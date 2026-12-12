import BandjeKit
import Foundation
import Observation

/// Reads and writes in the recordings folder through `NSFileCoordinator`: with iCloud sync on, other
/// devices change the same files, and a coordinated read downloads a file that is still in iCloud.
/// Harmless (and cheap) for local folders.
enum Files {
    static func write(_ data: Data, to url: URL) throws {
        try coordinate(writing: url, options: .forReplacing) { try data.write(to: $0, options: .atomic) }
    }

    static func read(_ url: URL) throws -> Data {
        var data = Data()
        try coordinate(reading: url) { data = try Data(contentsOf: $0) }
        return data
    }

    static func readString(_ url: URL) -> String? {
        (try? read(url)).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func copy(_ source: URL, to target: URL) throws {
        try coordinate(reading: source) { try FileManager.default.copyItem(at: $0, to: target) }
    }

    /// Swaps `temp` in for `url` (same folder), e.g. the audio with its cover put in.
    static func replace(_ url: URL, with temp: URL) throws {
        try coordinate(writing: url, options: .forReplacing) { _ = try FileManager.default.replaceItemAt($0, withItemAt: temp) }
    }

    static func move(_ source: URL, to target: URL) throws {
        var coordinationError: NSError?
        var bodyError: Error?
        NSFileCoordinator().coordinate(writingItemAt: source, options: .forMoving, writingItemAt: target, options: .forReplacing,
                                       error: &coordinationError) { from, to in
            do { try FileManager.default.moveItem(at: from, to: to) } catch { bodyError = error }
        }
        if let error = coordinationError ?? bodyError { throw error }
    }

    private static func coordinate(reading url: URL, _ body: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var bodyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { u in
            do { try body(u) } catch { bodyError = error }
        }
        if let error = coordinationError ?? bodyError { throw error }
    }

    private static func coordinate(writing url: URL, options: NSFileCoordinator.WritingOptions, _ body: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var bodyError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: options, error: &coordinationError) { u in
            do { try body(u) } catch { bodyError = error }
        }
        if let error = coordinationError ?? bodyError { throw error }
    }
}

/// "Synchroniseer via iCloud" (Instellingen, default off). Recordings,
/// transcripts, summaries and templates then live in the user's iCloud Drive › Band·je, shared with
/// the iPhone app (ios/docs/icloud-sync.md). Recording happens in a local staging folder;
/// the finished folder moves to iCloud with `setUbiquitous`. macOS syncs; our code has no network.
enum ICloudSync {
    static let containerID = "iCloud.com.neurendal.bandje"
    static let settingKey = "iCloudSync"

    enum Availability { case available, noAccount, noContainer }

    /// Resolved by `prepare()` at launch (the lookup can block), and again when the iCloud account
    /// changes while Band·je runs (`ICloudStatus.identityChanged`). Nil without an iCloud account,
    /// with iCloud Drive off, or in a build without the iCloud entitlement (local `make` builds).
    nonisolated(unsafe) private(set) static var container: URL?
    /// True once `prepare()` has asked iCloud (whatever the answer): from then on `directory` is known.
    /// It changes again only when iCloud comes or goes (a new `prepare()`); jobs keep the folder URLs
    /// they started with, so a change never moves anything.
    nonisolated(unsafe) private(set) static var prepared = false
    /// The newest lookup: an older one that answers later never overwrites its answer.
    @MainActor private static var lookups = 0

    static var availability: Availability {
        if FileManager.default.ubiquityIdentityToken == nil { return .noAccount }
        return container == nil ? .noContainer : .available
    }

    static var documents: URL? { container?.appendingPathComponent("Documents", isDirectory: true) }

    static var isOn: Bool {
        get {
            #if DEBUG
            if LiveAppSelftest.isOn { return false } // its recordings stay in the selftest folder
            #endif
            return Prefs.store.bool(forKey: settingKey)
        }
        set { Prefs.store.set(newValue, forKey: settingKey) }
    }

    /// Syncing: the setting is on and iCloud Drive is there.
    static var isActive: Bool { isOn && documents != nil }

