import Foundation
import Synchronization

/// Live text in the diagnostics log: only "started", "stopped", "unavailable", "fell behind",
/// "hold timeout" (spec 8.2).
let liveLog = DiagLog("live")

/// Whether live text runs, and how it was started (spec live-transcription 6.2, 13.1).
enum LiveMode: Equatable, Sendable {
    case off
    /// Started on its own (Live transcribe); a recording made from it ("Neem ook op") ends it with Stop.
    case alone
    /// Toggled on inside a recording: ends with the recording.
    case inRecording
}

/// Who may use Voz, and what Stop and dictation do to live text (spec 8.3, 13.1, 13.4).
enum LivePolicy {
    /// The shared Voz never runs live text and a transcription at once: live text wins while shown.
    static func transcriptionMayStart(live: LiveMode) -> Bool { live == .off }

    /// Stop ends everything (spec 6.2a, owner 2026-12-10): the recording and the live text, whether
    /// live text was started on its own or toggled on in the recording.
    static func afterStopRecording(live: LiveMode) -> LiveMode { .off }

    /// What the record button (menu, shortcut, sidebar) does now. With live text on its own and no
    /// recording it is "Neem ook op".
    static func recordButtonAction(live: LiveMode, isRecording: Bool) -> RecordButtonAction {
        if isRecording { return .stopRecording }
        return live == .alone ? .recordFromLive : .startRecording
    }

    /// The sidebar's record button and live button are hidden while the live screen is open (live
    /// text on its own, also once "Neem ook op" records): one record button on screen (spec 6.2a).
    static func showsSidebarButtons(live: LiveMode, isRecording: Bool) -> Bool { live != .alone }

    /// Setting "Knop voor live transcriptie naast opnemen" (off by default, spec 6.2a).
    static let buttonKey = "live.buttonNextToRecord"
    static func showsLiveButton(in store: UserDefaults = Prefs.store) -> Bool { store.bool(forKey: buttonKey) }

    /// Dictation wins: it pauses live text, which resumes afterwards with a gap.
    static func dictationPausesLive(live: LiveMode) -> Bool { live != .off }

    /// The capture without a file starts only for live text on its own, never beside a recording
    /// that is starting or running (one capture at a time, 13.2), and never twice. Checked again
    /// after every await: permissions can take a while.
    static func mayStartLiveCapture(live: LiveMode, recordingStartingOrRunning: Bool, liveCaptureRunning: Bool) -> Bool {
        live == .alone && !recordingStartingOrRunning && !liveCaptureRunning
    }

    /// An error in the live path ends the live text, nothing else (spec 8.1). Still downloading the
    /// models (notarized build) is not an error: live text starts once they are in.
    static func endsLive(on state: LiveFeed.State) -> Bool {
        if case .unavailable = state { return true }
        return false
    }

    /// After such an error live text is off, so it no longer holds Voz (13.1).
    static func afterLiveFailure(live: LiveMode) -> LiveMode { .off }

    /// Quitting during live text notes the live time since the last 30 s note (spec 8.5).
    static func notesLiveOnQuit(live: LiveMode) -> Bool { live != .off }
}

/// How long a stopped or paused feed may hold Voz for its final pass (`BandjeApp.holdVoz`).
enum VozHold {
    /// A final pass decodes at most about 15 s of held audio; past this the hold is released so a
    /// queued job never gets stuck. Voz's own pipeline lock still keeps the passes apart.
    static let timeout: Duration = .seconds(10)

    /// Runs `release` and returns true once it is done, or false after `timeout` (then `release`
    /// goes on by itself; it is not cancelled).
    static func wait(timeout: Duration = timeout, _ release: @escaping @Sendable () async -> Void) async -> Bool {
        let once = Mutex<CheckedContinuation<Bool, Never>?>(nil)
        @Sendable func resume(_ value: Bool) { once.withLock { $0.take() }?.resume(returning: value) }
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            once.withLock { $0 = continuation }
            let timer = Task {
                try? await Task.sleep(for: timeout)
                if !Task.isCancelled { resume(false) }
            }
            Task {
                await release()
                timer.cancel()
                resume(true)
            }
        }
    }
}

enum RecordButtonAction: Equatable { case startRecording, stopRecording, recordFromLive }

/// The free live minutes (spec 8.5): what a feed fed since the last note. One meter per feed
/// (`LiveFeed.secondsFed` starts at 0 for every feed). It only measures: nothing here can end live text.
struct LiveMeter {
    /// How often the running feed is noted, besides at its end.
    static let noteEvery: TimeInterval = 30
    private(set) var noted: Double = 0

    /// The seconds to note now, given the feed's total so far.
    mutating func take(fed: Double) -> Double {
        let delta = max(0, fed - noted)
        noted = max(noted, fed)
        return delta
    }
}

extension BandjeApp {
    /// The job `runNextTranscription` starts now: none while one runs, while live text is on, or
    /// while a feed that was stopped or paused is still finishing with Voz (`liveHoldsVoz`).
    static func nextJob(queue: [TranscriptionJob], running: Bool, live: LiveMode,
                        liveHoldsVoz: Bool = false) -> TranscriptionJob? {
        guard !running, !liveHoldsVoz, LivePolicy.transcriptionMayStart(live: live) else { return nil }
        return queue.first
    }
}
