import Foundation
import Synchronization

/// A mono copy of the capture for live text, filled from the recorder's IO callback.
///
/// The recording always wins (spec live-transcription 8.1): `push` runs on the Core Audio
/// realtime thread after the recording's own ring write, never allocates, locks or blocks, and
/// when its ring is full it drops live samples only (`dropped`). Disabled by default; the IO
/// callback calls `push` only while `isEnabled`.
///
/// Rate changes (AirPods switch the capture to 16 or 24 kHz on a rebuild): the ring is
/// single-producer / single-consumer, so the producer cannot clear it. Instead the producer
/// publishes, in one atomic word pair, the ring position where the new rate starts and the new
/// rate (`segment`), before writing the first sample at that rate. `drain` first loads the ring's
/// write position, then the segment: every sample below that write position was written after
/// its segment was published, so the segment it sees is the newest one covering those samples
/// (or a newer one starting past them). It discards everything before the segment's start and
/// reads only from there up to the loaded write position, so one drain never returns samples of
/// two rates, and older-rate samples are never returned after a newer rate was seen.
final class LiveTap: @unchecked Sendable {
    private let ring: RingBuffer
    /// Mono scratch for one push chunk, allocated once.
    private let mono: UnsafeMutablePointer<Float>
    private static let chunkFrames = 4_096
    private let enabled = Atomic<Bool>(false)
    /// first: ring position (samples) where the current rate starts; second: rate bits (Double).
    private let segment = Atomic<WordPair>(WordPair(first: 0, second: 0))

    init(seconds: Double = 10, maxRate: Double = 48_000) {
        ring = RingBuffer(capacity: max(1, Int((seconds * maxRate).rounded())))
        mono = .allocate(capacity: Self.chunkFrames)
        mono.initialize(repeating: 0, count: Self.chunkFrames)
    }

    deinit { mono.deallocate() }

    /// Read on the IO thread; set from anywhere.
    var isEnabled: Bool {
        get { enabled.load(ordering: .relaxed) }
        set { enabled.store(newValue, ordering: .relaxed) }
    }

    /// Live samples dropped because the consumer fell behind (or the rate changed before a drain).
    var dropped: Int { ring.dropped.load(ordering: .relaxed) }

    /// The rate of the newest pushed samples (0 before the first push).
    var currentRate: Double { Double(bitPattern: UInt64(segment.load(ordering: .acquiring).second)) }

    /// IO thread: mixes interleaved stereo `(L+R)/2` into mono and writes it to the ring.
    /// Realtime-safe: no allocation, locks or blocking; what does not fit is dropped.
    func push(stereo: UnsafePointer<Float>, frames: Int, rate: Double) {
        guard enabled.load(ordering: .relaxed), frames > 0 else { return }
        let current = segment.load(ordering: .relaxed)
        if Double(bitPattern: UInt64(current.second)) != rate {
            // New rate: it starts at the current write position. Published before the samples.
            segment.store(WordPair(first: UInt(ring.written), second: UInt(rate.bitPattern)), ordering: .releasing)
        }
        var done = 0
        while done < frames {
            let n = min(frames - done, Self.chunkFrames)
            let src = stereo + 2 * done
            var f = 0
            while f < n {
                mono[f] = (src[2 * f] + src[2 * f + 1]) * 0.5
                f += 1
            }
            ring.writeAvailable(mono, count: n)
            done += n
        }
    }

    /// Consumer side: appends the available samples (all at one rate) to `out`.
    /// Returns how many were appended and their rate.
    func drain(into out: inout [Float]) -> (count: Int, rate: Double) {
        let end = ring.written // load the write position first, then the segment (see above)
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
