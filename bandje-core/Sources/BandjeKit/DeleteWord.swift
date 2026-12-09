// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The word a person types to confirm deleting a folder with its recordings (specs/folders.md 6):
/// in the app's language, in plain letters every keyboard of that language has. The English
/// DELETE always works too; case and surrounding spaces don't matter.
public enum DeleteWord {
    static let words = ["en": "DELETE", "nl": "VERWIJDER", "de": "LOESCHEN", "fr": "SUPPRIMER", "es": "ELIMINAR",
                        "it": "ELIMINA", "pt": "APAGAR", "pl": "USUN", "ru": "УДАЛИТЬ", "uk": "ВИДАЛИТИ"]

    /// For a language code such as `nl`, `pt-BR` or `nl_NL`; English for any other language.
    public static func word(for languageCode: String) -> String {
        let base = languageCode.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { String($0).lowercased() } ?? ""
        return words[base] ?? "DELETE"
    }

    public static func matches(_ typed: String, languageCode: String) -> Bool {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return !t.isEmpty && (t == "DELETE" || t == word(for: languageCode).uppercased())
    }
}
