import AppKit
import Darwin
import Foundation

/// Prevents two Remote Mic processes from competing for the same BLE and HID device.
/// The running-app check also detects older builds that predate the lock file, while
/// `flock` closes the race between two new builds launched at the same time.
final class AppSingleInstanceGuard {
    private let lockFileDescriptor: Int32

    private init(lockFileDescriptor: Int32) {
        self.lockFileDescriptor = lockFileDescriptor
    }

    deinit {
        flock(lockFileDescriptor, LOCK_UN)
        close(lockFileDescriptor)
    }

    @MainActor
    static func acquire() -> AppSingleInstanceGuard? {
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.hd838a.RemoteMic"
        let runningApplications = NSRunningApplication.runningApplications(
            withBundleIdentifier: bundleIdentifier
        ).filter {
            !$0.isTerminated && $0.processIdentifier != currentPID
        }

        guard SingleInstancePolicy.shouldRun(
            currentProcessIdentifier: currentPID,
            runningProcessIdentifiers: runningApplications.map(\.processIdentifier),
            didAcquireLock: true
        ) else {
            let existing = runningApplications.first
            AppLogger.shared.write(
                "APP DUPLICATE blocked existing_pid=\(existing?.processIdentifier ?? 0) " +
                    "stage=running_app"
            )
            existing?.activate(options: [])
            return nil
        }

        let safeIdentifier = bundleIdentifier.map { character in
            character.isLetter || character.isNumber || character == "." || character == "-"
                ? character
                : "_"
        }
        let lockURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(String(safeIdentifier)).\(getuid()).instance.lock"
        )
        let fileDescriptor = open(lockURL.path, O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard fileDescriptor >= 0 else {
            AppLogger.shared.write("APP INSTANCE lock_open_failed errno=\(errno)")
            return nil
        }

        let didAcquireLock = flock(fileDescriptor, LOCK_EX | LOCK_NB) == 0
        guard SingleInstancePolicy.shouldRun(
            currentProcessIdentifier: currentPID,
            runningProcessIdentifiers: [],
            didAcquireLock: didAcquireLock
        ) else {
            let lockError = errno
            close(fileDescriptor)
            let existing = NSRunningApplication.runningApplications(
                withBundleIdentifier: bundleIdentifier
            ).first {
                !$0.isTerminated && $0.processIdentifier != currentPID
            }
            existing?.activate(options: [])
            AppLogger.shared.write(
                "APP DUPLICATE blocked existing_pid=\(existing?.processIdentifier ?? 0) " +
                    "stage=file_lock errno=\(lockError)"
            )
            return nil
        }

        AppLogger.shared.write("APP INSTANCE acquired pid=\(currentPID)")
        return AppSingleInstanceGuard(lockFileDescriptor: fileDescriptor)
    }
}
