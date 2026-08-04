import Combine
import Foundation

enum AppConfigurationError: Error {
    case unsupportedVersion
    case invalidValues
}

private struct PersonalizedConfiguration: Codable {
    let formatVersion: Int
    let gainDB: Double
    let selectedAudioDeviceUID: String
    let customMappingEnabled: Bool
    let buttonBindings: [String: ButtonAction]
    let buttonShortcuts: [String: CustomKeyboardShortcut]
    let buttonApplications: [String: CustomApplicationTarget]?
    let secondaryButtonBindings: [String: [String: ConfiguredButtonAction]]
    let applicationProfiles: [String: ApplicationButtonProfile]?
    let applicationLanguage: AppLanguage
    let showDockIcon: Bool
    let openMainWindowAtLaunch: Bool?
    let checksForPreReleaseUpdates: Bool?
}

final class AppSettings: ObservableObject {
    private enum Keys {
        static let gainDB = "gainDB"
        static let selectedAudioDeviceUID = "selectedAudioDeviceUID"
        static let customMappingEnabled = "customMappingEnabled"
        static let legacyExclusiveHID = "exclusiveHID"
        static let buttonBindings = "buttonBindings"
        static let buttonShortcuts = "buttonShortcuts"
        static let buttonApplications = "buttonApplications"
        static let secondaryButtonBindings = "secondaryButtonBindings"
        static let applicationProfiles = "applicationProfiles"
        static let peripheralIdentifier = "peripheralIdentifier"
        static let applicationLanguage = "applicationLanguage"
        static let showDockIcon = "showDockIcon"
        static let openMainWindowAtLaunch = "openMainWindowAtLaunch"
        static let checksForPreReleaseUpdates = "checksForPreReleaseUpdates"
        static let lastLaunchedBuild = "launch.lastLaunchedBuild"
        static let totalButtonPressCount = "usage.totalButtonPressCount"
        static let totalVoiceDuration = "usage.totalVoiceDuration"
        static let trustedPhoneIdentityFingerprints = "security.trustedPhoneIdentityFingerprints"
    }

    private let defaults: UserDefaults

    @Published var gainDB: Double {
        didSet { defaults.set(gainDB, forKey: Keys.gainDB) }
    }

    @Published var selectedAudioDeviceUID: String {
        didSet { defaults.set(selectedAudioDeviceUID, forKey: Keys.selectedAudioDeviceUID) }
    }

    @Published var customMappingEnabled: Bool {
        didSet { defaults.set(customMappingEnabled, forKey: Keys.customMappingEnabled) }
    }

    @Published var buttonBindings: [RemoteButton: ButtonAction] {
        didSet { saveBindings() }
    }

    @Published var buttonShortcuts: [RemoteButton: CustomKeyboardShortcut] {
        didSet { saveShortcuts() }
    }

    @Published var buttonApplications: [RemoteButton: CustomApplicationTarget] {
        didSet { saveApplications() }
    }

    @Published var secondaryButtonBindings: [RemoteButton: [ButtonTrigger: ConfiguredButtonAction]] {
        didSet { saveSecondaryBindings() }
    }

    @Published var applicationProfiles: [String: ApplicationButtonProfile] {
        didSet { saveApplicationProfiles() }
    }

    @Published var applicationLanguage: AppLanguage {
        didSet { defaults.set(applicationLanguage.rawValue, forKey: Keys.applicationLanguage) }
    }

    @Published var showDockIcon: Bool {
        didSet { defaults.set(showDockIcon, forKey: Keys.showDockIcon) }
    }

    @Published var openMainWindowAtLaunch: Bool {
        didSet { defaults.set(openMainWindowAtLaunch, forKey: Keys.openMainWindowAtLaunch) }
    }

    @Published var checksForPreReleaseUpdates: Bool {
        didSet {
            defaults.set(checksForPreReleaseUpdates, forKey: Keys.checksForPreReleaseUpdates)
        }
    }

    @Published private(set) var totalButtonPressCount: UInt64 {
        didSet {
            defaults.set(NSNumber(value: totalButtonPressCount), forKey: Keys.totalButtonPressCount)
        }
    }

