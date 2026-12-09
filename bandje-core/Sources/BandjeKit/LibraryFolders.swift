// SPDX-License-Identifier: GPL-3.0-only
import Darwin
import Foundation

// Folders in the recordings library (specs/folders.md): one level of real directories at the
// recordings root, each marked by `.bandje-folder.json`, holding recording folders. Shared by both
// apps; each app keeps its own idea of what a recording is (the `isRecording` closure).

/// A folder's colour: Finder's tag colours, or none.
public enum FolderColor: String, CaseIterable, Codable, Sendable {
    case none, red, orange, yellow, green, blue, purple, grey

    /// The Finder tag with this colour (English names: Finder shows them localized).
    public var finderTagName: String? {
        switch self {
        case .none: nil
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .grey: "Gray"
        }
    }

    /// Finder's colour number for the tag (`"Green\n2"` in the tags attribute).
    var finderNumber: Int {
        switch self {
        case .none: 0
        case .grey: 1
        case .green: 2
        case .purple: 3
        case .blue: 4
        case .yellow: 5
        case .red: 6
        case .orange: 7
        }
    }

    /// The first colour tag among `finderTags` (with or without Finder's `\n<number>`), else none.
    public init(finderTags: [String]) {
        for tag in finderTags {
            let name = FinderTag.name(of: tag)
            if let color = FolderColor.allCases.first(where: { $0.finderTagName == name }) {
                self = color
                return
            }
        }
        self = .none
    }
}

/// `.bandje-folder.json`: marks a directory as a folder and holds its colour.
public struct FolderMeta: Codable, Equatable, Sendable {
    public var color: FolderColor?

    public init(color: FolderColor? = nil) { self.color = color == FolderColor.none ? nil : color }

    public static let fileName = ".bandje-folder.json"

    public static func read(from dir: URL) -> FolderMeta? {
        guard let data = try? Data(contentsOf: dir.appending(path: fileName)) else { return nil }
        return (try? JSONDecoder().decode(FolderMeta.self, from: data)) ?? FolderMeta()
    }

    public func write(to dir: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try encoder.encode(self).write(to: dir.appending(path: Self.fileName), options: .atomic)
    }

    public static func isFolder(_ dir: URL) -> Bool {
        FileManager.default.fileExists(atPath: dir.appending(path: fileName).path)
    }
}

/// What a directory at the recordings root is.
public enum RootEntry: Equatable, Sendable { case recording, folder, skip }

/// A folder as the list shows it: one name, possibly a directory in more than one root (iCloud on:
/// the local one and the iCloud one, until everything is published).
public struct LibraryFolder: Identifiable, Hashable, Sendable {
    public let name: String
    public var directories: [URL]
    public var color: FolderColor
    public var id: String { name }

    public init(name: String, directories: [URL], color: FolderColor) {
        self.name = name
        self.directories = directories
        self.color = color
    }
}

public enum LibraryFolders {
    /// Directories at the root that are never recordings or folders (both apps).
    public static let reserved: Set<String> = ["selftest", "inbox", "templates"]

    /// Hidden or reserved: skip. The marker: a folder (it wins over stray audio inside). Else what
    /// the app calls a recording, or skip.
    public static func classify(_ dir: URL, isRecording: (URL) -> Bool) -> RootEntry {
        let name = dir.lastPathComponent
        if name.hasPrefix(".") || reserved.contains(name.lowercased()) { return .skip }
        if FolderMeta.isFolder(dir) { return .folder }
        return isRecording(dir) ? .recording : .skip
    }

