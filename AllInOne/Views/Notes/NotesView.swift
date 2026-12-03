import SwiftUI
import SwiftData

struct NotesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \NoteItem.updatedAt, order: .reverse) private var notes: [NoteItem]
    @State private var search = ""

    private var filtered: [NoteItem] {
        let q = search.trimmingCharacters(in: .whitespaces)
        let base = q.isEmpty ? notes : notes.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.body.localizedCaseInsensitiveContains(q)
        }
        return base.sorted { ($0.isPinned ? 1 : 0, $0.updatedAt) > ($1.isPinned ? 1 : 0, $1.updatedAt) }
    }

    var body: some View {
        Group {
            if notes.isEmpty {
                EmptyStateView(icon: "note.text", title: "لا توجد ملاحظات", message: "اضغط + لكتابة أول ملاحظة")
            } else {
                List {
                    ForEach(filtered) { note in
                        NavigationLink {
                            NoteEditorView(note: note)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    if note.isPinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(.orange) }
                                    Text(note.title.isEmpty ? "بدون عنوان" : note.title).font(.headline).lineLimit(1)
                                }
                                Text(note.body.isEmpty ? "لا يوجد نص" : note.body)
                                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                                Text(Fmt.dateTime(note.updatedAt)).font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                note.isPinned.toggle()
                            } label: {
                                Label(note.isPinned ? "إلغاء التثبيت" : "تثبيت", systemImage: "pin")
                            }
                            .tint(.orange)
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(filtered[i]) }
                    }
                }
                .overlay {
                    if filtered.isEmpty && !search.isEmpty {
                        ContentUnavailableView.search(text: search)
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "بحث في الملاحظات")
        .navigationTitle("الملاحظات")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    let note = NoteItem()
                    context.insert(note)
                    newNote = note
                } label: { Image(systemName: "square.and.pencil") }
            }
        }
        .navigationDestination(item: $newNote) { NoteEditorView(note: $0) }
    }

    @State private var newNote: NoteItem?
}

struct NoteEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var note: NoteItem
    @FocusState private var bodyFocused: Bool
    @State private var deleted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("العنوان", text: $note.title)
                .font(.title2.bold())
                .padding(.horizontal)
            Text(Fmt.dateTime(note.updatedAt)).font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            TextEditor(text: $note.body)
                .focused($bodyFocused)
                .padding(.horizontal, 12)
                .scrollContentBackground(.hidden)
        }
        .padding(.top)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: note.title) { _, _ in note.updatedAt = Date() }
        .onChange(of: note.body) { _, _ in note.updatedAt = Date() }
        .onAppear { if note.title.isEmpty && note.body.isEmpty { bodyFocused = true } }
        .onDisappear {
            // حذف الملاحظة الفارغة تلقائياً
            if !deleted && note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                note.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                context.delete(note)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { note.isPinned.toggle() } label: {
                        Label(note.isPinned ? "إلغاء التثبيت" : "تثبيت", systemImage: "pin")
                    }
                    ShareLink(item: "\(note.title)\n\n\(note.body)") { Label("مشاركة", systemImage: "square.and.arrow.up") }
                    Button(role: .destructive) {
                        deleted = true
                        context.delete(note)
                        dismiss()
                    } label: { Label("حذف", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
    }
}
