import AppKit
import Foundation
import NicheCore

/// Manages Niche's single menu bar trigger icon.
///
/// - On **macOS 27+**: Creates STRICTLY ONE `NSStatusItem` (`triggerItem`) with ZERO spacer item,
///   so Niche NEVER forces macOS 27 into horizontal overflow and NEVER triggers the `»` double arrow.
/// - On **macOS 15–26**: Optionally creates a zero-icon spacer for legacy Sequoia compatibility.
@MainActor
public final class SingleIconHider {
    public let triggerItem: NSStatusItem
    public let legacySpacerItem: NSStatusItem?

    public private(set) var isHiddenZoneCollapsed: Bool = false
    public var currentStyle: TriggerIconStyle = .nicheGrid {
        didSet { updateTriggerAppearance(isOpen: isPanelOpen) }
    }
    /// Reserved slot for the future official Niche logo asset (template NSImage).
    public var customLogoImage: NSImage? {
        didSet { updateTriggerAppearance(isOpen: isPanelOpen) }
    }

    private var isPanelOpen: Bool = false
    public var onTriggerClicked: (() -> Void)?
    public var onTriggerRightClicked: (() -> Void)?

    public init(enableLegacySpacer: Bool) {
        triggerItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        triggerItem.autosaveName = "dev.niche.app.trigger"

        if enableLegacySpacer {
            let sp = NSStatusBar.system.statusItem(withLength: 0)
            sp.autosaveName = "dev.niche.app.legacySpacer"
            sp.button?.title = ""
            sp.button?.image = nil
            sp.button?.isEnabled = false
            sp.button?.alphaValue = 0.0
            legacySpacerItem = sp
        } else {
            legacySpacerItem = nil
        }

        updateTriggerAppearance(isOpen: false)
        triggerItem.button?.target = self
        triggerItem.button?.action = #selector(handleTriggerButton(_:))
        triggerItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func handleTriggerButton(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            onTriggerRightClicked?()
        } else {
            onTriggerClicked?()
        }
    }

    public func updateTriggerAppearance(isOpen: Bool) {
        isPanelOpen = isOpen
        if let logo = customLogoImage {
            logo.isTemplate = true
            triggerItem.button?.image = logo
        } else {
            let name = isOpen ? currentStyle.openSymbolName : currentStyle.closedSymbolName
            let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            let img = NSImage(systemSymbolName: name, accessibilityDescription: "Niche")?
                .withSymbolConfiguration(cfg)
            img?.isTemplate = true
            triggerItem.button?.image = img
        }
        triggerItem.button?.toolTip = "Niche"
    }

    public var triggerFrameAppKit: CGRect? {
        triggerItem.button?.window?.frame
    }

    public var triggerFrameAX: CGRect? {
        guard let win = triggerItem.button?.window,
              let screen = win.screen ?? NSScreen.main else {
            return nil
        }
        let f = win.frame
        return CGRect(x: f.minX, y: screen.frame.maxY - f.maxY, width: f.width, height: f.height)
    }

    /// Legacy macOS 15–26 spacer collapse (no-op on macOS 27+, where NativeControlCenterHider is used).
    public func setLegacySpacerCollapsed(_ collapsed: Bool, hasHiddenItems: Bool) {
        guard let sp = legacySpacerItem else {
            isHiddenZoneCollapsed = false
            return
        }
        let shouldCollapse = collapsed && hasHiddenItems
        isHiddenZoneCollapsed = shouldCollapse
        sp.length = shouldCollapse ? 10_000 : 0
    }
}
