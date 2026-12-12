// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import StoreKit
import Testing
@testable import BandjeKit

@Suite struct PurchaseRulesTests {
    @Test func existingCustomerByIOSBuild() {
        let d = Date()
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "20261108.0231", originalPurchaseDate: d))
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "20261111.1639", originalPurchaseDate: d))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "20261112.0100", originalPurchaseDate: d))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "20261201", originalPurchaseDate: d))
    }

    @Test func existingCustomerByMacVersion() {
        let d = Date()
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "1.0.0", originalPurchaseDate: d))
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "1.0", originalPurchaseDate: d))
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "1.0.9", originalPurchaseDate: d))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "1.1.0", originalPurchaseDate: d))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "1.1", originalPurchaseDate: d))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "1.2.0", originalPurchaseDate: d))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "2.0", originalPurchaseDate: d))
    }

    @Test func existingCustomerByDateAndGarbage() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "1.1.0", originalPurchaseDate: day.addingTimeInterval(-1), freeSince: day))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "1.1.0", originalPurchaseDate: day, freeSince: day))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "", originalPurchaseDate: day))
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "abc", originalPurchaseDate: day))
    }

    @Test func paidForAFreemiumVersionBeforeThePriceWentToFree() throws {
        let cutoff = try #require(PurchaseRules.freeSince)
        #expect(cutoff == ISO8601DateFormatter().date(from: "2026-11-24T02:00:00Z"))
        // Paid for 1.1.1 on 2026-11-20 (iPhone build or Mac version): existing customer.
        let paid = try #require(ISO8601DateFormatter().date(from: "2026-11-20T12:00:00Z"))
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "20261120.1405", originalPurchaseDate: paid, freeSince: cutoff))
        #expect(PurchaseRules.isExistingCustomer(originalAppVersion: "1.1.1", originalPurchaseDate: paid, freeSince: cutoff))
        // Downloaded for free after the cutoff: not.
        let free = cutoff.addingTimeInterval(60)
        #expect(!PurchaseRules.isExistingCustomer(originalAppVersion: "1.1.1", originalPurchaseDate: free, freeSince: cutoff))
        // The production path uses freeSince.
        #expect(Purchases.existingCustomer(environment: .production, originalAppVersion: "1.1.1", originalPurchaseDate: paid))
        #expect(!Purchases.existingCustomer(environment: .production, originalAppVersion: "1.1.1", originalPurchaseDate: free))
    }

    @Test func fiveFreeTranscriptionsEachRecordingOnce() {
        #expect(FreeAllowance.transcriptions == 5)
        var u = FreeUsage()
        #expect(PurchaseRules.transcriptionsLeft(u) == 5)
        u = PurchaseRules.counting("a", in: u)
        u = PurchaseRules.counting("a", in: u)
        #expect(PurchaseRules.transcriptionsLeft(u) == 4)
        for key in ["b", "c", "d", "e"] { u = PurchaseRules.counting(key, in: u) }
        #expect(PurchaseRules.transcriptionsLeft(u) == 0)
        #expect(!PurchaseRules.mayTranscribe("f", unlocked: false, usage: u))
        // A counted recording may be transcribed again (another language, after naming speakers).
        #expect(PurchaseRules.mayTranscribe("b", unlocked: false, usage: u))
        #expect(PurchaseRules.mayTranscribe("f", unlocked: true, usage: u))
    }

    @Test func dictationNeverCountsTranscriptions() {
        var u = FreeUsage()
        u.dictationSeconds = FreeAllowance.dictationSeconds
        #expect(PurchaseRules.transcriptionsLeft(u) == FreeAllowance.transcriptions)
        #expect(!PurchaseRules.mayDictate(unlocked: false, usage: u))
        u = PurchaseRules.counting("a", in: u)
        #expect(u.dictationSeconds == FreeAllowance.dictationSeconds)
    }

    @Test func fifteenFreeDictationMinutes() {
        #expect(FreeAllowance.dictationSeconds == 15 * 60)
        var u = FreeUsage()
        #expect(PurchaseRules.mayDictate(unlocked: false, usage: u))
        #expect(PurchaseRules.dictationSecondsLeft(u) == 900)
        u.dictationSeconds = 899
        #expect(PurchaseRules.mayDictate(unlocked: false, usage: u))
        #expect(PurchaseRules.dictationSecondsLeft(u) == 1)
        u.dictationSeconds = 950
        #expect(!PurchaseRules.mayDictate(unlocked: false, usage: u))
        #expect(PurchaseRules.dictationSecondsLeft(u) == 0)
        #expect(PurchaseRules.mayDictate(unlocked: true, usage: u))
    }

    @Test func dictationWarningAtTenMinutes() {
        #expect(FreeAllowance.dictationWarnSeconds == 10 * 60)
        #expect(!PurchaseRules.crossesDictationWarning(before: 0, after: 599))
        #expect(PurchaseRules.crossesDictationWarning(before: 599, after: 600))
        #expect(PurchaseRules.crossesDictationWarning(before: 590, after: 700))
        // Past it in one long dictation, even past the end: still once.
        #expect(PurchaseRules.crossesDictationWarning(before: 0, after: 1000))
        // Already past: never again.
        #expect(!PurchaseRules.crossesDictationWarning(before: 600, after: 700))
        #expect(!PurchaseRules.crossesDictationWarning(before: 700, after: 800))
    }

    @Test func recordingKey() {
        let d = Date(timeIntervalSince1970: 1_794_000_000.4)
        #expect(PurchaseRules.recordingKey(created: d, folderName: "x") == "c1794000000")
        // Rounded down, as RecordingID: .6 past the second is still that second.
        let late = Date(timeIntervalSince1970: 1_794_000_000.6)
        #expect(PurchaseRules.recordingKey(created: late, folderName: "x") == "c1794000000")
        #expect(PurchaseRules.recordingKey(created: late, folderName: "x") == "c\(RecordingID(created: late, duration: 1).created)")
        #expect(PurchaseRules.recordingKey(created: nil, folderName: "Meeting") == "fMeeting")
    }
}

