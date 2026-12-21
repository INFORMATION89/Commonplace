# Commonplace

A native, Markdown-first app for writing, collecting ideas and organizing notes. Your notes stay ordinary files under your control.

**Status:** private alpha. Local notes on Windows and Android (AL-1 to AL-3) and private GitHub sync through PSC ([AL-4](https://github.com/INFORMATION89/Commonplace/pull/13)) are merged. AL-5, private beta fixes, is in progress, and the writing editor (W1) and a Mac evaluation app are being built alongside it. There is no public release.

## What it does

- Writes and stores notes as plain Markdown files on your device.
- Runs on Windows and Android, with macOS to follow.
- Syncs notes between devices through a private GitHub repository, using [PSC](https://github.com/INFORMATION89/Personal-Systems-Coordinator).

## Try it

Build and run instructions are per app: [Windows](apps/windows/README.md), [Android](apps/android/README.md) and the [Mac evaluation app](apps/macos/README.md). They are private alpha builds, so don't count on live sync being accepted yet.

## Platforms

Windows and Android are the first pair. The Mac app is an evaluation build for now.

## Documentation

| If you want to… | Read |
| --- | --- |
| Understand the planned product | [Desktop experience](docs/DESKTOP_DESIGN_RESEARCH.md) · [Writing experience](docs/WRITING_EXPERIENCE_RESEARCH.md) |
| See what has been agreed | [Decision log](docs/DECISIONS.md) |
| See what we are building next | [Development plan](docs/DEVELOPMENT_PLAN.md) · [Handoff](docs/HANDOFF.md) |
| Build or review a change | [Agent rules](AGENTS.md) · [Project rules](rules.md) · [AI usage policy](AI_USAGE_POLICY.md) |
| Find the technical contract | [Core API](docs/specs/CORE_API.md) · [PSC SDK](docs/PSC_SDK.md) · [Licenses](docs/LICENSES.md) |
| Read the background | [Research overview](docs/RESEARCH.md) · [Historical plan](docs/HISTORICAL_PLAN.md) · [Original pre-plan](PREPLAN.md) · [Licensing and updates brief](docs/OPUS_RESEARCH_BRIEF.md) |

The business model is undecided. Sharing notes with other people is a separate future decision and isn't needed to give Commonplace to friends. Design research doesn't authorize implementation.

## Development

Follow [AGENTS.md](AGENTS.md) and [rules.md](rules.md). Each app's README lists its build and test commands.

## License

No license has been chosen for Commonplace yet. Dependency licenses are listed in [docs/LICENSES.md](docs/LICENSES.md).
