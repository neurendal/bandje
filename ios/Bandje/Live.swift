// SPDX-License-Identifier: GPL-3.0-only
import BandjeKit
import Foundation
import Synchronization
import Voz

// Live transcribe (specs/live-transcription.md): the engine. Ported from the Mac (macos
// `LiveTap.swift`, `LiveFeed.swift`, `LiveSession.swift`, branch live-transcribe); the controller
// that ties it to the recorder, the transcriptions and the screens is `LiveTranscription.swift`.
// The live text is a view only: never saved, synced or logged (spec 7, 8.2).

// MARK: - Ring and tap

/// A single-producer, single-consumer ring of mono samples (the Mac's `RingBuffer`).
final class LiveRing: @unchecked Sendable {
    let capacity: Int
    private let storage: UnsafeMutablePointer<Float>
    private let head = Atomic<Int>(0) // total samples written (producer)
    private let tail = Atomic<Int>(0) // total samples read (consumer)
    /// Samples dropped because the consumer fell behind.
    let dropped = Atomic<Int>(0)

    init(capacity: Int) {
        self.capacity = capacity
        storage = .allocate(capacity: capacity)
        storage.initialize(repeating: 0, count: capacity)
    }

    deinit { storage.deallocate() }

    /// Producer side, never blocks: writes as much as fits and drops (counts) the rest.
    @discardableResult
    func writeAvailable(_ src: UnsafePointer<Float>, count: Int) -> Int {
        let h = head.load(ordering: .relaxed)
        let t = tail.load(ordering: .acquiring)
        let n = min(count, capacity - (h - t))
        if n < count { dropped.wrappingAdd(count - n, ordering: .relaxed) }
        guard n > 0 else { return 0 }
        let start = h % capacity
        let first = min(n, capacity - start)
        (storage + start).update(from: src, count: first)
        if first < n { storage.update(from: src + first, count: n - first) }
        head.store(h + n, ordering: .releasing)
        return n
    }

    /// Total samples written so far; on the consumer side every sample below it is readable.
    var written: Int { head.load(ordering: .acquiring) }
    /// Total samples read so far (consumer side).
    var readCount: Int { tail.load(ordering: .relaxed) }

    /// Consumer side: discards samples until `readCount == position` (never past what is written).
    func skip(to position: Int) {
        let t = tail.load(ordering: .relaxed)
        let target = min(position, head.load(ordering: .acquiring))
        if target > t { tail.store(target, ordering: .releasing) }
    }

    /// Consumer side. Returns the number of samples copied.
    func read(into dst: UnsafeMutablePointer<Float>, maxCount: Int) -> Int {
        let t = tail.load(ordering: .relaxed)
        let h = head.load(ordering: .acquiring)
        let count = min(h - t, maxCount)
        guard count > 0 else { return 0 }
        let start = t % capacity
        let first = min(count, capacity - start)
        dst.update(from: storage + start, count: first)
        if first < count { (dst + first).update(from: storage, count: count - first) }
        tail.store(t + count, ordering: .releasing)
        return count
    }
}

/// A mono copy of the capture for live text, filled from the microphone's tap block after the
/// recording's own write (`Recorder`), or by the capture without a file (live text alone).
///
/// The recording always wins (spec 8.1): `push` never locks or blocks, and when the ring is full
/// it drops live samples only (`dropped`). Disabled by default; the feed enables it while it runs.
///
/// Rate changes (AirPods switch the input to 16 or 24 kHz): the producer publishes, in one atomic
/// word pair, the ring position where the new rate starts and the rate (`segment`), before the
/// first sample at that rate. `drain` loads the write position first, then the segment, skips
/// what came before the segment's start, and so never returns samples of two rates at once.
final class LiveTap: @unchecked Sendable {
    private let ring: LiveRing
    private let enabled = Atomic<Bool>(false)
    /// first: ring position (samples) where the current rate starts; second: rate bits (Double).
    private let segment = Atomic<WordPair>(WordPair(first: 0, second: 0))

    init(seconds: Double = 10, maxRate: Double = 48_000) {
        ring = LiveRing(capacity: max(1, Int((seconds * maxRate).rounded())))
    }

