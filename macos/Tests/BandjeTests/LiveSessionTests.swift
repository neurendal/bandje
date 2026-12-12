import Foundation
import BandjeKit
import Testing
@testable import Bandje

@MainActor
struct LiveSessionTests {
    @Test func noTranscriptionWhileLive() {
        #expect(LivePolicy.transcriptionMayStart(live: .alone) == false)
        #expect(LivePolicy.transcriptionMayStart(live: .inRecording) == false)
        #expect(LivePolicy.transcriptionMayStart(live: .off) == true)
    }

    /// Spec 6.2a (owner, 2026-12-10): Stop ends the recording and the live text, whichever way
    /// live text was started; the transcription after Stop then runs.
    @Test func stopEndsEverything() {
        #expect(LivePolicy.afterStopRecording(live: .inRecording) == .off)
        #expect(LivePolicy.afterStopRecording(live: .alone) == .off)
        #expect(LivePolicy.afterStopRecording(live: .off) == .off)
    }

    @Test func recordButtonStartsRecordingWhenLiveOff() {
        #expect(LivePolicy.recordButtonAction(live: .off, isRecording: false) == .startRecording)
    }

    @Test func recordButtonIsNeemOokOpWhenLiveAlone() {
        #expect(LivePolicy.recordButtonAction(live: .alone, isRecording: false) == .recordFromLive)
    }

    @Test func recordButtonStopsWhileRecording() {
        #expect(LivePolicy.recordButtonAction(live: .off, isRecording: true) == .stopRecording)
        #expect(LivePolicy.recordButtonAction(live: .alone, isRecording: true) == .stopRecording)
        #expect(LivePolicy.recordButtonAction(live: .inRecording, isRecording: true) == .stopRecording)
    }

    /// "Knop voor live transcriptie naast opnemen": off unless turned on, and shared between builds.
    @Test func liveButtonSettingDefaultsOff() {
        let name = "bandje-tests-\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        defer { suite.removePersistentDomain(forName: name) }
        #expect(LivePolicy.buttonKey == "live.buttonNextToRecord")
        #expect(LivePolicy.showsLiveButton(in: suite) == false)
        suite.set(true, forKey: LivePolicy.buttonKey)
        #expect(LivePolicy.showsLiveButton(in: suite) == true)
        #expect(Prefs.isShared(LivePolicy.buttonKey))
    }

    /// While the live screen is open (live text alone, also once "Neem ook op" records) the
    /// sidebar's buttons are hidden: one record button on screen. Back when it closes.
    @Test func sidebarButtonsHiddenWhileLiveScreen() {
        #expect(LivePolicy.showsSidebarButtons(live: .alone, isRecording: false) == false)
        #expect(LivePolicy.showsSidebarButtons(live: .alone, isRecording: true) == false)
        #expect(LivePolicy.showsSidebarButtons(live: .off, isRecording: false) == true)
        #expect(LivePolicy.showsSidebarButtons(live: .off, isRecording: true) == true)
        #expect(LivePolicy.showsSidebarButtons(live: .inRecording, isRecording: true) == true)
    }

    @Test func dictationPausesLive() {
        #expect(LivePolicy.dictationPausesLive(live: .alone) == true)
        #expect(LivePolicy.dictationPausesLive(live: .inRecording) == true)
        #expect(LivePolicy.dictationPausesLive(live: .off) == false)
    }

    /// The capture without a file never starts beside a recording that is starting or running,
    /// nor twice, nor when live text ended meanwhile (checked again after every await).
    @Test func liveCaptureOnlyAloneWithoutRecording() {
        #expect(LivePolicy.mayStartLiveCapture(live: .alone, recordingStartingOrRunning: false, liveCaptureRunning: false))
        #expect(!LivePolicy.mayStartLiveCapture(live: .alone, recordingStartingOrRunning: true, liveCaptureRunning: false))
        #expect(!LivePolicy.mayStartLiveCapture(live: .alone, recordingStartingOrRunning: false, liveCaptureRunning: true))
        #expect(!LivePolicy.mayStartLiveCapture(live: .off, recordingStartingOrRunning: false, liveCaptureRunning: false))
        #expect(!LivePolicy.mayStartLiveCapture(live: .inRecording, recordingStartingOrRunning: false, liveCaptureRunning: false))
    }

    /// Spec 8.1: an error in the live path ends the live text (and frees Voz); the model download
    /// of the notarized build is not an error (live text starts when it is done).
    @Test func errorEndsLiveText() {
        #expect(LivePolicy.endsLive(on: .unavailable("x")))
        #expect(!LivePolicy.endsLive(on: .downloading))
        #expect(!LivePolicy.endsLive(on: .loading))
        #expect(!LivePolicy.endsLive(on: .listening))
        #expect(!LivePolicy.endsLive(on: .waiting))
        #expect(LivePolicy.afterLiveFailure(live: .alone) == .off)
        #expect(LivePolicy.afterLiveFailure(live: .inRecording) == .off)
        #expect(LivePolicy.transcriptionMayStart(live: LivePolicy.afterLiveFailure(live: .alone)))
    }

