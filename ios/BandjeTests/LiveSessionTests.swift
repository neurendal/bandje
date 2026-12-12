// SPDX-License-Identifier: GPL-3.0-only
import BandjeKit
import Foundation
import Testing
@testable import Bandje

/// Live transcribe's rules (specs/live-transcription.md 6.2a, 6.3, 8, 13), as on the Mac
/// (`LiveSessionTests`), plus the iPhone's: background, screen awake, the Voz gate for jobs.
@Suite(.serialized) @MainActor
struct LiveSessionTests {
    @Test func noTranscriptionWhileLive() {
        #expect(LivePolicy.transcriptionMayStart(live: .alone) == false)
        #expect(LivePolicy.transcriptionMayStart(live: .inRecording) == false)
        #expect(LivePolicy.transcriptionMayStart(live: .off) == true)
    }

    /// Owner 2026-12-10 (6.2a, overrides 6.3): Stop ends the recording and the live text.
    @Test func stopEndsEverything() {
        #expect(LivePolicy.afterStopRecording(live: .inRecording) == .off)
        #expect(LivePolicy.afterStopRecording(live: .alone) == .off)
        #expect(LivePolicy.afterStopRecording(live: .off) == .off)
    }

    /// "Live Transcribe button next to record": off unless turned on.
    @Test func liveButtonSettingDefaultsOff() {
        let name = "bandje-tests-\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        defer { suite.removePersistentDomain(forName: name) }
        #expect(LivePolicy.buttonKey == "live.buttonNextToRecord")
        #expect(LivePolicy.showsLiveButton(in: suite) == false)
        suite.set(true, forKey: LivePolicy.buttonKey)
        #expect(LivePolicy.showsLiveButton(in: suite) == true)
    }

    /// The capture without a file: only for live text alone, never beside a recording that is
    /// starting or running, never twice, never in the background.
    @Test func liveCaptureOnlyAloneWithoutRecordingInFront() {
        #expect(LivePolicy.mayStartLiveCapture(live: .alone, recordingStartingOrRunning: false, liveCaptureRunning: false, inBackground: false))
        #expect(!LivePolicy.mayStartLiveCapture(live: .alone, recordingStartingOrRunning: true, liveCaptureRunning: false, inBackground: false))
        #expect(!LivePolicy.mayStartLiveCapture(live: .alone, recordingStartingOrRunning: false, liveCaptureRunning: true, inBackground: false))
        #expect(!LivePolicy.mayStartLiveCapture(live: .alone, recordingStartingOrRunning: false, liveCaptureRunning: false, inBackground: true))
        #expect(!LivePolicy.mayStartLiveCapture(live: .off, recordingStartingOrRunning: false, liveCaptureRunning: false, inBackground: false))
        #expect(!LivePolicy.mayStartLiveCapture(live: .inRecording, recordingStartingOrRunning: false, liveCaptureRunning: false, inBackground: false))
    }

    /// No Voz work in the background; a transcription that runs finishes first.
    @Test func feedRunsOnlyInFrontAndWithoutAJob() {
        #expect(LivePolicy.feedMayRun(inBackground: false, transcriptionUsesVoz: false))
        #expect(!LivePolicy.feedMayRun(inBackground: true, transcriptionUsesVoz: false))
        #expect(!LivePolicy.feedMayRun(inBackground: false, transcriptionUsesVoz: true))
    }

    @Test func screenStaysAwakeWhileShown() {
        #expect(LivePolicy.keepsScreenAwake(live: .alone, inBackground: false))
        #expect(LivePolicy.keepsScreenAwake(live: .inRecording, inBackground: false))
        #expect(!LivePolicy.keepsScreenAwake(live: .alone, inBackground: true))
        #expect(!LivePolicy.keepsScreenAwake(live: .off, inBackground: false))
    }

    /// Spec 8.1: an error in the live path ends the live text.
    @Test func errorEndsLiveText() {
        #expect(LivePolicy.endsLive(on: .unavailable("x")))
        #expect(!LivePolicy.endsLive(on: .loading))
        #expect(!LivePolicy.endsLive(on: .listening))
        #expect(!LivePolicy.endsLive(on: .waiting))
    }

    /// "Record Too": the new capture's feed starts with empty joined text; what was shown stays.
    @Test func newFeedAppendsToShownText() {
        let m = LiveText()
        m.apply(committed: "a b", tentative: "c")
        m.apply(committed: "a b c", tentative: "")
        m.newFeed()
        m.apply(committed: "", tentative: "d")
        #expect(m.committed == "a b c")
        #expect(m.tentative == "d")
        m.apply(committed: "d e", tentative: "")
        #expect(m.committed == "a b c d e")
    }

    @Test func newFeedDropsOneDoubledWordAtTheJoin() {
        let m = LiveText()
        m.apply(committed: "a b c", tentative: "")
        m.newFeed()
        m.apply(committed: "c d", tentative: "")
        #expect(m.committed == "a b c d")
    }

    // MARK: Free live minutes (spec 8.5)

