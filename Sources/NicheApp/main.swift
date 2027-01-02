import AppKit
import Foundation
import NicheMenuBarEngine

// Fast headless emergency icon restoration invoked by CrashRecoveryGuardian if Niche ever crashes.
if CommandLine.arguments.contains(CrashRecoveryGuardian.emergencyRestoreFlag) {
    MainActor.assumeIsolated {
        _ = CrashRecoveryGuardian.performEmergencyRestore()
    }
    exit(0)
}

let isSelfTest = CommandLine.arguments.contains("--self-test")
let isPreviewUpdate = CommandLine.arguments.contains("--preview-update")
    || ProcessInfo.processInfo.environment["NICHE_PREVIEW_UPDATE"] == "1"
let isPreviewChangelog = CommandLine.arguments.contains("--preview-changelog")
    || ProcessInfo.processInfo.environment["NICHE_PREVIEW_CHANGELOG"] == "1"
let app = NSApplication.shared
let delegate = AppDelegate(
    runSelfTest: isSelfTest,
    previewUpdate: isPreviewUpdate,
    previewChangelog: isPreviewChangelog
)
app.delegate = delegate
app.run()
