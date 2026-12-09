// SPDX-License-Identifier: GPL-3.0-only
import BandjeKit
import Foundation
import PDFKit
import Testing
@testable import Bandje

/// Export a folder as one file (../specs/folders.md 7).
@Suite(.serialized)
struct FolderExportTests {
    /// "Hoofdstuk 3" with an older recording with a transcript and a summary, and a newer one without.
    private func fixture() throws -> (LibraryFolder, [Recording], URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "bandje-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let dir = try LibraryFolders.create(named: "Hoofdstuk 3", color: .none, in: root)
        func make(_ title: String, _ created: Date, transcript: Bool) throws -> URL {
            let folder = dir.appending(path: title, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try RecordingMeta(created: created).write(to: folder)
            FileManager.default.createFile(atPath: folder.appending(path: "\(title).m4a").path, contents: Data(repeating: 1, count: 100))
            if transcript {
                let words = [TimedWord(text: "hallo", start: 0, end: 1)]
                let t = Transcript(title: title, duration: 61, mode: TranscriptWriter.modeNoSpeakers, vozVersion: "v", whoVersion: nil,
                                   segments: TranscriptWriter.speakerSegments(words, turns: []), audioFile: "\(title).m4a")
                try TranscriptWriter.write(t, json: folder.appending(path: "\(title).json"))
            }
            return folder
        }
        let opa = try make("Opa", Date(timeIntervalSince1970: 1_700_000_000), transcript: true)
        try "# Opa\n\nx\n\n---\n\nOpa vertelt.".write(to: opa.appending(path: "Opa samenvatting.md"), atomically: true, encoding: .utf8)
        try make("Oma", Date(timeIntervalSince1970: 1_800_000_000), transcript: false)
        return (LibraryFolders.folders(in: [root])[0], Storage.scan(root), root)
    }

    private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    @Test func markdownOldestFirst() throws {
        let (folder, recordings, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let md = try text(FolderExport.document(folder: folder, recordings: recordings, options: FolderExportOptions(summaries: false)))
        #expect(md.hasPrefix("# Hoofdstuk 3\n"))
        let opa = try #require(md.range(of: "## Opa\n")), oma = try #require(md.range(of: "## Oma\n"))
        #expect(opa.lowerBound < oma.lowerBound)
        #expect(md.contains("hallo"))
        #expect(md.contains(String(localized: "(no transcript)")))
        #expect(!md.contains("Opa vertelt"))
    }

    @Test func newestFirstWithSummaries() throws {
        let (folder, recordings, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try FolderExport.document(folder: folder, recordings: recordings, options: FolderExportOptions(summaries: true, oldestFirst: false))
        #expect(url.lastPathComponent == "Hoofdstuk 3.md")
        let md = try text(url)
        let opa = try #require(md.range(of: "## Opa\n")), oma = try #require(md.range(of: "## Oma\n"))
        #expect(oma.lowerBound < opa.lowerBound)
        #expect(md.contains("Opa vertelt"))
    }

    @Test func plainTextAndPDF() throws {
        let (folder, recordings, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let txt = try FolderExport.document(folder: folder, recordings: recordings, options: FolderExportOptions(summaries: false, format: .text))
        #expect(txt.pathExtension == "txt")
        #expect(try text(txt).hasPrefix("Hoofdstuk 3\n"))
        let pdf = try FolderExport.document(folder: folder, recordings: recordings, options: FolderExportOptions(summaries: true, format: .pdf))
        #expect(pdf.lastPathComponent == "Hoofdstuk 3.pdf")
        let document = try #require(PDFDocument(url: pdf))
        #expect(document.pageCount >= 2)
        #expect(document.string?.contains(String(localized: "(no transcript)")) == true)
    }
}
