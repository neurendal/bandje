import AppKit
import BandjeKit
import Foundation
import PDFKit
import Testing
@testable import Bandje

/// Library folders on the Mac (../specs/folders.md): scanning, sync with folders, Finder tags,
/// and the folder operations.
@Suite(.serialized)
final class FolderTests {
    private let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("bandje-folders-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: dir) }

    private func newDir(_ name: String) throws -> URL {
        let url = dir.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// `<parent>/<title>/<title>.m4a` with `.bandje.json`; optionally a transcript.
    @discardableResult
    private func recording(_ title: String, in parent: URL, created: Date = Date(timeIntervalSince1970: 1_700_000_000),
                           transcript: Bool = false) throws -> URL {
        let folder = parent.appendingPathComponent(title, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var meta = RecordingMeta(created: created)
        meta.duration = 61
        try meta.write(to: folder)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("\(title).m4a").path, contents: Data(repeating: 1, count: 100))
        if transcript {
            var t = Transcript(title: title, duration: 61, mode: "sprekers", vozVersion: "v", whoVersion: nil,
                               segments: TranscriptWriter.segments([TimedWord(text: "hallo", start: 0, end: 1)], speaker: "Ik", channel: nil))
            t.audioFile = "\(title).m4a"
            try TranscriptWriter.write(t, for: folder.appendingPathComponent("\(title).m4a"))
        }
        return folder
    }

    private func names(_ recordings: [Recording]) -> Set<String> {
        Set(recordings.map { "\($0.folderName ?? "-")/\($0.title)" })
    }

    // MARK: Scanning (Task 6)

    @Test func scanFindsRecordingsInFolders() throws {
        let root = try newDir("root")
        try recording("Loose", in: root)
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .blue, in: root)
        try recording("Opa", in: folder)
        #expect(names(Library.scan(root)) == ["-/Loose", "Hoofdstuk/Opa"])
        #expect(OutputLocation.folderDirectories(in: root).map(\.lastPathComponent) == ["Hoofdstuk"])
    }

    @Test func strayAudioInFolderIgnored() throws {
        let root = try newDir("root")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .none, in: root)
        try recording("Opa", in: folder)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("Hoofdstuk.m4a").path, contents: Data([0]))
        FileManager.default.createFile(atPath: folder.appendingPathComponent("Hoofdstuk.json").path, contents: Data("{}".utf8))
        #expect(names(Library.scan(root)) == ["Hoofdstuk/Opa"])
    }

    @Test func handMadeDirectoryNotAFolder() throws {
        let root = try newDir("root")
        let plain = root.appendingPathComponent("Mijn map", isDirectory: true)
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        try recording("Opa", in: plain)
        #expect(Library.scan(root).isEmpty)
        #expect(OutputLocation.folderDirectories(in: root).isEmpty)
        #expect(FinderTag.tags(of: plain).isEmpty)
    }

    @Test func recentTranscriptsIncludeFolders() throws {
        let root = try newDir("root")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .none, in: root)
        try recording("Opa", in: folder, transcript: true)
        let recent = OutputLocation.recentTranscripts(in: root, limit: 10)
        #expect(recent.map(\.lastPathComponent) == ["Opa.json"])
        #expect(OutputLocation.latestRecording(in: root)?.lastPathComponent == "Opa.m4a")
    }

    @Test func importFolderReusesARecordingInAFolder() throws {
        let root = try newDir("root")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .none, in: root)
        let opa = try recording("Opa", in: folder)
        let result = OutputLocation.importFolder(for: opa.appendingPathComponent("Opa.m4a"), in: root)
        #expect(result.folder.standardizedFileURL == opa.standardizedFileURL)
    }

    @Test func syncOnOffKeepsFolders() async throws {
        let local = try newDir("local"), cloud = try newDir("cloud")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .green, in: local)
        try recording("Opa", in: folder, created: Date(timeIntervalSince1970: 1_700_000_000))
        try recording("Loose", in: local, created: Date(timeIntervalSince1970: 1_800_000_000))
        try LibraryFolders.create(named: "Leeg", color: .none, in: local)
        let plainMove: (URL, URL) throws -> URL = { from, target in
            let to = target.appendingPathComponent(from.lastPathComponent, isDirectory: true)
            try FileManager.default.moveItem(at: from, to: to)
            return to
        }
        let trash: (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }
        var on = ICloudSync.moveAllIn(from: local, to: cloud, move: plainMove, toTrash: trash)
        #expect(on.failed.isEmpty && on.kept.isEmpty)
        #expect(names(Library.scan(cloud)) == ["-/Loose", "Hoofdstuk/Opa"])
        #expect(OutputLocation.folderDirectories(in: cloud).map(\.lastPathComponent) == ["Hoofdstuk", "Leeg"])
        #expect(FolderMeta.read(from: cloud.appendingPathComponent("Hoofdstuk")) == FolderMeta(color: .green))
        #expect(Library.scan(local).isEmpty && OutputLocation.folderDirectories(in: local).isEmpty)

        // Off: copied back with the folders; on again: nothing twice.
        let off = await ICloudSync.copyAllOut(from: cloud, to: local)
        #expect(off.failed.isEmpty)
        #expect(names(Library.scan(local)) == ["-/Loose", "Hoofdstuk/Opa"])
        #expect(FolderMeta.read(from: local.appendingPathComponent("Hoofdstuk")) == FolderMeta(color: .green))
        let again = await ICloudSync.copyAllOut(from: cloud, to: local)
        #expect(again.alreadyHere == 2)
        on = ICloudSync.moveAllIn(from: local, to: cloud, move: plainMove, toTrash: trash)
        #expect(on.alreadyThere == 2)
        #expect(Library.scan(cloud).count == 2)
        #expect(!Library.scan(cloud).contains { $0.title.hasSuffix(" 2") })
    }

    @Test func stagedRecordingInAFolderIsFlushedIntoThatFolder() throws {
        let staging = try newDir("staging")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .none, in: staging)
        let opa = try recording("Opa", in: folder)
        #expect(ICloudSync.flushStagingPlan(staging: staging).map(\.standardizedFileURL) == [opa.standardizedFileURL])
    }

    @Test func finderTagFollowsMarker() throws {
        let root = try newDir("root")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .none, in: root)
        try FolderMeta(color: .green).write(to: folder)  // a colour set on the iPhone
        #expect(FinderTag.color(of: folder) == FolderColor.none)
        OutputLocation.syncFinderTags(in: [root])
        #expect(FinderTag.color(of: folder) == .green)
    }

    // MARK: Operations (Task 7)

    @MainActor @Test func moveIntoFolderAndBack() async throws {
        let root = try newDir("root")
        try recording("Opa", in: root)
        let library = Library(root: { root })
        await library.refresh()
        let opa = try #require(library.recordings.first)
        let moved = try await library.move(opa, toFolder: "Hoofdstuk")
        #expect(moved.folderName == "Hoofdstuk")
        #expect(moved.date == opa.date)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("Hoofdstuk/Opa/Opa.m4a").path))
        #expect(library.folders.map(\.name) == ["Hoofdstuk"])
        let back = try await library.move(moved, toFolder: nil)
        #expect(back.folderName == nil)
        #expect(back.folder.standardizedFileURL == root.appendingPathComponent("Opa").standardizedFileURL)
    }

    @MainActor @Test func moveNameTaken() async throws {
        let root = try newDir("root")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .none, in: root)
        try recording("Opa", in: folder, created: Date(timeIntervalSince1970: 1_000))
        try recording("Opa", in: root, created: Date(timeIntervalSince1970: 2_000))
        let library = Library(root: { root })
        await library.refresh()
        let loose = try #require(library.recordings(inFolder: nil).first)
        let moved = try await library.move(loose, toFolder: "Hoofdstuk")
        #expect(moved.title == "Opa 2")
        #expect(FileManager.default.fileExists(atPath: moved.folder.appendingPathComponent("Opa 2.m4a").path))
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Opa/Opa.m4a").path))
    }

    @MainActor @Test func moveRefusedWhileBusy() async throws {
        let root = try newDir("root")
        try recording("Opa", in: root)
        let library = Library(root: { root })
        library.isBusy = { _ in true }
        await library.refresh()
        let opa = try #require(library.recordings.first)
        await #expect(throws: Library.BusyError.self) { try await library.move(opa, toFolder: "Hoofdstuk") }
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("Opa").path))
    }

    @MainActor @Test func createFolderUnique() async throws {
        let root = try newDir("root")
        try recording("Hoofdstuk", in: root)
        let library = Library(root: { root })
        let made = try await library.createFolder(name: "Hoofdstuk", color: .purple)
        #expect(made.name == "Hoofdstuk 2")
        #expect(FinderTag.color(of: root.appendingPathComponent("Hoofdstuk 2")) == .purple)
    }

    @MainActor @Test func renameFolderKeepsRecordings() async throws {
        let root = try newDir("root")
        let dir = try LibraryFolders.create(named: "Hoofdstuk", color: .red, in: root)
        try recording("Opa", in: dir)
        let library = Library(root: { root })
        await library.refresh()
        let folder = try #require(library.folders.first)
        try await library.renameFolder(folder, to: "Jeugd", color: .blue)
        #expect(library.folders.map(\.name) == ["Jeugd"])
        #expect(library.folders.first?.color == .blue)
        #expect(FinderTag.color(of: root.appendingPathComponent("Jeugd")) == .blue)
        #expect(library.recordings.first?.folderName == "Jeugd")
        try await library.renameFolder(try #require(library.folders.first), to: "JEUGD", color: .blue)
        #expect(library.folders.map(\.name) == ["JEUGD"])
    }

    @MainActor @Test func deleteFolderToTrash() async throws {
        let root = try newDir("root")
        let dir = try LibraryFolders.create(named: "Weg", color: .none, in: root)
        try recording("Opa", in: dir)
        try recording("Blijft", in: root)
        let library = Library(root: { root })
        await library.refresh()
        try await library.deleteFolder(try #require(library.folders.first))
        #expect(!FileManager.default.fileExists(atPath: dir.path))
        #expect(library.folders.isEmpty)
        #expect(library.recordings.map(\.title) == ["Blijft"])
    }

    // MARK: Export (Task 9)

    /// "Hoofdstuk 3" with an older recording with a transcript and a summary, and a newer one without.
    private func exportFixture() throws -> (LibraryFolder, [Recording]) {
        let root = try newDir("root")
        let dir = try LibraryFolders.create(named: "Hoofdstuk 3", color: .none, in: root)
        let opa = try recording("Opa", in: dir, created: Date(timeIntervalSince1970: 1_700_000_000), transcript: true)
        try "# Samenvatting\n\nOpa vertelt.".write(to: opa.appendingPathComponent("Opa samenvatting Kort.md"), atomically: true, encoding: .utf8)
        try recording("Oma", in: dir, created: Date(timeIntervalSince1970: 1_800_000_000))
        let recordings = Library.scan(root)
        return (LibraryFolders.folders(in: [root])[0], recordings)
    }

    private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    @Test func exportMarkdownOldestFirst() throws {
        let (folder, recordings) = try exportFixture()
        let md = try text(FolderExport.document(folder: folder, recordings: recordings, options: FolderExportOptions(summaries: false)))
        #expect(md.hasPrefix("# Hoofdstuk 3\n"))
        let opa = try #require(md.range(of: "## Opa\n")), oma = try #require(md.range(of: "## Oma\n"))
        #expect(opa.lowerBound < oma.lowerBound)
        #expect(md.contains("hallo"))
        #expect(md.contains(tr("folder.export.noTranscript", "(geen transcript)")))
        #expect(!md.contains("Opa vertelt"))
    }

    @Test func exportNewestFirstWithSummaries() throws {
        let (folder, recordings) = try exportFixture()
        let url = try FolderExport.document(folder: folder, recordings: recordings,
                                            options: FolderExportOptions(summaries: true, oldestFirst: false))
        #expect(url.lastPathComponent == "Hoofdstuk 3.md")
        let md = try text(url)
        let opa = try #require(md.range(of: "## Opa\n")), oma = try #require(md.range(of: "## Oma\n"))
        #expect(oma.lowerBound < opa.lowerBound)
        #expect(md.contains("Opa vertelt"))
    }

    @Test func exportPlainTextAndPDF() throws {
        let (folder, recordings) = try exportFixture()
        let txt = try FolderExport.document(folder: folder, recordings: recordings, options: FolderExportOptions(summaries: false, format: .text))
        #expect(txt.pathExtension == "txt")
        #expect(try text(txt).hasPrefix("Hoofdstuk 3\n"))
        let pdf = try FolderExport.document(folder: folder, recordings: recordings, options: FolderExportOptions(summaries: true, format: .pdf))
        #expect(pdf.lastPathComponent == "Hoofdstuk 3.pdf")
        let document = try #require(PDFDocument(url: pdf))
        #expect(document.pageCount >= 2)
        #expect(document.string?.contains(tr("folder.export.noTranscript", "(geen transcript)")) == true)
    }

    // MARK: Final review fixes

    private let plainMove: (URL, URL) throws -> URL = { from, target in
        let to = target.appendingPathComponent(from.lastPathComponent, isDirectory: true)
        try FileManager.default.moveItem(at: from, to: to)
        return to
    }

    /// iCloud has a recording named like the folder: all recordings of the folder land in one "X 2".
    @Test func syncOnWithNameClashKeepsOneFolder() throws {
        let local = try newDir("local"), cloud = try newDir("cloud")
        let folder = try LibraryFolders.create(named: "Interviews", color: .green, in: local)
        for (i, name) in ["A", "B", "C"].enumerated() {
            try recording(name, in: folder, created: Date(timeIntervalSince1970: 1_700_000_000 + Double(i) * 100))
        }
        try recording("Interviews", in: cloud, created: Date(timeIntervalSince1970: 1_600_000_000))
        let on = ICloudSync.moveAllIn(from: local, to: cloud, move: plainMove, toTrash: { try FileManager.default.removeItem(at: $0) })
        #expect(on.failed.isEmpty)
        #expect(OutputLocation.folderDirectories(in: cloud).map(\.lastPathComponent) == ["Interviews 2"])
        #expect(names(Library.scan(cloud)) == ["-/Interviews", "Interviews 2/A", "Interviews 2/B", "Interviews 2/C"])
    }

    /// A file the user put in a folder is never thrown away with the emptied folder.
    @Test func syncOnKeepsLooseFilesInAFolder() throws {
        let local = try newDir("local"), cloud = try newDir("cloud")
        let folder = try LibraryFolders.create(named: "Hoofdstuk", color: .none, in: local)
        try recording("Opa", in: folder)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("notities.pdf").path, contents: Data([1]))
        _ = ICloudSync.moveAllIn(from: local, to: cloud, move: plainMove, toTrash: { try FileManager.default.removeItem(at: $0) })
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("notities.pdf").path))
        #expect(names(Library.scan(cloud)) == ["Hoofdstuk/Opa"])
    }

    /// The open recording's new place after its folder was renamed (the window follows it).
    @Test func openRecordingFollowsFolderRename() {
        let dirs = [URL(fileURLWithPath: "/s/Hoofdstuk 3", isDirectory: true), URL(fileURLWithPath: "/r/Hoofdstuk 3", isDirectory: true)]
        let open = URL(fileURLWithPath: "/r/Hoofdstuk 3/Opa", isDirectory: true)
        #expect(Library.followFolderRename(open: open, directories: dirs, to: "Jeugd")?.path == "/r/Jeugd/Opa")
        #expect(Library.followFolderRename(open: URL(fileURLWithPath: "/r/Ander/Opa", isDirectory: true), directories: dirs, to: "Jeugd") == nil)
        #expect(Library.followFolderRename(open: URL(fileURLWithPath: "/r/Opa", isDirectory: true), directories: dirs, to: "Jeugd") == nil)
    }

    /// Spec 5: the folders A–Z, "Opnames", a divider, New Folder…; with no folders only New Folder….
    @MainActor @Test func foldersMenuOrder() {
        #expect(BandjeApp.foldersMenuLayout(["Boek", "Werk"]) == [.folder("Boek"), .folder("Werk"), .top, .separator, .newFolder])
        #expect(BandjeApp.foldersMenuLayout([]) == [.newFolder])
    }

    // MARK: The list after a move (../specs/folders.md 10.3)

    @Test func listFolderAfterMoveStays() throws {
        let lutra = try OutputLocation.ensureFolder(named: "Lutra", color: .blue, in: dir)
        let rec = try recording("Rec", in: lutra)
        #expect(MainWindow.Selection.listFolder(showing: rec, open: nil, follow: false) == nil)
        #expect(MainWindow.Selection.listFolder(showing: rec, open: "Other", follow: false) == "Other")
    }

    @Test func listFolderFollowsElsewhere() throws {
        let lutra = try OutputLocation.ensureFolder(named: "Lutra", color: .blue, in: dir)
        let rec = try recording("Rec", in: lutra)
        #expect(MainWindow.Selection.listFolder(showing: rec, open: nil, follow: true) == "Lutra")
        let top = try recording("Top", in: dir)
        #expect(MainWindow.Selection.listFolder(showing: top, open: "Lutra", follow: true) == nil)
    }

    // MARK: Picking several recordings (../specs/folders.md 10.6)

    @Test func pickWithClicks() {
        let u = (0..<5).map { URL(fileURLWithPath: "/r/\($0)") }
        typealias S = MainWindow.Selection
        // A plain click: only that one.
        #expect(S.pick(u[2], in: u, picked: [u[0], u[1]], anchor: u[0], command: false, shift: false) == [u[2]])
        // ⌘: in and out.
        #expect(S.pick(u[3], in: u, picked: [u[1]], anchor: u[1], command: true, shift: false) == [u[1], u[3]])
        #expect(S.pick(u[1], in: u, picked: [u[1], u[3]], anchor: u[1], command: true, shift: false) == [u[3]])
        // ⇧: the range from the anchor, either way.
        #expect(S.pick(u[3], in: u, picked: [u[1]], anchor: u[1], command: false, shift: true) == [u[1], u[2], u[3]])
        #expect(S.pick(u[0], in: u, picked: [u[2]], anchor: u[2], command: false, shift: true) == [u[0], u[1], u[2]])
        // ⇧ without an anchor: only that one.
        #expect(S.pick(u[4], in: u, picked: [], anchor: nil, command: false, shift: true) == [u[4]])
    }

    // MARK: A recording running into a folder (review: rename/delete must wait)

    @Test func runningRecordingHoldsItsFolder() throws {
        let lutra = try OutputLocation.ensureFolder(named: "Lutra", color: .blue, in: dir)
        let running = try OutputLocation.newRecording(title: "Now", date: Date(), in: dir, folder: "Lutra").deletingLastPathComponent()
        #expect(Library.holdsRecording([lutra], recording: running))
        #expect(!Library.holdsRecording([lutra], recording: nil))
        let top = try OutputLocation.newRecording(title: "Top", date: Date(), in: dir).deletingLastPathComponent()
        #expect(!Library.holdsRecording([lutra], recording: top))
    }

    /// The open folder renamed or deleted elsewhere (the iPhone): back to the top.
    @Test func openFolderGoneGoesToTop() {
        typealias S = MainWindow.Selection
        #expect(S.stillOpen("Lutra", among: ["lutra", "Werk"]) == "Lutra")
        #expect(S.stillOpen("Lutra", among: ["Werk"]) == nil)
        #expect(S.stillOpen(nil, among: ["Werk"]) == nil)
    }

    /// Another level: nothing stays picked (rows of the level left behind are hidden).
    @Test @MainActor func changingLevelClearsPicks() {
        let s = MainWindow.Selection()
        s.picked = [URL(fileURLWithPath: "/r/1"), URL(fileURLWithPath: "/r/2")]
        s.pickAnchor = URL(fileURLWithPath: "/r/1")
        s.openFolder = "Lutra"
        #expect(s.picked.isEmpty)
        #expect(s.pickAnchor == nil)
        s.picked = [URL(fileURLWithPath: "/r/3")]
        s.openFolder = "lutra"  // the same folder (a case change after a rename): kept
        #expect(s.picked.count == 1)
    }

    /// A move during a search: the list does not follow then, and the mark is gone afterwards, so
    /// choosing that recording later from the menu does follow it.
    @Test @MainActor func justMovedClearedWhileSearching() throws {
        let lutra = try OutputLocation.ensureFolder(named: "Lutra", color: .blue, in: dir)
        let rec = try recording("Rec", in: lutra)
        let s = MainWindow.Selection()
        s.justMoved = rec
        s.showInList(rec, searching: true)
        #expect(s.justMoved == nil)
        #expect(s.openFolder == nil)
        s.showInList(rec, searching: false)
        #expect(s.openFolder == "Lutra")
    }

    /// Renaming the open folder keeps the level (no slide, picks kept); another folder is a new level.
    @Test @MainActor func renamingOpenFolderKeepsLevel() {
        let s = MainWindow.Selection()
        s.openFolder = "Lutra"
        let level = s.levelID
        s.picked = [URL(fileURLWithPath: "/r/1")]
        s.renaming = "Lutra"
        s.followRename(to: "Otter")
        #expect(s.openFolder == "Otter")
        #expect(s.levelID == level)
        #expect(s.picked.count == 1)
        #expect(s.renaming == nil)
        s.openFolder = "Werk"
        #expect(s.levelID != level)
    }

    /// ↑, ↓ and ⌘A reach the list through the window's key monitor (the window keeps no first
    /// responder, so space plays): the keys it takes, and the ones it leaves alone.
    @Test func listKeys() {
        let arrow: NSEvent.ModifierFlags = [.numericPad, .function]
        #expect(ListKey(keyCode: 126, modifiers: arrow) == .up)
        #expect(ListKey(keyCode: 125, modifiers: arrow) == .down)
        #expect(ListKey(keyCode: 0, modifiers: .command) == .all)
        #expect(ListKey(keyCode: 125, modifiers: arrow.union(.command)) == nil)  // ⌘↓ is not ↓
        #expect(ListKey(keyCode: 0, modifiers: []) == nil)                      // a plain "a"
        #expect(ListKey(keyCode: 123, modifiers: arrow) == nil)                 // ← stays the player's
    }
}
