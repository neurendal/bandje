// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// 1.2.0 (../specs/folders.md 1): once after the update, with iCloud sync on and recordings there,
/// a simple alert asks to update Band·je on the other devices too (an older version shows the
/// recordings in a folder nowhere).
public enum UpdateNotice {
    public static let key = "shownUpdateOtherDevices120"

    public static func shouldShow(syncOn: Bool, hasRecordings: Bool, defaults: UserDefaults) -> Bool {
        syncOn && hasRecordings && !defaults.bool(forKey: key)
    }

    public static func markShown(_ defaults: UserDefaults) {
        defaults.set(true, forKey: key)
    }
}
