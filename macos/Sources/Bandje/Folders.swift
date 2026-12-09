import AppKit
import BandjeKit
import SwiftUI

// Library folders in the window (../specs/folders.md 4–6): rows at the top of the list, a folder
// opens in the list (the player stays), Move to Folder, the folder sheet and the two-step delete.

extension FolderColor {
    /// The tint of the folder icon: Finder's tag colours; none is the secondary grey.
    var tint: Color {
        switch self {
        case .none: Color.secondary
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .grey: .gray
        }
    }

    var label: String {
        switch self {
        case .none: tr("folder.color.none", "Geen kleur")
        case .red: tr("folder.color.red", "Rood")
        case .orange: tr("folder.color.orange", "Oranje")
        case .yellow: tr("folder.color.yellow", "Geel")
        case .green: tr("folder.color.green", "Groen")
        case .blue: tr("folder.color.blue", "Blauw")
        case .purple: tr("folder.color.purple", "Paars")
        case .grey: tr("folder.color.grey", "Grijs")
        }
    }
}

/// The folder symbol in its colour. Drawn as a coloured image: the sidebar list repaints a plain
/// symbol's foreground (vibrancy), which would lose the colour.
struct FolderIcon: View {
    let color: FolderColor

    var body: some View {
        if color != .none, let image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(textStyle: .title2).applying(.init(paletteColors: [NSColor(color.tint)]))) {
            Image(nsImage: image)
        } else {
            Image(systemName: "folder.fill").foregroundStyle(Color.secondary)
        }
    }
}

/// A folder in the list: its tinted icon, name and number of recordings.
struct FolderRow: View {
    let folder: LibraryFolder
    let count: Int

