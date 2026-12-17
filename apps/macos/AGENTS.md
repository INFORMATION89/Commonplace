# Mac app notes for agents

- Build and test as in `README.md`. Edit `project.yml`; never commit the `.xcodeproj`.
- All note writes go through `Sources/Notes/NoteStore.swift`.
- The editor holds "\n" only; `LineEndings.swift` restores the file's own breaks.
  Do not bind editor text straight to a file. Compare note text by UTF-8 bytes,
  not with `==`.
- `Sources/Notes` is compiled into the unit tests, so keep SwiftUI out of it.
- Sizes and spacing come from `Sources/App/DesignTokens.swift`.
- Never run the app against the owner's notes: set `COMMONPLACE_DATA_DIR`.
- Contract: `docs/specs/CORE_API.md`.