    var isEnabled: Bool {
        get { enabled.load(ordering: .relaxed) }
        set { enabled.store(newValue, ordering: .relaxed) }
    }

    /// Live samples dropped because the consumer fell behind.
    var dropped: Int { ring.dropped.load(ordering: .relaxed) }

    /// The rate of the newest pushed samples (0 before the first push).
    var currentRate: Double { Double(bitPattern: UInt64(segment.load(ordering: .acquiring).second)) }

    /// Producer (the tap block's thread): mono samples at `rate`. Never blocks; what does not fit
    /// is dropped. Does nothing while disabled.
    func push(_ samples: [Float], rate: Double) {
        guard enabled.load(ordering: .relaxed), !samples.isEmpty, rate > 0 else { return }
        let current = segment.load(ordering: .relaxed)
        if Double(bitPattern: UInt64(current.second)) != rate {
            // New rate: it starts at the current write position. Published before the samples.
            segment.store(WordPair(first: UInt(ring.written), second: UInt(rate.bitPattern)), ordering: .releasing)
        }
        _ = samples.withUnsafeBufferPointer { ring.writeAvailable($0.baseAddress!, count: $0.count) }
    }

    /// Consumer side: appends the available samples (all at one rate) to `out`.
    func drain(into out: inout [Float]) -> (count: Int, rate: Double) {
        let end = ring.written // the write position first, then the segment (see above)
        let seg = segment.load(ordering: .acquiring)
        let rate = Double(bitPattern: UInt64(seg.second))
        let start = Int(seg.first)
        if ring.readCount < start { ring.skip(to: min(start, end)) }
        let available = end - ring.readCount
        guard available > 0 else { return (0, rate) }
        let old = out.count
        out.append(contentsOf: repeatElement(0, count: available))
        let got = out.withUnsafeMutableBufferPointer { ring.read(into: $0.baseAddress! + old, maxCount: available) }
        if got < available { out.removeLast(available - got) }
        return (got, rate)
    }
}

// MARK: - Feed

/// Tuning of live text (spec 9, results of 2026-12-10; the same values as on the Mac).
enum LiveConfig {
    /// `Voz.LiveConfiguration.updateInterval`: 1.0 s passes every spike threshold but silence.
    static let updateInterval: TimeInterval = 1.0
    /// Seconds of fed audio the text may lag before the session is restarted ("fell behind").
    static let behindLimit: TimeInterval = 5
    /// How often the live tap is drained.
    static let drainEvery: TimeInterval = 0.1
    /// Seconds of appended audio without a newly committed word before the session is restarted.
    /// `LiveTranscriber` releases audio only up to its last committed word, so without commits
    /// (noise, music) its held buffer and the cost of every pass grow without limit.
    static let silenceRestart: TimeInterval = 8
    /// RMS below this is silence and is not appended (after the hangover).
    static let silenceDBFS: Float = -55
    /// Silence still appended after sound: longer than `LiveTranscriber`'s 1 s update interval, so
    /// a pass runs (twice) after the last word and it shows without the next word (owner, 2026-12-11).
    static let silenceHangover: TimeInterval = 2
}

/// One update of a live session (`Voz.LiveUpdate` has no public initializer, so tests need this).
struct LiveSessionUpdate: Sendable {
    let committed: [Word]
    let tentative: [Word]
    let isFinal: Bool
}

/// A live transcription session: `LiveTranscriber` in the app, a fake in the tests.
protocol LiveSessionProtocol: Sendable {
    var updates: AsyncStream<LiveSessionUpdate> { get }
    /// Mono samples at the capture rate; the session resamples to its model rate itself.
    func append(_ samples: [Float], sampleRate: Double) async
    /// Asks for the final pass. May return before it ran (`LiveTranscriber` does): the pass is done
    /// once `updates` has delivered the final update and ended.
    func finish() async
}

/// `LiveTranscriber` as a `LiveSessionProtocol`.
struct VozLiveSession: LiveSessionProtocol {
    let live: LiveTranscriber
    let updates: AsyncStream<LiveSessionUpdate>
    /// Forwards `live.updates`; ends after the final update (or when `updates` is dropped).
    private let forwarder: Task<Void, Never>

