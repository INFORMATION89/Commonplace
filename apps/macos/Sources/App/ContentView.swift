import CommonplaceCore
import SwiftUI

struct ContentView: View {
    let model: NotesModel
    @Bindable var ui: UIState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationSplitView {
            Group {
                if model.showingDeleted {
                    DeletedList(model: model, ui: ui)
                } else {
                    NoteList(model: model)
                }
            }
            .navigationSplitViewColumnWidth(
                min: DesignTokens.listMinWidth, ideal: DesignTokens.listIdealWidth,
                max: DesignTokens.listMaxWidth)
        } detail: {
            VStack(spacing: 0) {
                if let notice = model.notice {
                    NoticeBanner(notice: notice, model: model)
                        .transition(.opacity)
                }
                if model.openID != nil {
                    EditorView(model: model, revision: model.replacements)
                        .id(model.replacements)
                } else {
                    ContentUnavailableView(
                        model.showingDeleted ? "Recently Deleted" : "No Note Open",
                        systemImage: model.showingDeleted ? "trash" : "note.text",
                        description: Text(
                            model.showingDeleted
                                ? "Restore a note from the list, or delete it permanently."
                                : "Choose a note or press ⌘N."))
                }
            }
            .animation(reduceMotion ? nil : DesignTokens.noticeAnimation, value: model.notice)
        }
        .navigationTitle(model.openID == nil ? "Commonplace" : model.openTitle)
        .navigationSubtitle(model.stateText)
        .toolbar { toolbar }
        .alert("Rename Note", isPresented: asking(.rename)) {
            TextField("Title", text: $ui.newTitle)
            Button("Rename") { if ui.targetID == model.openID { model.rename(to: ui.newTitle) } }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete “\(model.openTitle)”?", isPresented: asking(.delete)) {
            Button("Delete", role: .destructive) { if ui.targetID == model.openID { model.delete() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The note moves to Recently Deleted, where you can restore it.")
        }
        .confirmationDialog("Delete permanently?", isPresented: askingPurge) {
            if case .purge(let deletionId, _) = ui.prompt {
                Button("Delete Permanently", role: .destructive) { model.purge(deletionId) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if case .purge(_, let title) = ui.prompt {
                Text("“\(title)” cannot be brought back.")
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("New Note", systemImage: "square.and.pencil") { model.newNote() }
                .help("New Note (⌘N)")
                .accessibilityIdentifier("newNote")
            Button("Rename", systemImage: "pencil") { ui.ask(.rename, for: model) }
                .help("Rename (⇧⌘R)")
                .disabled(model.openID == nil)
            Button("Delete", systemImage: "trash") { ui.ask(.delete, for: model) }
                .help("Move to Recently Deleted")
                .disabled(model.openID == nil)
            Toggle(
                "Recently Deleted", systemImage: "clock.arrow.circlepath",
                isOn: Binding(
                    get: { model.showingDeleted },
                    set: { $0 ? model.showDeleted() : model.hideDeleted() })
            )
            .help("Recently Deleted (⇧⌘D)")
        }
    }

    private func asking(_ prompt: Prompt) -> Binding<Bool> {
        Binding(
            get: { ui.prompt == prompt && ui.targetID == model.openID },
            set: { if !$0 && ui.prompt == prompt { ui.prompt = nil } })
    }

    private var askingPurge: Binding<Bool> {
        Binding(
            get: { if case .purge = ui.prompt { true } else { false } },
            set: { if !$0 { ui.prompt = nil } })
    }
}

struct NoticeBanner: View {
    let notice: Notice
    let model: NotesModel

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.spacing) {
            Image(systemName: notice.kind == .error ? "xmark.octagon" : "exclamationmark.triangle")
                .foregroundStyle(notice.kind == .error ? Color.red : Color.orange)
                .accessibilityLabel(notice.kind == .error ? "Error" : "Warning")
            VStack(alignment: .leading, spacing: DesignTokens.spacingSmall) {
                Text(notice.title).font(.headline)
                Text(notice.message).textSelection(.enabled)
            }
            Spacer()
            if model.state == .failed {
                Button("Try Again") { model.save() }
            }
            Button("Dismiss") { model.dismissNotice() }
        }
        .padding(DesignTokens.spacingLarge)
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notice")
    }
}
