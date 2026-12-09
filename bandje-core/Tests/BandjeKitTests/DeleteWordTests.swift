// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import BandjeKit

@Suite("Delete word: specs/folders.md 6")
struct DeleteWordTests {
    @Test("The word per language, plain letters only")
    func words() {
        let expected = ["en": "DELETE", "nl": "VERWIJDER", "de": "LOESCHEN", "fr": "SUPPRIMER", "es": "ELIMINAR",
                        "it": "ELIMINA", "pt": "APAGAR", "pl": "USUN", "ru": "УДАЛИТЬ", "uk": "ВИДАЛИТИ"]
        for (code, word) in expected { #expect(DeleteWord.word(for: code) == word, "\(code)") }
        #expect(DeleteWord.word(for: "ja") == "DELETE")
        #expect(DeleteWord.word(for: "pt-BR") == "APAGAR")
        #expect(DeleteWord.word(for: "nl_NL") == "VERWIJDER")
    }

    @Test("Matching: case and spaces don't matter, DELETE always works, nothing else does")
    func matching() {
        #expect(DeleteWord.matches("verwijder", languageCode: "nl"))
        #expect(DeleteWord.matches("  Verwijder ", languageCode: "nl"))
        #expect(DeleteWord.matches("DELETE", languageCode: "ru"))
        #expect(DeleteWord.matches("delete", languageCode: "nl"))
        #expect(DeleteWord.matches("удалить", languageCode: "ru"))
        #expect(!DeleteWord.matches("VERWIJDEREN", languageCode: "nl"))
        #expect(!DeleteWord.matches("", languageCode: "en"))
        #expect(!DeleteWord.matches("LOESCHEN", languageCode: "nl"))
    }
}