    @Published private(set) var totalVoiceDuration: TimeInterval {
        didSet { defaults.set(totalVoiceDuration, forKey: Keys.totalVoiceDuration) }
    }

    @Published private(set) var trustedPhoneIdentityFingerprints: Set<String> {
        didSet {
            defaults.set(
                trustedPhoneIdentityFingerprints.sorted(),
                forKey: Keys.trustedPhoneIdentityFingerprints
            )
        }
    }

    var peripheralIdentifier: UUID? {
        get {
            guard let raw = defaults.string(forKey: Keys.peripheralIdentifier) else { return nil }
            return UUID(uuidString: raw)
        }
        set {
            defaults.set(newValue?.uuidString, forKey: Keys.peripheralIdentifier)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        gainDB = defaults.object(forKey: Keys.gainDB) == nil
            ? 10.0
            : defaults.double(forKey: Keys.gainDB)
        selectedAudioDeviceUID = defaults.string(forKey: Keys.selectedAudioDeviceUID) ?? ""
        if defaults.object(forKey: Keys.customMappingEnabled) != nil {
            customMappingEnabled = defaults.bool(forKey: Keys.customMappingEnabled)
        } else {
            customMappingEnabled = defaults.bool(forKey: Keys.legacyExclusiveHID)
        }

        if
            let data = defaults.data(forKey: Keys.buttonBindings),
            let decoded = try? JSONDecoder().decode([String: ButtonAction].self, from: data)
        {
            buttonBindings = Self.defaultBindings.merging(
                Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in
                    RemoteButton(rawValue: key).map { ($0, value) }
                })
            ) { _, saved in saved }
        } else {
            buttonBindings = Self.defaultBindings
        }