    var body: some View {
        HStack(spacing: 10) {
            // Explicit colours: the sidebar list tints labels and icons itself otherwise.
            FolderIcon(color: folder.color)
                .font(.title2)
                .frame(width: 56)
                .accessibilityHidden(true)
            Text(folder.name).font(.headline).lineLimit(1).foregroundStyle(Color.primary)
            Spacer(minLength: 8)
            Text(count, format: .number).monospacedDigit().foregroundStyle(Color.secondary)
            Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(Color.secondary.opacity(0.6))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// "Verplaats naar map" for a recording's menus: the folders, out of the folder, and a new one;
/// with no folders yet, "Maak map…" (it moves the recording into the folder it makes).
struct MoveToFolderMenu: View {
    @Environment(Library.self) private var library
    @Environment(MainWindow.Selection.self) private var selection
    /// One recording, or the ones picked in the list (folders.md 10.6).
    let recordings: [Recording]

    init(recording: Recording) { recordings = [recording] }
    init(recordings: [Recording]) { self.recordings = recordings }

    private var busy: Bool { recordings.contains { library.isBusy($0.folder) } }

    var body: some View {
        if library.folders.isEmpty {
            Button(tr("folder.createFor", "Maak map…")) { selection.newFolder(moving: recordings) }
                .disabled(busy)
        } else {
            Menu(tr("folder.moveTo", "Verplaats naar map")) {
                // Out of the folder, to the start screen: first, on its own (folders.md 10.5).
                if recordings.contains(where: { $0.folderName != nil }) {
                    Button { move(to: nil) } label: { Label(tr("folder.home", "Startscherm"), systemImage: "house") }
                    Divider()
                }
                ForEach(library.folders) { folder in
                    let current = recordings.allSatisfy { folder.name.lowercased() == $0.folderName?.lowercased() }
                    Toggle(folder.name, isOn: Binding(get: { current }, set: { _ in move(to: folder.name) }))
                        .disabled(current)
                }
                Divider()
                Button(tr("folder.new.menu", "Nieuwe map…")) { selection.newFolder(moving: recordings) }
            }
            .disabled(busy)
        }
    }

    private func move(to name: String?) {
        let selection = selection, recordings = recordings
        Task {
            for recording in recordings where recording.folderName?.lowercased() != name?.lowercased() {
                await selection.move(recording, to: name, library: library)
            }
            if recordings.count > 1 { selection.picked = [] }
        }
    }
}

/// New folder / a folder's name and colour.
struct FolderSheet: View {
    var folder: LibraryFolder?
    let save: (String, FolderColor) -> Void
    @State private var name = ""
    @State private var color = FolderColor.none
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Text(folder == nil ? tr("folder.new.title", "Nieuwe map") : tr("folder.edit.title", "Naam en kleur")).font(.headline)
            Image(systemName: "folder.fill")
                .font(.system(size: 56))
                .foregroundStyle(color.tint)
                .accessibilityHidden(true)
            TextField(tr("window.rename.field", "Naam"), text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 280)
                .onSubmit(done)
            HStack(spacing: 8) {
                ForEach(FolderColor.allCases, id: \.self) { c in
                    Button { color = c } label: {
                        ZStack {
                            Circle().fill(c == .none ? AnyShapeStyle(Color.secondary.opacity(0.2)) : AnyShapeStyle(c.tint))
                            if c == .none { Image(systemName: "slash.circle").foregroundStyle(.secondary) }
                        }
                        .frame(width: 24, height: 24)
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(c == color ? 0.7 : 0), lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .help(c.label)
                    .accessibilityLabel(Text(c.label))
                    .accessibilityAddTraits(c == color ? .isSelected : [])
                }
            }
            HStack {
                Button(tr("button.cancel", "Annuleer"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(folder == nil ? tr("folder.create", "Maak") : tr("window.rename.save", "Bewaar"), action: done)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .onAppear {
            name = folder?.name ?? ""
            color = folder?.color ?? FolderColor.none
        }
    }

    private func done() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        save(trimmed, color)
        dismiss()
    }
}

extension MainWindow.Selection {
    func newFolder(moving recordings: [Recording] = []) {
        moveAfterCreate = recordings
        creatingFolder = true
    }

    /// The folder the list shows once `recording` is the open one: its own folder when it was chosen
    /// elsewhere (`follow`), else the list stays at `open` (after a move, folders.md 10.3).
    static func listFolder(showing recording: URL, open: String?, follow: Bool) -> String? {
        follow ? OutputLocation.folderName(of: recording) : open
    }

    /// `open` when a folder of that name (any case) is still there, else nil (the top).
    static func stillOpen(_ open: String?, among names: [String]) -> String? {
        guard let open else { return nil }
        return names.contains { $0.lowercased() == open.lowercased() } ? open : nil
    }

    /// The recordings picked after a click on `url` (`order`: the list as shown). A plain click picks
    /// only it; ⌘ adds or removes it; ⇧ picks the range from `anchor` to it (folders.md 10.6).
    static func pick(_ url: URL, in order: [URL], picked: Set<URL>, anchor: URL?, command: Bool, shift: Bool) -> Set<URL> {
        if shift, let anchor, let a = order.firstIndex(of: anchor), let b = order.firstIndex(of: url) {
            return Set(order[min(a, b)...max(a, b)])
        }
        if command { return picked.symmetricDifference([url]) }
        return [url]
    }

    /// Moves a recording; the open recording stays open at its new place, and keeps playing.
    @MainActor func move(_ recording: Recording, to name: String?, library: Library) async {
        do {
            let moved = try await library.move(recording, toFolder: name)
            Playback.moved(from: recording.folder, to: moved.folder)
            // The list stays where it is (folders.md 10.3): the open recording follows the move
            // without the list opening the folder it went to.
            if folder == recording.folder {
                justMoved = moved.folder
                folder = moved.folder
            }
        } catch {
            folderError = error.localizedDescription
        }
    }
}

/// The folder sheets and the two-step delete, hosted once on the window.
struct FolderActionsHost: ViewModifier {
    @Environment(Library.self) private var library
    @Bindable var selection: MainWindow.Selection

    /// The app's language, for the word to type.
    private var languageCode: String { TranscriptWriter.appLocale.language.languageCode?.identifier ?? "en" }

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $selection.creatingFolder, onDismiss: { selection.moveAfterCreate = [] }) {
                FolderSheet(folder: nil) { name, color in
                    let moving = selection.moveAfterCreate
                    Task {
                        do {
                            let folder = try await library.createFolder(name: name, color: color)
                            for recording in moving { await selection.move(recording, to: folder.name, library: library) }
                        } catch {
                            selection.folderError = error.localizedDescription
                        }
                    }
                }
            }
            .sheet(item: $selection.editingFolder) { folder in
                FolderSheet(folder: folder) { name, color in
                    Task {
                        do {
                            let wasOpen = selection.openFolder?.lowercased() == folder.name.lowercased()
                            if wasOpen { selection.renaming = folder.name }
                            defer { if wasOpen { selection.renaming = nil } }
                            let newName = try await library.renameFolder(folder, to: name, color: color)
                            // Follow the open folder and the open recording to their new place.
                            if wasOpen { selection.followRename(to: newName) }
                            if let open = selection.folder,
                               let moved = Library.followFolderRename(open: open, directories: folder.directories, to: newName) {
                                if moved.standardizedFileURL != open.standardizedFileURL {
                                    Playback.moved(from: open, to: moved)
                                    selection.folder = library.recordings.first { $0.folder.standardizedFileURL == moved.standardizedFileURL }?.folder ?? moved
                                }
                            }
                        } catch {
                            selection.folderError = error.localizedDescription
                        }
                    }
                }
            }
            .sheet(item: $selection.exportingFolder) { folder in FolderExportSheet(folder: folder) }
            // Step 1. An empty folder: this is the only step.
            .alert(tr("folder.delete.title", "Map “%@” verwijderen?", selection.deletingFolder?.name ?? ""),
                   isPresented: Binding(get: { selection.deletingFolder != nil }, set: { if !$0 { selection.deletingFolder = nil } }),
                   presenting: selection.deletingFolder) { folder in
                Button(tr("button.cancel", "Annuleer"), role: .cancel) {}
                if library.recordings(inFolder: folder.name).isEmpty {
                    Button(tr("window.delete.ok", "Zet in prullenmand"), role: .destructive) { delete(folder) }
                } else {
                    Button(tr("folder.delete.next", "Zet in prullenmand…"), role: .destructive) {
                        selection.typedWord = ""
                        Task {
                            try? await Task.sleep(for: .milliseconds(300))  // after the first alert is gone
                            selection.confirmingFolder = folder
                        }
                    }
                }
            } message: { folder in
                let count = library.recordings(inFolder: folder.name).count
                Text(count == 0 ? tr("folder.delete.empty", "De map is leeg.")
                     : count == 1 ? tr("folder.delete.one", "Er staat nog 1 opname in. Die gaat ook naar de prullenmand.")
                     : tr("folder.delete.many", "Er staan nog %@ opnames in. Die gaan allemaal ook naar de prullenmand.", "\(count)"))
            }
            // Step 2: type the word.
            .alert(tr("folder.delete.type", "Typ %@ om te bevestigen", DeleteWord.word(for: languageCode)),
                   isPresented: Binding(get: { selection.confirmingFolder != nil }, set: { if !$0 { selection.confirmingFolder = nil } }),
                   presenting: selection.confirmingFolder) { folder in
                TextField(DeleteWord.word(for: languageCode), text: $selection.typedWord)
                Button(tr("button.cancel", "Annuleer"), role: .cancel) {}
                Button(tr("folder.delete.confirm", "Ja, zet in prullenmand"), role: .destructive) { delete(folder) }
                    .disabled(!DeleteWord.matches(selection.typedWord, languageCode: languageCode))
            } message: { folder in
                Text(ICloudSync.isActive
                     ? tr("folder.delete.icloud", "“%@” en de opnames erin gaan naar de prullenmand, ook op je andere apparaten.", folder.name)
                     : tr("folder.delete.text", "“%@” en de opnames erin gaan naar de prullenmand.", folder.name))
            }
            // Several recordings (folders.md 10.6): step 1, then the typed word as for a folder.
            .alert(tr("window.deleteMany.title", "%@ opnames in de prullenmand zetten?", "\(selection.deletingMany.count)"),
                   isPresented: Binding(get: { !selection.deletingMany.isEmpty }, set: { if !$0 { selection.deletingMany = [] } }),
                   presenting: selection.deletingMany) { recordings in
                Button(tr("button.cancel", "Annuleer"), role: .cancel) {}
                Button(tr("folder.delete.next", "Zet in prullenmand…"), role: .destructive) {
                    selection.typedWord = ""
                    Task {
                        try? await Task.sleep(for: .milliseconds(300))  // after the first alert is gone
                        selection.confirmingMany = recordings
                    }
                }
            } message: { _ in
                Text(ICloudSync.isActive
                     ? tr("window.deleteMany.icloud", "De opnames met transcripten en samenvattingen gaan naar de prullenmand, ook op je andere apparaten.")
                     : tr("window.deleteMany.text", "De opnames met transcripten en samenvattingen gaan naar de prullenmand."))
            }
            .alert(tr("folder.delete.type", "Typ %@ om te bevestigen", DeleteWord.word(for: languageCode)),
                   isPresented: Binding(get: { !selection.confirmingMany.isEmpty }, set: { if !$0 { selection.confirmingMany = [] } }),
                   presenting: selection.confirmingMany) { recordings in
                TextField(DeleteWord.word(for: languageCode), text: $selection.typedWord)
                Button(tr("button.cancel", "Annuleer"), role: .cancel) {}
                Button(tr("folder.delete.confirm", "Ja, zet in prullenmand"), role: .destructive) { delete(recordings) }
                    .disabled(!DeleteWord.matches(selection.typedWord, languageCode: languageCode))
            } message: { recordings in
                Text(tr("window.deleteMany.count", "%@ opnames gaan naar de prullenmand.", "\(recordings.count)"))
            }
            .alert(tr("window.error", "Er ging iets mis"),
                   isPresented: Binding(get: { selection.folderError != nil }, set: { if !$0 { selection.folderError = nil } })) {
                Button("OK") {}
            } message: {
                Text(selection.folderError ?? "")
            }
    }

    private func delete(_ recordings: [Recording]) {
        selection.picked = []
        Task {
            for recording in recordings where !library.isBusy(recording.folder) {
                do {
                    try await library.delete(recording)
                    Playback.removed(recording)  // P9
                    if selection.folder == recording.folder { selection.folder = nil }
                } catch {
                    appLog.error("library: delete failed: \(Diagnostics.code(error))")
                    selection.folderError = error.localizedDescription
                    return
                }
            }
        }
    }

    private func delete(_ folder: LibraryFolder) {
        let inside = library.recordings(inFolder: folder.name)
        Task {
            do {
                try await library.deleteFolder(folder)
                for recording in inside { Playback.removed(recording) }  // P9
                if let open = selection.folder, inside.contains(where: { $0.folder == open }) { selection.folder = nil }
                if selection.openFolder?.lowercased() == folder.name.lowercased() { selection.openFolder = nil }
            } catch {
                appLog.error("library: deleting a folder failed: \(Diagnostics.code(error))")
                selection.folderError = error.localizedDescription
            }
        }
    }
}
