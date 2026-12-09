import Foundation
import Testing
@testable import Bandje

@Suite struct HandoffTests {
    @Test func releasesWhileTheOtherAppRuns() {
        var h = HotkeyHandoff()
        #expect(h.update() == nil)
        h.otherRunning = true
        #expect(h.update() == true)
        #expect(h.released)
        #expect(h.update() == nil)
        h.otherRunning = false
        #expect(h.update() == false)
        #expect(!h.released)
    }

    /// A recording or dictation running here keeps the shortcuts until it ends.
    @Test func waitsForARecordingToEnd() {
        var h = HotkeyHandoff()
        h.busy = true
        h.otherRunning = true
        #expect(h.update() == nil)
        #expect(!h.released)
        h.busy = false
        #expect(h.update() == true)
    }

    /// Started from the window while released: stays released; the other app quitting takes them back.
    @Test func busyWhileReleasedStaysReleased() {
        var h = HotkeyHandoff()
        h.otherRunning = true
        _ = h.update()
        h.busy = true
        #expect(h.update() == nil)
        #expect(h.released)
        h.otherRunning = false
        #expect(h.update() == false)
    }

    /// The other app quits before a running recording ended: nothing was released, nothing changes.
    @Test func otherQuitsWhileWaiting() {
        var h = HotkeyHandoff()
        h.busy = true
        h.otherRunning = true
        _ = h.update()
        h.otherRunning = false
        h.busy = false
        #expect(h.update() == nil)
        #expect(!h.released)
    }

    @Test func otherAppIsTheNotarizedBandje() {
        #expect(HotkeyHandoff.otherBundleID == "je.bandje.mac")
    }

    /// The notarized build says nothing about an App Store build that hands over (1.1.1 and later).
    @Test func handsOverFromAppStore111() {
        #expect(HotkeyHandoff.handsOver(appStoreVersion: "1.1.1"))
        #expect(HotkeyHandoff.handsOver(appStoreVersion: "1.1.2"))
        #expect(HotkeyHandoff.handsOver(appStoreVersion: "1.2"))
        #expect(HotkeyHandoff.handsOver(appStoreVersion: "1.10.0"))
        #expect(HotkeyHandoff.handsOver(appStoreVersion: "2"))
        #expect(!HotkeyHandoff.handsOver(appStoreVersion: "1.1.0"))
        #expect(!HotkeyHandoff.handsOver(appStoreVersion: "1.1"))
        #expect(!HotkeyHandoff.handsOver(appStoreVersion: "1.0.9"))
        #expect(!HotkeyHandoff.handsOver(appStoreVersion: nil))
        #expect(!HotkeyHandoff.handsOver(appStoreVersion: ""))
        #expect(!HotkeyHandoff.handsOver(appStoreVersion: "1.1.x"))
    }
}
