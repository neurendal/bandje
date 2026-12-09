import AppKit
import BandjeKit
import os
import UniformTypeIdentifiers

/// An os `Logger` that also writes each line to the diagnostics log (`Diagnostics`, BandjeKit), which
/// the user can export from Help › Export Diagnostics…. Only text that may go there: events, counts,
/// settings and error codes (`Diagnostics.code`). Never a recording's title, a file name or path,
/// dictated or transcribed text, or the name of another app.
struct DiagLog: Sendable {
    let category: String
    private let os: Logger

    init(_ category: String) {
        self.category = category
        os = Logger(subsystem: "com.neurendal.bandje", category: category)
    }

    func notice(_ message: String) {
        os.notice("\(message, privacy: .public)")
        Diagnostics.log("\(category): \(message)")
    }

    func error(_ message: String) {
        os.error("\(message, privacy: .public)")
        Diagnostics.log("\(category): error: \(message)")
    }
}

/// Events without an os log of their own (recording, transcription, iCloud, library).
let appLog = DiagLog("app")

/// The diagnostics log of the Mac app: where it is kept, the launch line, the exported report's header.
@MainActor
enum DiagnosticsReport {
    /// `<Application Support>/Bandje/diagnostics.log`: in the sandbox container, never in the
    /// recordings folder or iCloud.
    static var file: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Bandje/diagnostics.log")
    }

    static func start() {
        Diagnostics.configure(file: file)
        appLog.notice("launch: \(appLine), \(macOSLine)")
    }

    nonisolated static var buildKind: String {
        #if APPSTORE
        let kind = "App Store build"
        #else
        let kind = "build from source"
        #endif
        #if DEBUG
        return kind + " (debug)"
        #else
        return kind
        #endif
    }

    nonisolated static var appLine: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "Band·je \(version) (\(build)), \(buildKind)"
    }

    nonisolated static var macOSLine: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    static var privacyLine: String {
        tr("diagnostics.privacy", "Dit rapport bevat alleen wat er in Band·je is gebeurd. Er staan geen gegevens over jou of je opnames in: geen opnametitels, geen transcripten, geen audio.")
    }

    /// Counts only: how many recordings, transcribed, in iCloud (`documents`), and folders.
    nonisolated static func libraryLine(_ recordings: [Recording], folders: Int, documents: URL?) -> String {
        let transcribed = recordings.filter { $0.transcript != nil }.count
        let inCloud = documents.map { ICloudSync.cloudCount(recordings.map(\.folder), in: $0) } ?? 0
        return "library: \(recordings.count) recordings, \(transcribed) transcribed, \(inCloud) in iCloud, \(folders) folders"
    }

    /// The report's header: the privacy line first, then the app, macOS, settings and counts.
    nonisolated static func header(privacy: String, app: String, macOS: String,
                                   settings: KeyValuePairs<String, String>, library: String) -> [String] {
        [privacy, "", app, macOS] + settings.map { "\($0.key): \($0.value)" } + [library]
    }

    /// What was bought, as a word (or that this build has no store).
    static var purchaseWord: String {
        guard Store.isActive else { return "no store" }
        if Store.knowsUnlimited { return "unlimited" }
        if Store.knowsDictation { return "dictation" }
        return "free, \(Store.purchases.transcriptionsLeft) transcriptions left"
    }

    static var currentHeader: [String] {
        let availability: String = switch ICloudSync.availability {
        case .available: "available"
        case .noAccount: "no account"
        case .noContainer: "no container"
        }
        let onOff = { (on: Bool) in on ? "on" : "off" }
        let library = Library.shared
        return header(privacy: privacyLine, app: appLine, macOS: macOSLine, settings: [
            "iCloud sync": onOff(ICloudSync.isOn),
            "iCloud": availability + (ICloudStatus.shared.unreachable ? ", unreachable (confirmed)" : ""),
            "iCloudRecordingsSeen": "\(Prefs.store.integer(forKey: ICloudSync.seenKey))",
            "auto transcribe": onOff(BandjeApp.autoTranscribe),
            "purchase": purchaseWord,
            "language": Prefs.store.string(forKey: Prefs.languageKey).flatMap { $0.isEmpty ? nil : $0 } ?? "system",
            "interface language": Bundle.main.preferredLocalizations.first ?? "?",
        ], library: libraryLine(library.recordings, folders: library.folders.count, documents: ICloudSync.documents))
    }

    /// Help › Export Diagnostics…: a save panel that says what is in it, then Finder shows the file.
    static func export(failed: (String) -> Void) {
        appLog.notice("diagnostics: export")
        let temp: URL
        do {
            temp = try Diagnostics.exportFile(header: currentHeader)
        } catch {
            failed(error.localizedDescription)
            return
        }
        defer { try? FileManager.default.removeItem(at: temp) }
        NSApp.activate()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = temp.lastPathComponent
        panel.allowedContentTypes = [.plainText]
        panel.message = privacyLine
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try Data(contentsOf: temp).write(to: destination, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        } catch {
            failed(error.localizedDescription)
        }
    }
}
