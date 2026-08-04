import Darwin
import Testing
@testable import RemoteMic

@Suite("Single app instance")
struct SingleInstancePolicyTests {
    @Test func allowsTheOnlyProcessAfterAcquiringTheLock() {
        #expect(SingleInstancePolicy.shouldRun(
            currentProcessIdentifier: 100,
            runningProcessIdentifiers: [100],
            didAcquireLock: true
        ))
    }

    @Test func rejectsAnotherRunningProcessOrAContendedLock() {
        #expect(!SingleInstancePolicy.shouldRun(
            currentProcessIdentifier: 100,
            runningProcessIdentifiers: [100, 200],
            didAcquireLock: true
        ))
        #expect(!SingleInstancePolicy.shouldRun(
            currentProcessIdentifier: 100,
            runningProcessIdentifiers: [],
            didAcquireLock: false
        ))
    }
}
