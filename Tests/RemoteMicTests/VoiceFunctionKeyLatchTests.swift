import Testing
@testable import RemoteMic

@Suite("Voice Fn hold")
struct VoiceFunctionKeyLatchTests {
    @Test func holdsThroughBluetoothDrainAndAcrossVoiceSources() {
        #expect(VoiceFunctionKeyPolicy.shouldHold(
            remoteButtonPressed: true,
            bluetoothStreaming: false,
            bluetoothDrainPending: false,
            mobileStreaming: false
        ))
        #expect(VoiceFunctionKeyPolicy.shouldHold(
            remoteButtonPressed: false,
            bluetoothStreaming: true,
            bluetoothDrainPending: false,
            mobileStreaming: false
        ))
        #expect(VoiceFunctionKeyPolicy.shouldHold(
            remoteButtonPressed: false,
            bluetoothStreaming: false,
            bluetoothDrainPending: true,
            mobileStreaming: false
        ))
        #expect(VoiceFunctionKeyPolicy.shouldHold(
            remoteButtonPressed: false,
            bluetoothStreaming: false,
            bluetoothDrainPending: false,
            mobileStreaming: true
        ))
        #expect(!VoiceFunctionKeyPolicy.shouldHold(
            remoteButtonPressed: false,
            bluetoothStreaming: false,
            bluetoothDrainPending: false,
            mobileStreaming: false
        ))
    }

    @Test func emitsOnePressAndOneReleasePerStream() {
        var latch = VoiceFunctionKeyLatch()

        #expect(latch.transition(streaming: true) == .press)
        #expect(latch.transition(streaming: true) == nil)
        #expect(latch.isHeld)
        #expect(latch.transition(streaming: false) == .release)
        #expect(latch.transition(streaming: false) == nil)
        #expect(!latch.isHeld)
    }

    @Test func retriggersOnlyAfterARealButtonReleaseWhileFnIsHeld() {
        #expect(VoiceFunctionKeyPolicy.shouldRetrigger(
            functionKeyHeld: true,
            remoteButtonWasReleased: true
        ))
        #expect(!VoiceFunctionKeyPolicy.shouldRetrigger(
            functionKeyHeld: true,
            remoteButtonWasReleased: false
        ))
        #expect(!VoiceFunctionKeyPolicy.shouldRetrigger(
            functionKeyHeld: false,
            remoteButtonWasReleased: true
        ))
    }

    @Test func rollsBackFailedTransitions() {
        var latch = VoiceFunctionKeyLatch()

        let press = latch.transition(streaming: true)
        #expect(press == .press)
        latch.rollback(.press)
        #expect(!latch.isHeld)

        #expect(latch.transition(streaming: true) == .press)
        let release = latch.transition(streaming: false)
        #expect(release == .release)
        latch.rollback(.release)
        #expect(latch.isHeld)
    }
}
