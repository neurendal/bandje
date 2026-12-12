// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import Bandje

@MainActor
struct LiveTextTests {
    @Test func committedAccumulates() {
        let m = LiveText()
        m.apply(committed: "a b", tentative: "c")
        m.apply(committed: "a b c d", tentative: "e")
        #expect(m.committed == "a b c d")
        #expect(m.tentative == "e")
    }

    @Test func keepsOnlyTailAtWordBoundary() {
        let m = LiveText()
        let words = (0..<1000).map { "word\($0)" }
        m.apply(committed: words.joined(separator: " "), tentative: "")
        #expect(m.committed.count <= LiveText.keepCharacters)
        #expect(m.committed.count > LiveText.keepCharacters - LiveText.paragraphLimit - 1)
        #expect(m.committed.hasSuffix("word999"))
        #expect(words.contains(String(m.committed.split(separator: " ").first!)))
    }

    /// Paragraphs close at a sentence end after `paragraphCharacters`, and dropping the oldest never
    /// changes the ones that stay (no re-wrap, so the text on screen does not jump).
    @Test func dropsWholeParagraphsOnly() {
        let m = LiveText()
        var said = ""
        var seen: [Int: String] = [:]
        for i in 0..<400 {
            said += (said.isEmpty ? "" : " ") + "Dit is zin nummer \(i)."
            m.apply(committed: said, tentative: "")
            for p in m.paragraphs {
                if let before = seen[p.id] { #expect(before == p.text) }
                seen[p.id] = p.text
                #expect(p.text.hasSuffix("."))
                #expect(p.text.count >= LiveText.paragraphCharacters)
                #expect(p.text.count < LiveText.paragraphCharacters + 30)
            }
            #expect(m.committed.count <= LiveText.keepCharacters)
        }
        #expect(m.committed.hasSuffix("Dit is zin nummer 399."))
        #expect(m.paragraphs.first!.id > 0) // old paragraphs were dropped
    }

    @Test func longParagraphWithoutSentenceEndCloses() {
        let m = LiveText()
        m.apply(committed: Array(repeating: "woord", count: 300).joined(separator: " "), tentative: "")
        #expect(m.paragraphs.allSatisfy { $0.text.count <= LiveText.paragraphLimit })
        #expect(!m.paragraphs.isEmpty)
    }

    @Test func resetClears() {
        let m = LiveText()
        m.apply(committed: "a b", tentative: "c")
        m.notice = "x"
        m.reset()
        #expect(m.committed.isEmpty)
        #expect(m.tentative.isEmpty)
        m.apply(committed: "q", tentative: "")
        #expect(m.committed == "q")
    }

    /// The feed reports the committed text of all sessions joined: after a restart it is the old
    /// text plus the new session's text.
    @Test func joinDropsDoubledWord() {
        let m = LiveText()
        m.apply(committed: "we gaan naar", tentative: "")
        m.apply(committed: "we gaan naar naar Utrecht", tentative: "") // restart: new session says "naar Utrecht"
        #expect(m.committed == "we gaan naar Utrecht")
        m.apply(committed: "we gaan naar naar Utrecht toe", tentative: "")
        #expect(m.committed == "we gaan naar Utrecht toe")

        let n = LiveText()
        n.apply(committed: "a b naar", tentative: "")
        n.apply(committed: "a b naar naar c", tentative: "")
        #expect(n.committed == "a b naar c")
    }

    @Test func joinIgnoresCaseAndPunctuation() {
        let m = LiveText()
        m.apply(committed: "Ga naar,", tentative: "")
        m.apply(committed: "Ga naar, Naar huis", tentative: "")
        #expect(m.committed == "Ga naar, huis")
    }

    /// The grey text never repeats the word the settled text ends with (Duo review, 2026-12-11).
    @Test func tentativeDropsRepeatedWord() {
        let m = LiveText()
        m.apply(committed: "dit jaar", tentative: "jaar is goed")
        #expect(m.tentative == "is goed")
        m.apply(committed: "dit jaar is", tentative: "goed")
        #expect(m.tentative == "goed")
    }

    /// No size makes a long word break mid-word on a phone: about 15 characters per line at least.
    @Test func sizeKeepsLongWordsWhole() {
        for factor in LiveTextSize.factors {
            for dt in [28.0, 53.0] {
                let size = LiveTextSize.size(height: 700, width: 390, dynamicType: dt, factor: factor)
                // 15 characters of about 0.55 em fit between the paddings.
                #expect(size * 0.55 * 15 <= 390 - 2 * LiveTextSize.padding(size) + 1)
            }
        }
        // A wide iPad keeps growing with the height.
        #expect(LiveTextSize.size(height: 1200, width: 1000, dynamicType: 28, factor: 1) == 75)
    }
}