    /// The marked directories in `roots`, merged by name (case-insensitive; the first spelling is
    /// kept), with their directories in root order and the colour of the last root that has one.
    public static func folders(in roots: [URL]) -> [LibraryFolder] {
        var merged: [String: LibraryFolder] = [:]
        var order: [String] = []
        for root in roots {
            for dir in directories(in: root) where classify(dir, isRecording: { _ in false }) == .folder {
                let key = dir.lastPathComponent.lowercased()
                let color = FolderMeta.read(from: dir)?.color
                if var folder = merged[key] {
                    folder.directories.append(dir)
                    if let color { folder.color = color }
                    merged[key] = folder
                } else {
                    merged[key] = LibraryFolder(name: dir.lastPathComponent, directories: [dir], color: color ?? .none)
                    order.append(key)
                }
            }
        }
        return order.compactMap { merged[$0] }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Where the folder `name` goes in `root`: `root/name` when it is a folder or free; when a
    /// recording has that name, the first of `name 2`, `name 3`… that is a folder (made earlier for
    /// this name) or free. So every recording of one folder lands in the same place (specs/folders.md 3).
    public static func destination(named name: String, in root: URL) -> (url: URL, exists: Bool) {
        var n = 1
        while true {
            let url = root.appending(path: n == 1 ? name : "\(name) \(n)", directoryHint: .isDirectory)
            if FolderMeta.isFolder(url) { return (url, true) }
            if !FileManager.default.fileExists(atPath: url.path) { return (url, false) }
            n += 1
        }
    }

    /// True when a folder holds nothing but its marker (and `.DS_Store`): it can go without losing
    /// anything. A file the user put there keeps it.
    public static func isEmptyFolder(_ dir: URL) -> Bool {
        let items = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return items.allSatisfy { $0 == FolderMeta.fileName || $0 == ".DS_Store" }
    }

    /// Renames every place of one folder (each root holds one), all or nothing: a rename that
    /// fails is tried once more (an iCloud coordination hiccup); when it still fails, the places
    /// already renamed go back with `restore(renamed, original)`, so the folder never splits into
    /// two rows. Returns the new places, in order.
    public static func renameAll(_ dirs: [URL], rename: (URL) throws -> URL,
                                 restore: (_ renamed: URL, _ original: URL) throws -> Void) throws -> [URL] {
        var done: [(renamed: URL, original: URL)] = []
        for dir in dirs {
            do {
                let renamed: URL
                do { renamed = try rename(dir) } catch { renamed = try rename(dir) }
                done.append((renamed, dir))
            } catch {
                for step in done.reversed() { try? restore(step.renamed, step.original) }
                throw error
            }
        }
        return done.map(\.renamed)
    }

    /// Makes `root/name` with its marker. `name` must already be safe and unique (the app's rules).
    @discardableResult
    public static func create(named name: String, color: FolderColor, in root: URL) throws -> URL {
        let dir = root.appending(path: name, directoryHint: .isDirectory)
        guard !FileManager.default.fileExists(atPath: dir.path) else { throw CocoaError(.fileWriteFileExists) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        try FolderMeta(color: color).write(to: dir)
        try? FinderTag.apply(color, to: dir)
        return dir
    }

    /// The visible subdirectories of `root`.
    public static func directories(in root: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                                  options: .skipsHiddenFiles)) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }
}

/// Finder tags on a directory, through the extended attribute Finder and the Files app use (also
/// on iOS, where `URLResourceValues.tagNames` does not exist). Only colour tags are touched.
public enum FinderTag {
    static let attribute = "com.apple.metadata:_kMDItemUserTags"

    /// The tag's name without Finder's `\n<colour number>`.
    static func name(of tag: String) -> String {
        tag.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? tag
    }

    public static func tags(of url: URL) -> [String] {
        let size = getxattr(url.path, attribute, nil, 0, 0, 0)
        guard size > 0 else { return [] }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { getxattr(url.path, attribute, $0.baseAddress, size, 0, 0) }
        guard read == size else { return [] }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String] ?? []
    }

    public static func setTags(_ tags: [String], on url: URL) throws {
        if tags.isEmpty {
            if removexattr(url.path, attribute, 0) != 0, errno != ENOATTR { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            return
        }
        let data = try PropertyListSerialization.data(fromPropertyList: tags, format: .binary, options: 0)
        let result = data.withUnsafeBytes { setxattr(url.path, attribute, $0.baseAddress, data.count, 0, 0) }
        if result != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    public static func color(of url: URL) -> FolderColor { FolderColor(finderTags: tags(of: url)) }

    /// Replaces the directory's colour tags with `color`'s (none: removes them), keeping other tags.
    public static func apply(_ color: FolderColor, to url: URL) throws {
        let colorNames = Set(FolderColor.allCases.compactMap(\.finderTagName))
        var tags = tags(of: url).filter { !colorNames.contains(name(of: $0)) }
        if let tagName = color.finderTagName { tags.append("\(tagName)\n\(color.finderNumber)") }
        try setTags(tags, on: url)
    }
}