        if
            let data = defaults.data(forKey: Keys.buttonShortcuts),
            let decoded = try? JSONDecoder().decode([String: CustomKeyboardShortcut].self, from: data)
        {
            buttonShortcuts = Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in
                RemoteButton(rawValue: key).map { ($0, value) }
            })
        } else {
            buttonShortcuts = [:]
        }

        if
            let data = defaults.data(forKey: Keys.buttonApplications),
            let decoded = try? JSONDecoder().decode([String: CustomApplicationTarget].self, from: data)
        {
            buttonApplications = Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in
                guard value.isValid, let button = RemoteButton(rawValue: key) else { return nil }
                return (button, value)
            })
        } else {
            buttonApplications = [:]
        }

        if
            let data = defaults.data(forKey: Keys.secondaryButtonBindings),
            let decoded = try? JSONDecoder().decode(
                [String: [String: ConfiguredButtonAction]].self,
                from: data
            )
        {
            secondaryButtonBindings = Dictionary(uniqueKeysWithValues: decoded.compactMap { buttonKey, bindings in
                guard let button = RemoteButton(rawValue: buttonKey) else { return nil }
                let parsed = Dictionary(uniqueKeysWithValues: bindings.compactMap { triggerKey, binding in
                    ButtonTrigger(rawValue: triggerKey).map { ($0, binding) }
                })
                return parsed.isEmpty ? nil : (button, parsed)
            })
        } else {
            secondaryButtonBindings = [:]
        }

        if
            let data = defaults.data(forKey: Keys.applicationProfiles),
            let decoded = try? JSONDecoder().decode([String: ApplicationButtonProfile].self, from: data)
        {
            applicationProfiles = Dictionary(uniqueKeysWithValues: decoded.compactMap { key, profile in
                guard profile.application.isValid,
                      key == profile.application.bundleIdentifier
                else { return nil }
                return (key, profile)
            })
        } else {
            applicationProfiles = [:]
        }

        applicationLanguage = AppLanguage(
            rawValue: defaults.string(forKey: Keys.applicationLanguage) ?? ""
        ) ?? .system
        showDockIcon = defaults.object(forKey: Keys.showDockIcon) == nil
            ? true
            : defaults.bool(forKey: Keys.showDockIcon)
        openMainWindowAtLaunch = defaults.object(forKey: Keys.openMainWindowAtLaunch) == nil
            ? true
            : defaults.bool(forKey: Keys.openMainWindowAtLaunch)
        checksForPreReleaseUpdates = defaults.bool(forKey: Keys.checksForPreReleaseUpdates)
        totalButtonPressCount = (
            defaults.object(forKey: Keys.totalButtonPressCount) as? NSNumber
        )?.uint64Value ?? 0
        totalVoiceDuration = defaults.object(forKey: Keys.totalVoiceDuration) == nil
            ? 0
            : max(0, defaults.double(forKey: Keys.totalVoiceDuration))
        trustedPhoneIdentityFingerprints = Set(
            defaults.stringArray(forKey: Keys.trustedPhoneIdentityFingerprints) ?? []
        )
    }

    func action(for button: RemoteButton) -> ButtonAction {
        buttonBindings[button] ?? .disabled
    }

    func setAction(_ action: ButtonAction, for button: RemoteButton) {
        buttonBindings[button] = action
        if action != .customShortcut { buttonShortcuts[button] = nil }
        if action != .openApplication { buttonApplications[button] = nil }
    }

    func shortcut(for button: RemoteButton) -> CustomKeyboardShortcut? {
        buttonShortcuts[button]
    }

    func setShortcut(_ shortcut: CustomKeyboardShortcut?, for button: RemoteButton) {
        buttonShortcuts[button] = shortcut
    }

    func application(for button: RemoteButton) -> CustomApplicationTarget? {
        buttonApplications[button]
    }

    func setApplication(_ application: CustomApplicationTarget?, for button: RemoteButton) {
        buttonApplications[button] = application
    }

    func configuredAction(
        for button: RemoteButton,
        trigger: ButtonTrigger
    ) -> ConfiguredButtonAction {
        if trigger == .singleClick {
            return ConfiguredButtonAction(
                action: action(for: button),
                shortcut: shortcut(for: button),
                application: application(for: button)
            )
        }
        return secondaryButtonBindings[button]?[trigger] ?? .disabled
    }

    func setAction(_ action: ButtonAction, for button: RemoteButton, trigger: ButtonTrigger) {
        guard trigger != .singleClick else {
            setAction(action, for: button)
            return
        }

        var bindings = secondaryButtonBindings[button] ?? [:]
        if action == .disabled {
            bindings.removeValue(forKey: trigger)
        } else {
            let shortcut = action == .customShortcut ? bindings[trigger]?.shortcut : nil
            let application = action == .openApplication ? bindings[trigger]?.application : nil
            bindings[trigger] = ConfiguredButtonAction(
                action: action,
                shortcut: shortcut,
                application: application
            )
        }
        secondaryButtonBindings[button] = bindings.isEmpty ? nil : bindings
    }

    func setShortcut(
        _ shortcut: CustomKeyboardShortcut?,
        for button: RemoteButton,
        trigger: ButtonTrigger
    ) {
        guard trigger != .singleClick else {
            setShortcut(shortcut, for: button)
            return
        }
        guard var bindings = secondaryButtonBindings[button], var binding = bindings[trigger] else {
            return
        }
        binding.shortcut = shortcut
        bindings[trigger] = binding
        secondaryButtonBindings[button] = bindings
    }

    func setApplication(
        _ application: CustomApplicationTarget?,
        for button: RemoteButton,
        trigger: ButtonTrigger
    ) {
        guard trigger != .singleClick else {
            setApplication(application, for: button)
            return
        }
        guard var bindings = secondaryButtonBindings[button], var binding = bindings[trigger] else {
            return
        }
        binding.application = application
        bindings[trigger] = binding
        secondaryButtonBindings[button] = bindings
    }

    func addApplicationProfile(_ application: CustomApplicationTarget) {
        guard application.isValid else { return }
        if var existing = applicationProfiles[application.bundleIdentifier] {
            existing.application = application
            applicationProfiles[application.bundleIdentifier] = existing
        } else {
            applicationProfiles[application.bundleIdentifier] = ApplicationButtonProfile(
                application: application
            )
        }
    }

    func removeApplicationProfile(bundleIdentifier: String) {
        applicationProfiles.removeValue(forKey: bundleIdentifier)
    }

    func actionOverride(
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String
    ) -> ConfiguredButtonAction? {
        applicationProfiles[profileBundleIdentifier]?.actionOverride(
            for: button,
            trigger: trigger
        )
    }

    func setActionOverride(
        _ action: ButtonAction?,
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String
    ) {
        guard var profile = applicationProfiles[profileBundleIdentifier] else { return }
        if let action {
            let existing = profile.actionOverride(for: button, trigger: trigger) ??
                configuredAction(for: button, trigger: trigger)
            profile.setActionOverride(
                ConfiguredButtonAction(
                    action: action,
                    shortcut: action == .customShortcut ? existing.shortcut : nil,
                    application: action == .openApplication ? existing.application : nil
                ),
                for: button,
                trigger: trigger
            )
        } else {
            profile.setActionOverride(nil, for: button, trigger: trigger)
        }
        applicationProfiles[profileBundleIdentifier] = profile
    }

    func setShortcutOverride(
        _ shortcut: CustomKeyboardShortcut?,
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String
    ) {
        guard var profile = applicationProfiles[profileBundleIdentifier],
              var configured = profile.actionOverride(for: button, trigger: trigger)
        else { return }
        configured.shortcut = shortcut
        profile.setActionOverride(configured, for: button, trigger: trigger)
        applicationProfiles[profileBundleIdentifier] = profile
    }

    func setApplicationOverride(
        _ application: CustomApplicationTarget?,
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String
    ) {
        guard var profile = applicationProfiles[profileBundleIdentifier],
              var configured = profile.actionOverride(for: button, trigger: trigger)
        else { return }
        configured.application = application
        profile.setActionOverride(configured, for: button, trigger: trigger)
        applicationProfiles[profileBundleIdentifier] = profile
    }

    func effectiveConfiguredAction(
        for button: RemoteButton,
        trigger: ButtonTrigger,
        frontmostBundleIdentifier: String?
    ) -> ConfiguredButtonAction {
        if let frontmostBundleIdentifier,
           let configured = actionOverride(
               for: button,
               trigger: trigger,
               profileBundleIdentifier: frontmostBundleIdentifier
           )
        {
            return configured
        }
        return configuredAction(for: button, trigger: trigger)
    }

    func configuredAction(
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String?
    ) -> ConfiguredButtonAction {
        guard let profileBundleIdentifier else {
            return configuredAction(for: button, trigger: trigger)
        }
        return actionOverride(
            for: button,
            trigger: trigger,
            profileBundleIdentifier: profileBundleIdentifier
        ) ?? configuredAction(for: button, trigger: trigger)
    }

    func actionSelection(
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String?
    ) -> ButtonAction? {
        guard let profileBundleIdentifier else {
            return configuredAction(for: button, trigger: trigger).action
        }
        return actionOverride(
            for: button,
            trigger: trigger,
            profileBundleIdentifier: profileBundleIdentifier
        )?.action
    }

    func setAction(
        _ action: ButtonAction?,
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String?
    ) {
        if let profileBundleIdentifier {
            setActionOverride(
                action,
                for: button,
                trigger: trigger,
                profileBundleIdentifier: profileBundleIdentifier
            )
        } else if let action {
            setAction(action, for: button, trigger: trigger)
        }
    }

    func setShortcut(
        _ shortcut: CustomKeyboardShortcut?,
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String?
    ) {
        if let profileBundleIdentifier {
            setShortcutOverride(
                shortcut,
                for: button,
                trigger: trigger,
                profileBundleIdentifier: profileBundleIdentifier
            )
        } else {
            setShortcut(shortcut, for: button, trigger: trigger)
        }
    }

    func setApplication(
        _ application: CustomApplicationTarget?,
        for button: RemoteButton,
        trigger: ButtonTrigger,
        profileBundleIdentifier: String?
    ) {
        if let profileBundleIdentifier {
            setApplicationOverride(
                application,
                for: button,
                trigger: trigger,
                profileBundleIdentifier: profileBundleIdentifier
            )
        } else {
            setApplication(application, for: button, trigger: trigger)
        }
    }

    func hasSecondaryAction(
        for button: RemoteButton,
        frontmostBundleIdentifier: String? = nil
    ) -> Bool {
        [.doubleClick, .longPress].contains { trigger in
            effectiveConfiguredAction(
                for: button,
                trigger: trigger,
                frontmostBundleIdentifier: frontmostBundleIdentifier
            ).action != .disabled
        }
    }

    func resetBindings() {
        buttonBindings = Self.defaultBindings
        buttonShortcuts = [:]
        buttonApplications = [:]
        secondaryButtonBindings = [:]
        applicationProfiles = [:]
    }

    func recordButtonPress() {
        guard totalButtonPressCount < .max else { return }
        totalButtonPressCount += 1
    }

    func recordVoiceDuration(_ duration: TimeInterval) {
        guard duration.isFinite, duration > 0 else { return }
        totalVoiceDuration += duration
    }

    func isPhoneIdentityTrusted(_ fingerprint: String) -> Bool {
        trustedPhoneIdentityFingerprints.contains(fingerprint)
    }

    func trustPhoneIdentity(_ fingerprint: String) {
        guard !fingerprint.isEmpty else { return }
        trustedPhoneIdentityFingerprints.insert(fingerprint)
    }

    func clearTrustedPhoneIdentities() {
        trustedPhoneIdentityFingerprints.removeAll()
    }

    func recordLaunchAndDetectCompletedUpdate(
        currentBuild: String,
        sparkleHadLaunchedBefore: Bool
    ) -> Bool {
        let previousBuild = defaults.string(forKey: Keys.lastLaunchedBuild)
        defaults.set(currentBuild, forKey: Keys.lastLaunchedBuild)
        if
            let previousBuild,
            let previousBuildNumber = Int(previousBuild),
            let currentBuildNumber = Int(currentBuild)
        {
            return currentBuildNumber > previousBuildNumber
        }
        return previousBuild == nil && sparkleHadLaunchedBefore
    }

    func exportedConfigurationData() throws -> Data {
        let configuration = PersonalizedConfiguration(
            formatVersion: 1,
            gainDB: gainDB,
            selectedAudioDeviceUID: selectedAudioDeviceUID,
            customMappingEnabled: customMappingEnabled,
            buttonBindings: Dictionary(
                uniqueKeysWithValues: buttonBindings.map { ($0.key.rawValue, $0.value) }
            ),
            buttonShortcuts: Dictionary(
                uniqueKeysWithValues: buttonShortcuts.map { ($0.key.rawValue, $0.value) }
            ),
            buttonApplications: Dictionary(
                uniqueKeysWithValues: buttonApplications.map { ($0.key.rawValue, $0.value) }
            ),
            secondaryButtonBindings: Dictionary(
                uniqueKeysWithValues: secondaryButtonBindings.map { button, bindings in
                    (
                        button.rawValue,
                        Dictionary(uniqueKeysWithValues: bindings.map { ($0.key.rawValue, $0.value) })
                    )
                }
            ),
            applicationProfiles: applicationProfiles,
            applicationLanguage: applicationLanguage,
            showDockIcon: showDockIcon,
            openMainWindowAtLaunch: openMainWindowAtLaunch,
            checksForPreReleaseUpdates: checksForPreReleaseUpdates
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(configuration)
    }

    func importConfiguration(from data: Data) throws {
        let configuration = try JSONDecoder().decode(PersonalizedConfiguration.self, from: data)
        guard configuration.formatVersion == 1 else {
            throw AppConfigurationError.unsupportedVersion
        }
        guard configuration.gainDB.isFinite, (0...24).contains(configuration.gainDB) else {
            throw AppConfigurationError.invalidValues
        }

        let importedBindings = Dictionary(
            uniqueKeysWithValues: configuration.buttonBindings.compactMap { key, value in
                RemoteButton(rawValue: key).map { ($0, value) }
            }
        )
        let importedShortcuts = Dictionary(
            uniqueKeysWithValues: configuration.buttonShortcuts.compactMap { key, value in
                RemoteButton(rawValue: key).map { ($0, value) }
            }
        )
        let importedApplications: [RemoteButton: CustomApplicationTarget] = Dictionary(
            uniqueKeysWithValues: (configuration.buttonApplications ?? [:]).compactMap { key, value in
                guard value.isValid, let button = RemoteButton(rawValue: key) else { return nil }
                return (button, value)
            }
        )
        let importedSecondaryBindings: [RemoteButton: [ButtonTrigger: ConfiguredButtonAction]] =
            Dictionary(
                uniqueKeysWithValues: configuration.secondaryButtonBindings.compactMap { buttonKey, bindings in
                    guard let button = RemoteButton(rawValue: buttonKey) else { return nil }
                    let parsed = Dictionary(
                        uniqueKeysWithValues: bindings.compactMap { triggerKey, binding in
                            ButtonTrigger(rawValue: triggerKey).map { ($0, binding) }
                        }
                    )
                    return parsed.isEmpty ? nil : (button, parsed)
                }
            )
        let importedProfiles: [String: ApplicationButtonProfile] = Dictionary(
            uniqueKeysWithValues: (configuration.applicationProfiles ?? [:]).compactMap { key, profile in
                guard profile.application.isValid,
                      key == profile.application.bundleIdentifier
                else { return nil }
                return (key, profile)
            }
        )

        gainDB = configuration.gainDB
        selectedAudioDeviceUID = configuration.selectedAudioDeviceUID
        customMappingEnabled = configuration.customMappingEnabled
        buttonBindings = Self.defaultBindings.merging(importedBindings) { _, imported in imported }
        buttonShortcuts = importedShortcuts
        buttonApplications = importedApplications
        secondaryButtonBindings = importedSecondaryBindings
        applicationProfiles = importedProfiles
        applicationLanguage = configuration.applicationLanguage
        showDockIcon = configuration.showDockIcon
        if let openMainWindowAtLaunch = configuration.openMainWindowAtLaunch {
            self.openMainWindowAtLaunch = openMainWindowAtLaunch
        }
        if let checksForPreReleaseUpdates = configuration.checksForPreReleaseUpdates {
            self.checksForPreReleaseUpdates = checksForPreReleaseUpdates
        }
    }

    private func saveBindings() {
        let raw = Dictionary(uniqueKeysWithValues: buttonBindings.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: Keys.buttonBindings)
        }
    }

    private func saveShortcuts() {
        let raw = Dictionary(uniqueKeysWithValues: buttonShortcuts.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: Keys.buttonShortcuts)
        }
    }

    private func saveApplications() {
        let raw = Dictionary(
            uniqueKeysWithValues: buttonApplications.map { ($0.key.rawValue, $0.value) }
        )
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: Keys.buttonApplications)
        }
    }

    private func saveSecondaryBindings() {
        let raw = Dictionary(uniqueKeysWithValues: secondaryButtonBindings.map { button, bindings in
            (
                button.rawValue,
                Dictionary(uniqueKeysWithValues: bindings.map { ($0.key.rawValue, $0.value) })
            )
        })
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: Keys.secondaryButtonBindings)
        }
    }

    private func saveApplicationProfiles() {
        if let data = try? JSONEncoder().encode(applicationProfiles) {
            defaults.set(data, forKey: Keys.applicationProfiles)
        }
    }

    static let defaultBindings: [RemoteButton: ButtonAction] = [
        .power: .escape,
        .up: .arrowUp,
        .left: .arrowLeft,
        .ok: .returnKey,
        .right: .arrowRight,
        .down: .arrowDown,
        .back: .deleteBackward,
        .volumeUp: .volumeUp,
        .home: .showDesktop,
        .volumeDown: .volumeDown,
        .menu: .contextMenu,
        .tv: .appSwitcher,
    ]
}
