import AppKit

let isSelfTest = CommandLine.arguments.contains("--self-test")
let isPreviewUpdate = CommandLine.arguments.contains("--preview-update")
    || ProcessInfo.processInfo.environment["NICHE_PREVIEW_UPDATE"] == "1"
let app = NSApplication.shared
let delegate = AppDelegate(runSelfTest: isSelfTest, previewUpdate: isPreviewUpdate)
app.delegate = delegate
app.run()
