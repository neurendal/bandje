// SPDX-License-Identifier: GPL-3.0-only
import BandjeKit
import SwiftUI

// Library folders in the list (../specs/folders.md 4): rows at the top, a folder opens in the list
// column (the player stays), and the actions on folders.

/// Where the list is: the top, the list of folders (the toolbar button, when folders are hidden
/// from the list), or one folder.
enum ListLevel: Hashable {
    case top, folders, folder(String)

    var folderName: String? { if case .folder(let name) = self { name } else { nil } }
}

extension FolderColor {
    /// The tint of the folder icon: Finder's tag colours; none is the secondary grey.
    var tint: Color {
        switch self {
        case .none: .secondary
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .grey: .gray
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .none: "No Colour"
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .grey: "Grey"
        }
    }
}

/// A folder in the list: its tinted icon, name and number of recordings.
struct FolderRow: View {
    let folder: LibraryFolder
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.title2)
                .foregroundStyle(folder.color.tint)
                .frame(width: 64)
                .accessibilityHidden(true)
            Text(folder.name)
                .font(.headline)
            Spacer(minLength: 8)
            Text(count, format: .number)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("folderRow")
    }
}

// MARK: Actions (../specs/folders.md 5 and 6)

/// The folder sheets and confirmations, shown from the list and from the player alike.
@MainActor @Observable
final class FolderUI {
    /// The New Folder sheet; with recordings, they move into the new folder once made.
    var creating = false
    var moveAfterCreate: [Recording] = []
    /// Deleting several selected recordings (folders.md 10.6): step 1, then the typed word.
    var deletingMany: [Recording] = []
    var confirmingMany: [Recording] = []
    /// Counts finished actions on a selection, so the list can leave Select.
    var manyDone = 0
    var editing: LibraryFolder?
    /// Delete, step 1 (and the only step for an empty folder).
    var deleting: LibraryFolder?
    /// Delete, step 2: type the word.
    var confirming: LibraryFolder?
    var typed = ""
    var exporting: LibraryFolder?
    var error: String?

    func newFolder(moving recordings: [Recording] = []) {
        moveAfterCreate = recordings
        creating = true
    }
}

/// "Move to Folder" for a recording's menus: the folders, out of the folder, and a new one; with no
/// folders yet, "Create Folder…" (it moves the recording into the folder it makes).
struct MoveToFolderMenu: View {
    @Environment(Library.self) private var library
    @Environment(FolderUI.self) private var ui
    /// One recording, or the ones selected in the list (folders.md 10.6).
    let recordings: [Recording]

    init(recording: Recording) { recordings = [recording] }
    init(recordings: [Recording]) { self.recordings = recordings }

    var body: some View {
        if library.folders.isEmpty {
            Button("Create Folder…", systemImage: "folder.badge.plus") { ui.newFolder(moving: recordings) }
                .accessibilityIdentifier("createFolderForRecording")
        } else {
            Menu {
                // Out of the folder, to the start screen: first, on its own (folders.md 10.5).
                if recordings.contains(where: { $0.folderName != nil }) {
                    Button("Home", systemImage: "house") { move(to: nil) }
                        .accessibilityIdentifier("moveOutOfFolder")
                    Divider()
                }
                ForEach(library.folders) { folder in
                    let current = recordings.allSatisfy { folder.name.lowercased() == $0.folderName?.lowercased() }
                    Button(folder.name, systemImage: current ? "checkmark" : "folder") { move(to: folder.name) }
                        .disabled(current)
                }
                Divider()
                Button("New Folder…", systemImage: "folder.badge.plus") { ui.newFolder(moving: recordings) }
            } label: {
                Label("Move to Folder", systemImage: "folder")
            }
            .accessibilityIdentifier("moveToFolder")
        }
    }

    private func move(to name: String?) {
        let recordings = recordings
        Task {
            do {
                for recording in recordings where recording.folderName?.lowercased() != name?.lowercased() {
                    try await library.move(recording, toFolder: name)
                }
            } catch {
                ui.error = error.localizedDescription
            }
            if recordings.count > 1 { ui.manyDone += 1 }
        }
    }
}

/// New Folder / a folder's name and colour.
struct FolderSheet: View {
    var folder: LibraryFolder?
    let save: (String, FolderColor) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = FolderColor.none
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(color.tint)
                    .animation(.smooth, value: color)
                    .accessibilityHidden(true)
                TextField("Name", text: $name)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(done)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityIdentifier("folderNameField")
                HStack(spacing: 8) {
                    ForEach(FolderColor.allCases, id: \.self) { option in
                        Button {
                            color = option
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(option == .none ? AnyShapeStyle(Color(uiColor: .tertiarySystemFill)) : AnyShapeStyle(option.tint))
                                if option == .none {
                                    Image(systemName: "slash.circle").foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 30, height: 30)
                            .overlay {
                                if option == color {
                                    Circle().strokeBorder(.background, lineWidth: 3)
                                    Circle().strokeBorder(option == .none ? Color.secondary : option.tint, lineWidth: 1.5).padding(-3)
                                }
                            }
                            .frame(width: 38, height: 38)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(option.label))
                        .accessibilityAddTraits(option == color ? .isSelected : [])
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .navigationTitle(folder == nil ? "New Folder" : "Name and Colour")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(folder == nil ? "Create" : "Save", action: done)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("saveFolder")
                }
            }
        }
        .presentationDetents([.height(340)])
        .onAppear {
            name = folder?.name ?? ""
            color = folder?.color ?? .none
            focused = true
        }
    }

    private func done() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        save(name.trimmingCharacters(in: .whitespaces), color)
        dismiss()
    }
}

