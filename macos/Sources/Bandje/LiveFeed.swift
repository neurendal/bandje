import Foundation
import Synchronization
import Voz

/// Tuning of live text (spec live-transcription 9, Results 2026-12-10).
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
    /// Mono samples at the device rate; the session resamples to its model rate itself.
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
    /// Voz's own pipeline lock (`acquirePipeline`) is the backstop that keeps passes apart; the
    /// app's hold is the priority policy (live text first, jobs wait).
    func finish() async {
        await live.finish()
        await forwarder.value
    }
}

/// Drains the recorder's live tap into a Voz live session and reports the text.
///
/// The recording always wins (spec 8.1): the feed only reads the tap's copy, on its own executor
/// (the `Core` actor), never on the IO thread or the main thread. Commands (`start`, `pause`,
/// `resume`, `stop`) and drain ticks run one after another in the order they were given.
///
/// Voz's held buffer is kept bounded two ways: silent chunks are not appended (after a short
/// hangover), and a session that commits no new word for `silenceRestart` seconds of appended
/// audio is finished and replaced. A session that lags more than `behindLimit` behind the audio
/// is replaced too ("live: fell behind"); the skipped audio is a gap in the text, never in the
/// recording. Committed text of finished sessions is kept, so the text stays whole across restarts.
final class LiveFeed: @unchecked Sendable {
    enum State: Sendable {
        case loading, listening, unavailable(String), downloading
        /// Set by the session controller, not the feed: Voz finishes a transcription first (spec 13.1).
        case waiting
    }

    typealias SessionFactory = @Sendable () async throws -> any LiveSessionProtocol

    private let core: Core
    private let fed: FedCounter
    private let commands: AsyncStream<Command>.Continuation
    private let worker: Task<Void, Never>
    private let ticker: Task<Void, Never>?

    /// Seconds of audio appended to live sessions in total (the audio clock of the feed).
    var secondsFed: Double { fed.value }

    convenience init(tap: LiveTap,
                     onUpdate: @escaping @MainActor (_ committed: String, _ tentative: String) -> Void,
                     onState: @escaping @MainActor (LiveFeed.State) -> Void) {
        self.init(tap: tap, onUpdate: onUpdate, onState: onState,
                  makeSession: { try await Transcriber.shared.liveFeedSession() })
    }

    /// `autoTick: false` (tests) drains only when `tick()` is called.
    init(tap: LiveTap,
         onUpdate: @escaping @MainActor (_ committed: String, _ tentative: String) -> Void,
         onState: @escaping @MainActor (LiveFeed.State) -> Void,
         makeSession: @escaping SessionFactory,
         autoTick: Bool = true,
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

    /// Pauses the feed and returns once its session's final pass is done (dictation waits for it).
    /// Returns at once when the feed was already stopped.
    func pauseAndWait() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            commands.yield(.pause)
            if case .terminated = commands.yield(.done(done)) { done.resume() }
        }
    }

    // The same, awaited (tests and callers that need the order).
    func startNow() async { await core.handle(.start) }
    func pauseNow() async { await core.handle(.pause) }
    func resumeNow() async { await core.handle(.resume) }
    func stopNow() async { await core.handle(.stop) }
    /// One drain of the tap (normally every `LiveConfig.drainEvery`).
    func tick() async { await core.handle(.tick) }

    // MARK: - Pure rules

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

    /// The notarized build is still downloading the models (they arrive by themselves).
    static var modelsDownloading: Bool {
        return false
    }

    // MARK: - Internals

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
        private let onUpdate: @MainActor (String, String) -> Void
        private let onState: @MainActor (State) -> Void
        private let makeSession: SessionFactory
        private let behindLimit: Double
        private let fed: FedCounter
        private nonisolated let tickPending = Atomic<Bool>(false)
        /// The ticker queues a tick only when none is waiting.
        nonisolated func claimTick() -> Bool { !tickPending.exchange(true, ordering: .relaxed) }
        private let log = DiagLog("live")

        private var session: (any LiveSessionProtocol)?
        /// Reads the current session's updates; ends when its stream ends (after the final update).
        private var listener: Task<Void, Never>?
        #if DEBUG
        /// Selftest: the span in which the current session holds Voz (`VozUse`).
        private var vozUse: Int?
        #endif
        private var generation = 0
        private var active = false
        /// Committed text per session (index = generation - 1), kept across restarts.
        private var texts: [String] = []
        private var tentative = ""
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

        init(tap: LiveTap, onUpdate: @escaping @MainActor (String, String) -> Void,
             onState: @escaping @MainActor (State) -> Void, makeSession: @escaping SessionFactory,
             behindLimit: Double, fed: FedCounter) {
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
                if wasActive { log.notice("stopped") }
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
            // The session first: loading the model takes seconds (about 20 the first time after an
            // update). Audio taken meanwhile would only fill the tap and be skipped at the first
            // drain as "fell behind".
            guard await openSession() else { return }
            // Audio from before a pause is not live any more.
            scratch.removeAll(keepingCapacity: true)
            _ = tap.drain(into: &scratch)
            tap.isEnabled = true
            log.notice("started")
            await send(.listening)
        }

        private func end() async {
            active = false
            tap.isEnabled = false
            if let old = session {
                session = nil
                await finishAndWait(old)
                releaseVozUse()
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

        private func releaseVozUse() {
            #if DEBUG
            if let use = vozUse { VozUse.end(use) }
            vozUse = nil
            #endif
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
                log.notice("unavailable")
                await send(LiveFeed.modelsDownloading ? .downloading : .unavailable(error.localizedDescription))
                return false
            }
        }

        private func install(_ new: any LiveSessionProtocol) {
            session = new
            #if DEBUG
            vozUse = VozUse.begin("live")
            #endif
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
            releaseVozUse()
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
            }
            let committed = texts.filter { !$0.isEmpty }.joined(separator: " ")
            let shown = tentative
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
            // At the rate this drain reported: `LiveTranscriber` resamples to the model rate itself
            // (one resampler over the whole stream, no edge per chunk).
            await session.append(keep, sampleRate: rate)
            sessionFed += seconds
            fed.add(seconds)

            // What the text covers: its last word, or at least the audio fed before the previous
            // update (a pass always reads everything fed before it started).
            let covered = max(lastWordEnd, fedAtPreviousUpdate)
            if LiveFeed.isBehind(fedSeconds: sessionFed, coveredSeconds: covered, limit: behindLimit) {
                log.notice("fell behind")
                await restart(finishOld: false)
            } else if LiveFeed.shouldRestartForSilence(secondsSinceLastCommit: sessionFed - fedAtLastCommit) {
                await restart(finishOld: true)
            }
        }

        private func send(_ state: State) async {
            await MainActor.run { onState(state) }
        }
    }
}
