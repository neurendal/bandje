// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import BandjeKit

@Suite("Update your other devices: specs/folders.md 1")
struct UpdateNoticeTests {
    private func defaults() -> UserDefaults {
        let name = "update-notice-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test("Once, with sync on and recordings")
    func once() {
        let d = defaults()
        #expect(UpdateNotice.shouldShow(syncOn: true, hasRecordings: true, defaults: d))
        UpdateNotice.markShown(d)
        #expect(!UpdateNotice.shouldShow(syncOn: true, hasRecordings: true, defaults: d))
        #expect(d.bool(forKey: UpdateNotice.key))
    }

    @Test("Never without sync or without recordings")
    func never() {
        let d = defaults()
        #expect(!UpdateNotice.shouldShow(syncOn: false, hasRecordings: true, defaults: d))
        #expect(!UpdateNotice.shouldShow(syncOn: true, hasRecordings: false, defaults: d))
    }
}
