import AppKit

let isSelfTest = CommandLine.arguments.contains("--self-test")
let app = NSApplication.shared
let delegate = AppDelegate(runSelfTest: isSelfTest)
app.delegate = delegate
app.run()
