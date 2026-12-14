# W1 synthetic Android harness

This separate SDK-only Activity loads the same self-contained HTML as the browser preview. It has no Internet permission, note storage, PSC, native bridge or external navigation. Closing the Activity discards edits. Keep the production app and its signing keys separate.

After building the editor, set ANDROID_HOME to the SDK described in ../README.md. Use JDK 17 or 21 and zip and unzip on PATH. From this folder run `bash build.sh`, then `adb install -r ../../../editor/dist/Commonplace-W1.apk`. Launch Commonplace W1. The script creates a local debug key on first use. If a previous preview was signed elsewhere, uninstall only org.commonplace.writing.preview before installing.