    init(_ live: LiveTranscriber) {
        self.live = live
        let source = live.updates
        let (stream, continuation) = AsyncStream<LiveSessionUpdate>.makeStream()
        let task = Task {
            for await u in source {
                continuation.yield(LiveSessionUpdate(committed: u.committedWords,
                                                     tentative: u.tentativeWords, isFinal: u.isFinal))
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        updates = stream
        forwarder = task
    }

    func append(_ samples: [Float], sampleRate: Double) async { await live.append(samples, sampleRate: sampleRate) }

    /// Returns once the final pass is done. `LiveTranscriber.finish()` only schedules that pass
    /// (Voz 4.2.3, Live.swift), so wait for the forwarder: it ends after the final update.
    func finish() async {
        await live.finish()
        await forwarder.value
    }
}

/// Drains a live tap into a Voz live session and reports the text.
///
/// The recording always wins (spec 8.1): the feed only reads the tap's copy, on its own executor
/// (the `Core` actor), never on the tap's thread or the main thread. Commands (`start`, `pause`,
/// `resume`, `stop`) and drain ticks run one after another in the order they were given.
///
/// Voz's held buffer is kept bounded two ways: silent chunks are not appended (after a short
/// hangover), and a session that commits no new word for `silenceRestart` seconds of appended
/// audio is finished and replaced. A session that lags more than `behindLimit` behind the audio
/// is replaced too ("live: fell behind"); the skipped audio is a gap in the text, never in the
/// recording. Committed text of finished sessions is kept, so the text stays whole across restarts.
final class LiveFeed: @unchecked Sendable {
    enum State: Sendable, Equatable {
        case loading, listening, unavailable(String)
        /// Set by the controller, not the feed: Voz finishes a transcription first (spec 13.1).
        case waiting
    }

    typealias SessionFactory = @Sendable () async throws -> any LiveSessionProtocol
    typealias UpdateHandler = @MainActor @Sendable (_ committed: String, _ tentative: String) -> Void
    typealias StateHandler = @MainActor @Sendable (LiveFeed.State) -> Void

    private let core: Core
    private let fed: FedCounter
    private let commands: AsyncStream<Command>.Continuation
    private let worker: Task<Void, Never>
    private let ticker: Task<Void, Never>?

    /// Seconds of audio appended to live sessions in total (the audio clock of the feed): what
    /// counts as free live minutes (sound, not silence).
    var secondsFed: Double { fed.value }

    /// `autoTick: false` (tests) drains only when `tick()` is called.
    init(tap: LiveTap, onUpdate: @escaping UpdateHandler, onState: @escaping StateHandler,
         makeSession: @escaping SessionFactory, autoTick: Bool = true,
         behindLimit: Double = LiveConfig.behindLimit) {
        let fed = FedCounter()
        self.fed = fed
        let core = Core(tap: tap, onUpdate: onUpdate, onState: onState, makeSession: makeSession,
                        behindLimit: behindLimit, fed: fed)
        self.core = core
        let (stream, continuation) = AsyncStream<Command>.makeStream()
        commands = continuation
        worker = Task.detached {
            for await command in stream { await core.handle(command) }
        }
        if autoTick {
            // One tick queued at a time: a slow tick never piles up more behind it.
            ticker = Task.detached {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(LiveConfig.drainEvery))
                    if core.claimTick() { continuation.yield(.tick) }
                }
            }
        } else {
            ticker = nil
        }
    }

    deinit {
        ticker?.cancel()
        commands.finish()
    }

    func start() { commands.yield(.start) }
    func pause() { commands.yield(.pause) }
    func resume() { commands.yield(.resume) }
    func stop() {
        commands.yield(.stop)
        ticker?.cancel()
        commands.finish()
    }

    /// Stops the feed and returns once its session's final pass is done: Voz is free then
    /// (spec 8.3). Commands queued before it (a tick inside `append`) are handled first.
    func stopAndWait() async {
        stop()
        await worker.value
    }

