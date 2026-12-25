#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// How the preview tests start and end a preview, and let the page's time to answer run out.

@MainActor
struct Preview {
    let rig: Rig
    let handle: NotesModel.LooksPreview

    init(_ rig: Rig) {
        self.rig = rig
        handle = rig.model.beginLooksPreview()
    }

    var held: Task<Void, Never> { handle.held }

    func end(after sent: @escaping () async -> Void = {}) {
        rig.model.endLooksPreview(handle.id, after: sent)
    }

    static func expire(_ rig: Rig) async { await rig.clock.advance(AppConfig.pageAnswer) }
}
