import Carbon.HIToolbox
import Testing
@testable import Bandje

@Suite struct ShortcutTests {
    /// Live transcribe: ⌃⌥⌘L (owner, 2026-12-10).
    @Test func liveDefaultIsControlOptionCommandL() {
        #expect(Shortcut.defaultLive == Shortcut(keyCode: kVK_ANSI_L, modifiers: Hotkey.controlOptionCommand))
    }

    @Test func defaultsHaveNoDuplicates() {
        let all: [ShortcutSettings.Field: Shortcut] = [.record: .defaultRecord, .dictate: .defaultDictate,
                                                        .mark: .defaultMark, .live: .defaultLive]
        #expect(ShortcutSettings.duplicates(all).isEmpty)
    }

    @Test func liveConflictsWithRecord() {
        let all: [ShortcutSettings.Field: Shortcut] = [.record: .defaultRecord, .dictate: .defaultDictate,
                                                        .mark: .defaultMark, .live: .defaultRecord]
        #expect(ShortcutSettings.duplicates(all) == [.record, .live])
    }
}
