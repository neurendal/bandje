// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import BandjeKit

@Suite("Library folders: specs/folders.md")
struct LibraryFoldersTests {
    private func root() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "bandjekit-folders-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func dir(_ name: String, in parent: URL) throws -> URL {
        let url = parent.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func file(_ name: String, in parent: URL) {
        FileManager.default.createFile(atPath: parent.appending(path: name).path, contents: Data([0]))
    }

    /// The test's idea of a recording: `<dir>/<dir>.m4a`.
    private func hasAudio(_ dir: URL) -> Bool {
        FileManager.default.fileExists(atPath: dir.appending(path: "\(dir.lastPathComponent).m4a").path)
    }

    @Test("The marker wins over a stray audio file")
    func markerWinsOverAudio() throws {
        let folder = try dir("Hoofdstuk 3", in: try root())
        try FolderMeta(color: .blue).write(to: folder)
        file("Hoofdstuk 3.m4a", in: folder)
        #expect(LibraryFolders.classify(folder, isRecording: hasAudio) == .folder)
    }

    @Test("A directory with audio and no marker is a recording")
    func recordingWithoutMarker() throws {
        let rec = try dir("Opa", in: try root())
        file("Opa.m4a", in: rec)
        #expect(LibraryFolders.classify(rec, isRecording: hasAudio) == .recording)
    }

    @Test("A directory made by hand (no marker) is not a folder, even holding a recording")
    func handMadeDirectoryIsSkipped() throws {
        let plain = try dir("Mijn map", in: try root())
        let rec = try dir("Opa", in: plain)
        file("Opa.m4a", in: rec)
        #expect(LibraryFolders.classify(plain, isRecording: hasAudio) == .skip)
    }

    @Test("Reserved and hidden directories are skipped, even with a marker")
    func reservedAndHiddenSkipped() throws {
        let r = try root()
        for name in ["Templates", ".hidden", "selftest", "Inbox"] {
            let d = try dir(name, in: r)
            try FolderMeta(color: .red).write(to: d)
            #expect(LibraryFolders.classify(d, isRecording: hasAudio) == .skip, "\(name)")
        }
    }

    @Test("The marker file holds the colour, or nothing for none")
    func metaRoundTrip() throws {
        let d = try dir("A", in: try root())
        try FolderMeta(color: .blue).write(to: d)
        let data = try Data(contentsOf: d.appending(path: FolderMeta.fileName))
        #expect(String(decoding: data, as: UTF8.self).replacingOccurrences(of: " ", with: "") == #"{"color":"blue"}"#)
        #expect(FolderMeta.read(from: d) == FolderMeta(color: .blue))
        try FolderMeta(color: nil).write(to: d)
        #expect(String(decoding: try Data(contentsOf: d.appending(path: FolderMeta.fileName)), as: UTF8.self) == "{}")
        #expect(FolderMeta.isFolder(d))
        #expect(!FolderMeta.isFolder(try dir("B", in: d.deletingLastPathComponent())))
    }

    @Test("Folders with the same name in two roots are one folder; the last root's colour wins")
    func foldersMergedAcrossRoots() throws {
        let a = try root(), b = try root()
        try FolderMeta(color: .red).write(to: try dir("Hoofdstuk 3", in: a))
        try FolderMeta(color: .blue).write(to: try dir("hoofdstuk 3", in: b))
        try FolderMeta(color: nil).write(to: try dir("Alpha", in: b))
        let rec = try dir("Opa", in: b)
        file("Opa.m4a", in: rec)
        let folders = LibraryFolders.folders(in: [a, b])
        #expect(folders.map(\.name) == ["Alpha", "Hoofdstuk 3"])
        #expect(folders[1].directories.count == 2)
        #expect(folders[1].directories.first?.deletingLastPathComponent().standardizedFileURL == a.standardizedFileURL)
        #expect(folders[1].color == .blue)
        #expect(folders[0].color == FolderColor.none)
    }

    @Test("Finder tag names and reading a colour from tags")
    func finderTags() {
        #expect(FolderColor.grey.finderTagName == "Gray")
        #expect(FolderColor.red.finderTagName == "Red")
        #expect(FolderColor.none.finderTagName == nil)
        #expect(FolderColor(finderTags: ["Work", "Green"]) == .green)
        #expect(FolderColor(finderTags: ["Work", "Purple\n3"]) == .purple)
        #expect(FolderColor(finderTags: []) == FolderColor.none)
    }