    /// Pauses the feed and returns once its session's final pass is done.
    /// Returns at once when the feed was already stopped.
    func pauseAndWait() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            commands.yield(.pause)
            if case .terminated = commands.yield(.done(done)) { done.resume() }
        }
    }

    // The same, awaited (tests).
    func startNow() async { await core.handle(.start) }
    func pauseNow() async { await core.handle(.pause) }
    func resumeNow() async { await core.handle(.resume) }
    func stopNow() async { await core.handle(.stop) }
    /// One drain of the tap (normally every `LiveConfig.drainEvery`).
    func tick() async { await core.handle(.tick) }

    // MARK: Pure rules

    /// RMS of `chunk` below `thresholdDBFS` (an empty chunk is silent).
    static func isSilent(_ chunk: ArraySlice<Float>, thresholdDBFS: Float = LiveConfig.silenceDBFS) -> Bool {
        guard !chunk.isEmpty else { return true }
        var sum: Float = 0
        for s in chunk { sum += s * s }
        let rms = (sum / Float(chunk.count)).squareRoot()
        return 20 * log10(max(rms, 1e-12)) < thresholdDBFS
    }

    static func shouldRestartForSilence(secondsSinceLastCommit: Double,
                                        limit: Double = LiveConfig.silenceRestart) -> Bool {
        secondsSinceLastCommit > limit
    }

    static func isBehind(fedSeconds: Double, coveredSeconds: Double,
                         limit: Double = LiveConfig.behindLimit) -> Bool {
        fedSeconds - coveredSeconds > limit
    }

    // MARK: Internals

    enum Command: Sendable {
        case start, pause, resume, stop, tick
        /// Resumed once every command before it was handled (`pauseAndWait`).
        case done(CheckedContinuation<Void, Never>)
    }

    final class FedCounter: Sendable {
        private let seconds = Mutex<Double>(0)
        var value: Double { seconds.withLock { $0 } }
        func add(_ s: Double) { seconds.withLock { $0 += s } }
    }

    actor Core {
        private let tap: LiveTap
        private let onUpdate: UpdateHandler
        private let onState: StateHandler
        private let makeSession: SessionFactory
        private let behindLimit: Double
        private let fed: FedCounter
        private nonisolated let tickPending = Atomic<Bool>(false)
        /// The ticker queues a tick only when none is waiting.
        nonisolated func claimTick() -> Bool { !tickPending.exchange(true, ordering: .relaxed) }

        private var session: (any LiveSessionProtocol)?
        /// Reads the current session's updates; ends when its stream ends (after the final update).
        private var listener: Task<Void, Never>?
        private var generation = 0
        private var active = false
        /// Committed text per session (index = generation - 1), kept across restarts.
        private var texts: [String] = []
        private var tentative = ""
        /// The session the grey text came from: its final update settles those words, so they go.
        private var tentativeGeneration = 0
        private var scratch: [Float] = []

        // Per session, in seconds of audio appended to it (word times are on the same clock).
        private var sessionFed = 0.0
        private var lastWordEnd = 0.0
        private var fedAtLastUpdate = 0.0
        private var fedAtPreviousUpdate = 0.0
        private var fedAtLastCommit = 0.0
        private var committedCount = 0
        /// Seconds of silence since the last sound; starts as "long silent" so leading silence is skipped.
        private var silentRun = Double.infinity

        init(tap: LiveTap, onUpdate: @escaping UpdateHandler, onState: @escaping StateHandler,
             makeSession: @escaping SessionFactory, behindLimit: Double, fed: FedCounter) {
            self.tap = tap
            self.onUpdate = onUpdate
            self.onState = onState
            self.makeSession = makeSession
            self.behindLimit = behindLimit
            self.fed = fed
        }

        func handle(_ command: Command) async {
            switch command {
            case .start:
                guard !active else { return }
                texts = []
                tentative = ""
                await begin()
            case .resume:
                guard !active else { return }
                await begin()
            case .pause:
                await end()
            case .stop:
                let wasActive = active
                await end()
                if wasActive { Diagnostics.log("live: stopped") }
            case .tick:
                tickPending.store(false, ordering: .relaxed)
                await tick()
            case .done(let continuation):
                continuation.resume()
            }
        }

        private func begin() async {
            await send(.loading)
            active = true
            // The session first: loading the model takes seconds. Audio taken meanwhile would only
            // fill the tap and be skipped at the first drain as "fell behind".
            guard await openSession() else { return }
            // Audio from before a pause is not live any more.
            scratch.removeAll(keepingCapacity: true)
            _ = tap.drain(into: &scratch)
            tap.isEnabled = true
            Diagnostics.log("live: started")
            await send(.listening)
        }

        private func end() async {
            active = false
            tap.isEnabled = false
            if let old = session {
                session = nil
                await finishAndWait(old)
            }
        }

        /// Finishes `old` and returns once its final update was delivered and its stream ended:
        /// only then is Voz free (spec 8.3).
        private func finishAndWait(_ old: any LiveSessionProtocol) async {
            let reader = listener
            listener = nil
            await old.finish()
            await reader?.value
        }

        /// Opens a new session; on failure live text ends (the recording does not).
        private func openSession() async -> Bool {
            do {
                let new = try await makeSession()
                guard active else { await new.finish(); return false } // paused meanwhile
                install(new)
                return true
            } catch {
                active = false
                tap.isEnabled = false
                Diagnostics.log("live: unavailable")
                await send(.unavailable(error.localizedDescription))
                return false
            }
        }

        private func install(_ new: any LiveSessionProtocol) {
            session = new
            generation += 1
            texts.append("")
            tentative = ""
            sessionFed = 0
            lastWordEnd = 0
            fedAtLastUpdate = 0
            fedAtPreviousUpdate = 0
            fedAtLastCommit = 0
            committedCount = 0
            silentRun = .infinity
            let gen = generation
            let updates = new.updates
            listener = Task { [weak self] in
                for await update in updates { await self?.received(update, generation: gen) }
            }
        }

        /// Replaces the session. `finishOld: false` (fell behind) drops the old one without a
        /// final pass: Voz is already behind, so its held audio is skipped (spec 8.1), and the text
        /// it committed so far stays. Its listener is cancelled: its stream would never end.
        private func restart(finishOld: Bool) async {
            guard let old = session else { return }
            session = nil
            if finishOld {
                await finishAndWait(old)
            } else {
                listener?.cancel()
                listener = nil
            }
            _ = await openSession()
        }

        private func received(_ update: LiveSessionUpdate, generation gen: Int) async {
            guard gen >= 1, gen <= texts.count else { return }
            texts[gen - 1] = update.committed.map(\.text).joined(separator: " ")
            if gen == generation, !update.isFinal {
                if update.committed.count > committedCount {
                    committedCount = update.committed.count
                    fedAtLastCommit = sessionFed
                }
                lastWordEnd = max(update.committed.last?.end ?? 0, update.tentative.last?.end ?? 0)
                fedAtPreviousUpdate = fedAtLastUpdate
                fedAtLastUpdate = sessionFed
                tentative = update.tentative.map(\.text).joined(separator: " ")
                tentativeGeneration = gen
            } else if update.isFinal, gen == tentativeGeneration {
                // A session's final pass settles its grey words (also after a restart, when the
                // new session has not said anything yet): never show them twice.
                tentative = update.tentative.map(\.text).joined(separator: " ")
            }
            let committed = texts.filter { !$0.isEmpty }.joined(separator: " ")
            let shown = tentative
            let onUpdate = onUpdate
            await MainActor.run { onUpdate(committed, shown) }
        }

        private func tick() async {
            guard active, let session else { return }
            scratch.removeAll(keepingCapacity: true)
            let (count, rate) = tap.drain(into: &scratch)
            guard count > 0, rate > 0 else { return }

            // Silence gate per drain-sized window, so a late, long drain is judged in pieces.
            let window = max(1, Int(LiveConfig.drainEvery * rate))
            var keep: [Float] = []
            keep.reserveCapacity(count)
            var index = 0
            while index < count {
                let piece = scratch[index..<min(count, index + window)]
                index += piece.count
                let seconds = Double(piece.count) / rate
                if LiveFeed.isSilent(piece) {
                    silentRun += seconds
                    if silentRun > LiveConfig.silenceHangover + 1e-6 { continue }
                } else {
                    silentRun = 0
                }
                keep.append(contentsOf: piece)
            }
            guard !keep.isEmpty else { return }

            let seconds = Double(keep.count) / rate
            // At the rate this drain reported: `LiveTranscriber` resamples to the model rate itself.
            await session.append(keep, sampleRate: rate)
            sessionFed += seconds
            fed.add(seconds)

            // What the text covers: its last word, or at least the audio fed before the previous
            // update (a pass always reads everything fed before it started).
            let covered = max(lastWordEnd, fedAtPreviousUpdate)
            if LiveFeed.isBehind(fedSeconds: sessionFed, coveredSeconds: covered, limit: behindLimit) {
                Diagnostics.log("live: fell behind")
                await restart(finishOld: false)
            } else if LiveFeed.shouldRestartForSilence(secondsSinceLastCommit: sessionFed - fedAtLastCommit) {
                await restart(finishOld: true)
            }
        }

        private func send(_ state: State) async {
            let onState = onState
            await MainActor.run { onState(state) }
        }
    }
}

