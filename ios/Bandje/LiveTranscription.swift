// SPDX-License-Identifier: GPL-3.0-only
import AVFoundation
import BandjeKit
import Foundation
import Observation
import UIKit

/// Live transcribe on the iPhone and iPad (specs/live-transcription.md 6.3, 6.2a, 8, 13): ties
/// the engine (`Live.swift`) to the recorder, the transcriptions and the screens. Ported from the
/// Mac's `BandjeApp` live section.
///
/// - Live text alone runs its own microphone capture without a file (`MicSource`, nothing is
///   written); during a recording the feed reads the recorder's tap (`Recorder.liveTap`).
/// - Voz never runs live text and a transcription at once (spec 13.1): a transcription that runs
///   finishes first (the text says so); a queued one waits until live text ends (`waitForVoz`).
/// - In the background live text pauses (no Voz work there) and the capture without a file gives
///   the microphone back; back in front it picks up from new audio (spec 6.3).
/// - Free minutes (spec 8.5): what the feed fed (sound, not silence) is noted every 30 s, when it
///   stops and when the app goes to the background; a running session is never cut off.
@MainActor @Observable
final class LiveTranscription {
    static let shared = LiveTranscription()

    private(set) var mode: LiveMode = .off
    /// The text shown while live text is on; kept across "Record Too" and the background.
    private(set) var text: LiveText?
    /// No free live minutes left: the library shows the paywall (from an intent or the + menu).
    var showPaywall = false
    /// After a session that used up the free minutes: the message, then the paywall (spec 8.5).
    var showUsedUp = false
    /// An error in the live path ended live text (spec 8.1): the library says why.
    var failure: String?
    /// "Record Too" could not start the recording: the live screen says why.
    var recordError: String?

    /// The free minutes; tests use their own.
    @ObservationIgnored var purchases = Purchases.shared
    /// Voz's live sessions; tests give fakes.
    @ObservationIgnored var makeSession: LiveFeed.SessionFactory = { try await Transcriber.shared.liveFeedSession() }

    @ObservationIgnored private var capture: (any CaptureSource)?
    @ObservationIgnored private var captureTap: LiveTap?
    @ObservationIgnored private var captureStarting = false
    @ObservationIgnored private var recordingStarting = false
    @ObservationIgnored private var feed: LiveFeed?
    @ObservationIgnored private var feedTap: LiveTap?
    @ObservationIgnored private var feedGeneration = 0
    /// The feed's newest text, shown at most every `uiInterval`: Voz reports many times a second,
    /// and redrawing the large text that often kept the main thread so busy that taps (aA) were
    /// missed (owner, 2026-12-10).
    @ObservationIgnored private var pendingText: (committed: String, tentative: String)?
    @ObservationIgnored private var lastShown = ContinuousClock.now.advanced(by: .seconds(-1))
    @ObservationIgnored private var showScheduled = false
    static let uiInterval: Duration = .milliseconds(250)
    @ObservationIgnored private var feedStarted = false
    @ObservationIgnored private var feedRunning = false
    @ObservationIgnored private var meter = LiveMeter()
    @ObservationIgnored private var meterTimer: Timer?
    @ObservationIgnored private var hold: Task<Void, Never>?
    @ObservationIgnored private var holdID = 0
    @ObservationIgnored private var inBackground = false
    @ObservationIgnored private var vozWaiters: [UUID: CheckedContinuation<Void, Never>] = [:]

