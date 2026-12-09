import AVFoundation
import BandjeKit
import Foundation
import Observation

/// One recording = one folder in the recordings folder: `<title>/<title>.m4a` (+ `.json`, `.md`,
/// summaries, `.bandje.json`), the same as on the iPhone.
struct Recording: Identifiable, Hashable {
    let folder: URL
    var title: String { folder.lastPathComponent }
    var audio: URL?
    var date: Date
    var duration: TimeInterval
    /// `<title>.json` when the recording has been transcribed.
    var transcript: URL? = nil
    /// The cassette's colour (`.bandje.json`, shared with the iPhone).
    var color: TapeColor = .red
    /// Seconds marked with the flag while recording (iPhone).
    var markers: [Double] = []
    /// The library folder it is in (`<root>/<folderName>/<title>/`), nil at the top (../specs/folders.md).
    var folderName: String? = nil
    var id: URL { folder }
}

/// The recordings shown in the Bandje window (ported from the iPhone's `Library`). Follows the
/// recordings folder (local or iCloud) through `.bandjeLibraryChanged`.
@MainActor @Observable
final class Library {
    static let shared = Library()

    private(set) var recordings: [Recording] = []
    /// The library folders, A–Z, merged by name across the staging folder and the recordings folder.
    private(set) var folders: [LibraryFolder] = []
    /// Transcript text (words and speaker names) per recording folder, for search.
    private(set) var searchTexts: [URL: String] = [:]
    /// The start of each transcript, for the list.
    private(set) var previews: [URL: String] = [:]
    /// False until the recordings folder has been read once (with sync on: once iCloud answered),
    /// so the list says "Opnames laden…" instead of looking empty.
    private(set) var hasLoaded = false

    /// The folder shown; the selftest points it at its own folder.
    @ObservationIgnored var root: () -> URL
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// Whether `root()` is the real recordings folder yet; the selftest's own folder always is.
    @ObservationIgnored var isRootKnown: () -> Bool = { !ICloudSync.isOn || ICloudSync.prepared }
    @ObservationIgnored private var refreshes = 0
    /// True while a job writes into that folder (transcription, summary): no rename or delete then.
    @ObservationIgnored var isBusy: (URL) -> Bool = { _ in false }
    /// The recording being made now (its folder), if any: its library folder can't be renamed or
    /// deleted meanwhile (folders.md 10.4).
    @ObservationIgnored var runningRecording: () -> URL? = { nil }
    /// The local staging folder (sync on): finished recordings that could not move into iCloud yet
    /// stay there and are shown from there (owner, 2026-11-09) until `ICloudSync.flushStaging`
    /// moves them. Nil: none (tests, the selftest's own folder).
    @ObservationIgnored var staging: () -> URL? = { ICloudSync.staging }

    struct BusyError: LocalizedError {
        var errorDescription: String? { tr("window.busy", "Wacht tot de transcriptie of samenvatting van deze opname klaar is.") }
    }

    struct RecordingInFolderError: LocalizedError {
        var errorDescription: String? { tr("folder.busyRecording", "Er wordt in deze map opgenomen. Stop de opname eerst.") }
    }

    /// Whether `recording` (a recording's folder) is inside one of `directories`, or in a library
    /// folder of the same name in another root (the staging folder while sync is on).
    nonisolated static func holdsRecording(_ directories: [URL], recording: URL?) -> Bool {
        guard let parent = recording?.deletingLastPathComponent().standardizedFileURL else { return false }
        if directories.contains(where: { $0.standardizedFileURL.path == parent.path }) { return true }
        guard let name = OutputLocation.folderName(of: recording!)?.lowercased() else { return false }
        return directories.contains { $0.lastPathComponent.lowercased() == name }
    }

    /// The recordings folder (local, or iCloud once it answered).
    init() {
        root = { OutputLocation.directory }
    }

    /// A folder of its own (tests): known at once.
    init(root: @escaping () -> URL, staging: URL? = nil) {
        self.root = root
        self.staging = { staging }
        isRootKnown = { true }
    }

