import CoreGraphics

struct ApplicationMediaKeyCommand: Equatable {
    let keyCode: CGKeyCode
    let flags: CGEventFlags
}

enum ApplicationMediaKeyPolicy {
    static func command(
        for action: ButtonAction,
        bundleIdentifier: String?
    ) -> ApplicationMediaKeyCommand? {
        guard bundleIdentifier == PresetApplication.neteaseMusic.bundleIdentifier else {
            return nil
        }
        switch action {
        case .playPause:
            return ApplicationMediaKeyCommand(keyCode: 49, flags: [])
        case .previousTrack:
            return ApplicationMediaKeyCommand(keyCode: 123, flags: .maskCommand)
        case .nextTrack:
            return ApplicationMediaKeyCommand(keyCode: 124, flags: .maskCommand)
        default:
            return nil
        }
    }
}
