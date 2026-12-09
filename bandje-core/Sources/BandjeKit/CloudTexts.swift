// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A recording's small files (transcript, summaries, `.bandje.json`) that are still only in iCloud:
/// fetched before something reads them all at once (a folder export). Audio is never fetched here.
/// Only the file system's iCloud Drive calls: macOS and iOS do the syncing.
public enum CloudTexts {
    static let textExtensions: Set<String> = ["json", "md", "txt"]

    /// The text files in `folder` that are not on this device yet: an iOS placeholder
    /// (`.<name>.icloud`) or an iCloud file whose newest version is not downloaded.
    public static func pending(in folder: URL) -> [URL] {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.compactMap { name -> URL? in
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                let real = String(name.dropFirst().dropLast(".icloud".count))
                guard textExtensions.contains((real as NSString).pathExtension.lowercased()) else { return nil }
                return folder.appending(path: real)
            }
            let url = folder.appending(path: name)
            guard textExtensions.contains(url.pathExtension.lowercased()) else { return nil }
            return isCurrent(url) ? nil : url
        }
    }

    /// Starts fetching every pending text file in `folders` and waits until they are here, at most
    /// `timeout` seconds (offline: the export goes on with what there is).
    public static func fetch(in folders: [URL], timeout: TimeInterval = 30) async {
        var waiting = folders.flatMap(pending(in:))
        guard !waiting.isEmpty else { return }
        for url in waiting { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
        let deadline = Date().addingTimeInterval(timeout)
        while !waiting.isEmpty, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(300))
            waiting.removeAll(where: isHere)
        }
    }

    private static func isHere(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path) && isCurrent(url)
    }

    private static func isCurrent(_ url: URL) -> Bool {
        var u = url
        u.removeAllCachedResourceValues()
        guard let v = try? u.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              v.isUbiquitousItem == true else { return true }
        return v.ubiquitousItemDownloadingStatus == .current
    }
}