    @Test func queuedJobRunsAfterLiveEnds() {
        let a = BandjeApp.TranscriptionJob(audio: URL(fileURLWithPath: "/tmp/a.m4a"), automatic: true)
        let b = BandjeApp.TranscriptionJob(audio: URL(fileURLWithPath: "/tmp/b.m4a"))
        let queue = [a, b]
        #expect(BandjeApp.nextJob(queue: queue, running: false, live: .alone) == nil)
        #expect(BandjeApp.nextJob(queue: queue, running: false, live: .inRecording) == nil)
        #expect(BandjeApp.nextJob(queue: queue, running: false, live: .off)?.audio == a.audio)
        #expect(BandjeApp.nextJob(queue: queue, running: true, live: .off) == nil)
        #expect(BandjeApp.nextJob(queue: [], running: false, live: .off) == nil)
    }

    /// Live text is off, but its feed is still finishing with Voz (✕, Stop, a dictation pause:
    /// the feed's stop is queued, its final pass may still run): the job waits for it.
    @Test func queuedJobWaitsForTheFeedToLetGoOfVoz() {
        let a = BandjeApp.TranscriptionJob(audio: URL(fileURLWithPath: "/tmp/a.m4a"), automatic: true)
        #expect(BandjeApp.nextJob(queue: [a], running: false, live: .off, liveHoldsVoz: true) == nil)
        #expect(BandjeApp.nextJob(queue: [a], running: false, live: .off, liveHoldsVoz: false)?.audio == a.audio)
    }

    /// "Neem ook op" and Stop with live alone: a new capture gets a new feed, whose joined text
    /// starts empty again. The text already shown stays and the new feed's text is appended.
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
        m.apply(committed: "d e f", tentative: "")
        #expect(m.committed == "a b c d e f")
    }

    /// The new feed's first word repeats the last shown one (a word cut by the capture restart).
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
        // A feed total never goes back; if it did, nothing negative is noted.
        #expect(meter.take(fed: 10) == 0)
        #expect(meter.take(fed: 80) == 5)
    }

    /// A session that runs past the 15 free minutes: the meter and the counting only count. The
    /// live mode is untouched (nothing in the path can stop it), the warning comes once at 10
    /// minutes, and only the next start needs Onbeperkt.
    @Test func sessionPastAllowanceIsNotCut() {
        let purchases = Purchases(storage: MemoryUsageStorage())
        purchases.start(override: .free) // nothing bought; counted in memory
        let live = LiveMode.alone
        var meter = LiveMeter()
        var warnings = 0
        var fed = 0.0
        while fed < 20 * 60 {
            fed += LiveMeter.noteEvery
            if purchases.noteLive(meter.take(fed: fed)) { warnings += 1 }
        }
        #expect(live == .alone)
        #expect(warnings == 1)
        #expect(purchases.usage.liveSeconds == 20 * 60)
        #expect(!purchases.mayStartLive)
    }

    /// Live time since the last 30 s note is noted when live text stops (also what the feed fed
    /// until its final pass) and when Band·je quits during live text (final review, minor 2).
    @Test func liveMinutesFlushedOnStopAndQuit() {
        #expect(LivePolicy.notesLiveOnQuit(live: .alone))
        #expect(LivePolicy.notesLiveOnQuit(live: .inRecording))
        #expect(!LivePolicy.notesLiveOnQuit(live: .off))
        // Stop: noted at once, then the rest the feed fed before its stop was handled.
        var meter = LiveMeter()
        #expect(meter.take(fed: 30) == 30)
        #expect(meter.take(fed: 41.5) == 11.5) // ✕ between two 30 s notes
        var after = meter
        #expect(abs(after.take(fed: 41.7) - 0.2) < 1e-9) // fed by ticks queued before the stop
    }

    /// The Voz hold waits for the feed's final pass, but never for ever: a queued job must never
    /// get stuck behind a pass that does not end (final review, 8b minor 1).
    @Test func vozHoldTimesOut() async {
        #expect(VozHold.timeout == .seconds(10))
        let clock = ContinuousClock()
        let start = clock.now
        let released = await VozHold.wait(timeout: .milliseconds(50)) {
            try? await Task.sleep(for: .seconds(30)) // a final pass that hangs
        }
        #expect(!released)
        #expect(clock.now - start < .seconds(5))
        #expect(await VozHold.wait(timeout: .seconds(5)) {})
    }
}
