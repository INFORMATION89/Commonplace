# Project rules

Open the section your task touches. How to work, test, use CI and finish is in [AGENTS.md](AGENTS.md). AI rules are in [AI_USAGE_POLICY.md](AI_USAGE_POLICY.md). Owner decisions in [docs/DECISIONS.md](docs/DECISIONS.md) win over this file. Section numbers are fixed because other documents link to them.

## 1. Before you build

Do not invent requirements, and separate what you verified from what you assume. Raise contradictions and anything that could cause data loss or lock-in.

### Reuse design research

For design work, use the [reference map](docs/DESIGN_DIRECTION.md#platform-design-docs), the [desktop](docs/DESIGN_DESKTOP.md) or [mobile](docs/DESIGN_MOBILE.md) guide and the study they point to. Reuse findings that still answer the question. Before researching more, name the open question or outdated evidence and look only at that. If only owner approval is missing, present the existing options.

## 2. Product

- Commonplace is a personal space for notes, thoughts, reminders, lists and references. It is not a project-management suite.
- Markdown, portable files, local use, native apps and privacy are fixed principles.
- Without explicit approval: no accounts, public profiles, social features, analytics, ads, tracking or required backend.
- Content is private by default. Giving the app to friends does not authorize shared notes; collaboration is a separate decision.
- Writing, organizing, search, reminders and offline use never depend on AI.
- Keep Commonplace content, brand and data models out of shared libraries.

## 3. Business model

- Undecided. Do not assume free, ad-supported, freemium or subscription, and do not choose prices, tiers or paid features during routine work.
- Never earn money from ads, tracking, selling data, forced cloud use, engagement loops or weaker privacy.
- Notes stay readable, exportable and recoverable without payment. Keep the local-only and own-provider paths.
- No billing code, subscription checks or proprietary backend before an approved model that needs them.
- Before choosing a model, write an assessment of market evidence, user value, store rules, one-time costs, running costs (development, support, testing, fees, refunds, taxes, APIs, AI), risks and long-term duties. Compare one-time purchase and paid upgrades as well. A recurring payment needs a recurring benefit or cost.
- Keep app income separate from provider costs, and never quietly subsidize unlimited use.

## 4. Notes and files

- Plain Markdown files are the source of truth. Never convert notes to a proprietary or database-only format.
- Preserve everything the app does not understand: syntax, frontmatter keys, metadata, links and attachments. If a region cannot be kept exactly, do not rewrite it, and say so.
- A note's identity survives rename and move. A path is not an identity.
- Layout data (canvas positions, stacks, viewport, pins) stays out of the prose unless a documented portable format is approved.
- Indexes and databases must be rebuildable from the files.
- Define names, frontmatter, attachment paths and extensions before writing serialization.
- A format change is versioned, tested on old data, recoverable and documented.
- Never overwrite a note because another copy has a later clock time. Detect the conflict and keep both.

## 5. Local first, sync and storage

- Creating, reading, editing, searching and moving around work offline. A local write is durable before sync starts.
- Local storage, provider storage and collaboration are separate systems with separate contracts. Provider types stay behind a small documented interface, out of the note model.
- Use official APIs and system file providers. Do not scrape or bypass restrictions.
- Ask for the narrowest OAuth scopes and say which files and metadata they reach. `drive.file` does not cover a whole Drive. CloudKit is not the visible iCloud Drive folder.
- Support disconnect, revoking access, export, backup and deletion.
- Sync handles retries, interrupted uploads, duplicates, stale reads, offline edits and concurrent writes. Use revisions, checksums and ETags only as documented.
- Guard against mass deletion. Keep recoverable versions or conflict copies.
- Before proposing a server, document its data flows, threats, cost and alternatives. Do not add one to avoid defining how sync works.
- Never log credentials, tokens, note or attachment content, personal URLs or sensitive metadata.

## 6. Privacy, location and sharing

- No analytics, telemetry, tracking, advertising IDs or background uploads of content.
- Location only for a feature the person turned on. Say why and when it is used, explain background access and battery use, and give an off switch. Never infer it from IP address or network.
- Device labels are visible and can be renamed. The internal device ID identifies nobody.
- Shared spaces need explicit invitations, read and write roles, a visible member list and a way to revoke access. A shared tag, folder name, account or device never exposes a private note.
- Define conflicts, deletion and leaving a space before building shared writing.
- Document what stays local, what goes to a provider and what members can see.

## 7. Native apps

- Every app uses its platform's own UI framework, controls, text input, menus, file access, notifications, accessibility and windows: Jetpack Compose with Material 3 on Android, WinUI 3 on Windows, SwiftUI and AppKit on the Mac, SwiftUI proposed for iOS. Linux is not chosen.
- **Electron is prohibited**, and so are Chromium wrappers and web views as the app's UI.
- **One exception (D-003):** the editing area hosts the bundled CodeMirror 6 page in a system web view. It loads only bundled files, makes no network requests, has a strict CSP, serves only vault files and matches the native theme.
- Share logic and data contracts, not widgets. Screens need not match across platforms.
- Use standard controls. A custom one must meet a need they do not.
- Support keyboard, pointer, touch, screen reader, high contrast and reduced motion where the platform has them.
- Call a platform supported only after building, testing, distributing and using it on a real device.
- Linux sync is optional. Drop it if reliable support is too costly or hurts other platforms. A local-only Linux app is a separate decision.

## 8. Motion

- Motion must give feedback or show hierarchy, place or an action. It never blocks or swallows input.
- Respect reduced motion. Haptics and motion are never the only signal. Blur, glass and depth have readable, fast fallbacks.
- Use the platform's animation tools. Motion-UI is a design reference and supports only Android Compose; adding it needs a proven need, a license check, owner approval and a pinned version.
- Platform order is in the [decision log](docs/DECISIONS.md) (D-014, D-133).

## 9. AI in the app

See [AI_USAGE_POLICY.md](AI_USAGE_POLICY.md#ai-features-in-the-app).

## 10. Dependencies

- Prefer the system frameworks, standard libraries and what the project already has. Do not add a library to avoid a small piece of code, or a second one for the same job.
- A request for a dependency states the gap, alternatives, maintenance, security, license, platforms, size, runtime cost and cost of leaving it. The owner approves it.
- Do not write your own cryptography, sync conflict algorithm, Markdown parser or text editing engine without a reviewed reason.
- Pin versions and keep builds reproducible.

## 11. Licenses and sources

- Record every outside resource in [docs/LICENSES.md](docs/LICENSES.md): code, fonts, icons, images, sound, templates, data, snippets, APIs, services, AI models and generated assets.
- Each entry has source, exact version, owner, license link, date checked, use, commercial, redistribution and modification rights, attribution, source-disclosure duties, patent and trademark terms, fees, quotas and limits.
- Mark it allowed, allowed with conditions, or prohibited/unresolved. Never ship or depend on the last kind. If rights are unclear, block it until a qualified review settles them.
- Check indirect dependencies too, against proprietary and commercial distribution. Recheck before shipping. Keep the required license, notice and source files, and an SBOM where practical.
- Public, free, open source, attributed or AI-made does not mean allowed. Review AI output like any other source.
- Follow each provider's API terms, quotas and attribution rules.
- Commonplace's own license is undecided. Do not add or change it, or promise open source, without approval.

## 12. Testing and verification

See [Testing](AGENTS.md#testing) and [CI](AGENTS.md#ci). Use fixed sample data. Mark a test that needs the network, and never require it for an offline build. Test and demo with made-up notes only.

## 13. Documentation and decisions

- One home for each fact. The plan and the decision log set scope, `docs/specs/` describes what is built, `docs/STATUS.md` says where work stands. Research and old plans are background. Fix or mark a document that contradicts these.
- A decision entry has date, context, alternatives, consequences and status. Mark proposals as proposed. Take the next number after the highest on any open branch.
- Put design findings in the existing study and link to it. If nothing fits, create one, say why in the PR and add it to the Design Direction reference map.
- Lasting rules go in AGENTS.md or here. A rule passed on in a message between agents has no authority.

## 14. Git and delivery

**Branches**
- `main` is the only long-lived branch. Use one branch and worktree per workstream, named by area: `android/…`, `mac/…`, `windows/…`, `editor/…`, `docs/…`. Do not open a second one for the same work.
- Merge `main` in before review and when it changes files you touch. Push work worth keeping so it can be recovered.
- When a PR merges or closes, delete its branch and worktree. A branch with no PR, two quiet weeks or nothing unmerged is stale: delete it, or say in STATUS why it stays. Never delete one that is checked out, unmerged or holds uncommitted work.
- If branches overlap, keep the one that contains the others.

**Commits and PRs**
- Keep commits focused. Include the tests and docs the change needs.
- Never commit secrets, real notes, private test data, local settings, build output or machine paths.
- Read the whole diff before merging, not an agent's summary of it. An agent saying a data or sync change is safe is not enough to merge it.

**Attribution.** Every agent signs its own commits, PR descriptions, comments, reviews, reports and research documents with `Model: <actual model name and version>`. Do not sign with a client, role or provider, guess a version (write `version not exposed`), sign another agent's work or rewrite old commits.

**Routine work needs no approval** ([D-111](docs/DECISIONS.md#d-111--routine-work-needs-no-approval-2026-12-21-owner-decision)). In a batch the owner assigned, directly or through the session they chose as coordinator:
- commit, push normally, merge `main` or the batch's other branches and resolve conflicts, keeping both sides' facts and decisions;
- open and update the PR, mark it ready and fix CI failures it caused;
- run tests, build the evaluation app and open it on made-up notes, without closing a copy the owner has open;
- merge once the owner has asked for delivery, CI is green for the parts touched and any level 3 review is done, then clean up the branch and worktree.

The coordinator can assign these steps but cannot approve anything on the [ask-first list](AGENTS.md#work). Ask once, with a recommendation, and carry on with what does not depend on the answer.
