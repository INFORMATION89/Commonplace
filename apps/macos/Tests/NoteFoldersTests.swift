import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// A note's folders inside the library, shown under its name in the list and the palette.

@MainActor
struct NoteFoldersTests {
    @Test func aNoteAtTheRootHasNoFolders() {
        #expect(NoteFolders(path: "Concrete.md").isEmpty)
        #expect(NoteFolders(path: "").isEmpty)
    }

    @Test func foldersAreTheLibraryRelativePathWithoutTheFile() {
        let folders = NoteFolders(path: "Architecture/Material studies/Concrete.md")
        #expect(folders.names == ["Architecture", "Material studies"])
        #expect(folders.line == "Architecture › Material studies")
    }

    @Test func noPartOfThePathLeavesTheLibrary() {
        let folders = NoteFolders(path: "../../Users/someone/./Notes/Concrete.md")
        #expect(folders.names == ["Users", "someone", "Notes"])
        #expect(!folders.line.contains(".."))
        #expect(!folders.line.contains("/"))
    }

    @Test func theOpenNotesFoldersAndNameFollowARenameAndAMoveDoneOutsideTheApp() async {
        let rig = Rig()
        rig.store.add(
            "n", title: "Concrete", in: "Architecture/Material studies", text: "---\nid: n\n---\nBody\n")
        await rig.model.openNote("n")
        #expect(rig.model.openFolders?.line == "Architecture › Material studies")
        #expect(rig.model.windowTitle == "Concrete")
        // Moved to another folder and renamed outside: the next refresh shows it.
        rig.store.moveOutside("n", to: "Archive/Concrete slab.md")
        await rig.model.refresh()
        #expect(rig.model.openFolders?.line == "Archive")
        #expect(rig.model.windowTitle == "Concrete slab")
        // Moved to the root.
        rig.store.moveOutside("n", to: "Concrete slab.md")
        await rig.model.refresh()
        #expect(rig.model.openFolders?.isEmpty == true)
    }

    @Test func renamingInTheAppUpdatesTheName() async {
        let rig = Rig()
        rig.store.add("n", title: "Concrete", in: "Architecture", text: "---\nid: n\n---\nBody\n")
        await rig.model.openNote("n")
        rig.page.typedTitle = "Poured concrete"
        await rig.model.save()
        #expect(rig.model.windowTitle == "Poured concrete")
    }

    @Test func aNoteWithoutATitleIsCalledUntitled() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.typedTitle = ""
        await rig.model.save()
        #expect(rig.model.windowTitle == AppConfig.untitledName)
    }
}
