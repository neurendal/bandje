// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import Bandje

/// The live tap: a mono copy of the microphone for live text, filled from the tap block.
struct LiveTapTests {
    @Test func pushedSamplesComeOut() {
        let tap = LiveTap()
        tap.isEnabled = true
        tap.push([0.5, -0.5, 0.25], rate: 48_000)
        var out: [Float] = []
        let result = tap.drain(into: &out)
        #expect(result.count == 3)
        #expect(result.rate == 48_000)
        #expect(out == [0.5, -0.5, 0.25])
    }

    /// The recording always wins: a full ring drops live samples, it never waits.
    @Test func fullRingDropsLiveNotBlocks() {
        let tap = LiveTap(seconds: 0.01, maxRate: 1000) // 10 samples
        tap.isEnabled = true
        let started = Date()
        tap.push([Float](repeating: 0.25, count: 50), rate: 1000)
        #expect(Date().timeIntervalSince(started) < 0.1)
        #expect(tap.dropped == 40)
        var out: [Float] = []
        #expect(tap.drain(into: &out).count == 10)
        #expect(out == [Float](repeating: 0.25, count: 10))
    }

    @Test func disabledPushesNothing() {
        let tap = LiveTap()
        #expect(tap.isEnabled == false) // disabled by default
        tap.push([1, 1], rate: 48_000)
        var out: [Float] = []
        #expect(tap.drain(into: &out).count == 0)
        #expect(out.isEmpty)
    }

    /// AirPods switch the input rate: a drain never returns samples of two rates.
    @Test func liveTapUsesCurrentRate() {
        let tap = LiveTap()
        tap.isEnabled = true
        tap.push([1, 1, 1, 1], rate: 48_000)
        tap.push([0.5, 0.5, 0.5], rate: 24_000)
        #expect(tap.currentRate == 24_000)
        var out: [Float] = []
        let result = tap.drain(into: &out)
        #expect(result.rate == 24_000)
        #expect(result.count == 3)
        #expect(out == [0.5, 0.5, 0.5])
        tap.push([0.5, 0.5, 0.5], rate: 24_000)
        out.removeAll()
        #expect(tap.drain(into: &out) == (3, 24_000))
    }

    /// The recorder's tap is off until a live feed runs on it: a recording alone pays nothing.
    @MainActor @Test func recorderTapIsOffByDefault() {
        let recorder = Recorder()
        #expect(recorder.liveTap.isEnabled == false)
    }

    /// A recording with the live tap on: every sample still reaches the file, the tap gets its copy.
    @MainActor @Test func recordingWritesEverythingWithLiveTapOn() async throws {
        let source = FileManager.default.temporaryDirectory.appending(path: "livetap-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: source) }
        try Selftest.writeSpeechLike(to: source, seconds: 3)
        let recorder = Recorder()
        recorder.liveTap.isEnabled = true // a consumer that never drains
        try await recorder.start(source: FakeMicSource(url: source))
        let folder = try #require(recorder.folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await Task.sleep(for: .milliseconds(2_000))
        await recorder.stop()
        #expect(recorder.state == .idle)
        let m4a = folder.appending(path: "\(folder.lastPathComponent).m4a")
        // The fake plays in real time: about 2 s, all of it written although live never drained.
        #expect(Storage.duration(of: m4a) > 1.8)
        var out: [Float] = []
        #expect(recorder.liveTap.drain(into: &out).count > 0)
    }
}
