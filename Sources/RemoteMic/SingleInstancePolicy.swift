import Darwin

enum SingleInstancePolicy {
    static func shouldRun(
        currentProcessIdentifier: pid_t,
        runningProcessIdentifiers: [pid_t],
        didAcquireLock: Bool
    ) -> Bool {
        didAcquireLock && !runningProcessIdentifiers.contains {
            $0 != currentProcessIdentifier
        }
    }
}
