# Mac app notes for agents

- Build as in `README.md`; `./test-logic.sh` runs the logic tests. Run `build-app.sh --test` and `measure.sh` only for
  level 3 work that needs them or when the owner asks. Edit `project.yml`; never commit the `.xcodeproj`.
- This is the evaluation build: it can only open `~/Library/Application Support/Commonplace Evaluation`
  (`AppPaths` refuses the other builds' folders, and a test proves it). Never run it on the owner's notes.
- All note writes go through `Sources/Notes/NoteStore.swift`, and all page traffic through the one queue in
  `NotesModel`. The editor page owns the open text; the model only asks for it (`take`).
- `Sources/Notes` is compiled into the logic tests, so keep AppKit and SwiftUI out of it.
- Sizes, timings and names live in `Sources/Notes/AppConfig.swift` and `Sources/App/Tokens.swift`.
- Compare note text by UTF-8 bytes, not with `==`.
- Contracts: `docs/specs/EDITOR_HOST.md` (page), `docs/specs/CORE_API.md` (core), `docs/specs/LIBRARY_UI.md` (sidebar, list, note).
- Design: `docs/DESIGN_DESKTOP.md` and `docs/DESIGN_DIRECTION.md`. Check every evaluation build against `docs/KNOWN_MISTAKES.md` before the owner sees it.
