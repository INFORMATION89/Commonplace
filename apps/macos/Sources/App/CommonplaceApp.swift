import AppKit
import CommonplaceCore
import SwiftUI

/// A question the app is asking before it acts.
enum Prompt: Equatable {
    case rename
    case delete
    case purge(deletionId: String, title: String)
}

@Observable
@MainActor
final class UIState {
    var prompt: Prompt?
    /// The text of the rename box.
    var newTitle = ""
    var targetID: String?

    func ask(_ action: Prompt, for model: NotesModel?) {
        targetID = model?.openID
        newTitle = model?.openTitle ?? ""
        prompt = action
    }
}

@main
struct CommonplaceApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // A single window: one editor on one set of notes.
        Window("Commonplace", id: "main") {
            Group {
                if let model = delegate.model {
                    ContentView(model: model, ui: delegate.ui)
                } else {
                    ContentUnavailableView(
                        "Your notes could not be opened",
                        systemImage: "exclamationmark.triangle",
                        description: Text("Nothing was changed. Quit and open Commonplace again."))
                }
            }
            .frame(minWidth: DesignTokens.windowMinWidth, minHeight: DesignTokens.windowMinHeight)
        }
        .defaultSize(width: DesignTokens.windowWidth, height: DesignTokens.windowHeight)
        .commands { NoteCommands(model: delegate.model, ui: delegate.ui) }
    }
}

struct NoteCommands: Commands {
    let model: NotesModel?
    let ui: UIState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Note") { model?.newNote() }
                .keyboardShortcut("n")
                .disabled(model == nil)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { model?.save() }
                .keyboardShortcut("s")
                .disabled(model?.openID == nil)
        }
        CommandMenu("Note") {
            Button("Rename…") { ui.ask(.rename, for: model) }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model?.openID == nil)
            Button("Delete…") { ui.ask(.delete, for: model) }
                .disabled(model?.openID == nil)
            Divider()
            Button(model?.showingDeleted == true ? "Show Notes" : "Show Recently Deleted") {
                if model?.showingDeleted == true {
                    model?.hideDeleted()
                } else {
                    model?.showDeleted()
                }
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .disabled(model == nil)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let paths = AppPaths.fromEnvironment()
    let ui = UIState()
    lazy var model: NotesModel? = makeModel()

    private func makeModel() -> NotesModel? {
        do {
            let model = NotesModel(store: try NoteStore(paths: paths))
            model.load()
            return model
        } catch {
            try? CrashLog.write(paths, kind: String(reflecting: type(of: error)), stack: [])
            return nil
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSSetUncaughtExceptionHandler { exception in
            try? CrashLog.write(
                AppPaths.fromEnvironment(), kind: exception.name.rawValue,
                stack: exception.callStackSymbols)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model?.refresh()
    }

    func applicationDidResignActive(_ notification: Notification) {
        model?.save()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.save() == .failed else { return .terminateNow }
        return model.keepRecoveryCopy() ? .terminateNow : .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