    @Test("Creating a folder writes the marker; an existing name is refused")
    func createRefusesExisting() throws {
        let r = try root()
        let made = try LibraryFolders.create(named: "Hoofdstuk 1", color: .green, in: r)
        #expect(FolderMeta.read(from: made) == FolderMeta(color: .green))
        #expect(throws: (any Error).self) { try LibraryFolders.create(named: "Hoofdstuk 1", color: .red, in: r) }
    }

    @Test("The Finder tag: set, replaced, removed, other tags kept")
    func finderTagRoundTrip() throws {
        let d = try dir("Tagged", in: try root())
        try FinderTag.setTags(["Work"], on: d)
        try FinderTag.apply(.green, to: d)
        #expect(FinderTag.tags(of: d) == ["Work", "Green\n2"])
        #expect(FinderTag.color(of: d) == .green)
        try FinderTag.apply(.orange, to: d)
        #expect(FinderTag.tags(of: d) == ["Work", "Orange\n7"])
        try FinderTag.apply(.none, to: d)
        #expect(FinderTag.tags(of: d) == ["Work"])
        #expect(FinderTag.color(of: d) == FolderColor.none)
    }

    @Test("A folder's place: itself, or the \" N\" folder already made for it when a recording has its name")
    func destination() throws {
        let r = try root()
        #expect(LibraryFolders.destination(named: "Interviews", in: r) == (r.appending(path: "Interviews", directoryHint: .isDirectory), false))
        _ = try dir("Interviews", in: r)  // a recording with the folder's name
        let first = LibraryFolders.destination(named: "Interviews", in: r)
        #expect(first.url.lastPathComponent == "Interviews 2" && !first.exists)
        try LibraryFolders.create(named: "Interviews 2", color: .none, in: r)
        let again = LibraryFolders.destination(named: "Interviews", in: r)
        #expect(again.url.lastPathComponent == "Interviews 2" && again.exists)
        try LibraryFolders.create(named: "Werk", color: .none, in: r)
        #expect(LibraryFolders.destination(named: "Werk", in: r).exists)
    }

    @Test("Empty: only the marker (and .DS_Store); a loose file of the user's keeps it")
    func emptyFolder() throws {
        let r = try root()
        let d = try LibraryFolders.create(named: "Hoofdstuk", color: .blue, in: r)
        file(".DS_Store", in: d)
        #expect(LibraryFolders.isEmptyFolder(d))
        file("notities.pdf", in: d)
        #expect(!LibraryFolders.isEmptyFolder(d))
        let e = try LibraryFolders.create(named: "Leeg", color: .none, in: r)
        _ = try dir("Opa", in: e)
        #expect(!LibraryFolders.isEmptyFolder(e))
    }

    struct Flaky: Error {}

    @Test("Renaming every place of a folder: a failure is tried once more")
    func renameAllRetries() throws {
        let dirs = [URL(fileURLWithPath: "/a/X"), URL(fileURLWithPath: "/b/X")]
        var calls: [String] = []
        var failOnce = true
        let done = try LibraryFolders.renameAll(dirs, rename: { dir in
            calls.append(dir.path)
            if dir.path == "/b/X", failOnce { failOnce = false; throw Flaky() }
            return dir.deletingLastPathComponent().appending(path: "Y")
        }, restore: { _, _ in Issue.record("no restore") })
        #expect(done.map(\.path) == ["/a/Y", "/b/Y"])
        #expect(calls == ["/a/X", "/b/X", "/b/X"])
    }

    @Test("Renaming every place of a folder: all or nothing, the renamed ones go back")
    func renameAllRollsBack() throws {
        let dirs = [URL(fileURLWithPath: "/a/X"), URL(fileURLWithPath: "/b/X")]
        var restored: [String] = []
        #expect(throws: Flaky.self) {
            _ = try LibraryFolders.renameAll(dirs, rename: { dir in
                if dir.path == "/b/X" { throw Flaky() }
                return dir.deletingLastPathComponent().appending(path: "Y")
            }, restore: { renamed, original in restored.append("\(renamed.path)>\(original.path)") })
        }
        #expect(restored == ["/a/Y>/a/X"])
    }
}
