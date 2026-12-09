import Foundation
import Testing
@testable import Bandje

/// The exported diagnostics report's header: counts only, never a recording's title or path.
struct DiagnosticsReportTests {
    private let documents = URL(fileURLWithPath: "/tmp/iCloud/Documents")
    private let local = URL(fileURLWithPath: "/Users/someone/Music/Bandje")

    private func recordings() -> [Recording] {
        [
            Recording(folder: documents.appendingPathComponent("Gesprek met Anna"), audio: nil, date: Date(), duration: 60,
                      transcript: documents.appendingPathComponent("Gesprek met Anna/Gesprek met Anna.json")),
            Recording(folder: documents.appendingPathComponent("Klant/Offerte Jansen"), audio: nil, date: Date(), duration: 30,
                      folderName: "Klant"),
            Recording(folder: local.appendingPathComponent("Sollicitatie"), audio: nil, date: Date(), duration: 10,
                      transcript: local.appendingPathComponent("Sollicitatie/Sollicitatie.json")),
        ]
    }

    @Test func libraryLineCountsRecordingsTranscriptsAndICloud() {
        let line = DiagnosticsReport.libraryLine(recordings(), folders: 1, documents: documents)
        #expect(line == "library: 3 recordings, 2 transcribed, 2 in iCloud, 1 folders")
        #expect(DiagnosticsReport.libraryLine(recordings(), folders: 0, documents: nil).contains("0 in iCloud"))
    }

    @Test func headerStartsWithThePrivacyLineAndHoldsNoTitleOrPath() {
        let header = DiagnosticsReport.header(
            privacy: "PRIVACY", app: "Band·je 1.2.0 (1), build from source", macOS: "macOS 26.2.0",
            settings: ["iCloud sync": "on", "purchase": "unlimited"],
            library: DiagnosticsReport.libraryLine(recordings(), folders: 1, documents: documents))
        #expect(header.first == "PRIVACY")
        #expect(header.contains("iCloud sync: on"))
        let text = header.joined(separator: "\n")
        for secret in ["Anna", "Jansen", "Sollicitatie", "Klant", "someone", "/"] {
            #expect(!text.contains(secret), "header holds \(secret)")
        }
    }
}
