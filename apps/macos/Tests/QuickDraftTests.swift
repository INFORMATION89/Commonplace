import CommonplaceCore
import Foundation
import Testing

@testable import CommonplaceNotes

@MainActor struct QuickDraftTests {
    private func setup() -> (FakeStore, QuickDraftStore) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)")
        return (FakeStore(), QuickDraftStore(folder: folder))
    }

    @Test func aCaptureNeverTypedInMakesNothing() throws {
        let (store, drafts) = setup()
        let capture = QuickCapture(store: store, drafts: drafts)
        try capture.type("")
        try capture.save()
        #expect(store.notes.isEmpty && drafts.all().isEmpty)
    }

    @Test func textIsKeptUntilSavedAndRetryReusesTheNote() throws {
        let (store, drafts) = setup()
        let capture = QuickCapture(store: store, drafts: drafts)
        try capture.type("Ask Emi")
        #expect(store.notes.isEmpty && drafts.all().map(\.body) == ["Ask Emi"])
        store.failing = ["save"]
        #expect(throws: (any Error).self) { try capture.save() }
        // After a restart the same text and note come back.
        let restored = QuickCapture(store: store, drafts: drafts, restoring: drafts.all().first)
        try restored.save()
        #expect(store.notes.count == 1 && drafts.all().isEmpty)
        #expect(store.notes.values.first?.text.hasSuffix("---\nAsk Emi") == true)
        try restored.type("")
        try restored.save()
        #expect(store.notes.count == 1)
    }

    /// The one gap: a crash after the note was made and before the draft recorded it. Nothing typed is lost; the
    /// first, empty note stays.
    @Test func aCrashWhileMakingTheNoteLeavesAtMostAnEmptyOne() throws {
        let (store, drafts) = setup()
        _ = try store.create(title: nil, folder: "")
        try drafts.keep(QuickDraft(body: "Ask Emi"))
        try QuickCapture(store: store, drafts: drafts, restoring: drafts.all().first).save()
        #expect(store.notes.count == 2)
        #expect(store.notes.values.filter { $0.text.hasSuffix("Ask Emi") }.count == 1)
    }

    @Test func aChangeElsewhereIsNeverOverwritten() throws {
        let (store, drafts) = setup()
        let capture = QuickCapture(store: store, drafts: drafts)
        try capture.type("one")
        try capture.save()
        let id = try #require(capture.draft.noteID)
        store.changeOutside(id, text: "theirs")
        try capture.type("mine")
        try capture.save()
        #expect(store.notes[id]?.text == "theirs" && capture.draft.noteID != id)
        #expect(store.notes.count == 2)
        let copy = try #require(capture.draft.noteID)
        try capture.type("mine again")
        try capture.save()
        #expect(store.notes[copy]?.text == "---\nid: \(copy)\n---\nmine again" && store.notes[id]?.text == "theirs")
        store.removeOutside(copy)
        try capture.type("mine still")
        #expect(throws: (any Error).self) { try capture.save() }
        try capture.save()
        #expect(store.notes.values.contains { $0.text.hasSuffix("mine still") })
    }
}
