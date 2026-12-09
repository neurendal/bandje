// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import BandjeKit

@Suite("Marked passages: specs/markers.md 10")
struct MarkedPassagesTests {
    /// Sentences of 10 s each, alternating speakers A and B: 0–10 A, 10–20 B, ...
    private func parts(_ count: Int) -> [TranscriptPart] {
        (0..<count).map { i in
            TranscriptPart(start: Double(i * 10), end: Double(i * 10 + 9), speaker: i % 2 == 0 ? "A" : "B", text: "s\(i).")
        }
    }

    private func clock(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }

    @Test("A passage reaches 30 s back and 10 s ahead")
    func window() {
        let p = Markers(times: [100]).passages(in: parts(30))
        #expect(p.count == 1)
        #expect(p[0].parts.map(\.text) == ["s7.", "s8.", "s9.", "s10."])
    }

    @Test("Close markers share one passage; far ones get their own")
    func merging() {
        let p = Markers(times: [100, 120, 250]).passages(in: parts(30))
        #expect(p.map(\.markers) == [[100, 120], [250]])
        #expect(p[0].parts.first?.text == "s7.")
        #expect(p[0].parts.last?.text == "s12.")
    }

    @Test("A marker in a long silence still gets the sentence it falls in")
    func silence() {
        let parts = [TranscriptPart(start: 0, end: 5, speaker: "", text: "Hallo."),
                     TranscriptPart(start: 300, end: 305, speaker: "", text: "Daar."),]
        let p = Markers(times: [200]).passages(in: parts)
        #expect(p.map { $0.parts.map(\.text) } == [["Hallo."]])
    }

    @Test("No markers or no transcript: nothing")
    func empty() {
        #expect(Markers().passages(in: parts(3)).isEmpty)
        #expect(Markers(times: [5]).passages(in: []).isEmpty)
    }

    @Test("Text: heading, marker lines, a paragraph per turn")
    func text() {
        let m = Markers(times: [25], notes: ["25.0": "Mooi citaat"])
        let parts = [TranscriptPart(start: 0, end: 9, speaker: "Anna", text: "Een."),
                     TranscriptPart(start: 10, end: 19, speaker: "Anna", text: "Twee."),
                     TranscriptPart(start: 20, end: 29, speaker: "Ildar", text: "Drie."),]
        let text = m.passagesText(m.passages(in: parts), heading: "Interview", clock: clock)
        #expect(text == "Interview\n\n🚩 0:25 Mooi citaat\n0:00 · Anna\nEen. Twee.\n0:20 · Ildar\nDrie.\n")
    }

    @Test("Without speakers a paragraph is headed by its time only")
    func noSpeakers() {
        let m = Markers(times: [5])
        let parts = [TranscriptPart(start: 0, end: 9, speaker: "", text: "Hallo.")]
        #expect(m.passagesText(m.passages(in: parts), heading: "T", clock: clock) == "T\n\n🚩 0:05\n0:00\nHallo.\n")
    }
}
