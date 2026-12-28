import AppKit
import CoreFoundation
import NicheCore
import QuartzCore

/// Reads macOS 26/27 live Liquid Glass system intensity (`NSGlassTintAmount` global preference
/// plus Accessibility Reduce Transparency / Increase Contrast) so Niche's native glass automatically
/// tracks the user's exact macOS Liquid Glass slider in real time.
@MainActor
public enum SystemGlassEnvironment {
    /// Returns the system Liquid Glass tint intensity in `0.0...1.0` if configured by macOS 26/27
    /// (`0.0` = Clear / maximal translucency, `1.0` = Tinted / higher frosted legibility).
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

    /// Human-readable live summary shown in Settings -> Appearance.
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

/// Pure AppKit borderless floating panel rendered with native macOS 26/27 Interactive Liquid Glass
/// (`NSGlassEffectView`) and graceful macOS 15 `NSVisualEffectView` fallback.
///
/// Crucial macOS 26/27 detail: `hasShadow` MUST be `false` when hosting `NSGlassEffectView`
/// inside a borderless `NSPanel`, otherwise WindowServer draws a harsh rectangular shadow/frame
/// outside the rounded glass corners (`NSGlassEffectView` renders its own native optical edge & shadow).
@MainActor
public final class AlcovePanel: NSPanel {
    public private(set) var activeMaterialName: String = "NSVisualEffectView"
    public private(set) var currentGlassTheme: GlassThemeStyle = .auto
    public var isInternalDragActive: Bool = false
    public var shouldSuppressOutsideDismiss: (() -> Bool)?
    public var onDismissRequested: (() -> Void)?

    private var glassSurfaceView: AnyObject?
    private var legacyVisualEffectView: NSVisualEffectView?
    private var legacyTintOverlay: NSView?

    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private nonisolated(unsafe) var accessibilityObserver: NSObjectProtocol?
    private nonisolated(unsafe) var themeObserver: NSObjectProtocol?

    public init(contentViewController: NSViewController) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 244, height: 340),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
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
                    // Continuously mirror macOS 26/27 system Liquid Glass intensity (0.0 Clear -> 1.0 Tinted)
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
        if #available(macOS 26.0, *) {
            // Disable rectangular NSPanel shadow so zero square outer border bleeds past rounded glass corners
            self.hasShadow = false

            let wrapper = NSView()
            wrapper.wantsLayer = true
            wrapper.layer?.backgroundColor = NSColor.clear.cgColor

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

            wrapper.addSubview(glass)
            NSLayoutConstraint.activate([
                glass.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor),
                glass.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor),
                glass.topAnchor.constraint(equalTo: wrapper.topAnchor),
                glass.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor)
            ])
            return wrapper
        } else {
            self.hasShadow = true
            let visual = NSVisualEffectView()
            visual.material = .popover
            visual.blendingMode = .behindWindow
            visual.state = .active
            visual.wantsLayer = true
            visual.layer?.cornerRadius = 20
            visual.layer?.masksToBounds = true
            visual.layer?.borderWidth = 0.5
            visual.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor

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
            return visual
        }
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
        // Re-sync live system Liquid Glass intensity right before every reveal (< 0.05 ms)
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

        let width = preferredSize.width
        let height = min(preferredSize.height, visible.height - 24)

        let anchorCenterX = triggerFrame?.midX ?? (full.maxX - width / 2 - 16)
        let clampedX = min(max(anchorCenterX - width / 2, visible.minX + 10), visible.maxX - width - 10)
        let topY = (triggerFrame?.minY ?? visible.maxY) - 6
        return NSRect(x: clampedX, y: topY - height, width: width, height: height)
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
                if !self.frame.contains(loc) {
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
