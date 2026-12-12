import Foundation
import OSLog

/// The one store for the user's settings. The App Store build (`APPSTORE`, since 1.1.1) and the
/// notarized build (`DIRECT`) keep them in the App Group suite so they share them (design 9.1); the
/// build from source uses the standard defaults. Stays on `UserDefaults.standard` on purpose, because it is per build: window frame
/// autosave, the `outputBookmark`, a declined shared folder (`outputPathDeclined`), whether the App
/// Store build published its own folder's path once (`outputPathPublished`), the system's `AppleLanguages`, the system-audio permission's
/// outcome (`systemAudioChecked`, `systemAudioHeard`: macOS asks each app), the first launch and
/// update (`onboardingVersion`, `lastLaunchedBuild`), the models loaded once (`prepared.<model>`),
/// and DEBUG selftest flags from launch arguments.
/// `AppleLanguages` must stay in the app's own domain (macOS reads it only there), so the interface
/// language is mirrored under `languageKey` in `store`; the shared builds copy the mirror into
/// `AppleLanguages` at launch (`syncLanguage`), which applies from the next launch.
/// Every key read or written through `store` is listed in `sharedKeys` / `sharedKeyPrefixes`
/// (PrefsTests checks the sources): those are the keys the App Store build moves into the suite.
enum Prefs {
    static let store: UserDefaults = {
        #if DEBUG
        HandoffSelftest.refuseRealIDs()
        // `--selftest-handoff … --selftest-suite <name>`: a test suite instead of the App Group, so the
        // live tests never touch the user's settings. The App Store build moves into it as into the group.
        if let name = HandoffSelftest.suiteName, let suite = UserDefaults(suiteName: name) {
            #if APPSTORE
            moveOnce(from: .standard, to: suite)
            #endif
            return suite
        }
        #endif
        #if APPSTORE
        if let id = groupIdentifier(Bundle.main), let suite = UserDefaults(suiteName: id) {
            #if APPSTORE
            moveOnce(from: .standard, to: suite)
            #endif
            return suite
        }
        DiagLog("prefs").error("No App Group in Info.plist (BandjeAppGroup); settings stay in this build's own defaults")
        #endif
        return .standard
    }()

    #if DEBUG
    /// `--selftest-handoff`: the settings are not in this build's own defaults.
    static var selftestUsesSuite: Bool { store !== UserDefaults.standard }
    #endif

    /// The settings shared through `store` (design 9.1).
    static let sharedKeys: Set<String> = [
        "shortcut.record", "shortcut.dictate", "shortcut.mark", "shortcut.live", languageKey,
        "iCloudSync", "iCloudPendingNoticeShown", "micUID", "outputPath", "outputDir",
        "autoTranscribe", "detectSpeakers", "showInDock", "showWindowAtLaunch", "permissionsCheckAtLaunch",
        "closeNoticeSuppressed", "recordingNoticeShown", "helpOpened",
        "firstLaunchDate", "reviewAskedVersion", "vozLoadSeconds", "crosstalkOverlap", "crosstalkDb",
        "showFoldersInList", "shownUpdateOtherDevices120", "iCloudRecordingsSeen", "dictationSounds",
        "live.textScale", "live.buttonNextToRecord",
    ]
    /// Shared keys made from a name: the player's positions (`player.positions`, `.rate`,
    /// `.lastPlayed`), the share chooser's format per action, the example template flags.
    static let sharedKeyPrefixes = ["player.", "shareFormat.", "templateAdded."]

    static func isShared(_ key: String) -> Bool {
        sharedKeys.contains(key) || sharedKeyPrefixes.contains { key.hasPrefix($0) }
    }

    /// `.standard`'s flag: the App Store build moved its settings into the suite (once, 1.1.1).
    static let movedKey = "prefsMovedToAppGroup"
    /// Once: the shared settings from this build's own defaults (`domainName`, the app's own
    /// persistent domain) into `suite` (`movedKey` in `own`).
    static func moveOnce(from own: UserDefaults, to suite: UserDefaults,
                         domainName: String = Bundle.main.bundleIdentifier ?? "") {
        guard !own.bool(forKey: movedKey) else { return }
        let domain = own.persistentDomain(forName: domainName) ?? [:]
        let copied = copyShared(from: domain, to: suite)
        own.set(true, forKey: movedKey)
        DiagLog("prefs").notice("settings moved to the App Group: \(copied.count) keys")
    }

    /// Copies the shared keys of `domain` (an app's own persistent domain) into `suite`, only those
    /// `suite` does not have yet: what the other build set there wins. The interface language comes
    /// from `AppleLanguages` when `domain` has no mirror. Returns the keys copied.
    @discardableResult
    static func copyShared(from domain: [String: Any], to suite: UserDefaults) -> [String] {
        var values = domain.filter { isShared($0.key) }
        if values[languageKey] == nil, let code = AppLanguage.code(in: domain["AppleLanguages"] as? [String]) {
            values[languageKey] = code
        }
        var copied: [String] = []
        for (key, value) in values.sorted(by: { $0.key < $1.key }) where suite.object(forKey: key) == nil {
            suite.set(value, forKey: key)
            copied.append(key)
        }
        return copied
    }

    /// `BandjeAppGroup` from `bundle`'s Info.plist, nil when missing or not filled in.
    static func groupIdentifier(_ bundle: Bundle) -> String? {
        guard let id = bundle.object(forInfoDictionaryKey: "BandjeAppGroup") as? String,
              !id.isEmpty, !id.contains("$(") else { return nil }
        return id
    }

    /// The interface language (a code, or absent for "system") as shared through `store`.
    static let languageKey = "appLanguage"

    enum LanguageSync: Equatable { case set([String]), remove }

    /// What to write to `AppleLanguages` so it follows the shared `mirror`; nil when it already does.
    static func languageSync(mirror: String?, current: [String]?) -> LanguageSync? {
        if let mirror, !mirror.isEmpty { return current == [mirror] ? nil : .set([mirror]) }
        return current == nil ? nil : .remove
    }

    /// At launch, App Store and direct build: make this build's `AppleLanguages` follow the shared language.
    static func syncLanguage() {
        #if APPSTORE
        let key = "AppleLanguages"
        let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        switch languageSync(mirror: store.string(forKey: languageKey), current: domain?[key] as? [String]) {
        case .set(let value)?: UserDefaults.standard.set(value, forKey: key)
        case .remove?: UserDefaults.standard.removeObject(forKey: key)
        case nil: break
        }
        #endif
    }
}
