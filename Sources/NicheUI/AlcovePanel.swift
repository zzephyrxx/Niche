import AppKit
import CoreFoundation
import NicheCore
import QuartzCore

/// Reads macOS 26/27 live Liquid Glass system intensity (`NSGlassTintAmount` global preference
/// plus Accessibility Reduce Transparency / Increase Contrast) so Niche's native glass automatically
/// tracks the user's exact macOS Liquid Glass slider in real time.
@MainActor
public enum SystemGlassEnvironment {
    public static func currentSystemTintAmount() -> Double? {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        guard let raw = CFPreferencesCopyAppValue("NSGlassTintAmount" as CFString, kCFPreferencesAnyApplication) else {
            return nil
        }
        if let num = raw as? NSNumber {
            return min(max(num.doubleValue, 0.0), 1.0)
        }
        return nil
    }

    public static var reduceTransparency: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    public static var increaseContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    public static func localizedSummary() -> String {
        if reduceTransparency {
            return "已开启「降低透明度」· 自动切换高可读柔雾"
        }
        guard #available(macOS 26.0, *) else {
            return "macOS 15 兼容模式 · 原生毛玻璃材质"
        }
        guard let tint = currentSystemTintAmount() else {
            return "系统原生标准液态玻璃"
        }
        let pct = Int((tint * 100.0).rounded())
        let level: String
        if tint < 0.25 {
            level = "清透"
        } else if tint < 0.65 {
            level = "均衡"
        } else {
            level = "柔雾"
        }
        return "系统当前液态玻璃：\(level)（强度 \(pct)%）"
    }
}

/// Non-interactive optical hairline rim overlay rendered crisp over rounded Liquid Glass corners.
@MainActor
private final class PanelBorderOverlayView: NSView {
    var borderEnabled: Bool = true {
        didSet { updateBorder() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 20
        layer?.backgroundColor = NSColor.clear.cgColor
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    func updateBorder() {
        guard let layer else { return }
        guard borderEnabled else {
            layer.borderWidth = 0
            layer.borderColor = NSColor.clear.cgColor
            return
        }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer.borderWidth = 0.75
        // Delicate specular optical edge matching macOS Liquid Glass craftsmanship
        layer.borderColor = isDark
            ? NSColor.white.withAlphaComponent(0.24).cgColor
            : NSColor.black.withAlphaComponent(0.11).cgColor
    }
}

/// Dedicated rounded CALayer shadow caster sitting cleanly behind `NSGlassEffectView` inside
/// transparent window margins so `NSPanel.hasShadow` stays `false` (ZERO rectangular WindowServer box!)
/// while delivering an authentic, optional, rounded macOS elevation shadow.
@MainActor
private final class RoundedShadowCasterView: NSView {
    var shadowEnabled: Bool = true {
        didSet { updateShadow() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 20
        layer?.masksToBounds = false
        updateShadow()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        updateShadowPath()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateShadow()
    }

    func updateShadow() {
        guard let layer else { return }
        guard shadowEnabled else {
            layer.shadowOpacity = 0
            layer.backgroundColor = NSColor.clear.cgColor
            return
        }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        // Almost-invisible fill purely to ensure CoreAnimation composites the rounded shadowPath reliably
        layer.backgroundColor = NSColor.black.withAlphaComponent(0.004).cgColor
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = isDark ? 0.44 : 0.22
        layer.shadowRadius = 15
        layer.shadowOffset = CGSize(width: 0, height: -7)
        updateShadowPath()
    }

    private func updateShadowPath() {
        guard let layer, bounds.width > 4, bounds.height > 4 else { return }
        layer.shadowPath = CGPath(roundedRect: bounds, cornerWidth: 20, cornerHeight: 20, transform: nil)
    }
}

/// Pure AppKit borderless floating panel rendered with native macOS 26/27 Interactive Liquid Glass
/// (`NSGlassEffectView`), delicate optional hairline rim, and clean rounded shadow without any
/// rectangular WindowServer outer frame.
@MainActor
public final class AlcovePanel: NSPanel {
    public private(set) var activeMaterialName: String = "NSVisualEffectView"
    public private(set) var currentGlassTheme: GlassThemeStyle = .auto
    public private(set) var panelBorderEnabled: Bool = true
    public private(set) var panelShadowEnabled: Bool = true

    public var isInternalDragActive: Bool = false
    public var shouldSuppressOutsideDismiss: (() -> Bool)?
    public var onDismissRequested: (() -> Void)?

    // Transparent shadow-bleed margins around the visible glass surface (kept zero-cost inside the same window)
    private let shadowPadX: CGFloat = 22
    private let shadowPadTop: CGFloat = 10
    private let shadowPadBottom: CGFloat = 26

    private var glassSurfaceView: AnyObject?
    private var legacyVisualEffectView: NSVisualEffectView?
    private var legacyTintOverlay: NSView?
    private var shadowCasterView: RoundedShadowCasterView?
    private var borderOverlayView: PanelBorderOverlayView?

    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private nonisolated(unsafe) var accessibilityObserver: NSObjectProtocol?
    private nonisolated(unsafe) var themeObserver: NSObjectProtocol?

    public init(contentViewController: NSViewController) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 288, height: 376),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        // ALWAYS false so WindowServer never paints a square outer border around rounded Liquid Glass!
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none

        let childView = contentViewController.view
        childView.translatesAutoresizingMaskIntoConstraints = false
        self.contentView = makeSurface(embedding: childView)

        installSystemGlassObservers()
        applyGlassTheme(.auto)
    }

    deinit {
        if let accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)
        }
        if let themeObserver {
            DistributedNotificationCenter.default().removeObserver(themeObserver)
        }
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    /// Exact visible rounded glass frame in AppKit screen coordinates (excluding transparent shadow bleed).
    public var visibleGlassFrameInScreen: NSRect {
        NSRect(
            x: frame.minX + shadowPadX,
            y: frame.minY + shadowPadBottom,
            width: max(0, frame.width - shadowPadX * 2),
            height: max(0, frame.height - shadowPadTop - shadowPadBottom)
        )
    }

