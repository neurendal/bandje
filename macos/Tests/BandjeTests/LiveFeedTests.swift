import Foundation
import Testing
import Voz
@testable import Bandje

/// LiveFeed: drains the live tap into a live session. The drain tick is called directly and the
/// clock is the audio fed, so nothing here sleeps.
struct LiveFeedTests {
    /// A session that records what it got and never says anything (no commits, no updates).
    final class FakeSession: LiveSessionProtocol, @unchecked Sendable {
        let updates: AsyncStream<LiveSessionUpdate>
        private let continuation: AsyncStream<LiveSessionUpdate>.Continuation
        private let lock = NSLock()
        private var _appended: [Float] = []
        private var _rates: [Double] = []
        private var _finished = false
        private var _terminated = false

        init() {
            (updates, continuation) = AsyncStream.makeStream()
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.withLock { self._terminated = true }
            }
        }
        var appended: [Float] { lock.withLock { _appended } }
        var finished: Bool { lock.withLock { _finished } }
        /// Its update stream ended: finished, or its listener cancelled.
        var terminated: Bool { lock.withLock { _terminated } }
        /// The rate of every append, in order.
        var rates: [Double] { lock.withLock { _rates } }

        func append(_ samples: [Float], sampleRate: Double) async {
            lock.withLock { _appended.append(contentsOf: samples); _rates.append(sampleRate) }
        }
        func finish() async {
            lock.withLock { _finished = true }
            continuation.finish()
        }
    }

    /// Hands out fake sessions and counts how often it was asked.
    final class Factory: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var sessions: [FakeSession] = []
        var calls: Int { lock.withLock { sessions.count } }
        func make() throws -> any LiveSessionProtocol {
            let s = FakeSession()
            lock.withLock { sessions.append(s) }
            return s
        }
    }

    static let rate = 16_000.0

    /// 0.1 s of mono audio as interleaved stereo into the tap (both channels the same).
    static func push(_ tap: LiveTap, _ mono: [Float]) {
        var stereo: [Float] = []
        stereo.reserveCapacity(mono.count * 2)
        for s in mono { stereo.append(s); stereo.append(s) }
        stereo.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: mono.count, rate: rate) }
    }

    /// A 1 kHz sine with its peak at `dbfs`.
    static func sine(seconds: Double, dbfs: Float, rate: Double = rate) -> [Float] {
        let amp = pow(10, dbfs / 20)
        return (0..<Int(seconds * rate)).map { amp * sin(2 * .pi * 1000 * Float($0) / Float(rate)) }
    }

    /// Deterministic noise around -20 dBFS (no words: a fake session never commits on it).
    static func noise(seconds: Double) -> [Float] {
        var x: UInt32 = 12345
        return (0..<Int(seconds * rate)).map { _ in
            x = x &* 1_664_525 &+ 1_013_904_223
            return (Float(x >> 8) / Float(1 << 24) - 0.5) * 0.2
        }
    }

    static func makeFeed(_ tap: LiveTap, _ factory: Factory, behindLimit: Double = LiveConfig.behindLimit) -> LiveFeed {
        LiveFeed(tap: tap, onUpdate: { _, _ in }, onState: { _ in },
                 makeSession: { try factory.make() }, autoTick: false, behindLimit: behindLimit)
    }

    final class States: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [String] = []
        func add(_ s: String) { lock.withLock { list.append(s) } }
        var all: [String] { lock.withLock { list } }
    }

    @Test func isBehindPastLimit() {
        #expect(LiveFeed.isBehind(fedSeconds: 20, coveredSeconds: 14.9))
        #expect(!LiveFeed.isBehind(fedSeconds: 20, coveredSeconds: 15.1))
    }

    @Test func pauseStopsFeeding() async {
        let tap = LiveTap()
        let factory = Factory()
        let feed = Self.makeFeed(tap, factory)
        await feed.startNow()
        let chunk = Self.sine(seconds: 0.1, dbfs: -20)
        Self.push(tap, chunk); await feed.tick()
        Self.push(tap, chunk); await feed.tick()
        #expect(abs(feed.secondsFed - 0.2) < 0.01)
        await feed.pauseNow()
        let fed = feed.secondsFed
        Self.push(tap, chunk); await feed.tick()
        Self.push(tap, chunk); await feed.tick()
        #expect(feed.secondsFed == fed)
        #expect(!tap.isEnabled)
        #expect(factory.sessions.first?.finished == true)
    }

    /// A cold model loads for seconds: the tap stays off meanwhile, so the first drain is live audio,
    /// not a backlog that is skipped at once as "fell behind" (seen in the live selftest).
    @Test func noBacklogWhileTheSessionLoads() async {
        let tap = LiveTap()
        let factory = Factory()
        let feed = LiveFeed(tap: tap, onUpdate: { _, _ in }, onState: { _ in },
                            makeSession: {
                                Self.push(tap, Self.noise(seconds: 6)) // the capture runs while the model loads
                                return try factory.make()
                            }, autoTick: false)
        await feed.startNow()
        #expect(tap.isEnabled)
        let chunk = Self.sine(seconds: 0.1, dbfs: -20)
        Self.push(tap, chunk); await feed.tick()
        #expect(factory.calls == 1) // not restarted as behind
        #expect(factory.sessions.first?.appended.count == 1_600)
        #expect(tap.dropped == 0)
    }

    /// A session with `LiveTranscriber`'s real shape (Voz 4.2.3, Live.swift): `finish()` only asks
    /// for the final pass and returns at once; the final update arrives later, then the stream ends.
    final class SlowFinishSession: LiveSessionProtocol, @unchecked Sendable {
        let updates: AsyncStream<LiveSessionUpdate>
        private let continuation: AsyncStream<LiveSessionUpdate>.Continuation
        private let lock = NSLock()
        private var _finalSent = false
        var finalSent: Bool { lock.withLock { _finalSent } }
        init() { (updates, continuation) = AsyncStream.makeStream() }
        func append(_ samples: [Float], sampleRate: Double) async {}
        func finish() async {
            let continuation = continuation
            Task {
                try? await Task.sleep(for: .milliseconds(200))
                continuation.yield(LiveSessionUpdate(committed: [Word(text: "final", start: 0, end: 0.5)],
                                                     tentative: [], isFinal: true))
                self.lock.withLock { self._finalSent = true }
                continuation.finish()
            }
        }
    }

    final class Texts: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [String] = []
        func add(_ s: String) { lock.withLock { list.append(s) } }
        var all: [String] { lock.withLock { list } }
    }

    /// ✕ and Stop: the queued stop is awaited until the session's final update was delivered, so
    /// Voz is free when it returns (spec 8.3; final review, Important 1). `finish()` alone returns
    /// before the final pass even began.
    @Test func stopAndWaitReturnsAfterTheFinalPass() async {
        let tap = LiveTap()
        let session = SlowFinishSession()
        let texts = Texts()
        let feed = LiveFeed(tap: tap, onUpdate: { committed, _ in texts.add(committed) }, onState: { _ in },
                            makeSession: { session }, autoTick: false)
        feed.start() // queued, as the controller does
        await feed.stopAndWait()
        #expect(session.finalSent)
        #expect(texts.all.last == "final")
        #expect(!tap.isEnabled)
    }

    /// A dictation pause: awaited the same way; the feed takes commands again afterwards.
    @Test func pauseAndWaitReturnsAfterTheFinalPass() async {
        let tap = LiveTap()
        let sessions = Factory()
        let first = SlowFinishSession()
        let texts = Texts()
        let feed = LiveFeed(tap: tap, onUpdate: { committed, _ in texts.add(committed) }, onState: { _ in },
                            makeSession: {
                                let fake = try sessions.make()
                                return sessions.calls == 1 ? first : fake
                            }, autoTick: false)
        feed.start()
        await feed.pauseAndWait()
        #expect(first.finalSent)
        #expect(texts.all.last == "final")
        #expect(!tap.isEnabled)
        feed.resume()
        await feed.stopAndWait()
        #expect(sessions.calls == 2)
    }

    /// Waiting on a feed that was already stopped returns at once (nothing left to wait for).
    @Test func waitingOnAStoppedFeedReturns() async {
        let feed = Self.makeFeed(LiveTap(), Factory())
        feed.stop()
        await feed.stopAndWait()
        await feed.pauseAndWait()
    }

    @Test func resumeStartsNewSession() async {
        let tap = LiveTap()
        let factory = Factory()
        let feed = Self.makeFeed(tap, factory)
        await feed.startNow()
        await feed.pauseNow()
        await feed.resumeNow()
        #expect(factory.calls == 2)
        #expect(tap.isEnabled)
        // Audio pushed before the pause is not fed into the new session.
        let chunk = Self.sine(seconds: 0.1, dbfs: -20)
        Self.push(tap, chunk); await feed.tick()
        #expect(factory.sessions.last!.appended.count == 1_600)
    }

    @Test func missingModelsGivesUnavailable() async {
        let tap = LiveTap()
        let states = States()
        let feed = LiveFeed(tap: tap, onUpdate: { _, _ in }, onState: { state in
            states.add("\(state)")
        }, makeSession: { throw TranscriberError(message: "missing") }, autoTick: false)
        await feed.startNow()
        let seen = states.all
        #expect(seen.last?.hasPrefix("unavailable") == true)
        #expect(!tap.isEnabled)
    }

    @Test func silentChunkIsSilent() {
        #expect(LiveFeed.isSilent([Float](repeating: 0, count: 1_600)[...]))
        #expect(!LiveFeed.isSilent(Self.sine(seconds: 0.1, dbfs: -20)[...]))
        #expect(LiveFeed.isSilent(Self.sine(seconds: 0.1, dbfs: -60)[...]))
    }

    @Test func silenceGateSkipsAppend() async {
        let tap = LiveTap()
        let factory = Factory()
        let feed = Self.makeFeed(tap, factory)
        await feed.startNow()
        let sine = Self.sine(seconds: 0.5, dbfs: -20)
        for i in 0..<5 {
            Self.push(tap, Array(sine[(i * 1_600)..<((i + 1) * 1_600)])); await feed.tick()
        }
        let zeros = [Float](repeating: 0, count: 1_600)
        for _ in 0..<20 { Self.push(tap, zeros); await feed.tick() }
        let appended = factory.sessions[0].appended.count
        #expect(appended >= sine.count)
        #expect(appended <= sine.count + Int(LiveConfig.silenceHangover * Self.rate))
    }

    /// Voz runs a pass per second of appended audio: the silence after speech is appended long
    /// enough for one more pass, so the last words show without the next word (owner, 2026-12-11).
    @Test func lastWordsReachVozAfterSpeechEnds() async {
        let tap = LiveTap()
        let factory = Factory()
        let feed = Self.makeFeed(tap, factory)
        await feed.startNow()
        let sine = Self.sine(seconds: 0.5, dbfs: -20)
        for i in 0..<5 {
            Self.push(tap, Array(sine[(i * 1_600)..<((i + 1) * 1_600)])); await feed.tick()
        }
        let zeros = [Float](repeating: 0, count: 1_600)
        for _ in 0..<40 { Self.push(tap, zeros); await feed.tick() }
        let appended = factory.sessions[0].appended.count
        #expect(appended >= sine.count + Int(1.2 * Self.rate))
        #expect(appended <= sine.count + Int(LiveConfig.silenceHangover * Self.rate) + 1_600)
    }

    @Test func restartsAfterSilenceWithoutCommit() async {
        #expect(LiveFeed.shouldRestartForSilence(secondsSinceLastCommit: 8.1))
        #expect(!LiveFeed.shouldRestartForSilence(secondsSinceLastCommit: 7.9))

        let tap = LiveTap()
        let factory = Factory()
        // The fake sends no updates at all, which would also count as falling behind; this test is
        // about the silence restart only.
        let feed = Self.makeFeed(tap, factory, behindLimit: 100)
        await feed.startNow()
        let noise = Self.noise(seconds: 9)
        for i in 0..<90 {
            Self.push(tap, Array(noise[(i * 1_600)..<((i + 1) * 1_600)])); await feed.tick()
        }
        #expect(factory.calls == 2)
        #expect(factory.sessions[0].finished)
    }

    @Test func fallsBehindRestarts() async {
        let tap = LiveTap()
        let factory = Factory()
        let feed = Self.makeFeed(tap, factory)
        await feed.startNow()
        let noise = Self.noise(seconds: 6)
        for i in 0..<60 {
            Self.push(tap, Array(noise[(i * 1_600)..<((i + 1) * 1_600)])); await feed.tick()
        }
        // No update in 5 s of audio: the session is behind, a new one starts, and the old one is
        // dropped without a final pass (finish would add work while Voz is behind).
        #expect(factory.calls == 2)
        #expect(!factory.sessions[0].finished)
        // Its listener is cancelled, so the dropped session's update stream ends (no leaked tasks).
        for _ in 0..<100 where !factory.sessions[0].terminated { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(factory.sessions[0].terminated)
    }

    @Test func appendsAtTheDrainedRate() async {
        let tap = LiveTap()
        let factory = Factory()
        let feed = Self.makeFeed(tap, factory)
        await feed.startNow()
        // 0.1 s at 48 kHz: appended as drained, at 48 000 Hz (LiveTranscriber resamples itself).
        let loud = Self.sine(seconds: 0.1, dbfs: -20, rate: 48_000)
        var stereo: [Float] = []
        for s in loud { stereo.append(s); stereo.append(s) }
        stereo.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: loud.count, rate: 48_000) }
        await feed.tick()
        let session = factory.sessions[0]
        #expect(session.appended.count == 4_800)
        #expect(session.rates == [48_000])
        // The device switches to 16 kHz: the next drain is passed through at its own rate.
        Self.push(tap, Self.sine(seconds: 0.1, dbfs: -20))
        await feed.tick()
        #expect(session.appended.count == 4_800 + 1_600)
        #expect(session.rates == [48_000, 16_000])
        #expect(abs(feed.secondsFed - 0.2) < 1e-9)
    }
}