@MainActor @Suite struct PurchasesStateTests {
    @Test func countingIsKeptAndStopsWhenUnlocked() {
        let storage = MemoryUsageStorage()
        // Without start(): no StoreKit, no override.
        let p = Purchases(storage: storage)
        p.setExistingCustomerForTesting(false)
        p.noteTranscribed("a")
        p.noteTranscribed("a")
        p.noteDictated(90)
        #expect(storage.load() == FreeUsage(transcribed: ["a"], dictationSeconds: 90))
        #expect(p.transcriptionsLeft == FreeAllowance.transcriptions - 1)
        #expect(Purchases(storage: storage).usage.transcribed == ["a"])

        let paid = Purchases(storage: MemoryUsageStorage())
        paid.start(override: .unlimited)
        paid.noteTranscribed("a")
        paid.noteDictated(90)
        #expect(paid.usage == FreeUsage())
        #expect(paid.hasDictation)

        // An override (DEBUG builds) never writes the Keychain; .free starts from nothing used.
        let kept = FreeUsage(transcribed: ["x", "y"], dictationSeconds: 100)
        let debugStorage = MemoryUsageStorage(kept)
        let debug = Purchases(storage: debugStorage)
        debug.start(override: .free)
        #expect(debug.transcriptionsLeft == FreeAllowance.transcriptions)
        #expect(debug.dictationSecondsLeft == FreeAllowance.dictationSeconds)
        debug.noteTranscribed("a")
        #expect(debug.transcriptionsLeft == FreeAllowance.transcriptions - 1)
        #expect(debugStorage.load() == kept)
        // Without the override again: the kept usage, untouched.
        debug.start(override: nil)
        #expect(debug.usage == kept)
    }

