import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The command palette's ranking, its commands and its recent notes (no window needed).

struct PaletteTests {
    private func hit(_ id: String, _ title: String) -> NoteHit {
        NoteHit(
            meta: NoteMeta(id: id, path: "\(title).md", title: title, modifiedMs: 0, hasStableId: true),
            preview: "")
    }

    private func command(_ title: String, menu: String = "File", enabled: Bool = true) -> PaletteCommand {
        PaletteCommand(
            id: menu + "/" + title, title: title, menu: menu, shortcut: "", symbol: nil, isEnabled: enabled)
    }

    @Test func titleMatchesComeBeforeTextMatches() {
        // The core lists notes newest first, whatever the reason they match.
        let found = [hit("1", "Shopping"), hit("2", "Garden notes"), hit("3", "Garden")]
        let ranked = PaletteRanking.rankNotes("garden", found).map(\.hit.meta.id)
        // "Garden" is the same text, "Garden notes" starts with it, "Shopping" only holds it in its text.
        #expect(ranked == ["3", "2", "1"])
    }

    @Test func sameLevelKeepsTheCoreOrder() {
        let ranked = PaletteRanking.rankNotes("trip", [hit("a", "Trip one"), hit("b", "Trip two")]).map(
            \.hit.meta.id)
        #expect(ranked == ["a", "b"])
    }

    @Test func accentsAndCaseDoNotMatter() {
        #expect(PaletteRanking.score(PaletteRanking.words("CAFE"), in: "Café") == 0)
        #expect(PaletteRanking.score(PaletteRanking.words("notes garden"), in: "Garden notes") == 2)
        #expect(PaletteRanking.score(PaletteRanking.words("zebra"), in: "Garden notes") == nil)
    }

    @Test func aDisabledCommandNeverShows() {
        let commands = [command("New Note"), command("Delete Note", enabled: false), command("Pin Note")]
        #expect(PaletteRanking.available(commands).map(\.title) == ["New Note", "Pin Note"])
        let typed = PaletteRanking.rankCommands("note", commands).map(\.command.title)
        #expect(!typed.contains("Delete Note"))
        let empty = PaletteRanking.suggestions(recent: [], commands: commands, commandLimit: 5)
        #expect(empty.flatMap(\.items).count == 2)
        // It returns the moment the menu says it can be used.
        let back = [command("New Note"), command("Delete Note"), command("Pin Note")]
        #expect(PaletteRanking.rankCommands("delete", back).map(\.command.title) == ["Delete Note"])
    }

    @Test func aCommandIsFoundByItsMenuToo() {
        let commands = [
            command("Hide Interface", menu: "View › Focus"), command("Hide Sidebar", menu: "View"),
        ]
        #expect(PaletteRanking.rankCommands("focus", commands).map(\.command.title) == ["Hide Interface"])
        // A name match ranks above a menu match.
        #expect(
            PaletteRanking.rankCommands("hide", commands).map(\.command.title) == [
                "Hide Interface", "Hide Sidebar",
            ])
    }

    @Test func theBestMatchIsFirstAndSectionsAreOrderedByIt() {
        let notes = [hit("1", "Pin recipes")]
        let commands = [command("Pin Note"), command("Pin Note Elsewhere")]
        // The command "Pin Note" starts with the words and the note too; the note wins the tie by being listed first.
        let tie = PaletteRanking.results(
            query: "pin", notes: notes, commands: commands, noteLimit: 6, commandLimit: 6)
        #expect(tie.map(\.title) == ["Notes", "Commands"])
        // A command that is exactly what was typed goes above a note that only starts with it.
        let exact = PaletteRanking.results(
            query: "pin note", notes: [hit("1", "Pin notes")], commands: commands, noteLimit: 6,
            commandLimit: 6)
        #expect(exact.first?.title == "Commands")
        #expect(exact.first?.items.first == .command(commands[0]))
        // Text-only matches never lead.
        let body = PaletteRanking.results(
            query: "pin", notes: [hit("2", "Groceries")], commands: commands, noteLimit: 6, commandLimit: 6)
        #expect(body.first?.title == "Commands")
    }

    @Test func limitsApply() {
        let notes = (0..<10).map { hit("\($0)", "Note \($0)") }
        let sections = PaletteRanking.results(
            query: "note", notes: notes, commands: [], noteLimit: 4, commandLimit: 4)
        #expect(sections.first?.items.count == 4)
    }

    @Test func emptyFieldShowsRecentThenSuggested() {
        let sections = PaletteRanking.suggestions(
            recent: [hit("1", "A")], commands: [command("New Note"), command("Rename Note", enabled: false)],
            commandLimit: 5)
        #expect(sections.map(\.title) == ["Recent", "Suggested"])
        #expect(sections[1].items.count == 1)
        #expect(PaletteRanking.suggestions(recent: [], commands: [], commandLimit: 5).isEmpty)
    }

    @Test func recentNotesAreNewestFirstAndNeverRepeat() {
        var recent = RecentNotes(limit: 3)
        for id in ["a", "b", "c", "a"] { recent.opened(id) }
        #expect(recent.ids == ["a", "c", "b"])
        // Opening the note already at the front changes nothing.
        recent.opened("a")
        #expect(recent.ids == ["a", "c", "b"])
    }

    @Test func recentNotesSkipNotesThatAreGoneAndFillFromTheNewest() {
        var recent = RecentNotes(limit: 3)
        for id in ["a", "b", "gone"] { recent.opened(id) }
        let library = [hit("n1", "N1"), hit("a", "A"), hit("b", "B"), hit("n2", "N2")]
        // Opened order first (b was opened after a), then the library's newest to fill the third place.
        #expect(recent.hits(in: library).map(\.meta.id) == ["b", "a", "n1"])
        #expect(RecentNotes(limit: 2).hits(in: library).map(\.meta.id) == ["n1", "a"])
        recent.forget("b")
        #expect(recent.ids == ["gone", "a"])
    }
}