    /// Starts following the recordings folder (the window calls this once). With sync on, iCloud's
    /// answer at launch (`.bandjeICloudReady`) refreshes at once, without waiting for the watcher.
    func start() {
        guard observers.isEmpty else { return }
        for name in [Notification.Name.bandjeLibraryChanged, .bandjeICloudReady] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { _ = Task { await self?.refresh() } }
            })
        }
        Task { await refresh() }
    }

    /// Rescans the recordings folder off the main actor: first the list (folders, dates, lengths),
    /// shown at once; then the transcripts' text for the previews and search.
    func refresh() async {
        // Sync on but iCloud has not answered yet: the folder is not known, so nothing is shown yet
        // (the local folder would show the wrong recordings, or none).
        guard isRootKnown() else { return }
        refreshes += 1
        let mine = refreshes
        let dir = root(), staging = staging()
        let (found, folders) = await Task.detached(priority: .userInitiated) {
            let roots = [staging, dir].compactMap { $0 }
            OutputLocation.syncFinderTags(in: roots)
            return (Library.scan(dir, staging: staging), LibraryFolders.folders(in: roots))
        }.value
        guard mine == refreshes else { return }  // a newer refresh is on its way
        recordings = found
        self.folders = folders
        if !hasLoaded {
            appLog.notice(DiagnosticsReport.libraryLine(found, folders: folders.count, documents: ICloudSync.documents) + " (first look)")
        }
        hasLoaded = true
        // How many recordings iCloud holds (a count, no names), for when it goes missing. Only a
        // positive count is kept: right after launch iCloud may not have listed everything yet.
        if ICloudSync.isActive, ICloudSync.isReachableNow, !ICloudStatus.shared.unreachable, let documents = ICloudSync.documents {
            let inCloud = ICloudSync.cloudCount(found.map(\.folder), in: documents)
            if inCloud > 0 { Prefs.store.set(inCloud, forKey: ICloudSync.seenKey) }
        }
        makeCovers()
        backfill(found)
        let (texts, previews) = await Task.detached(priority: .utility) { Library.texts(found) }.value
        guard mine == refreshes else { return }
        searchTexts = texts
        self.previews = previews
    }

    /// Covers in the `.m4a`s, one at a time in the background (`CoverArt.embed`): a new one after a
    /// rename or another colour made on this Mac (`ownChanges`), and one for a recording that never
    /// had one. A rename or colour from the iPhone gets its cover there (specs/icloud-sync.md). Asked
    /// again while busy: another round follows with the current list, so the newest title and colour
    /// always get their cover.
    private func makeCovers() {
        coversAgain = true
        guard coverTask == nil else { return }
        coverTask = Task { [weak self] in
            defer { self?.coverTask = nil }
            while self?.coversAgain == true {
                self?.coversAgain = false
                for recording in self?.recordings ?? [] {
                    if Task.isCancelled { return }
                    guard let self, !self.isBusy(recording.folder) else { continue }
                    let own = self.ownChanges.remove(recording.folder.standardizedFileURL.path) != nil
                    await CoverArt.embed(in: recording.folder, own: own)
                    await Task.yield()
                }
            }
        }
    }
    @ObservationIgnored private var coverTask: Task<Void, Never>?
    @ObservationIgnored private var coversAgain = false
    /// Folders whose title or colour this Mac changed itself, waiting for their new cover.
    @ObservationIgnored private var ownChanges: Set<String> = []

    /// This Mac renamed the recording in `folder` or changed its colour (also a new name when it
    /// moved into iCloud, " 2"): its cover is made again here (`CoverArt.embed(own:)`).
    func noteOwnChange(_ folder: URL) {
        ownChanges.insert(folder.standardizedFileURL.path)
        makeCovers()
    }

    /// Older recordings get their length in `.bandje.json` (a hint for the iPhone while the audio is
    /// still in iCloud there), in the background, one round at a time; folders a job writes to wait.
    private func backfill(_ recordings: [Recording]) {
        guard backfillTask == nil else { return }
        let ready = recordings.filter { !isBusy($0.folder) }
        backfillTask = Task { [weak self] in
            _ = await Task.detached(priority: .utility) { Library.backfillDurations(ready) }.value
            self?.backfillTask = nil
        }
    }
    @ObservationIgnored private var backfillTask: Task<Void, Never>?

    /// Writes `duration` into the `.bandje.json` of each recording that has that file without it,
    /// when its audio is on this Mac (never downloads). Only that key changes, coordinated (iCloud).
    /// Never for a recording in progress. Returns the folders written.
    @discardableResult
    nonisolated static func backfillDurations(_ recordings: [Recording]) -> [URL] {
        var written: [URL] = []
        for r in recordings {
            guard let meta = RecordingMeta.read(from: r.folder), meta.duration == nil, meta.recording != true,
                  let audio = r.audio, let seconds = audioDuration(audio),
                  let stored = RecordingMeta.storedDuration(seconds) else { continue }
            if (try? RecordingMeta.fillIn(duration: stored, in: r.folder)) == true { written.append(r.folder) }
        }
        return written
    }

    /// The transcripts' text per recording folder: everything (for search) and the start (the list).
    nonisolated static func texts(_ recordings: [Recording]) -> (search: [URL: String], previews: [URL: String]) {
        var texts: [URL: String] = [:], previews: [URL: String] = [:]
        for r in recordings {
            guard let json = r.transcript, let t = try? TranscriptWriter.read(json: json) else { continue }
            let words = t.segments.map(\.text)
            texts[r.folder] = (Array(t.speakerNames.values) + words).joined(separator: " ")
            previews[r.folder] = String(words.joined(separator: " ").prefix(160))
        }
        return (texts, previews)
    }

    /// The recordings in `dir`, newest first, plus the finished ones in `staging` that are not in
    /// iCloud yet (`ICloudSync.flushStagingPlan`: never one still being recorded). `dir` is read
    /// first: a folder that moves into iCloud during the scan is missed once, never shown twice;
    /// the move's refresh brings it back. The length: `duration(audio:meta:transcript:)`.
    nonisolated static func scan(_ dir: URL, staging: URL? = nil) -> [Recording] {
        let folders = OutputLocation.allRecordingFolders(in: dir)
        let pending = staging.map { ICloudSync.flushStagingPlan(staging: $0) } ?? []
        return (folders + pending).compactMap(recording(in:)).sorted { $0.date > $1.date }
    }

    nonisolated static func recording(in folder: URL) -> Recording? {
        let audio = audioFile(in: folder)
        let transcript = transcriptFile(in: folder)
        guard audio != nil || transcript != nil else { return nil }
        let meta = RecordingMeta.read(from: folder)
        return Recording(folder: folder, audio: audio, date: OutputLocation.recordingDate(folder.appendingPathComponent("\(folder.lastPathComponent).json")),
                         duration: duration(audio: audio, meta: meta, transcript: transcript), transcript: transcript,
                         color: TapeColor(meta?.color), markers: meta?.markers ?? [],
                         folderName: OutputLocation.folderName(of: folder))
    }

    /// `<folder>/<title>.json` when the recording has been transcribed.
    nonisolated static func transcriptFile(in folder: URL) -> URL? {
        let json = folder.appendingPathComponent("\(folder.lastPathComponent).json")
        return FileManager.default.fileExists(atPath: json.path) ? json : nil
    }

    nonisolated static let audioExtensions: Set<String> = ["m4a", "mp3", "wav", "aif", "aiff", "aifc", "aac", "mp4", "m4b", "mov", "flac"]

    /// `<title>.<audio>` first, else any audio file (never a leftover `.caf` or `.converting.`).
    nonisolated static func audioFile(in folder: URL) -> URL? {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        let audio = files.filter { audioExtensions.contains($0.pathExtension.lowercased()) && !$0.lastPathComponent.contains(".converting.") }
        return audio.first { $0.deletingPathExtension().lastPathComponent == folder.lastPathComponent }
            ?? audio.sorted { $0.lastPathComponent < $1.lastPathComponent }.first
    }

    /// A recording's length (as on the iPhone, ../specs/icloud-sync.md): the audio's own when it is
    /// on this Mac (opening audio that is still in iCloud would download it), else `duration` in
    /// `.bandje.json`, else the transcript's, else 0. The audio comes first so the `RecordingID` of
    /// a local recording stays what it was (the transcript's length is the same audio's).
    nonisolated static func duration(audio: URL?, meta: RecordingMeta?, transcript: URL?) -> TimeInterval {
        if let audio, let seconds = audioDuration(audio) { return seconds }
        if let d = meta?.duration, d > 0 { return d }
        if let transcript, let data = try? Files.read(transcript),
           let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let d = o["duration"] as? Double {
            return d
        }
        return 0
    }

    /// The same for the recording in `folder`.
    nonisolated static func duration(of folder: URL) -> TimeInterval {
        duration(audio: audioFile(in: folder), meta: RecordingMeta.read(from: folder), transcript: transcriptFile(in: folder))
    }

    /// The length of `audio` when it is on this Mac and readable, else nil (never downloads).
    nonisolated static func audioDuration(_ audio: URL) -> TimeInterval? {
        guard isLocal(audio), let file = try? AVAudioFile(forReading: audio), file.fileFormat.sampleRate > 0, file.length > 0 else { return nil }
        return Double(file.length) / file.fileFormat.sampleRate
    }

    /// A file that is not in iCloud, or fully downloaded.
    nonisolated static func isLocal(_ url: URL) -> Bool {
        let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        return v?.isUbiquitousItem != true || v?.ubiquitousItemDownloadingStatus == .current
    }

    // MARK: Days and search

    /// Recordings (newest first) grouped per day: "Vandaag", "Gisteren", a weekday within the last
    /// week, else the date.
    nonisolated static func days(_ recordings: [Recording], now: Date = .now, calendar: Calendar = .current) -> [(title: String, recordings: [Recording])] {
        var out: [(title: String, recordings: [Recording])] = []
        for recording in recordings {
            let title = dayTitle(recording.date, now: now, calendar: calendar)
            if out.last?.title == title { out[out.count - 1].recordings.append(recording) } else { out.append((title, [recording])) }
        }
        return out
    }

    nonisolated static func dayTitle(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let locale = TranscriptWriter.appLocale
        if calendar.isDate(date, inSameDayAs: now) { return tr("library.today", "Vandaag") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return tr("library.yesterday", "Gisteren")
        }
        var style = Date.FormatStyle.dateTime.locale(locale)
        style.timeZone = calendar.timeZone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 99
        if days > 0, days < 7 { return date.formatted(style.weekday(.wide)).capitalized(with: locale) }
        let sameYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
        return sameYear ? date.formatted(style.weekday(.wide).day().month(.wide)).capitalized(with: locale)
                        : date.formatted(style.day().month(.wide).year())
    }

    /// Recordings whose title or transcript contains `query` (all when it is empty), everywhere
    /// (`inFolder` nil) or in one library folder.
    func search(_ query: String, inFolder folder: String? = nil) -> [Recording] {
        Self.search(recordings, texts: searchTexts, query: query, inFolder: folder)
    }

    nonisolated static func search(_ recordings: [Recording], texts: [URL: String], query: String, inFolder folder: String?) -> [Recording] {
        let scoped = folder.map { name in recordings.filter { $0.folderName?.lowercased() == name.lowercased() } } ?? recordings
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return scoped }
        return scoped.filter { $0.title.localizedStandardContains(q) || (texts[$0.folder]?.localizedStandardContains(q) ?? false) }
    }

    /// The recordings in the folder `name` (case-insensitive), or at the top for nil.
    func recordings(inFolder name: String?) -> [Recording] {
        recordings.filter { $0.folderName?.lowercased() == name?.lowercased() }
    }

    func preview(for recording: Recording) -> String? { previews[recording.folder] }

    // MARK: Rename and delete

    /// Renames a recording: the folder and every file in it that starts with the old name
    /// (`<old>.m4a`, `<old>.json`, `<old> samenvatting ….md`). A taken name gets ` 2`.
    nonisolated static func renameFolder(_ folder: URL, to title: String) throws -> URL {
        let old = folder.lastPathComponent
        let parent = folder.deletingLastPathComponent()
        let wanted = OutputLocation.safeName(title)
        if wanted == old { return folder }
        // An old Mac recording (`2026-11-05_14-30`) keeps its date and its me/other-side channels
        // after a rename: they came from the name, so they go into `.bandje.json` first.
        if RecordingMeta.read(from: folder) == nil, TranscriptWriter.isRecordingName(old) {
            let date = OutputLocation.recordingDate(folder.appendingPathComponent("\(old).json"))
            try? RecordingMeta(created: date).write(to: folder)
        }
        let caseOnly = wanted.lowercased() == old.lowercased()
        let name = caseOnly ? wanted : OutputLocation.uniqueName(wanted, in: parent)
        let target = parent.appendingPathComponent(name, isDirectory: true)
        if caseOnly {
            let temp = parent.appendingPathComponent(".rename-\(UUID().uuidString)", isDirectory: true)
            try Files.move(folder, to: temp)
            do {
                try Files.move(temp, to: target)
            } catch {
                try? Files.move(temp, to: folder)  // never leave it hidden
                throw error
            }
        } else {
            try Files.move(folder, to: target)
        }
        renameFilesAfterMove(in: target, from: old, to: name)
        return target
    }

    /// `renameFiles` once the folder itself has moved: the folder is at its new place whatever
    /// happens to its files, so callers must get that place. A failure is logged, not thrown
    /// (`audioFile` still finds audio under the old name; the next rename tries again).
    nonisolated static func renameFilesAfterMove(in folder: URL, from old: String, to new: String) {
        do {
            try renameFiles(in: folder, from: old, to: new)
        } catch {
            appLog.error("library: folder moved, but renaming its files failed: \(Diagnostics.code(error))")
        }
    }

    /// Renames every file in `folder` that starts with `old` (`<old>.m4a`, `<old>.json`,
    /// `<old> samenvatting ….md`) to start with `new`; the transcript's title and audio name follow,
    /// and its Markdown is rewritten (the heading is the title).
    nonisolated static func renameFiles(in folder: URL, from old: String, to new: String) throws {
        guard old != new else { return }
        for file in try FileManager.default.contentsOfDirectory(atPath: folder.path) where file.hasPrefix(old + ".") || file.hasPrefix(old + " ") {
            try Files.move(folder.appendingPathComponent(file), to: folder.appendingPathComponent(new + file.dropFirst(old.count)))
        }
        let json = folder.appendingPathComponent("\(new).json")
        if var t = try? TranscriptWriter.read(json: json) {
            if let audio = t.audioFile, audio.hasPrefix(old) { t.audioFile = new + audio.dropFirst(old.count) }
            t.title = new
            try? TranscriptWriter.rewrite(t, json: json)
        }
    }

    /// Old Mac names ("2026-11-05_14-30") become the iPhone's name for that moment ("Opname 5 nov
    /// 14.30"), with the date in this Mac's language and region (owner: the computer's own setting),
    /// so the iPhone and the Mac show the same title. A taken name gets " 2"; the date goes into
    /// `.bandje.json` first (`renameFolder`). Skips folders a job is writing to. Returns how many.
    @discardableResult
    nonisolated static func renameLegacyFolders(in dir: URL, locale: Locale = .current, isBusy: (URL) -> Bool) -> Int {
        var count = 0
        for folder in OutputLocation.recordingFolders(in: dir) where TranscriptWriter.isRecordingName(folder.lastPathComponent) && !isBusy(folder) {
            let date = OutputLocation.recordingDate(folder.appendingPathComponent("\(folder.lastPathComponent).json"))
            if (try? renameFolder(folder, to: OutputLocation.defaultTitle(for: date, locale: locale))) != nil { count += 1 }
        }
        return count
    }

    /// Gives the recording's cassette `color` (red = the default: no key), only that key
    /// (`RecordingMeta.update`). A folder without `.bandje.json` gets one with its recording date.
    nonisolated static func setColor(_ color: TapeColor, in folder: URL) throws {
        try RecordingMeta.update(in: folder, created: OutputLocation.recordingDate(folder.appendingPathComponent("\(folder.lastPathComponent).json"))) {
            $0["color"] = color.stored
            return true
        }
    }

    func setColor(_ color: TapeColor, of recording: Recording) async throws {
        guard !isBusy(recording.folder) else { throw BusyError() }
        try await Task.detached { try Library.setColor(color, in: recording.folder) }.value
        ownChanges.insert(recording.folder.standardizedFileURL.path)
        await refresh()
    }

    func rename(_ recording: Recording, to title: String) async throws -> Recording {
        guard !isBusy(recording.folder) else { throw BusyError() }
        let folder = try await Task.detached { try Library.renameFolder(recording.folder, to: title) }.value
        ownChanges.insert(folder.standardizedFileURL.path)
        await refresh()
        return recordings.first { $0.folder.standardizedFileURL == folder.standardizedFileURL }
            ?? Recording(folder: folder, audio: Library.audioFile(in: folder), date: recording.date, duration: recording.duration)
    }

    /// Moves the recording's folder to the Trash (also in iCloud: the Trash keeps it for a while).
    func delete(_ recording: Recording) async throws {
        guard !isBusy(recording.folder) else { throw BusyError() }
        try FileManager.default.trashItem(at: recording.folder, resultingItemURL: nil)
        appLog.notice("library: 1 recording to the Trash")
        await refresh()
    }

    // MARK: Library folders (../specs/folders.md)

    /// Where folders can be: the staging folder (sync on, recordings not in iCloud yet) and the
    /// recordings folder.
    private var roots: [URL] { [staging(), root()].compactMap { $0 } }

    /// A safe folder name no root uses yet (no folder, no recording): `name`, `name 2`…
    nonisolated static func newFolderName(_ name: String, roots: [URL]) -> String {
        let base = OutputLocation.safeName(name)
        var candidate = base, n = 2
        while roots.contains(where: { OutputLocation.uniqueName(candidate, in: $0) != candidate }) {
            candidate = "\(base) \(n)"
            n += 1
        }
        return candidate
    }

    /// Moves a recording into the folder `name` of its own `root` (made there when missing), or to
    /// the top of `root`. A taken name gets " 2"; the files follow the new name. Returns the new folder.
    nonisolated static func moveRecording(_ folder: URL, toFolder name: String?, color: FolderColor, root: URL) throws -> URL {
        let targetDir = try name.map { try OutputLocation.ensureFolder(named: $0, color: color, in: root) } ?? root
        guard folder.deletingLastPathComponent().standardizedFileURL != targetDir.standardizedFileURL else { return folder }
        let old = folder.lastPathComponent
        let newName = OutputLocation.uniqueName(old, in: targetDir)
        let target = targetDir.appendingPathComponent(newName, isDirectory: true)
        try Files.move(folder, to: target)
        renameFilesAfterMove(in: target, from: old, to: newName)
        return target
    }

    /// Renames a library folder directory (to a free name, or a change in case) and sets its colour,
    /// in the marker and as Finder tag.
    nonisolated static func renameLibraryFolder(_ dir: URL, to name: String, color: FolderColor) throws -> URL {
        let parent = dir.deletingLastPathComponent()
        var target = dir
        if name != dir.lastPathComponent {
            target = parent.appendingPathComponent(name, isDirectory: true)
            if name.lowercased() == dir.lastPathComponent.lowercased() {
                let temp = parent.appendingPathComponent(".rename-\(UUID().uuidString)", isDirectory: true)
                try Files.move(dir, to: temp)
                do { try Files.move(temp, to: target) } catch {
                    try? Files.move(temp, to: dir)  // never leave it hidden
                    throw error
                }
            } else {
                try Files.move(dir, to: target)
            }
        }
        try FolderMeta(color: color).write(to: target)
        try? FinderTag.apply(color, to: target)
        return target
    }

    /// Where the open recording `open` is after its folder (`directories`, its old places) was renamed
    /// to `name`; nil when it is not in that folder.
    nonisolated static func followFolderRename(open: URL, directories: [URL], to name: String) -> URL? {
        let parent = open.deletingLastPathComponent().standardizedFileURL
        guard directories.contains(where: { $0.standardizedFileURL == parent }) else { return nil }
        return parent.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent(open.lastPathComponent, isDirectory: true)
    }

    /// A new folder in the recordings folder (iCloud when syncing), with a name no root uses yet.
    @discardableResult
    func createFolder(name: String, color: FolderColor) async throws -> LibraryFolder {
        let unique = Self.newFolderName(name, roots: roots)
        let dir = try LibraryFolders.create(named: unique, color: color, in: root())
        await refresh()
        return folders.first { $0.name == unique } ?? LibraryFolder(name: unique, directories: [dir], color: color)
    }

    /// Moves a recording into the folder `name` (nil: out of its folder), within its own root.
    /// Refused while a job writes into it.
    @discardableResult
    func move(_ recording: Recording, toFolder name: String?) async throws -> Recording {
        guard !isBusy(recording.folder) else { throw BusyError() }
        guard recording.folderName?.lowercased() != name?.lowercased() else { return recording }
        let parent = recording.folder.deletingLastPathComponent()
        let root = FolderMeta.isFolder(parent) ? parent.deletingLastPathComponent() : parent
        let color = folders.first { $0.name.lowercased() == name?.lowercased() }?.color ?? FolderColor.none
        let folder = try await Task.detached { try Library.moveRecording(recording.folder, toFolder: name, color: color, root: root) }.value
        if folder.lastPathComponent != recording.title { ownChanges.insert(folder.standardizedFileURL.path) }
        await refresh()
        return recordings.first { $0.folder.standardizedFileURL == folder.standardizedFileURL }
            ?? Recording(folder: folder, audio: Library.audioFile(in: folder), date: recording.date, duration: recording.duration,
                         folderName: OutputLocation.folderName(of: folder))
    }

    /// Renames a folder (in every root) and sets its colour. Refused while a job writes into one of
    /// its recordings.
    @discardableResult
    func renameFolder(_ folder: LibraryFolder, to name: String, color: FolderColor) async throws -> String {
        guard !recordings(inFolder: folder.name).contains(where: { isBusy($0.folder) }) else { throw BusyError() }
        guard !Self.holdsRecording(folder.directories, recording: runningRecording()) else { throw RecordingInFolderError() }
        let wanted = OutputLocation.safeName(name)
        let newName = wanted.lowercased() == folder.name.lowercased() ? wanted : Self.newFolderName(wanted, roots: roots)
        let dirs = folder.directories
        let colors = Dictionary(dirs.map { ($0, FolderMeta.read(from: $0)?.color ?? FolderColor.none) }, uniquingKeysWith: { a, _ in a })
        // All places or none (`LibraryFolders.renameAll`): a half rename would show two folders.
        try await Task.detached {
            _ = try LibraryFolders.renameAll(dirs, rename: { try Library.renameLibraryFolder($0, to: newName, color: color) },
                                             restore: { renamed, original in
                _ = try Library.renameLibraryFolder(renamed, to: original.lastPathComponent,
                                                    color: colors[original] ?? FolderColor.none)
            })
        }.value
        await refresh()
        return newName
    }

    /// Moves a folder with its recordings to the Trash (as a recording's delete on the Mac).
    /// Refused while a job writes into one of its recordings.
    func deleteFolder(_ folder: LibraryFolder) async throws {
        guard !recordings(inFolder: folder.name).contains(where: { isBusy($0.folder) }) else { throw BusyError() }
        guard !Self.holdsRecording(folder.directories, recording: runningRecording()) else { throw RecordingInFolderError() }
        let inside = recordings(inFolder: folder.name).count
        for dir in folder.directories { try FileManager.default.trashItem(at: dir, resultingItemURL: nil) }
        appLog.notice("library: a folder with \(inside) recordings to the Trash")
        await refresh()
    }
}
