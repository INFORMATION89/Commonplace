import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The window's title is a breadcrumb: folders inside the library, then the note's name.

@MainActor
struct BreadcrumbTests {
    @Test func aNoteAtTheRootShowsJustItsName() {
        let crumb = Breadcrumb(path: "Concrete.md", title: "Concrete")
        #expect(crumb.folders.isEmpty)
        #expect(crumb.full == "Concrete")
        #expect(crumb.folderText { _ in true } == "")
    }

    @Test func aNestedNoteShowsItsPathWithTheNameLast() {
        let crumb = Breadcrumb(path: "Architecture/Material studies/Concrete.md", title: "Concrete")
        #expect(crumb.folders == ["Architecture", "Material studies"])
        #expect(crumb.full == "Architecture › Material studies › Concrete")
    }

    @Test func nothingAboveTheLibraryRootEverAppears() {
        let crumb = Breadcrumb(path: "../../Users/someone/./Notes/Concrete.md", title: "Concrete")
        #expect(crumb.folders == ["Users", "someone", "Notes"])
        #expect(!crumb.full.contains(".."))
        #expect(!crumb.full.contains("/"))
        #expect(Breadcrumb(path: "", title: "").full == AppConfig.untitledName)
    }

    @Test func longPathsGiveWayInTheMiddleAndNeverTouchTheName() {
        let crumb = Breadcrumb(path: "One/Two/Three/Four/Name.md", title: "Name")
        let every = crumb.folderText { _ in true }
        #expect(every == "One › Two › Three › Four › ")
        #expect(crumb.folderText { $0.count <= 20 } == "One › … › Four › ")
        #expect(crumb.folderText { $0.count <= 11 } == "… › Four › ")
        #expect(crumb.folderText { $0.count <= 3 } == "… › ")
        // Even when nothing fits the name is not part of what gives way.
        #expect(crumb.folderText { _ in false } == "… › ")
        #expect(crumb.name == "Name")
    }

    @Test func voiceOverReadsTheWholePathWhateverIsDrawn() {
        let crumb = Breadcrumb(path: "A/B/C/Name.md", title: "Name")
        #expect(crumb.spoken == "A, B, C, Name")
        #expect(crumb.folderText { _ in false } != crumb.full)
    }

    @Test func theOpenNotesBreadcrumbFollowsARenameAndAMoveDoneOutsideTheApp() async {
        let rig = Rig()
        rig.store.add(
            "n", title: "Concrete", in: "Architecture/Material studies", text: "---\nid: n\n---\nBody\n")
        await rig.model.openNote("n")
        #expect(rig.model.openBreadcrumb?.full == "Architecture › Material studies › Concrete")
        // Moved to another folder and renamed outside: the next refresh shows it.
        rig.store.moveOutside("n", to: "Archive/Concrete slab.md")
        await rig.model.refresh()
        #expect(rig.model.openBreadcrumb?.full == "Archive › Concrete slab")
        // Moved to the root.
        rig.store.moveOutside("n", to: "Concrete slab.md")
        await rig.model.refresh()
        #expect(rig.model.openBreadcrumb?.folders.isEmpty == true)
    }

    @Test func renamingInTheAppUpdatesTheBreadcrumb() async {
        let rig = Rig()
        rig.store.add("n", title: "Concrete", in: "Architecture", text: "---\nid: n\n---\nBody\n")
        await rig.model.openNote("n")
        rig.page.typedTitle = "Poured concrete"
        await rig.model.save()
        #expect(rig.model.openBreadcrumb?.name == "Poured concrete")
    }

    @Test func theTitleIsInViewWhenANoteOpensAndAfterEverySwitch() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        #expect(rig.model.titleInView)
        let first = rig.model.openSession!
        rig.model.pageTitleVisible(session: first, visible: false)
        #expect(!rig.model.titleInView)
        rig.model.pageTitleVisible(session: first, visible: true)
        #expect(rig.model.titleInView)
        rig.model.pageTitleVisible(session: first, visible: false)
        await rig.model.openNote("b")
        #expect(rig.model.titleInView, "the new note starts with its title in view")
    }

    @Test func aLateTitleEventFromThePreviousNoteIsIgnored() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        let old = rig.model.openSession!
        await rig.model.openNote("b")
        rig.model.pageTitleVisible(session: old, visible: false)
        #expect(rig.model.titleInView)
        rig.model.pageTitleVisible(session: "not a session", visible: false)
        #expect(rig.model.titleInView)
    }
}