    /// Where recordings are made while syncing: local, so a crash never leaves half a file in iCloud.
    static var staging: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Bandje/Recording", isDirectory: true)
    }

    /// At launch (and when the iCloud account changes), off the main thread: find the container and
    /// make sure `Documents` exists. Posts `.bandjeICloudReady` with the answer.
    @MainActor static func prepare() async {
        lookups += 1
        let mine = lookups
        let url = await Task.detached { FileManager.default.url(forUbiquityContainerIdentifier: containerID) }.value
        guard mine == lookups else { return }  // a newer lookup answers instead
        container = url
        prepared = true
        if let documents { try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true) }
        NotificationCenter.default.post(name: .bandjeICloudReady, object: nil)
    }

    // MARK: iCloud not reachable while syncing is on (specs/icloud-sync.md, "iCloud niet bereikbaar")

    /// How many recordings the library last saw in iCloud (a count, never names): only when there
    /// were some does a list without them say they are missing. Removed when sync is turned off.
    static let seenKey = "iCloudRecordingsSeen"

    /// iCloud is there for syncing: an account and the container (signed in, iCloud Drive on, and
    /// Band·je on under iCloud Drive).
    nonisolated static func isReachable(hasAccount: Bool, hasContainer: Bool) -> Bool { hasAccount && hasContainer }

    static var isReachableNow: Bool {
        isReachable(hasAccount: FileManager.default.ubiquityIdentityToken != nil, hasContainer: documents != nil)
    }

    /// What the window says about recordings missing from iCloud.
    enum Notice: Equatable {
        case none
        /// The list is empty: in the middle, "Je opnames staan in iCloud" with the explanation.
        case empty
        /// The list still shows recordings from this Mac: one quiet line at its top.
        case row
    }

    /// `unreachable`: confirmed after the second look; `seen`: `seenKey`; `listEmpty`: no recordings,
    /// no folders and no recording running.
    nonisolated static func notice(unreachable: Bool, seen: Int, listEmpty: Bool) -> Notice {
        guard unreachable, seen > 0 else { return .none }
        return listEmpty ? .empty : .row
    }

    /// The recordings among `folders` that are in iCloud (`documents`, also in a library folder there).
    nonisolated static func cloudCount(_ folders: [URL], in documents: URL) -> Int {
        let root = documents.standardizedFileURL.path + "/"
        return folders.filter { $0.standardizedFileURL.path.hasPrefix(root) }.count
    }

    /// The explanation, in the middle of an empty list and under the line above a list.
    static var unreachableText: String {
        tr("icloud.unreachable.text", "iCloud is niet bereikbaar. Controleer in Systeeminstellingen of je bent ingelogd bij iCloud en of iCloud Drive aanstaat voor Band·je. Er is niets verwijderd.")
    }

    /// Turning sync on or off moves the recordings folder: never while something writes into it.
    static func canToggle(recording: Bool, transcribing: Bool, summarizing: Bool, finishing: Bool = false) -> Bool {
        !recording && !transcribing && !summarizing && !finishing
    }

    struct DownloadError: LocalizedError {
        let file: String
        var errorDescription: String? { tr("icloud.downloadFailed", "%@ staat nog in iCloud en kon niet worden opgehaald.", file) }
    }

    /// Makes sure `url` is on this Mac: returns at once for a local or downloaded file, else starts
    /// the download and waits until it is there (audio from the iPhone before playing or transcribing).
    /// A local copy that is not the newest version (`.downloaded`: iCloud has a newer one, or can't
    /// be asked while offline) is used after `grace` seconds instead of waiting the whole `timeout`;
    /// `grace` nil waits for the newest version.
    static func ensureDownloaded(_ url: URL, timeout: TimeInterval = 300, grace: TimeInterval? = 5) async throws {
        func status() -> URLUbiquitousItemDownloadingStatus? {
            var u = url
            u.removeAllCachedResourceValues()
            let v = try? u.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
            guard v?.isUbiquitousItem == true else { return .current }
            return v?.ubiquitousItemDownloadingStatus
        }
        if status() == .current { return }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        let start = Date(), deadline = start.addingTimeInterval(timeout)
        while Date() < deadline {
            try await Task.sleep(for: .milliseconds(500))
            let now = status()
            if now == .current { return }
            if now == .downloaded, let grace, Date().timeIntervalSince(start) >= grace { return }
        }
        throw DownloadError(file: url.lastPathComponent)
    }

    /// Moves a finished recording folder from the staging folder to the local recordings folder
    /// `target` (sync turned off): under a free name, with the files following it (" 2").
    /// Returns the new folder.
    nonisolated static func moveLocal(_ folder: URL, into target: URL) throws -> URL {
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let destination = target.appendingPathComponent(OutputLocation.uniqueName(folder.lastPathComponent, in: target), isDirectory: true)
        try Files.move(folder, to: destination)
        Library.renameFilesAfterMove(in: destination, from: folder.lastPathComponent, to: destination.lastPathComponent)
        return destination
    }

    /// Moves a finished recording folder into iCloud (`target` = `documents`); returns the new folder.
    /// `setUbiquitous` can block: never call this on the main thread.
    nonisolated static func publish(_ folder: URL, into target: URL) throws -> URL {
        let ready = try preparePublish(folder, into: target)
        let destination = target.appendingPathComponent(ready.lastPathComponent, isDirectory: true)
        try FileManager.default.setUbiquitous(true, itemAt: ready, destinationURL: destination)
        return destination
    }

    /// When the name is taken in `target`, renames the local folder and its files to the free name
    /// first (` 2`), so folder and files keep matching. Returns the folder to move.
    nonisolated static func preparePublish(_ folder: URL, into target: URL) throws -> URL {
        let name = OutputLocation.uniqueName(folder.lastPathComponent, in: target)  // the same, or " 2" when taken there
        guard name != folder.lastPathComponent else { return folder }
        let renamed = folder.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        try Files.move(folder, to: renamed)
        Library.renameFilesAfterMove(in: renamed, from: folder.lastPathComponent, to: name)
        return renamed
    }

    /// Copies a recording folder into `target` (downloading what is still in iCloud), under a free
    /// name; files follow a new name. Off the main thread: it can be gigabytes.
    static func copyRecording(_ folder: URL, into target: URL) async throws -> URL {
        // Nothing to copy (the folder can't be read, or its audio is gone) is a failure, not an empty copy.
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        guard Library.audioFile(in: folder) != nil else {
            throw RecorderError(message: tr("audio.empty", "%@ bevat geen bruikbare audio.", folder.lastPathComponent))
        }
        let name = OutputLocation.uniqueName(folder.lastPathComponent, in: target)
        let destination = target.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        do {
            for file in files {
                // Sync turns off: the copy must be the newest version, not an older local one.
                try await ensureDownloaded(file, grace: nil)
                try await Task.detached(priority: .utility) { try Files.copy(file, to: destination.appendingPathComponent(file.lastPathComponent)) }.value
            }
        } catch {
            // Half a copy (the disk filled up, a download failed) would show as a broken recording,
            // and a second try would make another one next to it.
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
        Library.renameFilesAfterMove(in: destination, from: folder.lastPathComponent, to: name)
        return destination
    }

    // MARK: The same recording on both sides (owner, 2026-11-09)
    //
    // Turning sync off with Copy and on again with Move made every recording a second time ("Name 2"),
    // each round. A recording is the same when `.bandje.json` has the same `created` and the lengths
    // differ by at most a second; the name may differ.

    /// The recording folders in `dir` by their `created` (folders without `.bandje.json` are left out).
    nonisolated static func byCreated(_ dir: URL) -> [Date: [URL]] {
        var out: [Date: [URL]] = [:]
        for folder in OutputLocation.allRecordingFolders(in: dir) {
            if let created = RecordingMeta.read(from: folder)?.created { out[created, default: []].append(folder) }
        }
        return out
    }

    enum Counterpart: Equatable {
        /// No recording with the same `created`.
        case none
        /// The same recording: same `created`, lengths within a second.
        case same(URL)
        /// Same `created`, but a length is unknown (audio still in iCloud, no transcript) or differs.
        case doubt(URL)
    }

    /// The length of the recording in `folder`, nil when unknown (local audio, `.bandje.json` or the transcript).
    nonisolated static func length(of folder: URL) -> TimeInterval? {
        let d = Library.duration(of: folder)
        return d > 0 ? d : nil
    }

    /// The recording in `index` (`byCreated` of the other side) that is the same as `folder`.
    nonisolated static func counterpart(of folder: URL, in index: [Date: [URL]]) -> Counterpart {
        guard let created = RecordingMeta.read(from: folder)?.created, let candidates = index[created], !candidates.isEmpty else { return .none }
        let mine = length(of: folder)
        for other in candidates where other.standardizedFileURL != folder.standardizedFileURL {
            if let mine, let theirs = length(of: other), abs(mine - theirs) <= 1 { return .same(other) }
        }
        return candidates.first { $0.standardizedFileURL != folder.standardizedFileURL }.map { .doubt($0) } ?? .none
    }

    /// True when `copy` holds everything `folder` has: every file (a name that starts with the folder's
    /// name follows the other folder's name), with the same size where both sizes are known, and an
    /// audio file. The cover image and half files don't count. Downloaded or not does not matter.
    nonisolated static func holdsEverything(_ copy: URL, of folder: URL) -> Bool {
        let fm = FileManager.default
        guard Library.audioFile(in: copy) != nil,
              let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey]) else { return false }
        let old = folder.lastPathComponent, new = copy.lastPathComponent
        func size(_ url: URL) -> Int? { try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize }
        for file in files {
            let name = file.lastPathComponent
            if name == ".DS_Store" || name.hasPrefix(".cover-") || name.hasPrefix(".embedding-") || name.contains(".converting.") { continue }
            if (try? file.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { return false }
            let mapped = name.hasPrefix(old + ".") || name.hasPrefix(old + " ") ? new + name.dropFirst(old.count) : name
            let other = copy.appendingPathComponent(mapped)
            guard fm.fileExists(atPath: other.path) else { return false }
            if let a = size(file), let b = size(other), a != b { return false }
        }
        return true
    }

    enum MoveOutcome: Equatable {
        /// Moved into iCloud.
        case moved
        /// Already in iCloud, complete: the local folder went to the Trash.
        case alreadyThere
        /// Possibly already in iCloud but not certainly the same or complete: left where it is.
        case keptLocal
    }

    /// Turning sync on with Move, for one local recording folder: moved into `target`, unless the
    /// same recording is already there. Then the local folder goes to the Trash (never deleted
    /// outright) only when the iCloud copy holds everything; in doubt it stays where it is.
    nonisolated static func moveIn(_ folder: URL, into target: URL, index: [Date: [URL]],
                                   move: (URL, URL) throws -> URL = { try publish($0, into: $1) },
                                   toTrash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) throws -> MoveOutcome {
        switch counterpart(of: folder, in: index) {
        case .none:
            _ = try move(folder, target)
            return .moved
        case .same(let copy) where holdsEverything(copy, of: folder):
            try toTrash(folder)
            return .alreadyThere
        case .same, .doubt:
            return .keptLocal
        }
    }

    /// Turning sync on with Move: every recording in `local` (folders included) into `documents`
    /// (`moveIn`); each library folder is made in iCloud with its colour, and goes here once empty.
    nonisolated static func moveAllIn(from local: URL, to documents: URL,
                                      move: (URL, URL) throws -> URL = { try publish($0, into: $1) },
                                      toTrash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) })
        -> (failed: [String], kept: [String], alreadyThere: Int) {
        var failed: [String] = [], kept: [String] = [], alreadyThere = 0
        let index = byCreated(documents)
        for folder in OutputLocation.allRecordingFolders(in: local) {
            do {
                var target = documents
                if let name = OutputLocation.folderName(of: folder) {
                    let color = FolderMeta.read(from: folder.deletingLastPathComponent())?.color ?? FolderColor.none
                    target = try OutputLocation.ensureFolder(named: name, color: color, in: documents)
                }
                switch try moveIn(folder, into: target, index: index, move: move, toTrash: toTrash) {
                case .moved: break
                case .alreadyThere: alreadyThere += 1
                case .keptLocal: kept.append(folder.lastPathComponent)
                }
            } catch {
                failed.append(folder.lastPathComponent)
            }
        }
        for dir in OutputLocation.folderDirectories(in: local) {
            let color = FolderMeta.read(from: dir)?.color ?? FolderColor.none
            // Only an emptied folder goes: a file the user put there keeps it here.
            guard (try? OutputLocation.ensureFolder(named: dir.lastPathComponent, color: color, in: documents)) != nil,
                  LibraryFolders.isEmptyFolder(dir) else { continue }
            try? toTrash(dir)
        }
        return (failed, kept, alreadyThere)
    }

    /// Turning sync off with Copy: every recording in `documents` (folders included) copied to
    /// `local` unless it is there already; library folders are made here with their colour. Stops
    /// when the disk gets too full (`diskFull`); what was not copied is in `failed`.
    static func copyAllOut(from documents: URL, to local: URL,
                           diskFull: @escaping @Sendable () -> Bool = { false }) async -> (failed: [String], alreadyHere: Int, diskFull: Bool) {
        var failed: [String] = [], alreadyHere = 0
        var index = await Task.detached(priority: .userInitiated) { byCreated(local) }.value
        let folders = OutputLocation.allRecordingFolders(in: documents)
        for (i, folder) in folders.enumerated() {
            let known = index
            if case .same = await Task.detached(priority: .userInitiated, operation: { counterpart(of: folder, in: known) }).value {
                alreadyHere += 1
                continue
            }
            if await Task.detached(priority: .utility, operation: diskFull).value {
                return (failed + folders[i...].map(\.lastPathComponent), alreadyHere, true)
            }
            do {
                var target = local
                if let name = OutputLocation.folderName(of: folder) {
                    let color = FolderMeta.read(from: folder.deletingLastPathComponent())?.color ?? FolderColor.none
                    target = try OutputLocation.ensureFolder(named: name, color: color, in: local)
                }
                let copy = try await copyRecording(folder, into: target)
                if let created = RecordingMeta.read(from: copy)?.created { index[created, default: []].append(copy) }
            } catch {
                failed.append(folder.lastPathComponent)
            }
        }
        for dir in OutputLocation.folderDirectories(in: documents) {
            _ = try? OutputLocation.ensureFolder(named: dir.lastPathComponent, color: FolderMeta.read(from: dir)?.color ?? FolderColor.none, in: local)
        }
        return (failed, alreadyHere, false)
    }

    /// True when the recording `folder` is in the staging folder (at its top or in a library folder there).
    static func isStaged(_ folder: URL) -> Bool {
        let parent = folder.deletingLastPathComponent().standardizedFileURL
        let path = staging.standardizedFileURL.path
        return parent.path == path || (FolderMeta.isFolder(parent) && parent.deletingLastPathComponent().standardizedFileURL.path == path)
    }

    /// A recording folder that waits in the staging folder while sync is on: not in iCloud yet
    /// (the library's mark). Read from where the folder is, so it can never be out of date.
    static func isWaiting(_ folder: URL) -> Bool { isOn && isStaged(folder) }

    /// Staging folders that are finished (converted to `.m4a`, `.bandje.json` no longer recording):
    /// left behind by a crash or a failed move.
    static func flushStagingPlan(staging: URL = staging) -> [URL] {
        let fm = FileManager.default
        // At the top, and in library folders (a recording moved into a folder before it reached iCloud).
        let folders = OutputLocation.allRecordingFolders(in: staging)
        return folders.filter { folder in
            let files = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
            return !files.contains { $0.hasSuffix(".caf") } && files.contains { $0.hasSuffix(".m4a") }
                && RecordingMeta.read(from: folder)?.recording != true
        }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// What `flushStaging` did: the folders that moved, and why the others could not (yet).
    struct FlushResult {
        var moved: [(from: URL, to: URL)] = []
        /// One entry per folder that stays in the staging folder for now; nil = iCloud is not there.
        var failed: [Error?] = []
    }

    /// Moves the finished staging folders to the recordings folder: into iCloud when syncing, to the
    /// local recordings folder when sync is off (turned off in the meantime). With sync on but iCloud
    /// not there (signed out, iCloud Drive off) or a move that fails (iCloud full), a folder stays in
    /// the staging folder, where the library shows it (`Library.staging`), and is tried again later
    /// (owner, 2026-11-09). Folders a job writes to (`isBusy`) wait. One flush at a time.
    @MainActor static func flushStaging(isBusy: (URL) -> Bool = { _ in false }) async -> FlushResult {
        var result = FlushResult()
        guard !flushing else { return result }
        flushing = true
        defer { flushing = false }
        let target = OutputLocation.directory
        let on = isOn, active = isActive
        let plan = await Task.detached(priority: .utility) { flushStagingPlan() }.value
        for folder in plan where !isBusy(folder) {
            guard active || !on else {
                result.failed.append(nil)
                continue
            }
            do {
                let destination = try await Task.detached(priority: .userInitiated) {
                    // In a library folder: into the folder of the same name there.
                    var into = target
                    if let name = OutputLocation.folderName(of: folder) {
                        let color = FolderMeta.read(from: folder.deletingLastPathComponent())?.color ?? FolderColor.none
                        into = try OutputLocation.ensureFolder(named: name, color: color, in: target)
                    }
                    let moved = try active ? publish(folder, into: into) : moveLocal(folder, into: into)
                    // The staging folder's library folder goes once it is empty.
                    let parent = folder.deletingLastPathComponent()
                    if FolderMeta.isFolder(parent), LibraryFolders.isEmptyFolder(parent) {
                        try? FileManager.default.removeItem(at: parent)
                    }
                    return moved
                }.value
                result.moved.append((folder, destination))
            } catch {
                appLog.error("icloud: a recording stays in the staging folder for now: \(Diagnostics.code(error))")
                result.failed.append(error)
            }
        }
        return result
    }
    @MainActor private static var flushing = false

    /// Why a recording is not in iCloud yet, in one calm sentence (`error`: what the move said; nil
    /// when it was not tried because iCloud is not there).
    static func pendingReason(_ error: Error?) -> String {
        if FileManager.default.ubiquityIdentityToken == nil {
            return tr("icloud.pending.noAccount", "Deze Mac is niet ingelogd bij iCloud.")
        }
        if container == nil {
            return tr("icloud.pending.noDrive", "iCloud Drive staat uit voor Band·je op deze Mac.")
        }
        let ns = error.map { $0 as NSError }
        if ns?.domain == NSCocoaErrorDomain, ns?.code == NSUbiquitousFileNotUploadedDueToQuotaError || ns?.code == NSFileWriteOutOfSpaceError {
            return tr("icloud.pending.full", "Er is niet genoeg ruimte in iCloud.")
        }
        return tr("icloud.pending.unavailable", "iCloud Drive is nu niet bereikbaar.")
    }
}