    @Test func liveMeterNotesOnlyNewSeconds() {
        var meter = LiveMeter()
        #expect(meter.take(fed: 30) == 30)
        #expect(meter.take(fed: 30) == 0)
        #expect(meter.take(fed: 75) == 45)
        #expect(meter.take(fed: 10) == 0)
        #expect(meter.take(fed: 80) == 5)
    }

    /// 15 free minutes per device, a warning once at 10 minutes used, a session past the allowance
    /// is never cut off, the next start needs Unlimited.
    @Test func sessionPastAllowanceIsNotCut() {
        #expect(FreeAllowance.liveSeconds == 15 * 60)
        #expect(FreeAllowance.liveWarnSeconds == 10 * 60)
        let purchases = Purchases(storage: MemoryUsageStorage())
        purchases.start(override: .free)
        #expect(purchases.mayStartLive)
        var meter = LiveMeter()
        var warnings = 0
        var fed = 0.0
        while fed < 20 * 60 {
            fed += LiveMeter.noteEvery
            if purchases.noteLive(meter.take(fed: fed)) { warnings += 1 }
        }
        #expect(warnings == 1)
        #expect(purchases.usage.liveSeconds == 20 * 60)
        #expect(!purchases.mayStartLive)
    }

    /// Only Unlimited unlocks live text past the free minutes, not Dictation.
    @Test func onlyUnlimitedUnlocksLive() {
        let used = FreeUsage(liveSeconds: 15 * 60)
        #expect(PurchaseRules.mayStartLive(unlimited: true, usage: used))
        #expect(!PurchaseRules.mayStartLive(unlimited: false, usage: used))
        let dictation = Purchases(storage: MemoryUsageStorage(used))
        dictation.start(override: .dictation)
        #expect(!dictation.mayStartLive)
        let unlimited = Purchases(storage: MemoryUsageStorage(used))
        unlimited.start(override: .unlimited)
        #expect(unlimited.mayStartLive)
    }

    /// The quiet line: only in the last five free minutes, rounded up, never with Unlimited.
    @Test func fewMinutesLeft() {
        #expect(LivePolicy.fewMinutesLeft(secondsLeft: 300, unlimited: false) == 5)
        #expect(LivePolicy.fewMinutesLeft(secondsLeft: 299, unlimited: false) == 5)
        #expect(LivePolicy.fewMinutesLeft(secondsLeft: 61, unlimited: false) == 2)
        #expect(LivePolicy.fewMinutesLeft(secondsLeft: 301, unlimited: false) == nil)
        #expect(LivePolicy.fewMinutesLeft(secondsLeft: 0, unlimited: false) == nil)
        #expect(LivePolicy.fewMinutesLeft(secondsLeft: 100, unlimited: true) == nil)
    }

    /// Without free minutes nothing starts (the caller shows the paywall).
    @Test func noStartWithoutMinutes() {
        let live = LiveTranscription()
        let purchases = Purchases(storage: MemoryUsageStorage(FreeUsage(liveSeconds: 15 * 60)))
        purchases.start(override: .used) // the free allowance used up, nothing bought
        live.purchases = purchases
        #expect(!live.start())
        #expect(live.mode == .off)
        #expect(live.text == nil)
    }

    /// The Voz hold waits for the feed's final pass, but never for ever.
    @Test func vozHoldTimesOut() async {
        #expect(VozHold.timeout == .seconds(10))
        let clock = ContinuousClock()
        let start = clock.now
        let released = await VozHold.wait(timeout: .milliseconds(50)) {
            try? await Task.sleep(for: .seconds(30))
        }
        #expect(!released)
        #expect(clock.now - start < .seconds(5))
        #expect(await VozHold.wait(timeout: .seconds(5)) {})
    }

    /// A transcription job waits while live text is on and starts once it ends (spec 13.1).
    /// Live text alone in this test: a fake session, and no microphone (the test host is in the
    /// background, so the capture without a file does not start).
    @Test func transcriptionWaitsForLiveToEnd() async throws {
        let live = LiveTranscription()
        live.purchases = Purchases(storage: MemoryUsageStorage())
        live.purchases.start(override: .unlimited)
        live.makeSession = { LiveFeedTests.FakeSession() }
        live.scenePhaseChanged(toBackground: true)
        #expect(live.vozIsFree)
        #expect(live.start())
        #expect(live.mode == .alone)
        #expect(!live.vozIsFree)

        final class Flag: @unchecked Sendable { var done = false }
        let flag = Flag()
        let job = Task { @MainActor in
            await live.waitForVoz()
            flag.done = true
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(!flag.done)
        live.stop()
        await job.value
        #expect(flag.done)
        #expect(live.mode == .off)
        #expect(live.vozIsFree)
    }

    /// A job cancelled while it waits for live text does not hang.
    @Test func cancelledWaitReturns() async {
        let live = LiveTranscription()
        live.purchases = Purchases(storage: MemoryUsageStorage())
        live.purchases.start(override: .unlimited)
        live.scenePhaseChanged(toBackground: true)
        #expect(live.start())
        let job = Task { @MainActor in await live.waitForVoz() }
        try? await Task.sleep(for: .milliseconds(100))
        job.cancel()
        await job.value
        #expect(live.mode == .alone)
        live.stop()
    }
}