    public func applyPanelChrome(borderEnabled: Bool, shadowEnabled: Bool) {
        panelBorderEnabled = borderEnabled
        panelShadowEnabled = shadowEnabled
        borderOverlayView?.borderEnabled = borderEnabled
        shadowCasterView?.shadowEnabled = shadowEnabled
    }

    /// Applies the user's chosen Liquid Glass theme — when `.auto`, dynamically syncs
    /// `NSGlassEffectView.style` and `tintColor` to macOS's live `NSGlassTintAmount` slider
    /// and Accessibility Reduce Transparency setting.
    public func applyGlassTheme(_ theme: GlassThemeStyle) {
        currentGlassTheme = theme

        if #available(macOS 26.0, *), let glass = glassSurfaceView as? NSGlassEffectView {
            let reduceTrans = SystemGlassEnvironment.reduceTransparency
            let incContrast = SystemGlassEnvironment.increaseContrast
            let sysTint = SystemGlassEnvironment.currentSystemTintAmount()

            switch theme {
            case .auto:
                if reduceTrans {
                    glass.style = .regular
                    glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(0.72)
                    activeMaterialName = "NSGlassEffectView (Auto · Reduce Transparency)"
                } else if let t = sysTint {
                    if t < 0.25 {
                        glass.style = .clear
                        let alpha = t > 0.02 ? CGFloat(t * 0.14) : 0
                        glass.tintColor = alpha > 0 ? NSColor.windowBackgroundColor.withAlphaComponent(alpha) : nil
                    } else if t < 0.65 {
                        glass.style = .regular
                        let alpha = CGFloat((t - 0.25) * 0.22) + (incContrast ? 0.06 : 0)
                        glass.tintColor = alpha > 0.01 ? NSColor.windowBackgroundColor.withAlphaComponent(alpha) : nil
                    } else {
                        glass.style = .regular
                        let alpha = CGFloat(0.09 + (t - 0.65) * 0.30) + (incContrast ? 0.08 : 0)
                        glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(min(alpha, 0.36))
                    }
                    let pct = Int((t * 100.0).rounded())
                    activeMaterialName = "NSGlassEffectView (Auto · System Glass \(pct)%)"
                } else {
                    glass.style = .regular
                    glass.tintColor = incContrast ? NSColor.windowBackgroundColor.withAlphaComponent(0.14) : nil
                    activeMaterialName = "NSGlassEffectView (Auto · Regular)"
                }

            case .clear:
                glass.style = .clear
                glass.tintColor = nil
                activeMaterialName = "NSGlassEffectView (Clear Liquid Glass)"

            case .regular:
                glass.style = .regular
                glass.tintColor = nil
                activeMaterialName = "NSGlassEffectView (Regular Liquid Glass)"

            case .tinted:
                glass.style = .regular
                glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(0.24)
                activeMaterialName = "NSGlassEffectView (Tinted Liquid Glass)"
            }
        } else if let visual = legacyVisualEffectView {
            let reduceTrans = SystemGlassEnvironment.reduceTransparency
            switch theme {
            case .clear:
                visual.material = .hudWindow
                legacyTintOverlay?.layer?.backgroundColor = NSColor.clear.cgColor
            case .regular:
                visual.material = .popover
                legacyTintOverlay?.layer?.backgroundColor = NSColor.clear.cgColor
            case .tinted:
                visual.material = .windowBackground
                legacyTintOverlay?.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.28).cgColor
            case .auto:
                visual.material = reduceTrans ? .windowBackground : .popover
                legacyTintOverlay?.layer?.backgroundColor = reduceTrans
                    ? NSColor.windowBackgroundColor.withAlphaComponent(0.45).cgColor
                    : NSColor.clear.cgColor
            }
        }
    }

    private func makeSurface(embedding childView: NSView) -> NSView {
        let wrapper = NSView()
        wrapper.wantsLayer = true
        wrapper.layer?.backgroundColor = NSColor.clear.cgColor
        wrapper.layer?.masksToBounds = false

        let caster = RoundedShadowCasterView()
        caster.translatesAutoresizingMaskIntoConstraints = false
        caster.shadowEnabled = panelShadowEnabled
        self.shadowCasterView = caster
        wrapper.addSubview(caster)

        let surfaceHost: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = 20
            glass.wantsLayer = true
            glass.layer?.cornerRadius = 20
            glass.layer?.masksToBounds = true
            glass.translatesAutoresizingMaskIntoConstraints = false
            if #available(macOS 27.0, *) {
                glass.effectIsInteractive = true
            }
            glass.contentView = childView
            self.glassSurfaceView = glass
            surfaceHost = glass
        } else {
            let visual = NSVisualEffectView()
            visual.material = .popover
            visual.blendingMode = .behindWindow
            visual.state = .active
            visual.wantsLayer = true
            visual.layer?.cornerRadius = 20
            visual.layer?.masksToBounds = true
            visual.translatesAutoresizingMaskIntoConstraints = false

            let tintOverlay = NSView()
            tintOverlay.wantsLayer = true
            tintOverlay.translatesAutoresizingMaskIntoConstraints = false
            visual.addSubview(tintOverlay)
            visual.addSubview(childView)
            NSLayoutConstraint.activate([
                tintOverlay.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
                tintOverlay.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
                tintOverlay.topAnchor.constraint(equalTo: visual.topAnchor),
                tintOverlay.bottomAnchor.constraint(equalTo: visual.bottomAnchor),
                childView.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
                childView.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
                childView.topAnchor.constraint(equalTo: visual.topAnchor),
                childView.bottomAnchor.constraint(equalTo: visual.bottomAnchor)
            ])
            self.legacyVisualEffectView = visual
            self.legacyTintOverlay = tintOverlay
            activeMaterialName = "NSVisualEffectView (.popover fallback)"
            surfaceHost = visual
        }
        wrapper.addSubview(surfaceHost)

        let rim = PanelBorderOverlayView()
        rim.translatesAutoresizingMaskIntoConstraints = false
        rim.borderEnabled = panelBorderEnabled
        self.borderOverlayView = rim
        wrapper.addSubview(rim)

        NSLayoutConstraint.activate([
            surfaceHost.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: shadowPadX),
            surfaceHost.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -shadowPadX),
            surfaceHost.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: shadowPadTop),
            surfaceHost.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -shadowPadBottom),

            caster.leadingAnchor.constraint(equalTo: surfaceHost.leadingAnchor),
            caster.trailingAnchor.constraint(equalTo: surfaceHost.trailingAnchor),
            caster.topAnchor.constraint(equalTo: surfaceHost.topAnchor),
            caster.bottomAnchor.constraint(equalTo: surfaceHost.bottomAnchor),

            rim.leadingAnchor.constraint(equalTo: surfaceHost.leadingAnchor),
            rim.trailingAnchor.constraint(equalTo: surfaceHost.trailingAnchor),
            rim.topAnchor.constraint(equalTo: surfaceHost.topAnchor),
            rim.bottomAnchor.constraint(equalTo: surfaceHost.bottomAnchor)
        ])

        return wrapper
    }

    private func installSystemGlassObservers() {
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.applyGlassTheme(self.currentGlassTheme)
            }
        }
        themeObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.applyGlassTheme(self.currentGlassTheme)
            }
        }
    }

    public func showAnchored(below triggerFrame: CGRect?, preferredSize: NSSize) {
        applyGlassTheme(currentGlassTheme)

        let finalFrame = anchoredFrame(below: triggerFrame, preferredSize: preferredSize)
        let startFrame = NSRect(
            x: finalFrame.origin.x,
            y: finalFrame.origin.y + 7,
            width: finalFrame.width,
            height: finalFrame.height
        )

        setFrame(startFrame, display: false)
        alphaValue = 0.0
        orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            self.animator().setFrame(finalFrame, display: true)
            self.animator().alphaValue = 1.0
        }

        installDismissMonitors()
    }

    public func updateSizeAnchored(below triggerFrame: CGRect?, preferredSize: NSSize, animated: Bool = true) {
        guard isVisible else { return }
        let targetFrame = anchoredFrame(below: triggerFrame, preferredSize: preferredSize)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                self.animator().setFrame(targetFrame, display: true)
            }
        } else {
            setFrame(targetFrame, display: true)
        }
    }

    public func hideAnimated() {
        removeDismissMonitors()
        guard isVisible else { return }
        let target = NSRect(
            x: frame.origin.x,
            y: frame.origin.y + 5,
            width: frame.width,
            height: frame.height
        )
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            self.animator().setFrame(target, display: true)
            self.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.orderOut(nil)
            }
        })
    }

    private func anchoredFrame(below triggerFrame: CGRect?, preferredSize: NSSize) -> NSRect {
        let screen = screenContaining(triggerFrame) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let full = screen?.frame ?? visible

        let glassW = preferredSize.width
        let glassH = min(preferredSize.height, visible.height - 28)

        let anchorCenterX = triggerFrame?.midX ?? (full.maxX - glassW / 2 - 16)
        let clampedGlassX = min(max(anchorCenterX - glassW / 2, visible.minX + 10), visible.maxX - glassW - 10)
        let glassTopY = (triggerFrame?.minY ?? visible.maxY) - 6
        let glassBottomY = glassTopY - glassH

        // Expand outward by transparent shadow bleed while keeping visible glass perfectly anchored
        return NSRect(
            x: clampedGlassX - shadowPadX,
            y: glassBottomY - shadowPadBottom,
            width: glassW + shadowPadX * 2,
            height: glassH + shadowPadTop + shadowPadBottom
        )
    }

    private func screenContaining(_ rect: CGRect?) -> NSScreen? {
        guard let rect else { return NSScreen.main }
        return NSScreen.screens.first { $0.frame.intersects(rect) }
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self,
                      self.isVisible,
                      !self.isInternalDragActive,
                      !(self.shouldSuppressOutsideDismiss?() ?? false) else {
                    return
                }
                let loc = NSEvent.mouseLocation
                if !self.visibleGlassFrameInScreen.contains(loc) {
                    self.onDismissRequested?()
                }
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.onDismissRequested?()
                return nil
            }
            return event
        }
    }

    private func removeDismissMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}
