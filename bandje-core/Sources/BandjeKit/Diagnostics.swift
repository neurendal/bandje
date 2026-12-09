// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Synchronization

/// A small diagnostics log that the user can export and send to support (Help › Export Diagnostics…
/// on the Mac, Settings › Share Diagnostics… on iPhone). It stays on the device; nothing is sent.
///
/// Only what happened in the app goes in: events, counts, settings, error domains and codes.
/// Never a recording's title, a file or folder name, transcribed or dictated text, or anything
/// about the user. An error's `localizedDescription` can hold a file name: log `Diagnostics.code(error)`.
public enum Diagnostics {
    /// The log rolls over to `<file>.1` past this size, so at most twice this is kept.
    public static let maxBytes = 256 * 1024

    private struct State: ~Copyable {
        var file: URL?
    }
    private static let state = Mutex(State())

    /// Where the log is kept. Call once at launch, before the first `log`.
    public static func configure(file: URL) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        state.withLock { $0.file = file }
    }

    /// Appends one line: an ISO 8601 time (UTC) and the event.
    public static func log(_ event: String, now: Date = Date()) {
        let line = now.formatted(.iso8601) + " " + event.replacingOccurrences(of: "\n", with: " ") + "\n"
        state.withLock { state in
            guard let file = state.file else { return }
            let fm = FileManager.default
            if let size = (try? fm.attributesOfItem(atPath: file.path))?[.size] as? Int, size > maxBytes {
                let old = older(file)
                try? fm.removeItem(at: old)
                try? fm.moveItem(at: file, to: old)
            }
            guard let data = line.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: file) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: file)
            }
        }
    }

    /// An error as `domain code`, never its description (that can hold a file name).
    public static func code(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code)"
    }

    /// The text to export: the header lines (the app's privacy line, version, settings, counts),
    /// a blank line, then the log, oldest first.
    public static func report(header: [String]) -> String {
        let log = state.withLock { state -> String in
            guard let file = state.file else { return "" }
            let read = { (url: URL) in (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
            return read(older(file)) + read(file)
        }
        return header.joined(separator: "\n") + "\n\n" + log
    }

    /// Writes `report(header:)` to a temporary `Bandje diagnostics <date>.txt` for the share sheet
    /// or a save panel.
    public static func exportFile(header: [String], now: Date = Date()) throws -> URL {
        let day = now.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appending(path: "Bandje diagnostics \(day).txt")
        try report(header: header).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func older(_ file: URL) -> URL {
        file.deletingLastPathComponent().appending(path: file.lastPathComponent + ".1")
    }
}
