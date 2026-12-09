// SPDX-License-Identifier: GPL-3.0-only
import BandjeKit
import PDFKit
import SwiftUI

/// Export a folder as one file (../specs/folders.md 7): per recording what one recording's Share
/// gives (title block, summaries, transcript with markers), one after another.
enum FolderExportFormat: String, CaseIterable, Sendable {
    case markdown, pdf, text

    var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .pdf: "pdf"
        case .text: "txt"
        }
    }
}

struct FolderExportOptions: Sendable {
    var summaries: Bool
    var transcripts = true
    var oldestFirst = true
    var format: FolderExportFormat = .markdown
}

enum FolderExport {
    static var noTranscript: String { String(localized: "(no transcript)") }

    /// Writes the folder's document to a new temporary file `<folder>.<ext>` and returns it.
    nonisolated static func document(folder: LibraryFolder, recordings: [Recording], options: FolderExportOptions,
                                     wordmark: UIImage? = nil, cassette: UIImage? = nil) throws -> URL {
        let sorted = recordings.sorted { options.oldestFirst ? $0.date < $1.date : $0.date > $1.date }
        let parts = sorted.map { part(for: $0, options: options) }
        let dir = FileManager.default.temporaryDirectory.appending(path: "folder-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: "\(Storage.safeName(folder.name)).\(options.format.fileExtension)")
        switch options.format {
        case .markdown:
            // The folder's name on top; each recording's headings one level down.
            let body = parts.map { part -> String in
                var md = TranscriptWriter.markdown(part.transcript, summaries: part.summaries, turns: part.turns)
                if part.missing { md += "\n_\(noTranscript)_\n" }
                return md.components(separatedBy: "\n")
                    .map { $0.hasPrefix("#") && !$0.hasPrefix("######") ? "#" + $0 : $0 }
                    .joined(separator: "\n")
            }
            try ("# \(folder.name)\n\n" + body.joined(separator: "\n")).write(to: url, atomically: true, encoding: .utf8)
        case .text:
            let rule = String(repeating: "—", count: 24)
            let body = parts.map { part in
                TranscriptWriter.plainText(part.transcript, summaries: part.summaries, turns: part.turns)
                    + (part.missing ? "\n" + noTranscript + "\n" : "")
            }
            try (folder.name + "\n\n" + body.joined(separator: "\n" + rule + "\n\n")).write(to: url, atomically: true, encoding: .utf8)
        case .pdf:
            // Each recording from a new page, as its own Share › PDF.
            let document = PDFDocument()
            for part in parts {
                let data = SharedPDF.pdf(part.transcript, summaries: part.summaries, turns: part.turns,
                                         wordmark: wordmark, cassette: cassette, note: part.missing ? noTranscript : nil)
                guard let one = PDFDocument(data: data) else { continue }
                for i in 0..<one.pageCount {
                    if let page = one.page(at: i) { document.insert(page, at: document.pageCount) }
                }
            }
            document.documentAttributes = [PDFDocumentAttribute.titleAttribute: folder.name,
                                           PDFDocumentAttribute.creatorAttribute: "Band·je"]
            guard document.write(to: url) else { throw CocoaError(.fileWriteUnknown) }
        }
        return url
    }

    private struct Part {
        var transcript: Transcript
        var summaries: [Summaries.Part]
        var turns: Bool
        var missing: Bool
    }

    /// One recording: its transcript (title, date, place and markers as they are now) and
    /// summaries, or only its title block with "(no transcript)".
    private static func part(for recording: Recording, options: FolderExportOptions) -> Part {
        let summaries = options.summaries ? Summaries.parts(in: recording.folder) : []
        // Fetched from iCloud after the library's last scan: found in the folder now.
        if let json = recording.transcript ?? Storage.transcriptFile(in: recording.folder), var t = try? TranscriptWriter.read(json: json) {
            t.title = recording.title
            t.recorded = t.recorded ?? recording.date
            t.location = t.location ?? recording.location
            t.markerSet = Markers.read(from: recording.folder)
            return Part(transcript: t, summaries: summaries, turns: options.transcripts, missing: false)
        }
        var t = Transcript(title: recording.title, duration: recording.duration, mode: TranscriptWriter.modeNoSpeakers,
                           vozVersion: "", whoVersion: nil, segments: [])
        t.recorded = recording.date
        t.location = recording.location
        return Part(transcript: t, summaries: summaries, turns: false, missing: true)
    }
}

/// The system share sheet for a file made beforehand (the folder's document).
private struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Folder › Export…: what, order and format, then the share sheet.
struct FolderExportSheet: View {
    let folder: LibraryFolder
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var transcripts = true
    @State private var summaries = true
    @State private var oldestFirst = true
    @State private var format = FolderExportFormat.markdown
    @State private var file: URL?
    @State private var error: String?
    @State private var working = false

    private var recordings: [Recording] { library.recordings(inFolder: folder.name) }
    private var hasSummaries: Bool { recordings.contains { $0.summary != nil } }
    private var options: FolderExportOptions {
        FolderExportOptions(summaries: summaries && hasSummaries, transcripts: transcripts, oldestFirst: oldestFirst, format: format)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Transcripts", isOn: $transcripts)
                    if hasSummaries { Toggle("Summaries", isOn: $summaries) }
                }
                Section {
                    Picker("Order", selection: $oldestFirst) {
                        Text("Oldest First").tag(true)
                        Text("Newest First").tag(false)
                    }
                    Picker("Format", selection: $format) {
                        Text(verbatim: "Markdown").tag(FolderExportFormat.markdown)
                        Text(verbatim: "PDF").tag(FolderExportFormat.pdf)
                        Text("Text").tag(FolderExportFormat.text)
                    }
                }
                Section {
                    Button {
                        export()
                    } label: {
                        HStack {
                            Label("Export…", systemImage: "square.and.arrow.up")
                            if working { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(working || (!transcripts && !(summaries && hasSummaries)))
                    .accessibilityIdentifier("exportFolderShare")
                }
            }
            .navigationTitle(Text("Export “\(folder.name)”"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .sheet(item: Binding(get: { file.map(IdentifiedURL.init) }, set: { file = $0?.url })) { ActivitySheet(url: $0.url) }
        .alert("Something went wrong", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: {
            Text(error ?? "")
        }
    }

    private func export() {
        let brand = format == .pdf ? SharedPDF.brandImages() : (nil, nil)
        let folder = folder, recordings = recordings, options = options
        working = true
        Task {
            defer { working = false }
            // Transcripts and summaries still only in iCloud come first (`CloudTexts`).
            await CloudTexts.fetch(in: recordings.map(\.folder))
            do {
                file = try await Task.detached {
                    try FolderExport.document(folder: folder, recordings: recordings, options: options,
                                              wordmark: brand.0, cassette: brand.1)
                }.value
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct IdentifiedURL: Identifiable {
    let url: URL
    var id: URL { url }
}
