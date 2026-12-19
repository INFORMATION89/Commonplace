import Foundation

/// Invented notes for a library that did not exist before this launch. Nothing
/// here is ever added to a library that already exists.
enum StarterNotes {
    struct Starter {
        let title: String
        let body: String
    }

    static let all: [Starter] = [
        Starter(
            title: "Welcome to the evaluation library",
            body: """
                This is an evaluation copy of Commonplace. It keeps its own notes, apart from any other version, \
                and everything in it is invented or written by you.

                Start typing, press ⌘N for a new note, and quit and reopen the app to see your notes come back \
                as you left them.

                ## What to try

                - Write a few paragraphs, then change the look from the inspector.
                - Drag a picture in, or paste one.
                - Search the sidebar for a word from another note.
                - Delete a note and bring it back with Undo.
                """),
        Starter(
            title: "Reading list",
            body: """
                - [ ] A long novel for the winter
                - [x] A book of essays
                - [ ] Something short and strange

                Notes on what to read next go here.
                """),
        Starter(
            title: "A walk by the river",
            body: """
                The path runs beside the water for about three miles. Herons stand in the shallows, and the \
                light changes every few minutes.

                > Nothing is lost by looking slowly.

                Next time: bring the good camera.
                """),
    ]
}