// MARK: - Policy

/// Whether live text runs, and how it was started (spec 6.2, 6.3, 13.1).
enum LiveMode: Equatable, Sendable {
    case off
    /// Started on its own (the live screen); a recording made from it ("Record Too") ends it with Stop.
    case alone
    /// Toggled on inside a recording (the record sheet's `captions.bubble`): ends with the recording.
    case inRecording
}

/// Who may use Voz, and what Stop does to live text (spec 8.3, 13.1, 6.2a).
enum LivePolicy {
    /// The shared Voz never runs live text and a transcription at once: live text wins while on.
    static func transcriptionMayStart(live: LiveMode) -> Bool { live == .off }

    /// Stop ends everything (spec 6.2a, owner 2026-12-10; overrides 6.3): the recording and the
    /// live text, whether live text was started on its own or toggled on in the recording.
    static func afterStopRecording(live: LiveMode) -> LiveMode { .off }

    /// Setting "Live Transcribe button next to record" (off by default, spec 6.3).
    static let buttonKey = "live.buttonNextToRecord"
    static func showsLiveButton(in store: UserDefaults = .standard) -> Bool { store.bool(forKey: buttonKey) }

    /// The capture without a file runs only for live text on its own, never beside a recording
    /// that is starting or running (one capture at a time), never twice, and not in the
    /// background (spec 6.3: no background compute; the microphone is given back).
    static func mayStartLiveCapture(live: LiveMode, recordingStartingOrRunning: Bool, liveCaptureRunning: Bool,
                                    inBackground: Bool) -> Bool {
        live == .alone && !recordingStartingOrRunning && !liveCaptureRunning && !inBackground
    }

