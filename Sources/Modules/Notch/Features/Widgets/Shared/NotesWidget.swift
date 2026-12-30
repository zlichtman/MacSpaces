import SwiftUI

/// A note's other versions, in the widget's popover and the Notes page's menu; nothing when it has none.
/// `prepare` saves the editor first, since restoring replaces what it shows.
struct NoteVersionsMenu: View {
    let note: StoredNote
    let service: NotesService
    let prepare: () -> Bool
    let restored: () -> Void

    var body: some View {
        if !note.conflicts.isEmpty {
            NookMenu {
                NoteVersionRows(note: note, service: service, prepare: prepare, restored: restored)
            } label: {
                Text("Other versions (\(note.conflicts.count))")
            }
            .buttonStyle(WidgetChipStyle(height: 24))
        }
    }
}

/// The rows of a note's other versions, for a `NookMenu`.
struct NoteVersionRows: View {
    let note: StoredNote
    let service: NotesService
    /// Saves the draft now; a failed save leaves it as typed, with the error on the page.
    let prepare: () -> Bool
    let restored: () -> Void

    var body: some View {
        if !note.conflicts.isEmpty {
            NookMenuHeading("Other versions (\(note.conflicts.count))")
            ForEach(note.conflicts) { revision in
                NookMenuRow(label(revision)) {
                    guard prepare() else { return }
                    service.restoreVersion(note: note.id, revision: revision.id)
                    restored()
                }
            }
        }
    }

    private func label(_ revision: NoteRevision) -> String {
        let line = revision.text.prefix(200).split(whereSeparator: \.isNewline).joined(separator: " ").prefix(55)
        return (revision.deleted ? "Deleted: " : "") + (line.isEmpty ? "Empty note" : String(line))
    }
}

/// Multiple local notes. The legacy scratchpad is migrated once without deleting its saved value.
struct NotesWidget: View {
    var compact = false
    @ObservedObject private var service = AppServices.shared.notes
    @State private var editing = false
    @State private var draft: NoteDraft?
    @State private var showDeleted = false

    var body: some View {
        tileContent
        .nookPopover(isPresented: $editing, arrowEdge: .top) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading) {
                    HStack {
                        Text("Notes").font(.headline)
                        Spacer()
                        Button { openEditor() } label: { Image(systemName: "plus") }.help("New note")
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(service.notes.filter { $0.current.deleted == showDeleted }) { note in
                                Button {
                                    openEditor(note.id)
                                } label: {
                                    Text(note.title.isEmpty ? "Untitled note" : note.title).lineLimit(2)
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(6)
                                        .background(draft?.id == note.id ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 6))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Button(showDeleted ? "Show notes" : "Recently deleted") {
                        let target = !showDeleted
                        if saveDraft() { draft = nil; showDeleted = target }
                    }.font(.caption)
                }.frame(width: 135)
                VStack(alignment: .leading, spacing: 8) {
                    if let draft {
                        TextEditor(text: draftText).font(.system(size: 12)).frame(width: 280, height: 170)
                            .disabled(draft.deleted)
                            .id(draft.id)
                        HStack {
                            if draft.deleted {
                                Button("Restore") {
                                    if service.restore(draft.id) { loadDraft(draft.id) }
                                }
                            } else {
                                Button("Save") { _ = saveDraft() }
                                Button("Delete", role: .destructive) {
                                    guard service.trash(draft.id, text: draft.text, base: draft.base) else { return }
                                    // A stale deletion becomes another version. Keep the newer note open.
                                    if let current = service.draft(of: draft.id), !current.deleted {
                                        self.draft = current
                                    } else {
                                        self.draft = nil
                                    }
                                }
                            }
                        }
                    } else { Text("Choose a note or create one.").frame(width: 280, height: 170) }
                    if let note = service.notes.first(where: { $0.id == draft?.id }) {
                        NoteVersionsMenu(note: note, service: service, prepare: saveDraft) {
                            loadDraft(note.id)
                        }
                    }
                    if let error = service.error { Text(error).font(.caption).foregroundStyle(.red) }
                }
            }.padding(12)
            .onChange(of: service.notes) { _ in
                if let draft, !draft.isDirty { loadDraft(draft.id) }
            }
            .onDisappear { _ = saveDraft() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in _ = saveDraft() }
        }
    }
    /// Recent notes as tappable cards, plus a one-click new note.
    @ViewBuilder
    private var tileContent: some View {
        let notes = service.active.filter { !$0.current.text.isEmpty }
        VStack(alignment: .leading, spacing: 5) {
            if notes.isEmpty {
                Button { openEditor() } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "square.and.pencil").font(.system(size: 16))
                        Text("Write a note").font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                ForEach(notes.prefix(compact ? 1 : 2)) { note in
                    Button { openEditor(note.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(note.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                            if !compact {
                                Text(preview(of: note)).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(7)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                HStack {
                    if !compact {
                        Text("\(notes.count) note\(notes.count == 1 ? "" : "s")").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { openEditor() } label: { Label("New", systemImage: "plus") }
                        .buttonStyle(WidgetChipStyle(height: 20)).help("New note")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, compact ? 6 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func preview(of note: StoredNote) -> String {
        note.current.text.split(separator: "\n").dropFirst().joined(separator: " ")
    }

    private var draftText: Binding<String> {
        Binding(get: { draft?.text ?? "" }, set: { draft?.text = $0 })
    }

    private func openEditor(_ id: UUID? = nil) {
        // Reopening after a failed dismissal save must keep the unsaved draft visible.
        if saveDraft(), let id = id ?? service.blankNote() { loadDraft(id) }
        editing = true
    }
    private func loadDraft(_ id: UUID) {
        draft = service.draft(of: id)
        showDeleted = draft?.deleted ?? false
    }
    private func saveDraft() -> Bool {
        guard var saving = draft else { return true }
        guard service.commit(&saving) else { return false }
        draft = saving
        showDeleted = saving.deleted
        return true
    }
}
