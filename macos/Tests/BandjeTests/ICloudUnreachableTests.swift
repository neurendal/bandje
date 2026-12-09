import Foundation
import Testing
@testable import Bandje

/// iCloud not reachable while syncing is on (../specs/icloud-sync.md, "iCloud niet bereikbaar"):
/// the window only says so when recordings were seen in iCloud before.
struct ICloudUnreachableTests {
    @Test func reachableNeedsAccountAndContainer() {
        #expect(ICloudSync.isReachable(hasAccount: true, hasContainer: true))
        #expect(!ICloudSync.isReachable(hasAccount: false, hasContainer: true))  // signed out, container still cached
        #expect(!ICloudSync.isReachable(hasAccount: true, hasContainer: false))  // iCloud Drive or Band·je off
        #expect(!ICloudSync.isReachable(hasAccount: false, hasContainer: false))
    }

    @Test func nothingWithoutTheSecondLookOrWithoutRecordingsSeen() {
        #expect(ICloudSync.notice(unreachable: false, seen: 12, listEmpty: true) == .none)
        #expect(ICloudSync.notice(unreachable: false, seen: 12, listEmpty: false) == .none)
        #expect(ICloudSync.notice(unreachable: true, seen: 0, listEmpty: true) == .none)
        #expect(ICloudSync.notice(unreachable: true, seen: 0, listEmpty: false) == .none)
    }

    @Test func emptyListGetsTheNoticeOtherwiseTheRow() {
        #expect(ICloudSync.notice(unreachable: true, seen: 3, listEmpty: true) == .empty)
        #expect(ICloudSync.notice(unreachable: true, seen: 3, listEmpty: false) == .row)
    }

    @Test func cloudCountOnlyCountsRecordingsInICloud() {
        let documents = URL(fileURLWithPath: "/Users/x/Library/Mobile Documents/iCloud~com~neurendal~bandje/Documents", isDirectory: true)
        let staging = URL(fileURLWithPath: "/Users/x/Library/Application Support/Bandje/Recording", isDirectory: true)
        let folders = [
            documents.appendingPathComponent("Overleg", isDirectory: true),
            documents.appendingPathComponent("Klant/Gesprek", isDirectory: true),  // in a library folder
            staging.appendingPathComponent("Nog niet in iCloud", isDirectory: true),
            URL(fileURLWithPath: "/Users/x/Library/Mobile Documents/iCloud~com~neurendal~bandje/DocumentsOther/A", isDirectory: true),
        ]
        #expect(ICloudSync.cloudCount(folders, in: documents) == 2)
        #expect(ICloudSync.cloudCount([], in: documents) == 0)
    }

    @MainActor @Test func turningSyncOffForgetsTheCount() {
        let saved = Prefs.store.object(forKey: ICloudSync.seenKey)
        defer { Prefs.store.set(saved, forKey: ICloudSync.seenKey) }
        Prefs.store.set(4, forKey: ICloudSync.seenKey)
        ICloudStatus.shared.syncTurnedOff()
        #expect(Prefs.store.object(forKey: ICloudSync.seenKey) == nil)
        #expect(ICloudStatus.shared.notice(listEmpty: true) == .none)
    }
}
