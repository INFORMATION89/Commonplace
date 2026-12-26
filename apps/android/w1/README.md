# W1 synthetic Android harness

This separate SDK-only Activity loads the same self-contained HTML as the browser preview. It has no Internet permission, note storage, PSC, native bridge or external navigation. Closing the Activity discards edits. Keep the production app and its signing keys separate.

After building the editor, set ANDROID_HOME to the SDK described in ../README.md. Use JDK 17 or 21 and zip and unzip on PATH. From this folder run `bash build.sh`, then `adb install --no-incremental -r ../../../editor/dist/Commonplace-W1.apk`. Launch Commonplace W1. The script creates a local debug key on first use. If a previous preview was signed elsewhere, uninstall only org.commonplace.writing.preview before installing.


On Android 11 and later the system bars follow light and dark without reopening the note.

## Verification

Last local run: 2026-12-15, Android 16 emulator, WebView 134, passed. Model: Claude Opus 5.5 (claude-opus-5-5).

The API 37 step in CI, which runs for level 3 changes and full runs, exercises the synthetic note after its existing reliability checks. To run the W1 portion alone on an unlocked disposable emulator, set ANDROID_SERIAL to its emulator serial and run `bash test-on-emulator.sh` here with the editor and SDK prerequisites, adb and GNU timeout available. Keep the guest offline. The host needs npm cache or registry access. The script builds a separate test-only instrumentation APK signed with the same local key. It checks rendered emphasis, opens Markdown source and returns to visual editing in the actual WebView. No test class is included in the preview or enabled at runtime. If the renderer exits, the Activity offers to restart the synthetic sample or close. Unsaved edits cannot survive renderer loss.

Model: exact executing model identifier and variant unavailable, version not exposed
