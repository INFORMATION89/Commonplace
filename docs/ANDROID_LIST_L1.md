# Android L1 · Keep your place in All Notes

18 December 2026 · Model: GPT-6 · Independent list assignment

The owner requested a separate Android List session while A2 integrates the editor. Both List and Canvas remain available in the product plan. Only the existing List is in scope here.

**Review status · Model: GPT-6.** The assignment below is historical. Use [L1 verification](testing/ANDROID_LIST_L1.md) for outcomes and [mobile design](DESIGN_MOBILE.md#the-library-list-first) for current guidance.

## Isolate the work

- From the same local Commonplace repository, create a new worktree at `~/Developer/Commonplace-android-list-l1` on `codex/android-list-l1` from `3a2eae067a16d53fd05db57a84fe8e6361fac871`. Verify the branch and directory are free first. Never switch or clean another session's checkout.
- Give this worktree its own `COMMONPLACE_BUILD_DIR` outside Git. Point `COMMONPLACE_PSC_AAR` to a verified read-only copy of the pinned package. Reuse installed tools and caches. Keep the existing A1 build variant and package ID. Use a dedicated disposable emulator with an explicit serial for all device operations. The A1 package and instrumented test package would collide on a shared device. Leave the owner's Pixel, A2's devices, AVDs, build output and running services alone.
- Read the base rules, handoff, active tracks, `apps/android/AGENTS.md`, Android README, `docs/testing/ANDROID_A1.md`, `docs/specs/LIBRARY_UI.md` and `docs/KNOWN_MISTAKES.md`. Read the coordinator's [List and Canvas comparison](LIST_AND_CANVAS.md) from the research revision. Follow actual-model attribution and the no-publication instruction.

## Ownership

Only change these files in the new worktree.

- `apps/android/app/src/main/kotlin/org/commonplace/android/ui/NotesScreen.kt`
- `apps/android/app/src/androidTest/kotlin/org/commonplace/android/ListContinuityTest.kt` (new)
- `docs/testing/ANDROID_LIST_L1.md` (new) and one signed L1 entry in the branch's `docs/HANDOFF.md`. Keep documentation in a separate commit for easy integration.

Check A2's current ownership before editing. `NotesApp.kt` is a different file and belongs to A2. Do not edit session, store, editor, shared components, resources, build files, dependencies, CI, core, PSC, Mac or Windows. Do not merge or rebase A2. If a change outside the boundary is necessary, report why and complete independent work.

## Deliver one workflow

Someone scrolling a long library should know the current date group, recognize the intended note and return from it without losing their place.

1. Keep the current Pinned or date heading visible under the app bar and search area until the next section takes over. Use the pinned Compose Foundation version's [native list support](https://developer.android.com/reference/kotlin/androidx/compose/foundation/lazy/LazyListScope) first. Check measured insets and actual behavior with Haze and the stock surface. Do not hardcode offsets, add a blur layer, duplicate a heading in the accessibility tree or build a scrolling engine.
2. Preserve A1's group ordering, note IDs, folder disambiguation, preview, row menu, long press, keyboard shortcuts, search and New note. Search stays one Results section. Avoid a second pinned count. Maintain readable labels at large text size and keep the last item clear of the creation button.
3. Check A1's existing scroll restoration carefully. A sticky heading may remain in visible items after its natural position has passed. A returning reader should see the same note and offset when possible. If that result vanished, retain a surviving neighbor. No selection or focus jump on ordinary scroll.
4. Reuse the native Material theme, typography, motion, spacing and resources. No pin writes, new swipe gestures, filters, view switcher, editor integration or canvas code.

## Verify and stop

Use invented notes only. Exercise Pinned → Today → older dates, a long search for charger, the two Trip results, open Work/Trip and Back, loss of a match, clearing search and rotation. Confirm headings, row visibility and focus with large text and TalkBack when available. Cover the highest-risk behavior in focused instrumentation using existing fixtures. Avoid screen-coordinate assertions and arbitrary sleeps.

Run the README's A1 build, lint and device checks on the isolated emulator. Target Android 15–18 where available, preserving CI and minimum SDK. Keep `-A1` on installation. Do not install on a shared device. If device setup is blocked, complete buildable work and report the exact gap. Avoid redundant runs.

Return the local APK path with its A1 package warning, before/after screenshots from the same synthetic example, exact commit IDs, changed files, checks and unverified cases. Stop for independent review. No subagents, push, publication, merge, real data or later batches.