/// Hosts the folder sheets and the two-step delete (once, on the split view).
struct FolderActionsHost: ViewModifier {
    @Environment(Library.self) private var library
    @Bindable var ui: FolderUI

    /// The app's language, for the word to type.
    private var languageCode: String { Bundle.main.preferredLocalizations.first ?? "en" }

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $ui.creating, onDismiss: { ui.moveAfterCreate = [] }) {
                FolderSheet(folder: nil) { name, color in
                    let moving = ui.moveAfterCreate
                    Task {
                        do {
                            let folder = try await library.createFolder(name: name, color: color)
                            for recording in moving { try await library.move(recording, toFolder: folder.name) }
                            if moving.count > 1 { ui.manyDone += 1 }
                        } catch {
                            ui.error = error.localizedDescription
                        }
                    }
                }
            }
            .sheet(item: $ui.editing) { folder in
                FolderSheet(folder: folder) { name, color in
                    Task {
                        do { try await library.renameFolder(folder, to: name, color: color) } catch { ui.error = error.localizedDescription }
                    }
                }
            }
            .sheet(item: $ui.exporting) { folder in FolderExportSheet(folder: folder) }
            // Step 1. An empty folder: this is the only step.
            .alert(Text("Delete the folder “\(ui.deleting?.name ?? "")”?"),
                   isPresented: Binding(get: { ui.deleting != nil }, set: { if !$0 { ui.deleting = nil } }),
                   presenting: ui.deleting) { folder in
                Button("Cancel", role: .cancel) {}
                if library.recordings(inFolder: folder.name).isEmpty {
                    Button("Delete", role: .destructive) { delete(folder) }
                } else {
                    Button("Delete…", role: .destructive) {
                        ui.typed = ""
                        Task {
                            try? await Task.sleep(for: .milliseconds(350))  // after the first alert is gone
                            ui.confirming = folder
                        }
                    }
                    .accessibilityIdentifier("deleteFolderStep1")
                }
            } message: { folder in
                let count = library.recordings(inFolder: folder.name).count
                if count == 0 {
                    Text("The folder is empty.")
                } else {
                    Text("It still holds \(count) recordings. They will all be deleted too.")
                }
            }
            // Step 2: type the word.
            .alert(Text("Type \(DeleteWord.word(for: languageCode)) to confirm"),
                   isPresented: Binding(get: { ui.confirming != nil }, set: { if !$0 { ui.confirming = nil } }),
                   presenting: ui.confirming) { folder in
                TextField(DeleteWord.word(for: languageCode), text: $ui.typed)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("deleteWordField")
                Button("Cancel", role: .cancel) {}
                Button("Yes, delete", role: .destructive) { delete(folder) }
                    .disabled(!DeleteWord.matches(ui.typed, languageCode: languageCode))
                    .accessibilityIdentifier("deleteFolderConfirm")
            } message: { folder in
                if folder.directories.contains(where: Storage.isInCloud) {
                    Text("“\(folder.name)” and its recordings will be deleted from iCloud and from all your devices.")
                } else {
                    Text("“\(folder.name)” and its recordings will be removed from this \(Device.name).")
                }
            }
            // Several selected recordings (folders.md 10.6): step 1, then the typed word.
            .alert(Text("Delete \(ui.deletingMany.count) recordings?"),
                   isPresented: Binding(get: { !ui.deletingMany.isEmpty }, set: { if !$0 { ui.deletingMany = [] } }),
                   presenting: ui.deletingMany) { recordings in
                Button("Cancel", role: .cancel) {}
                Button("Delete…", role: .destructive) {
                    ui.typed = ""
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))  // after the first alert is gone
                        ui.confirmingMany = recordings
                    }
                }
                .accessibilityIdentifier("deleteManyStep1")
            } message: { recordings in
                if recordings.contains(where: { Storage.isInCloud($0.folder) }) {
                    Text("The recordings and their transcripts will be deleted from iCloud and from all your devices.")
                } else {
                    Text("The recordings and their transcripts will be removed from this \(Device.name).")
                }
            }
            .alert(Text("Type \(DeleteWord.word(for: languageCode)) to confirm"),
                   isPresented: Binding(get: { !ui.confirmingMany.isEmpty }, set: { if !$0 { ui.confirmingMany = [] } }),
                   presenting: ui.confirmingMany) { recordings in
                TextField(DeleteWord.word(for: languageCode), text: $ui.typed)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("deleteWordField")
                Button("Cancel", role: .cancel) {}
                Button("Yes, delete", role: .destructive) { delete(recordings) }
                    .disabled(!DeleteWord.matches(ui.typed, languageCode: languageCode))
                    .accessibilityIdentifier("deleteManyConfirm")
            } message: { recordings in
                Text("\(recordings.count) recordings will be deleted.")
            }
            .alert("Something went wrong", isPresented: Binding(get: { ui.error != nil }, set: { if !$0 { ui.error = nil } })) {
                Button("OK") {}
            } message: {
                Text(ui.error ?? "")
            }
    }

    private func delete(_ recordings: [Recording]) {
        Task {
            // As a single delete: Library.delete cancels a running job of that recording first.
            for recording in recordings {
                do { try await library.delete(recording) } catch { ui.error = error.localizedDescription; break }
            }
            ui.manyDone += 1
        }
    }

    private func delete(_ folder: LibraryFolder) {
        Task {
            do { try await library.deleteFolder(folder) } catch { ui.error = error.localizedDescription }
        }
    }
}
