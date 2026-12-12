import AppKit
import Foundation
import Testing
@testable import Bandje

@Suite struct DictationSoundTests {
    private func scratchSuite() -> (UserDefaults, String) {
        let name = "bandje-tests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    /// Off unless the user turns it on in Settings (owner, 2026-12-09).
    @Test func offByDefault() {
        let (suite, name) = scratchSuite()
        defer { suite.removePersistentDomain(forName: name) }
        #expect(DictationSound.isOn(in: suite) == false)
        #expect(DictationSound.sound(.start, in: suite) == nil)
        #expect(DictationSound.sound(.stop, in: suite) == nil)
    }

    @Test func onGivesTwoDifferentSounds() {
        let (suite, name) = scratchSuite()
        defer { suite.removePersistentDomain(forName: name) }
        suite.set(true, forKey: DictationSound.key)
        let start = DictationSound.sound(.start, in: suite)
        let stop = DictationSound.sound(.stop, in: suite)
        #expect(start != nil && stop != nil && start != stop)
        // Not the sounds that already mean something: marker (Tink), paste yourself (Funk).
        for taken in ["Tink", "Funk"] { #expect(start != taken && stop != taken) }
        // System sounds that exist on every Mac.
        for sound in [start, stop] { #expect(sound.flatMap { NSSound(named: $0) } != nil) }
    }

    /// Same setting in the App Store and the notarized build (the App Group suite).
    @Test func settingIsShared() {
        #expect(Prefs.isShared(DictationSound.key))
    }
}

@Suite struct LiveSoundTests {
    /// The start sound must never land in a recording: no sound for the toggle inside one (spec 6.2).
    @Test func noSoundForToggleInRecording() {
        #expect(DictationSound.shouldPlayForLive(start: true, live: .inRecording, settingOn: true) == false)
        #expect(DictationSound.shouldPlayForLive(start: false, live: .inRecording, settingOn: true) == false)
        #expect(DictationSound.shouldPlayForLive(start: true, live: .alone, settingOn: true) == true)
        #expect(DictationSound.shouldPlayForLive(start: false, live: .alone, settingOn: true) == true)
        #expect(DictationSound.shouldPlayForLive(start: true, live: .alone, settingOn: false) == false)
        #expect(DictationSound.shouldPlayForLive(start: false, live: .alone, settingOn: false) == false)
    }
}