    @Test func countsWhileExistingCustomerIsUnknown() {
        let storage = MemoryUsageStorage()
        let p = Purchases(storage: storage)
        #expect(p.existingCustomer == nil)
        // Unknown: benefit of the doubt for what may be done...
        #expect(p.hasUnlimited && p.hasDictation)
        #expect(p.mayTranscribe("a"))
        // ...but what was used is counted, in case it turns out to be a new customer.
        p.noteTranscribed("a")
        p.noteDictated(30)
        #expect(storage.load() == FreeUsage(transcribed: ["a"], dictationSeconds: 30))

        // A known existing customer is not counted.
        let existing = MemoryUsageStorage()
        let e = Purchases(storage: existing)
        e.setExistingCustomerForTesting(true)
        e.noteTranscribed("a")
        e.noteDictated(30)
        #expect(existing.load() == nil)
    }

    @Test func noteDictatedSaysOnceWhenTheWarningIsDue() {
        let p = Purchases(storage: MemoryUsageStorage())
        p.setExistingCustomerForTesting(false)
        #expect(!p.noteDictated(500))
        #expect(p.noteDictated(120))
        #expect(!p.noteDictated(60))
        #expect(!p.noteDictated(600))

        // Unlocked: never.
        let paid = Purchases(storage: MemoryUsageStorage())
        paid.start(override: .dictation)
        #expect(!paid.noteDictated(700))
        // Unknown whether this is an existing customer: counted, but no warning (treated as unlocked).
        let unknown = Purchases(storage: MemoryUsageStorage())
        #expect(!unknown.noteDictated(700))
        #expect(unknown.usage.dictationSeconds == 700)
    }

    @Test func dictationOverrideCountsTranscriptionsOnly() {
        let p = Purchases(storage: MemoryUsageStorage())
        p.start(override: .dictation)
        p.noteTranscribed("a")
        p.noteDictated(30)
        #expect(p.usage.transcribed == ["a"])
        #expect(p.usage.dictationSeconds == 0)
    }

    @Test func overrides() {
        let p = Purchases(storage: MemoryUsageStorage())
        p.start(override: .used)
        #expect(!p.mayTranscribe("x"))
        #expect(!p.mayDictate)
        p.start(override: .dictation)
        #expect(p.mayDictate)
        #expect(!p.hasUnlimited)
        p.start(override: .existing)
        #expect(p.hasUnlimited && p.hasDictation)
    }
}

@MainActor @Suite struct PurchasesLicenseTests {
    @Test func licenseUnlimitedUnlocksTranscribing() {
        let p = Purchases(storage: MemoryUsageStorage())
        p.setExistingCustomerForTesting(false)
        #expect(!p.hasUnlimited && !p.hasDictation)
        p.licenseUnlimited = true
        #expect(p.hasUnlimited && p.hasDictation && p.mayTranscribe("x"))
        p.noteTranscribed("a")
        #expect(p.usage.transcribed.isEmpty)
    }

    @Test func overrideFreeWinsOverLicense() {
        let p = Purchases(storage: MemoryUsageStorage())
        p.licenseUnlimited = true
        p.start(override: .free)
        #expect(!p.hasUnlimited && !p.hasDictation)
    }
}

@Suite struct ExistingCustomerCheckTests {
    @Test func onlyProductionDecides() {
        // Downloaded after the price went to free, so only the version decides.
        let d = Date(timeIntervalSince1970: 1_900_000_000)
        #expect(Purchases.existingCustomer(environment: .production, originalAppVersion: "1.0", originalPurchaseDate: d))
        #expect(!Purchases.existingCustomer(environment: .production, originalAppVersion: "1.1.0", originalPurchaseDate: d))
        // Sandbox and Xcode say "1.0" for everyone: never an existing customer there.
        #expect(!Purchases.existingCustomer(environment: .sandbox, originalAppVersion: "1.0", originalPurchaseDate: d))
        #expect(!Purchases.existingCustomer(environment: .xcode, originalAppVersion: "1.0", originalPurchaseDate: d))
    }
}