/// Whether the recordings in iCloud are missing from the list because iCloud is not reachable while
/// syncing is on (specs/icloud-sync.md, "iCloud niet bereikbaar terwijl synchroniseren aan staat").
/// Decided only after a second look `grace` later (right after login, boot or an account switch
/// macOS can give no container for a moment). Never moves, copies or deletes anything, and the
/// setting stays on. When iCloud comes back (`NSUbiquityIdentityDidChange`) syncing resumes as at
/// launch through `resume`.
@MainActor @Observable
final class ICloudStatus {
    static let shared = ICloudStatus()

    nonisolated static let grace: Duration = .seconds(8)

    /// Confirmed: the setting is on but iCloud is not there.
    private(set) var unreachable = false
    /// `seenKey` when it was confirmed (a count; 0 = nothing is missing).
    private(set) var seen = 0

    /// The app follows the folder as it is now: watcher, staging folder, templates, menu.
    @ObservationIgnored var resume: () async -> Void = {}
    @ObservationIgnored private var recheck: Task<Void, Never>?

    func notice(listEmpty: Bool) -> ICloudSync.Notice {
        ICloudSync.notice(unreachable: unreachable, seen: seen, listEmpty: listEmpty)
    }

    /// After `ICloudSync.prepare()`: reachable (or sync off) clears the state; otherwise a second look
    /// after `grace`, which asks iCloud again.
    func check() {
        guard ICloudSync.isOn, !ICloudSync.isReachableNow else {
            clear()
            return
        }
        guard recheck == nil else { return }
        recheck = Task {
            try? await Task.sleep(for: Self.grace)
            guard !Task.isCancelled else { return }
            recheck = nil
            await ICloudSync.prepare()
            guard ICloudSync.isOn else { return clear() }
            if ICloudSync.isReachableNow {
                // There by now: carry on quietly, as at launch.
                clear()
                appLog.notice("icloud: reachable at the second look, resumed")
                await resume()
            } else {
                unreachable = true
                seen = Prefs.store.integer(forKey: ICloudSync.seenKey)
                appLog.notice("icloud: unreachable confirmed (\(ICloudSync.availability), \(seen) recordings seen before)")
            }
        }
    }