@Suite struct SwipeActionTests {
    @Test func theDefaultKeepsDeleteFirstThenPin() {
        #expect(SwipeActions.parse(AppConfig.swipeDefaults.trailing) == [.delete, .pin])
        #expect(SwipeActions.parse(AppConfig.swipeDefaults.leading).isEmpty)
    }

    @Test func aChoiceReplacesItsSlotAndNeverRepeats() {
        var stored = AppConfig.swipeDefaults.trailing
        stored = SwipeActions.setting(stored, slot: 0, to: .pin)
        #expect(SwipeActions.parse(stored) == [.pin])
        stored = SwipeActions.setting(stored, slot: 1, to: .rename)
        #expect(SwipeActions.parse(stored) == [.pin, .rename])
        stored = SwipeActions.setting(stored, slot: 1, to: nil)
        #expect(SwipeActions.parse(stored) == [.pin])
    }

    @Test func unknownWordsAndExtrasAreIgnored() {
        #expect(SwipeActions.parse("fly,delete,delete,pin,rename") == [.delete, .pin])
    }
}

@Suite struct SwipeLogicTests {
    let reach = SwipeReach(leading: 0, trailing: 160)
    let width: CGFloat = 400

    @Test func theRowFollowsTheFingersUpToTheButtonsThenIsPulledBack() {
        #expect(SwipeLogic.shown(offset: -100, reach: reach) == -100)
        let past = SwipeLogic.shown(offset: -260, reach: reach)
        #expect(past < -160 && past > -260)
        #expect(SwipeLogic.shown(offset: 0, reach: reach) == 0)
    }

    @Test func aSideWithoutButtonsOnlyGivesALittle() {
        #expect(abs(SwipeLogic.shown(offset: 300, reach: reach)) <= AppConfig.swipe.emptyGive)
        #expect(SwipeLogic.settle(offset: 300, velocity: 2000, reach: reach, rowWidth: width) == .rest)
    }

    @Test func releasingPastTheThresholdOpensAndBeforeItClosesWithoutAHardFlick() {
        let open = reach.trailing * AppConfig.swipe.openFraction
        #expect(
            SwipeLogic.settle(offset: -(open + 1), velocity: 0, reach: reach, rowWidth: width)
                == .open(.trailing))
        #expect(SwipeLogic.settle(offset: -(open - 1), velocity: 0, reach: reach, rowWidth: width) == .rest)
    }

    @Test func aShortQuickSwipeOpensAndAQuickSwipeBackCloses() {
        #expect(
            SwipeLogic.settle(offset: -30, velocity: -900, reach: reach, rowWidth: width) == .open(.trailing))
        #expect(
            SwipeLogic.settle(offset: -reach.trailing, velocity: 900, reach: reach, rowWidth: width) == .rest)
    }

    @Test func goingAllTheWayRunsTheFirstAction() {
        #expect(
            SwipeLogic.settle(
                offset: -(width * AppConfig.swipe.fullFraction), velocity: 0, reach: reach, rowWidth: width)
                == .full(.trailing))
        #expect(SwipeLogic.target(for: .full(.trailing), reach: reach, rowWidth: width) == -width)
        #expect(SwipeLogic.target(for: .open(.trailing), reach: reach, rowWidth: width) == -160)
        #expect(SwipeLogic.target(for: .rest, reach: reach, rowWidth: width) == 0)
    }

    @Test func theFirstMovementDecidesBetweenSwipingAndScrolling() {
        #expect(SwipeLogic.axis(dx: 0.5, dy: 0.5) == nil)
        #expect(SwipeLogic.axis(dx: -4, dy: 1) == .horizontal)
        #expect(SwipeLogic.axis(dx: 1, dy: 5) == .vertical)
    }

    @Test func aClickClosesAnOpenRowUnlessItIsOnAButton() {
        #expect(SwipeLogic.closes(openRow: true, onButtons: false))
        #expect(!SwipeLogic.closes(openRow: true, onButtons: true))
        #expect(!SwipeLogic.closes(openRow: false, onButtons: false))
    }

    @Test func speedIsReadOverTheLatestMovementsOnly() {
        var speed = SwipeVelocity()
        speed.add(delta: -50, at: 0)
        speed.add(delta: -10, at: 0.05)
        speed.add(delta: -10, at: 0.1)
        #expect(speed.value < -150 && speed.value > -250)
        speed.add(delta: 0, at: 1)
        #expect(speed.value == 0)
    }

    @Test func theSpringComesToRestOnItsTargetAndBouncesPastIt() {
        var spring = SwipeSpring(position: 0, target: -160)
        var lowest: CGFloat = 0
        var steps = 0
        while !spring.step(1.0 / 60), steps < 600 {
            lowest = min(lowest, spring.position)
            steps += 1
        }
        #expect(spring.position == -160)
        #expect(lowest < -160)
    }
}