@MainActor @Suite struct PurchasesPendingTests {
    @Test func declinedAskToBuyIsForgottenOnRefresh() {
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let p = Purchases(storage: MemoryUsageStorage())
        p.now = { clock }
        p.notePending(.unlimited)
        #expect(p.pending)
        // The app comes back right after the purchase sheet: still pending.
        clock += 5
        p.forgetStalePending()
        #expect(p.pending)
        // Later (declined, or still waiting): forgotten; an approval comes through Transaction.updates.
        clock += Purchases.pendingGrace
        p.forgetStalePending()
        #expect(!p.pending)
    }

    @Test func pendingPerProduct() {
        let p = Purchases(storage: MemoryUsageStorage())
        p.notePending(.unlimited)
        p.notePending(.dictation)
        // Dictation approved: Onbeperkt still waits.
        p.applyEntitlements(unlimited: false, dictation: true, generation: p.beginEntitlements())
        #expect(p.pending)
        #expect(Set(p.pendingPurchases.keys) == [BandjeProduct.unlimited.rawValue])
        // Onbeperkt covers everything.
        p.applyEntitlements(unlimited: true, dictation: true, generation: p.beginEntitlements())
        #expect(!p.pending)
    }

    @Test func staleEntitlementsRunIsDropped() {
        let p = Purchases(storage: MemoryUsageStorage())
        let older = p.beginEntitlements()
        let newer = p.beginEntitlements()
        p.applyEntitlements(unlimited: true, dictation: false, generation: newer)
        p.applyEntitlements(unlimited: false, dictation: false, generation: older)
        #expect(p.ownsUnlimited)
    }
}

/// A fake Keychain for `KeychainUsageStorage`: `swift test` runs without the entitlement the data
/// protection Keychain needs.
final class FakeKeychain: @unchecked Sendable {
    private let lock = NSLock()
    var item: Data?
    var readStatus: OSStatus?
    var writes = 0

    var calls: KeychainUsageStorage.Calls {
        KeychainUsageStorage.Calls(
            copy: { [self] _ in
                lock.withLock {
                    if let readStatus { return (readStatus, nil) }
                    return item.map { (errSecSuccess, $0) } ?? (errSecItemNotFound, nil)
                }
            },
            update: { [self] _, attributes in
                lock.withLock {
                    guard item != nil else { return errSecItemNotFound }
                    item = attributes[kSecValueData as String] as? Data
                    writes += 1
                    return errSecSuccess
                }
            },
            add: { [self] attributes in
                lock.withLock {
                    item = attributes[kSecValueData as String] as? Data
                    writes += 1
                    return errSecSuccess
                }
            })
    }
}

@Suite struct KeychainUsageStorageTests {
    @Test func notFoundThenAddThenUpdate() {
        let keychain = FakeKeychain()
        let storage = KeychainUsageStorage(service: "test", calls: keychain.calls)
        #expect(storage.load() == nil)
        storage.save(FreeUsage(transcribed: ["a"]))
        storage.save(FreeUsage(transcribed: ["a", "b"]))
        #expect(keychain.writes == 2)
        #expect(storage.load() == FreeUsage(transcribed: ["a", "b"]))
    }

    @Test func failedReadIsNeverOverwritten() {
        let keychain = FakeKeychain()
        keychain.item = try? JSONEncoder().encode(FreeUsage(transcribed: ["a", "b", "c"]))
        keychain.readStatus = errSecInteractionNotAllowed  // locked before the first unlock
        let storage = KeychainUsageStorage(service: "test", calls: keychain.calls)
        #expect(storage.load() == nil)
        storage.save(FreeUsage(transcribed: ["x"]))
        // Readable again later in the same process: still not written.
        keychain.readStatus = nil
        storage.save(FreeUsage(transcribed: ["x"]))
        #expect(keychain.writes == 0)
        #expect(KeychainUsageStorage(service: "test", calls: keychain.calls).load()?.transcribed == ["a", "b", "c"])
    }

