import Foundation
import NicheCore

/// Crash-safe emergency restoration guardian that guarantees Niche-hidden menu bar icons
/// and Protection Override Live Activities are automatically released if Niche ever crashes
/// (`SIGTRAP`, `SIGABRT`, `SIGSEGV`, `SIGBUS`, `NSException`, or even `SIGKILL` / Force Quit).
///
/// Architecture:
/// - **Zero CPU / zero polling wakeups**: spawns a tiny `/bin/sh` child blocked on `read` over an
///   anonymous kernel pipe held open by Niche (only while at least one item is actually hidden).
/// - **Clean quit / intentional restart**: Niche removes the sentinel file and closes the pipe;
///   the child wakes on EOF, sees no sentinel, and exits immediately without touching any icons.
/// - **Unexpected crash / Force Quit**: the macOS kernel immediately closes the pipe write-end ->
///   the child wakes on EOF, sees the sentinel still present, and launches `Niche --emergency-restore`
///   (same code signature & Security-Scoped Bookmark) to restore all entries in `SwitchLedger` in ~30 ms.
@MainActor
public final class CrashRecoveryGuardian {
    public static let emergencyRestoreFlag = "--emergency-restore"

    private let sentinelURL: URL
    private let executablePath: String
    private var guardianProcess: Process?
    private var keepAlivePipe: Pipe?
    private var isArmed = false

    private nonisolated(unsafe) static var activeExceptionRestoreHandler: (@Sendable () -> Void)?
    private static var exceptionHandlerInstalled = false

    public init(
        sentinelURL: URL? = nil,
        executablePath: String? = nil
    ) {
        self.sentinelURL = sentinelURL ?? Self.defaultSentinelURL()
        self.executablePath = executablePath
            ?? Bundle.main.executablePath
            ?? CommandLine.arguments.first
            ?? ""
    }

    public static func defaultSentinelURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base
            .appendingPathComponent("Niche", isDirectory: true)
            .appendingPathComponent(".crash_guardian_active")
    }

    /// Registers an Objective-C `NSException` safety net in addition to the out-of-process pipe guardian.
    public static func installUncaughtExceptionRestore(_ handler: @escaping @Sendable () -> Void) {
        activeExceptionRestoreHandler = handler
        guard !exceptionHandlerInstalled else { return }
        exceptionHandlerInstalled = true
        NSSetUncaughtExceptionHandler { _ in
            CrashRecoveryGuardian.activeExceptionRestoreHandler?()
        }
    }

    /// Arms or disarms the zero-CPU pipe guardian based on whether Niche currently holds hidden state.
    public func syncArmedState(hasManagedHiddenState: Bool) {
        if hasManagedHiddenState {
            armIfNeeded()
        } else {
            disarmCleanly()
        }
    }

    public var isCurrentlyArmed: Bool { isArmed }

    /// Writes the active sentinel and ensures the zero-CPU pipe guardian process is waiting on EOF.
    public func armIfNeeded() {
        guard !executablePath.isEmpty, FileManager.default.isExecutableFile(atPath: executablePath) else {
            return
        }
        writeSentinel()
        isArmed = true

        if let proc = guardianProcess, proc.isRunning {
            return
        }

        let pipe = Pipe()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Blocks in kernel `read()` with 0% CPU until Niche closes the pipe or dies for ANY reason.
        let script = """
        SENTINEL="$1"
        NICHE_BIN="$2"
        IFS= read -r _ || true
        if [ -f "$SENTINEL" ] && [ -x "$NICHE_BIN" ]; then
            "$NICHE_BIN" --emergency-restore >/dev/null 2>&1 || true
        fi
        """
        proc.arguments = ["-c", script, "niche-crash-guardian", sentinelURL.path, executablePath]
        proc.standardInput = pipe.fileHandleForReading
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
            // Close our copy of the read-end so only the guardian holds it; keep write-end open!
            try? pipe.fileHandleForReading.close()
            guardianProcess = proc
            keepAlivePipe = pipe
        } catch {
            try? pipe.fileHandleForReading.close()
            try? pipe.fileHandleForWriting.close()
        }
    }

    /// Cleanly disarms the guardian on normal Quit, intentional Restart, or when nothing is hidden.
    /// Removes the sentinel BEFORE closing the pipe so the guardian exits silently with zero side effects.
    public func disarmCleanly() {
        isArmed = false
        removeSentinel()
        if let pipe = keepAlivePipe {
            try? pipe.fileHandleForWriting.close()
            keepAlivePipe = nil
        }
        guardianProcess = nil
    }

    /// Runs synchronously when invoked as `Niche --emergency-restore` (before `NSApplication` launches).
    /// Restores all Niche-hidden apps recorded in `SwitchLedger` and any Niche-hidden Live Activities.
    @discardableResult
    public static func performEmergencyRestore(
        switchLedger: SwitchLedger? = nil,
        nativeHider: NativeControlCenterHider? = nil,
        protectionOverrideHider: ProtectionOverrideHider? = nil,
        sentinelURL: URL? = nil
    ) -> Int {
        let ledger = switchLedger ?? SwitchLedger()
        let hider = nativeHider ?? NativeControlCenterHider()
        let protHider = protectionOverrideHider ?? ProtectionOverrideHider(nativeHider: hider)
        let sentinel = sentinelURL ?? defaultSentinelURL()

        var restored = 0
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27, hider.hasAccess {
            _ = hider.ensureSelfVisible()
            for entry in ledger.entries {
                let execURL = entry.executableURL.flatMap(URL.init(string:))
                if hider.setAllowed(true, forBundleID: entry.bundleID, appPath: entry.appPath, executableURL: execURL) {
                    restored += 1
                }
            }
            ledger.clearAll()
        }

        if ProtectionOverrideHider.isSupportedOnCurrentOS {
            protHider.restoreAllSynchronously()
        }

        try? FileManager.default.removeItem(at: sentinel)
        return restored
    }

    private func writeSentinel() {
        let dir = sentinelURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = "\(ProcessInfo.processInfo.processIdentifier)\n"
        try? payload.write(to: sentinelURL, atomically: true, encoding: .utf8)
    }

    private func removeSentinel() {
        try? FileManager.default.removeItem(at: sentinelURL)
    }
}