    init() {
        let center = NotificationCenter.default
        // A call took the microphone of the capture without a file: take it back when it ends.
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            guard type == .ended else { return }
            MainActor.assumeIsolated { self?.interruptionEnded() }
        }
    }

    var isOn: Bool { mode != .off }

    // MARK: Starting and stopping

    /// Live Transcribe (the + menu, the button next to record, the intent): live text on its own;
    /// during a recording, live text in the recording. False when no free minutes are left (the
    /// caller shows the paywall; nothing started).
    @discardableResult
    func start() -> Bool {
        if Recorder.shared.isActive { return mode != .off || toggleInRecording() }
        guard mode == .off else { return true }
        guard purchases.mayStartLive else { return false }
        mode = .alone
        text = LiveText()
        Diagnostics.log("live: opened alone")
        connect()
        updateIdleTimer()
        return true
    }

    /// From the intent (Siri, Shortcuts, the Action button, the Control): as `start`, or the paywall.
    func startFromIntent() {
        if !start() { showPaywall = true }
    }

    /// The record sheet's `captions.bubble`: live text over the recording on or off. False when
    /// no free minutes are left (the caller shows the paywall).
    @discardableResult
    func toggleInRecording() -> Bool {
        guard Recorder.shared.isActive else { return true }
        if mode != .off { stop(); return true }
        guard purchases.mayStartLive else { return false }
        mode = .inRecording
        text = LiveText()
        Diagnostics.log("live: opened in recording")
        connect()
        updateIdleTimer()
        return true
    }

    /// "Record Too": a recording from now on; the live text runs on from the recorder's tap.
    func recordToo() {
        guard mode == .alone, !Recorder.shared.isActive else { return }
        Task {
            do {
                try await RecordingCommands.start()
            } catch {
                recordError = error.localizedDescription
            }
        }
    }

    /// ✕, Stop, or an error: live text ends. A transcription that waited for it starts once the
    /// feed's final pass is done. With the free minutes used up, a message afterwards
    /// (`usedUpMessage`: not after an error, which has its own).
    func stop(usedUpMessage: Bool = true) {
        guard mode != .off else { return }
        endOwnCapture()
        detachFeed()
        mode = .off
        text = nil
        Diagnostics.log("live: closed")
        updateIdleTimer()
        vozMayBeFree()
        // After the session, never during it (spec 8.5); after the screen closed.
        if usedUpMessage, !purchases.mayStartLive {
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                showUsedUp = true
            }
        }
    }

    #if DEBUG
    /// `--demo-state live` (App Store screenshots): the live screen with this text, as if it was
    /// listening. No capture, no feed, no free minutes counted.
    func showDemo(committed: String, tentative: String) {
        guard mode == .off else { return }
        let demo = LiveText()
        demo.state = .listening
        demo.apply(committed: committed, tentative: tentative)
        text = demo
        mode = .alone
    }
    #endif

    // MARK: The recorder's hooks (`RecordingCommands`)

    /// A recording is about to start: one capture at a time, so the capture without a file ends.
    func recordingWillStart() {
        recordingStarting = true
        endOwnCapture()
    }

    /// The recording started (the feed reads its tap now), or did not (the capture without a file
    /// comes back).
    func recordingDidStart() {
        recordingStarting = false
        connect()
    }

    /// Stop ends everything (spec 6.2a): the recording and the live text.
    func recordingStopping() {
        if LivePolicy.afterStopRecording(live: mode) == .off { stop() }
    }

    // MARK: Voz for the transcriptions (spec 13.1)

    /// Voz is free for a transcription: no live text and no feed finishing its last pass.
    var vozIsFree: Bool { LivePolicy.transcriptionMayStart(live: mode) && hold == nil }

    /// Returns once Voz is free for a transcription (or the task was cancelled).
    func waitForVoz() async {
        while !vozIsFree, !Task.isCancelled {
            let id = UUID()
            await withTaskCancellationHandler {
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                    if vozIsFree || Task.isCancelled { c.resume() } else { vozWaiters[id] = c }
                }
            } onCancel: {
                Task { @MainActor in self.vozWaiters.removeValue(forKey: id)?.resume() }
            }
        }
    }

    private func vozMayBeFree() {
        guard vozIsFree else { return }
        let waiting = vozWaiters
        vozWaiters = [:]
        for c in waiting.values { c.resume() }
    }

    // MARK: Background (spec 6.3)

    func scenePhaseChanged(toBackground background: Bool) {
        guard background != inBackground else { return }
        inBackground = background
        defer { updateIdleTimer() }
        guard mode != .off else { return }
        if background {
            noteMinutes()
            // The microphone is given back when nothing records; a recording goes on, its live
            // text pauses.
            if capture != nil { endOwnCapture() } else { updateFeed() }
        } else {
            connect()
        }
    }

    // MARK: Capture and feed

    /// The feed on the capture that runs: the recording's tap, or the capture without a file.
    private func connect() {
        guard mode != .off, !inBackground else { return }
        let recorder = Recorder.shared
        if recorder.isActive {
            endOwnCapture()
            attach(to: recorder.liveTap)
        } else if mode == .alone {
            startOwnCapture()
        } else {
            // In a recording that is gone (stopped without `RecordingCommands`): live text ends.
            stop()
        }
    }

    private var mayStartOwnCapture: Bool {
        LivePolicy.mayStartLiveCapture(live: mode, recordingStartingOrRunning: recordingStarting || Recorder.shared.isActive,
                                       liveCaptureRunning: capture != nil || captureStarting, inBackground: inBackground)
    }

    /// The capture without a file (spec 8.4): the microphone, nothing written.
    private func startOwnCapture() {
        guard mayStartOwnCapture else { return }
        captureStarting = true
        let onLost: @MainActor () -> Void = { [weak self] in self?.failed(String(localized: "No microphone available.")) }
        Task {
            let allowed = await AVAudioApplication.requestRecordPermission()
            captureStarting = false
            guard mayStartOwnCapture else { return } // closed, a recording started, or in the background
            guard allowed else {
                failed(RecorderError.permissionDenied.message)
                return
            }
            // As for a recording (P7): the microphone would hear the player.
            Playback.player.pause(reason: .recordingStarted)
            let tap = LiveTap()
            let source = Self.makeCaptureSource(onLost: onLost)
            do {
                try source.start(sink: { [tap] samples, rate in tap.push(samples, rate: rate) }, onEnd: {})
            } catch {
                failed(error.localizedDescription)
                return
            }
            capture = source
            captureTap = tap
            Diagnostics.log("live: capture started")
            attach(to: tap)
        }
    }

    private static func makeCaptureSource(onLost: @escaping @MainActor () -> Void) -> any CaptureSource {
        #if DEBUG
        // UI tests: the fixture microphone (`--fake-mic`), as for a recording.
        if let fake = Selftest.uiFakeMic() { return fake }
        #endif
        let mic = MicSource()
        mic.onRestartFailed = onLost
        return mic
    }

    /// Ends the feed on the capture without a file and that capture (a recording's is left alone).
    private func endOwnCapture() {
        guard let source = capture else { return }
        if feedTap === captureTap { detachFeed() }
        source.stop()
        capture = nil
        captureTap = nil
        Diagnostics.log("live: capture stopped")
    }

    private func interruptionEnded() {
        guard mode == .alone, let capture, !inBackground else { return }
        try? capture.resume()
    }

    /// An error in the live path (capture, permission, model): live text ends and frees Voz; a
    /// recording goes on (spec 8.1).
    private func failed(_ message: String) {
        guard mode != .off else { return }
        stop(usedUpMessage: false)
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            failure = message
        }
    }

    /// Shows the pending text now when the last showing is `uiInterval` ago, else once it is.
    private func showSoon() {
        let wait = lastShown.advanced(by: Self.uiInterval) - ContinuousClock.now
        if wait <= .zero { showPending(); return }
        guard !showScheduled else { return }
        showScheduled = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: wait)
            guard let self else { return }
            self.showScheduled = false
            self.showPending()
        }
    }

    private func showPending() {
        guard let pending = pendingText else { return }
        pendingText = nil
        lastShown = .now
        text?.apply(committed: pending.committed, tentative: pending.tentative)
    }

    /// A feed on `tap`; the text shown so far stays.
    private func attach(to tap: LiveTap) {
        guard mode != .off, let text else { return }
        if feed != nil, feedTap === tap {
            updateFeed()
            return
        }
        detachFeed()
        text.newFeed()
        feedTap = tap
        let generation = feedGeneration
        feed = LiveFeed(tap: tap, onUpdate: { [weak self] committed, tentative in
            guard let self, self.feedGeneration == generation else { return }
            self.pendingText = (committed, tentative)
            self.showSoon()
        }, onState: { [weak self] state in
            guard let self, self.feedGeneration == generation else { return }
            if LivePolicy.endsLive(on: state), case .unavailable(let message) = state {
                self.failed(message)
            } else {
                // The model ran once since this install: the next start says no "first time" line.
                if state == .listening { Transcriber.markPrepared("voz") }
                self.text?.state = state
            }
        }, makeSession: makeSession)
        meter = LiveMeter()
        let timer = Timer(timeInterval: LiveMeter.noteEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.noteMinutes() }
        }
        RunLoop.main.add(timer, forMode: .common)
        meterTimer = timer
        updateFeed()
    }

    /// Starts, pauses or resumes the feed: only in front, and not while a transcription uses Voz.
    /// Called again when a transcription lets go of Voz (`Transcriptions`).
    func updateFeed() {
        guard mode != .off, let feed else { return }
        let usesVoz = Transcriptions.shared.usesVoz
        let mayRun = LivePolicy.feedMayRun(inBackground: inBackground, transcriptionUsesVoz: usesVoz)
        if mayRun, !feedRunning {
            feedRunning = true
            if feedStarted { feed.resume() } else { feedStarted = true; feed.start() }
        } else if !mayRun, feedRunning {
            feedRunning = false
            holdVoz { await feed.pauseAndWait() }
        }
        if usesVoz, !feedStarted { text?.state = .waiting }
    }

    private func detachFeed() {
        noteMinutes()
        meterTimer?.invalidate()
        meterTimer = nil
        if let feed {
            // What the feed fed until its stop was handled (ticks queued before it) counts too.
            let meter = self.meter
            let purchases = self.purchases
            holdVoz {
                await feed.stopAndWait()
                var rest = meter
                let seconds = rest.take(fed: feed.secondsFed)
                if seconds > 0 { await MainActor.run { _ = purchases.noteLive(seconds) } }
            }
        }
        feed = nil
        feedTap = nil
        showPending() // the old feed's last words, before the next feed's text joins them
        feedGeneration += 1
        feedStarted = false
        feedRunning = false
    }

    /// Voz stays live text's until `release` (a feed's stop or pause, awaited) is done; then a job
    /// that waited starts. Never longer than `VozHold.timeout`.
    private func holdVoz(_ release: @escaping @Sendable () async -> Void) {
        let previous = hold
        holdID += 1
        let id = holdID
        hold = Task {
            await previous?.value
            if !(await VozHold.wait(release)) { Diagnostics.log("live: hold timeout") }
            guard holdID == id else { return } // a later hold takes over
            hold = nil
            vozMayBeFree()
        }
    }

    // MARK: Free minutes (spec 8.5)

    /// Notes what the feed fed since the last note (only counts; the session runs on past the
    /// allowance). At the warning point a quiet line in the live text, no alert.
    func noteMinutes() {
        guard let feed else { return }
        let seconds = meter.take(fed: feed.secondsFed)
        guard seconds > 0, purchases.noteLive(seconds) else { return }
        showMinutesNotice()
    }

    /// "5 free minutes of Live Transcribe left" at the top of the live text for a few seconds.
    private func showMinutesNotice() {
        guard let text, let few = LivePolicy.fewMinutesLeft(secondsLeft: purchases.liveSecondsLeft,
                                                           unlimited: purchases.hasUnlimited) else { return }
        let notice = String(localized: "\(few) free minutes of Live Transcribe left")
        text.notice = notice
        Task { [weak text] in
            try? await Task.sleep(for: .seconds(5))
            if let text, text.notice == notice { text.notice = nil }
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = LivePolicy.keepsScreenAwake(live: mode, inBackground: inBackground)
        // A paused recording keeps the microphone for live text in front (owner, 2026-12-11:
        // pause stops the recording, not the live text); without live text, or in the
        // background, pause gives the microphone back as before.
        Recorder.shared.keepsMicWhilePaused = mode != .off && !inBackground
    }
}