    @Test func undecodableItemIsLeftAlone() {
        let keychain = FakeKeychain()
        keychain.item = Data("garbage".utf8)
        let storage = KeychainUsageStorage(service: "test", calls: keychain.calls)
        #expect(storage.load() == nil)
        storage.save(FreeUsage(transcribed: ["x"]))
        #expect(keychain.writes == 0)
    }

    @Test func saveWithoutLoadReadsFirst() {
        let keychain = FakeKeychain()
        keychain.readStatus = errSecInteractionNotAllowed
        let storage = KeychainUsageStorage(service: "test", calls: keychain.calls)
        storage.save(FreeUsage(transcribed: ["x"]))
        #expect(keychain.writes == 0)
    }
}

struct FixedSource: EntitlementSource {
    let u: Bool, d: Bool
    func current() async -> (unlimited: Bool, dictation: Bool) { (u, d) }
}

@MainActor @Suite struct PurchasesSourceTests {
    @Test func sourceWithNothingIsNotExistingCustomer() async {
        let p = Purchases(storage: MemoryUsageStorage())
        p.start(source: FixedSource(u: false, d: false))
        await p.refresh()
        #expect(p.existingCustomer == false)
        #expect(!p.hasUnlimited)
        #expect(!p.hasDictation)
    }

    @Test func sourceDictationOnly() async {
        let p = Purchases(storage: MemoryUsageStorage())
        p.start(source: FixedSource(u: false, d: true))
        await p.refresh()
        #expect(p.existingCustomer == false)
        #expect(!p.hasUnlimited)
        #expect(p.hasDictation)
    }

    @Test func sourceUnlimitedIncludesDictation() async {
        let p = Purchases(storage: MemoryUsageStorage())
        p.start(source: FixedSource(u: true, d: false))
        await p.refresh()
        #expect(p.hasUnlimited)
        #expect(p.hasDictation)
    }

    @Test func overrideWinsOverSource() async {
        let p = Purchases(storage: MemoryUsageStorage())
        p.start(override: .free, source: FixedSource(u: true, d: true))
        await p.refresh()
        #expect(!p.hasUnlimited)
        #expect(!p.hasDictation)
    }
}

