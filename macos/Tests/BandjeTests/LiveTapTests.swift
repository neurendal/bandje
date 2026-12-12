import Foundation
import Testing
@testable import Bandje

/// The live tap: a mono copy of the capture for live text, filled on the IO thread.
struct LiveTapTests {
    @Test func monoMixIsAverage() {
        let tap = LiveTap()
        tap.isEnabled = true
        let stereo: [Float] = [1, 0, 0.5, 0.5]
        stereo.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: 2, rate: 48_000) }
        var out: [Float] = []
        let result = tap.drain(into: &out)
        #expect(result.count == 2)
        #expect(result.rate == 48_000)
        #expect(out == [0.5, 0.5])
    }

    @Test func fullRingDropsLiveNotBlocks() {
        let tap = LiveTap(seconds: 0.01, maxRate: 1000) // 10 samples
        tap.isEnabled = true
        let stereo = [Float](repeating: 0.25, count: 100) // 50 frames
        let started = Date()
        stereo.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: 50, rate: 1000) }
        #expect(Date().timeIntervalSince(started) < 0.1)
        #expect(tap.dropped == 40)
        var out: [Float] = []
        #expect(tap.drain(into: &out).count == 10)
        #expect(out == [Float](repeating: 0.25, count: 10))
    }

    @Test func disabledPushesNothing() {
        let tap = LiveTap()
        #expect(tap.isEnabled == false) // disabled by default
        let stereo: [Float] = [1, 1, 1, 1]
        stereo.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: 2, rate: 48_000) }
        var out: [Float] = []
        #expect(tap.drain(into: &out).count == 0)
        #expect(out.isEmpty)
    }

    @Test func liveTapUsesCurrentRate() {
        let tap = LiveTap()
        tap.isEnabled = true
        let old = [Float](repeating: 1, count: 8)   // 4 frames at 48 kHz
        let new = [Float](repeating: 0.5, count: 6) // 3 frames at 24 kHz
        old.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: 4, rate: 48_000) }
        new.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: 3, rate: 24_000) }
        #expect(tap.currentRate == 24_000)
        var out: [Float] = []
        let result = tap.drain(into: &out)
        // Only the newest rate's samples: never two rates mixed.
        #expect(result.rate == 24_000)
        #expect(result.count == 3)
        #expect(out == [0.5, 0.5, 0.5])
        // Later pushes at the same rate keep coming through.
        new.withUnsafeBufferPointer { tap.push(stereo: $0.baseAddress!, frames: 3, rate: 24_000) }
        out.removeAll()
        #expect(tap.drain(into: &out) == (3, 24_000))
    }

    /// Recorder without a file (live only): constructing it needs no folder and no disk check.
    @Test func recorderWithoutURLHasDisabledTap() {
        let recorder = Recorder(url: nil)
        #expect(recorder.url == nil)
        #expect(recorder.liveTap.isEnabled == false)
        #expect(recorder.framesWritten == 0)
    }
}