    /// The iCloud account came, went or changed while Band·je runs: look up the container again;
    /// with sync on, the app follows the folder as it is now and the list is read again.
    func identityChanged() async {
        appLog.notice("icloud: account changed, sync \(ICloudSync.isOn ? "on" : "off")")
        await ICloudSync.prepare()
        if ICloudSync.isOn { await resume() }
        check()
    }

    func clear() {
        if unreachable { appLog.notice("icloud: reachable again") }
        recheck?.cancel()
        recheck = nil
        unreachable = false
        seen = 0
    }

    /// Sync turned off: everything is in the local folder again; nothing is missing.
    func syncTurnedOff() {
        clear()
        Prefs.store.removeObject(forKey: ICloudSync.seenKey)
    }

    #if DEBUG
    /// `--selftest-snapshot window --icloud-unreachable`: the confirmed state at once, from the real
    /// setting and container (a local build has no container), for a screenshot of the notice.
    func confirmForSnapshot() {
        unreachable = ICloudSync.isOn && !ICloudSync.isReachableNow
        seen = Prefs.store.integer(forKey: ICloudSync.seenKey)
    }
    #endif
}

extension Notification.Name {
    /// Something changed in the recordings folder (this Mac or another device): the menu and the
    /// window refresh. Coalesced: at most one per 300 ms.
    static let bandjeLibraryChanged = Notification.Name("bandjeLibraryChanged")
    /// iCloud answered (at launch, or again after an account change): Settings show the real state.
    static let bandjeICloudReady = Notification.Name("bandjeICloudReady")
}