/// Live transcription: 15 free minutes per device, own counter, then Band·je Unlimited only
/// (specs/live-transcription.md 8.5, owner 2026-12-10).
@MainActor @Suite struct LiveAllowanceTests {
    @Test func oldUsageDecodesWithZeroLive() throws {
        let json = Data(#"{"transcribed":[],"dictationSeconds":120}"#.utf8)
        let usage = try JSONDecoder().decode(FreeUsage.self, from: json)
        #expect(usage.liveSeconds == 0)
        #expect(usage.dictationSeconds == 120)
        // And back: a usage with live seconds round-trips.
        let live = FreeUsage(transcribed: ["a"], dictationSeconds: 1, liveSeconds: 42)
        #expect(try JSONDecoder().decode(FreeUsage.self, from: JSONEncoder().encode(live)) == live)
    }

    @Test func liveAllowanceIs15Minutes() {
        #expect(FreeAllowance.liveSeconds == 15 * 60)
        #expect(FreeAllowance.liveWarnSeconds == 10 * 60)
        #expect(PurchaseRules.mayStartLive(unlimited: false, usage: FreeUsage(liveSeconds: 899)))
        #expect(PurchaseRules.liveSecondsLeft(FreeUsage(liveSeconds: 899)) == 1)
        #expect(!PurchaseRules.mayStartLive(unlimited: false, usage: FreeUsage(liveSeconds: 900)))
        #expect(PurchaseRules.liveSecondsLeft(FreeUsage(liveSeconds: 950)) == 0)
        #expect(PurchaseRules.mayStartLive(unlimited: true, usage: FreeUsage(liveSeconds: 950)))
        // Its own counter: dictation used up leaves live untouched, and the other way round.
        let dictated = FreeUsage(dictationSeconds: FreeAllowance.dictationSeconds)
        #expect(PurchaseRules.mayStartLive(unlimited: false, usage: dictated))
        let lived = FreeUsage(liveSeconds: FreeAllowance.liveSeconds)
        #expect(PurchaseRules.mayDictate(unlocked: false, usage: lived))
    }

    @Test func dictationDoesNotUnlockLive() {
        let p = Purchases(storage: MemoryUsageStorage(FreeUsage(liveSeconds: 900)))
        p.start(override: .dictation)
        #expect(p.hasDictation && !p.hasUnlimited)
        #expect(!p.mayStartLive)

        // Nothing bought: the same, and the minutes keep being counted.
        let s = Purchases(storage: MemoryUsageStorage(FreeUsage(liveSeconds: 900)))
        s.setExistingCustomerForTesting(false)
        #expect(s.mayStartLive == false)
        s.noteLive(10)
        #expect(s.usage.liveSeconds == 910)
    }

    @Test func legacyHasLive() {
        let p = Purchases(storage: MemoryUsageStorage(FreeUsage(liveSeconds: 10_000)))
        p.start(override: .existing)
        #expect(p.mayStartLive)
        let known = Purchases(storage: MemoryUsageStorage(FreeUsage(liveSeconds: 10_000)))
        known.setExistingCustomerForTesting(true)
        #expect(known.mayStartLive)
        // Not counted for whoever has Unlimited.
        known.noteLive(60)
        #expect(known.usage.liveSeconds == 10_000)
        let u = Purchases(storage: MemoryUsageStorage())
        u.start(override: .unlimited)
        #expect(!u.noteLive(700))
        #expect(u.usage.liveSeconds == 0)
    }

    @Test func liveWarningOnce() {
        #expect(PurchaseRules.crossesLiveWarning(before: 590, after: 610))
        #expect(!PurchaseRules.crossesLiveWarning(before: 610, after: 700))
        #expect(!PurchaseRules.crossesLiveWarning(before: 0, after: 599))
        let p = Purchases(storage: MemoryUsageStorage())
        p.setExistingCustomerForTesting(false)
        #expect(!p.noteLive(590))
        #expect(p.noteLive(20))
        #expect(!p.noteLive(30))
        // Unknown whether this is an existing customer: counted, no warning (treated as unlocked).
        let unknown = Purchases(storage: MemoryUsageStorage())
        #expect(!unknown.noteLive(700))
        #expect(unknown.usage.liveSeconds == 700)
    }

    @Test func sessionPastAllowanceIsNotCut() {
        let storage = MemoryUsageStorage()
        let p = Purchases(storage: storage)
        p.setExistingCustomerForTesting(false)
        // One session runs on past the allowance: every note is only counted, nothing else.
        for _ in 0..<40 { p.noteLive(30) }
        #expect(p.usage.liveSeconds == 1200)
        #expect(storage.load()?.liveSeconds == 1200)
        #expect(p.liveSecondsLeft == 0)
        // Live minutes never touch the other counters.
        #expect(p.usage.dictationSeconds == 0 && p.usage.transcribed.isEmpty)
        #expect(!p.noteLive(0) && !p.noteLive(-5))
        #expect(p.usage.liveSeconds == 1200)
    }

    @Test func nextStartNeedsUnlimited() {
        let p = Purchases(storage: MemoryUsageStorage())
        p.setExistingCustomerForTesting(false)
        #expect(p.mayStartLive)
        p.noteLive(905)
        #expect(!p.mayStartLive)
        p.licenseUnlimited = true
        #expect(p.mayStartLive)

        let used = Purchases(storage: MemoryUsageStorage())
        used.start(override: .used)
        #expect(!used.mayStartLive)
        used.start(override: .free)
        #expect(used.mayStartLive && used.liveSecondsLeft == FreeAllowance.liveSeconds)
    }
}
