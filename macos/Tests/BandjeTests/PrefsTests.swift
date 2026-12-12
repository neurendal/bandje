import BandjeKit
import Foundation
import Testing
@testable import Bandje

@Suite struct PrefsTests {
    /// The SwiftPM test build is neither APPSTORE nor DIRECT: one store, the standard one.
    @Test func prefsStoreIsStandardOutsideDirect() {
        #expect(Prefs.store === UserDefaults.standard)
    }

    @Test func languageSyncFollowsTheMirror() {
        #expect(Prefs.languageSync(mirror: "de", current: nil) == .set(["de"]))
        #expect(Prefs.languageSync(mirror: "de", current: ["nl"]) == .set(["de"]))
        #expect(Prefs.languageSync(mirror: "de", current: ["de"]) == nil)
        #expect(Prefs.languageSync(mirror: nil, current: ["de"]) == .remove)
        #expect(Prefs.languageSync(mirror: nil, current: nil) == nil)
    }

    private func scratchSuite() -> (UserDefaults, String) {
        let name = "bandje-tests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    /// The move into the App Group copies shared keys only, and never over what the suite has.
    @Test func copySharedKeepsWhatTheSuiteHas() {
        let (suite, name) = scratchSuite()
        defer { suite.removePersistentDomain(forName: name) }
        suite.set(false, forKey: "autoTranscribe")
        let own: [String: Any] = [
            "autoTranscribe": true,
            "micUID": "BuiltInMic",
            "shortcut.record": ["keyCode": 15, "modifiers": 6400],
            "player.rate": 1.5,
            "templateAdded.Notulen": true,
            "outputBookmark": Data([1, 2, 3]),
            "onboardingVersion": 1,
            "NSWindow Frame main": "0 0 100 100",
        ]
        let copied = Prefs.copyShared(from: own, to: suite)
        #expect(Set(copied) == ["micUID", "shortcut.record", "player.rate", "templateAdded.Notulen"])
        #expect(suite.bool(forKey: "autoTranscribe") == false)
        #expect(suite.string(forKey: "micUID") == "BuiltInMic")
        #expect(suite.object(forKey: "outputBookmark") == nil)
        #expect(suite.object(forKey: "onboardingVersion") == nil)
        // A second run copies nothing new.
        #expect(Prefs.copyShared(from: own, to: suite).isEmpty)
    }

    @Test func copySharedTakesTheLanguageFromAppleLanguages() {
        let (suite, name) = scratchSuite()
        defer { suite.removePersistentDomain(forName: name) }
        #expect(Prefs.copyShared(from: ["AppleLanguages": ["de-DE"]], to: suite) == [Prefs.languageKey])
        #expect(suite.string(forKey: Prefs.languageKey) == "de")
        #expect(suite.persistentDomain(forName: name)?["AppleLanguages"] == nil)
        // The suite's own language (set in the other build) stays.
        #expect(Prefs.copyShared(from: ["AppleLanguages": ["fr"]], to: suite).isEmpty)
        #expect(suite.string(forKey: Prefs.languageKey) == "de")
    }

    @Test func moveOnceCopiesOnce() {
        let (own, ownName) = scratchSuite()
        let (suite, suiteName) = scratchSuite()
        defer {
            own.removePersistentDomain(forName: ownName)
            suite.removePersistentDomain(forName: suiteName)
        }
        own.set("BuiltInMic", forKey: "micUID")
        own.set(1, forKey: "onboardingVersion")
        Prefs.moveOnce(from: own, to: suite, domainName: ownName)
        #expect(own.bool(forKey: Prefs.movedKey))
        #expect(suite.string(forKey: "micUID") == "BuiltInMic")
        #expect(suite.object(forKey: "onboardingVersion") == nil)
        // Once: a later change in the app's own defaults is not copied again.
        suite.removeObject(forKey: "micUID")
        Prefs.moveOnce(from: own, to: suite, domainName: ownName)
        #expect(suite.object(forKey: "micUID") == nil)
    }

    /// Every key used with `Prefs.store` in Sources is a shared key (the list the App Store build
    /// moves into the App Group). A place that hands `Prefs.store` on to other code must be listed
    /// in `passedOn` with the keys that code uses.
    /// The update notice's key (BandjeKit) is the literal listed here: shown once per Mac.
    @Test func updateNoticeKeyIsShared() {
        #expect(Prefs.sharedKeys.contains(UpdateNotice.key))
    }

    @Test func everyKeyUsedWithTheStoreIsShared() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Bandje")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "Prefs.swift" }
        let texts = try Dictionary(uniqueKeysWithValues: files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) })
        #expect(texts.count > 10)

        // `static let fooKey = "bar"` anywhere, for `forKey: fooKey`.
        var constants: [String: String] = ["languageKey": Prefs.languageKey]
        let constant = try Regex(#"static let (\w+) = "([^"]+)""#)
        for text in texts.values {
            for m in text.matches(of: constant) {
                constants[String(m.output[1].substring!)] = String(m.output[2].substring!)
            }
        }
        // Files that hand the store on, or use it with a key from a parameter, with those keys.
        let passedOn: [String: [String]] = [
            "Shortcuts.swift": ["shortcut.record", "shortcut.dictate", "shortcut.mark", "shortcut.live"],
            "LiveTextView.swift": ["live.textScale"],
            "FileWriter.swift": ["outputPath"],
            "Playback.swift": ["player.positions", "player.rate", "player.lastPlayed"],
            "Summarizer.swift": ["templateAdded."],
            "MainWindow.swift": ["closeNoticeSuppressed"],
            "RecordingView.swift": ["shareFormat."],
            "TranscriptWriter.swift": ["crosstalkOverlap", "crosstalkDb"],
            "BandjeApp.swift": ["shownUpdateOtherDevices120"],
            "Dictation.swift": ["dictationSounds"],
        ]
        let literal = try Regex(#"forKey: "([^"]+)""#)
        let named = try Regex(#"forKey: (?:\w+\.)?([A-Za-z_]\w*)"#)
        var checked = 0
        for (file, text) in texts {
            for line in text.split(separator: "\n") where line.contains("Prefs.store") {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") || code.hasSuffix("Prefs.store.synchronize()") { continue }
                var keys = code.matches(of: literal).map { String($0.output[1].substring!) }
                var unresolved = false
                for m in code.matches(of: named) {
                    if let value = constants[String(m.output[1].substring!)] { keys.append(value) } else { unresolved = true }
                }
                if keys.isEmpty || unresolved {
                    let listed = try #require(passedOn[file], "\(file) hands Prefs.store on: list it in passedOn: \(code)")
                    keys += listed
                    for key in listed { #expect(text.contains(key.hasSuffix(".") ? key : "\"\(key)\"") || key.hasPrefix("player."), "\(file): \(key)") }
                }
                for key in keys {
                    #expect(Prefs.isShared(key), "\(file): \(key) is used with Prefs.store but not in Prefs.sharedKeys")
                    checked += 1
                }
            }
        }
        #expect(checked > 30)
    }

    // MARK: Recordings folder in the shared settings (design 9.1)

    private let music = "/Users/u/Music/Bandje"

    @Test func writeProbe() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bandje-probe-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(OutputLocation.canWrite(in: dir))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
        #expect(!OutputLocation.canWrite(in: dir.appendingPathComponent("missing")))
    }

    @Test func sharedFolderPlan() {
        func plan(_ shared: String?, _ own: String?, publish: Bool = false) -> OutputLocation.SharedFolderPlan {
            OutputLocation.sharedFolderPlan(sharedPath: shared, bookmarkPath: own, defaultPath: music, mayPublish: publish)
        }
        #expect(plan(nil, nil) == .standard)
        #expect(plan("", nil) == .standard)
        #expect(plan(music, nil) == .standard)
        // Chosen in App Store 1.1.0, before the path was shared: published in the launch that moves.
        #expect(plan(nil, "/Volumes/A/Rec", publish: true) == .publishBookmark)
        // Any other time no path means ~/Music/Bandje (never in the direct build).
        #expect(plan(nil, "/Volumes/A/Rec") == .standard)
        #expect(plan("/Volumes/A/Rec/", "/Volumes/A/Rec") == .bookmark)
        // Set in the other build: reach that folder.
        #expect(plan("/Volumes/A/Rec", nil) == .ask("/Volumes/A/Rec"))
        #expect(plan("/Volumes/B", "/Volumes/A/Rec") == .ask("/Volumes/B"))
        // Reset to ~/Music/Bandje in the other build (written explicitly): follow it.
        #expect(plan(music, "/Volumes/A/Rec") == .standard)
    }
}
