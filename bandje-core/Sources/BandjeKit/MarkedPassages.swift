// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A piece of a transcript for marked passages: a sentence, with the name to show for its speaker
/// ("" without speakers).
public struct TranscriptPart: Equatable, Sendable {
    public var start: Double
    public var end: Double
    public var speaker: String
    public var text: String

    public init(start: Double, end: Double, speaker: String, text: String) {
        self.start = start
        self.end = end
        self.speaker = speaker
        self.text = text
    }
}

/// The sentences around one or more markers (specs/markers.md 10).
public struct MarkedPassage: Equatable, Sendable {
    public var markers: [Double]
    public var parts: [TranscriptPart]
}

extension Markers {
    /// How far a passage reaches before and after its marker. Mostly before: a marker is usually
    /// set just after something worth keeping was said.
    public static let passageLead: Double = 30
    public static let passageTrail: Double = 10

    /// Per marker, the sentences that overlap from `passageLead` before to `passageTrail` after it
    /// (at least the sentence it falls in). Passages that touch or overlap become one. `parts` are
    /// in time order.
    public func passages(in parts: [TranscriptPart]) -> [MarkedPassage] {
        guard !parts.isEmpty else { return [] }
        let placed = placed(in: parts.map(\.start))
        var ranges: [(markers: [Double], range: ClosedRange<Int>)] = []
        for time in times {
            let low = time - Self.passageLead, high = time + Self.passageTrail
            let hits = parts.indices.filter { parts[$0].end > low && parts[$0].start < high }
            let own = placed.first { $0.value.contains(time) }?.key ?? 0
            let range = min(hits.first ?? own, own)...max(hits.last ?? own, own)
            if let last = ranges.last, range.lowerBound <= last.range.upperBound + 1 {
                ranges[ranges.count - 1] = (last.markers + [time],
                                            last.range.lowerBound...max(last.range.upperBound, range.upperBound))
            } else {
                ranges.append(([time], range))
            }
        }
        return ranges.map { MarkedPassage(markers: $0.markers, parts: Array(parts[$0.range])) }
    }

    /// The passages as plain text: the heading, then per passage its marker lines ("🚩 12:34 note")
    /// and the sentences, a paragraph per speaker turn headed "12:05 · Name" (as the shared text).
    public func passagesText(_ passages: [MarkedPassage], heading: String, clock: (Double) -> String) -> String {
        var blocks = [heading]
        for passage in passages {
            var lines = passage.markers.map { line(at: $0, clock: clock) }
            var turn: (speaker: String, start: Double, text: [String])?
            func flush() {
                guard let t = turn else { return }
                let time = clock(t.start)
                lines.append((t.speaker.isEmpty ? time : "\(time) · \(t.speaker)") + "\n" + t.text.joined(separator: " "))
            }
            for part in passage.parts {
                if let t = turn, t.speaker == part.speaker {
                    turn?.text.append(part.text)
                } else {
                    flush()
                    turn = (part.speaker, part.start, [part.text])
                }
            }
            flush()
            blocks.append(lines.joined(separator: "\n"))
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }
}