/// Watches the recordings folder and posts `.bandjeLibraryChanged`. Syncing: an `NSMetadataQuery`
/// over iCloud Drive › Band·je, which also downloads transcripts, `.bandje.json` and templates right
/// away (audio only when it is played or transcribed). Not syncing: one FSEvents stream on the folder
/// (recursive; no open file per recording, so hundreds of recordings cost nothing).
@MainActor
final class LibraryWatcher {
    static let shared = LibraryWatcher()

    /// True once the metadata query has gathered what is in iCloud (or right away when not syncing):
    /// only then may Bandje create the example templates, so two devices don't both do it.
    private(set) var gathered = false
    private var query: NSMetadataQuery?
    private var stream: FSEventStreamRef?
    private var observers: [NSObjectProtocol] = []
    private var pending: Task<Void, Never>?
    /// The folder to watch; nil = the recordings folder (tests pass their own).
    private var root: URL?

    /// (Re)starts watching the current recordings folder; call after turning sync on or off.
    func start(root: URL? = nil) {
        stop()
        self.root = root
        if root == nil, ICloudSync.isActive {
            let q = NSMetadataQuery()
            q.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
            q.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
            for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: q, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.queryChanged() }
                })
            }
            query = q
            q.start()
        } else {
            gathered = true
            watchFolders()
        }
    }

    func stop() {
        query?.stop()
        query = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        stream = nil
        gathered = false
    }

    /// Posts `.bandjeLibraryChanged` once for a burst of events.
    func changed() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            NotificationCenter.default.post(name: .bandjeLibraryChanged, object: nil)
        }
    }

    private func queryChanged() {
        guard let q = query else { return }
        q.disableUpdates()
        for i in 0..<q.resultCount {
            guard let item = q.result(at: i) as? NSMetadataItem,
                  let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
            let small = ["json", "md", "txt"].contains(url.pathExtension.lowercased()) || url.lastPathComponent == RecordingMeta.fileName
            let status = item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
            if small, status != NSMetadataUbiquitousItemDownloadingStatusCurrent {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
        }
        q.enableUpdates()
        if !gathered {
            gathered = true
            Summaries.seedIfMissing()
        }
        changed()
    }

    private func watchFolders() {
        let dir = root ?? OutputLocation.directory
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<LibraryWatcher>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.changed() }  // the stream runs on the main queue
        }
        guard let stream = FSEventStreamCreate(nil, callback, &context, [dir.path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3,
                                               FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer)) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }
}