    /// The feed runs only in front, and not while a transcription uses Voz (it waits, saying so).
    static func feedMayRun(inBackground: Bool, transcriptionUsesVoz: Bool) -> Bool {
        !inBackground && !transcriptionUsesVoz
    }

    /// An error in the live path ends the live text, nothing else (spec 8.1).
    static func endsLive(on state: LiveFeed.State) -> Bool {
        if case .unavailable = state { return true }
        return false
    }

    /// The screen stays awake while live text is shown (spec 6.3).
    static func keepsScreenAwake(live: LiveMode, inBackground: Bool) -> Bool { live != .off && !inBackground }

    /// Free live minutes left, rounded up, while they are few (at most the minutes after the
    /// warning point) and Unlimited is not owned; nil otherwise (spec 8.5).
    static func fewMinutesLeft(secondsLeft: Double, unlimited: Bool) -> Int? {
        guard !unlimited, secondsLeft > 0,
              secondsLeft <= FreeAllowance.liveSeconds - FreeAllowance.liveWarnSeconds else { return nil }
        return Int((secondsLeft / 60).rounded(.up))
    }
}

/// How long a stopped or paused feed may hold Voz for its final pass.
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

/// The free live minutes (spec 8.5): what a feed fed since the last note. One meter per feed. It
/// only measures: nothing here can end live text.
struct LiveMeter {
    /// How often the running feed is noted, besides at its end and when the app goes to the background.
    static let noteEvery: TimeInterval = 30
    private(set) var noted: Double = 0

    /// The seconds to note now, given the feed's total so far.
    mutating func take(fed: Double) -> Double {
        let delta = max(0, fed - noted)
        noted = max(noted, fed)
        return delta
    }
}
