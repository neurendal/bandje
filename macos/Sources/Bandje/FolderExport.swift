import AppKit
import BandjeKit
import Foundation
import PDFKit
import SwiftUI

/// Export a folder as one file (../specs/folders.md 7): per recording what one recording's Share
/// gives (`ShareDocument`: title block, summaries, transcript with markers), one after another.
enum FolderExportFormat: String, CaseIterable {
    case markdown, pdf, text

    var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .pdf: "pdf"
        case .text: "txt"
        }
    }
}

struct FolderExportOptions {
    var summaries: Bool
    var transcripts = true
    var oldestFirst = true
    var format: FolderExportFormat = .markdown
}

enum FolderExport {
    /// Writes the folder's document to a new temporary file `<folder>.<ext>` and returns it.
    static func document(folder: LibraryFolder, recordings: [Recording], options: FolderExportOptions,
                         locale: Locale = TranscriptWriter.appLocale, cassette: NSImage? = nil) throws -> URL {
        let sorted = recordings.sorted { options.oldestFirst ? $0.date < $1.date : $0.date > $1.date }
        let parts = sorted.map { part(for: $0, options: options) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("folder-export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(OutputLocation.safeName(folder.name)).\(options.format.fileExtension)")
        switch options.format {
        case .markdown:
            // The folder's name on top; each recording's headings one level down.
            let body = parts.map { part -> String in
                part.markdown(locale: locale).components(separatedBy: "\n")
                    .map { $0.hasPrefix("#") && !$0.hasPrefix("######") ? "#" + $0 : $0 }
                    .joined(separator: "\n")
            }
            try ("# \(folder.name)\n\n" + body.joined(separator: "\n")).write(to: url, atomically: true, encoding: .utf8)
        case .text:
            let rule = String(repeating: "—", count: 24)
            let body = parts.map { $0.plainText(locale: locale) }.joined(separator: "\n" + rule + "\n\n")
            try (folder.name + "\n\n" + body).write(to: url, atomically: true, encoding: .utf8)
        case .pdf:
            // Each recording from a new page, as its own Share › PDF.
            let document = PDFDocument()
            for part in parts {
                guard let one = PDFDocument(data: part.pdf(locale: locale, cassette: cassette)) else { continue }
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

    /// One recording: its transcript (markers included) and summaries as Share makes them, or only
    /// its title block with "(geen transcript)".
    private static func part(for recording: Recording, options: FolderExportOptions) -> Part {
        if let json = recording.transcript, let t = try? TranscriptWriter.read(json: json) {
            return Part(document: ShareDocument(transcript: TranscriptWriter.withFolderMarkers(t, json: json),
                                                summaries: options.summaries ? WebExport.summaries(for: json) : [],
                                                includesTranscript: options.transcripts),
                        missing: false)
        }
        var t = Transcript(title: recording.title, duration: recording.duration, mode: "", vozVersion: "", whoVersion: nil, segments: [])
        t.recorded = recording.date
        return Part(document: ShareDocument(transcript: t, includesTranscript: false), missing: true)
    }

    private struct Part {
        var document: ShareDocument
        var missing: Bool

        static var noTranscript: String { tr("folder.export.noTranscript", "(geen transcript)") }

        func markdown(locale: Locale) -> String {
            document.markdown(locale: locale) + (missing ? "_\(Self.noTranscript)_\n\n" : "")
        }

        func plainText(locale: Locale) -> String {
            missing ? document.plainText(locale: locale) + "\n" + Self.noTranscript + "\n" : document.plainText(locale: locale)
        }

        func pdf(locale: Locale, cassette: NSImage?) -> Data {
            WebExport.pdf(document.transcript, locale: locale, cassette: cassette, summaries: document.summaries,
                          turns: document.includesTranscript, note: missing ? Self.noTranscript : nil)
        }
    }
}

/// Folder › Export…: what, order and format, then a save panel.
struct FolderExportSheet: View {
    let folder: LibraryFolder
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var transcripts = true
    @State private var summaries = true
    @State private var oldestFirst = true
    @State private var format = FolderExportFormat.markdown
    @State private var error: String?

    /// Read once, when the sheet opens (after fetching from iCloud), not on every redraw.
    @State private var hasSummaries = false
    @State private var working = false

    private var recordings: [Recording] { library.recordings(inFolder: folder.name) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(tr("folder.export.title", "Exporteer “%@”", folder.name)).font(.headline)
            Form {
                Section {
                    Toggle(tr("folder.export.transcripts", "Transcripten"), isOn: $transcripts)
                    if hasSummaries {
                        Toggle(tr("folder.export.summaries", "Samenvattingen"), isOn: $summaries)
                    }
                }
                Picker(tr("folder.export.order", "Volgorde"), selection: $oldestFirst) {
                    Text(tr("folder.export.oldest", "Oudste eerst")).tag(true)
                    Text(tr("folder.export.newest", "Nieuwste eerst")).tag(false)
                }
                Picker(tr("folder.export.format", "Formaat"), selection: $format) {
                    Text("Markdown").tag(FolderExportFormat.markdown)
                    Text("PDF").tag(FolderExportFormat.pdf)
                    Text(tr("folder.export.text", "Tekst")).tag(FolderExportFormat.text)
                }
            }
            .formStyle(.grouped)
            .frame(width: 360)
            HStack {
                Spacer()
                Button(tr("button.cancel", "Annuleer"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if working { ProgressView().controlSize(.small) }
                Button(tr("folder.export", "Exporteer…")) { Task { await export() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || (!transcripts && !(summaries && hasSummaries)))
            }
        }
        .padding(20)
        .task {
            // Transcripts and summaries still only in iCloud come first (`CloudTexts`).
            working = true
            let recordings = recordings
            await CloudTexts.fetch(in: recordings.map(\.folder))
            hasSummaries = recordings.contains { $0.transcript.map { !WebExport.summaries(for: $0).isEmpty } ?? false }
            working = false
        }
        .alert(tr("window.error", "Er ging iets mis"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: {
            Text(error ?? "")
        }
    }

    private func export() async {
        working = true
        defer { working = false }
        await CloudTexts.fetch(in: recordings.map(\.folder))
        let options = FolderExportOptions(summaries: summaries && hasSummaries, transcripts: transcripts,
                                          oldestFirst: oldestFirst, format: format)
        let cassette = format == .pdf ? WebExport.pdfCassette() : nil
        let file: URL
        do {
            file = try FolderExport.document(folder: folder, recordings: recordings, options: options, cassette: cassette)
        } catch {
            self.error = error.localizedDescription
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.lastPathComponent
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let target = panel.url else { return }
        do {
            if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
            try FileManager.default.copyItem(at: file, to: target)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
