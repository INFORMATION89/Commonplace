#!/usr/bin/env bash
# On a disposable emulator, ensure the offline WebView actually renders the
# synthetic document and can switch to source. An Activity launch alone can
# succeed even if its renderer crashes. Never print the accessibility tree.
set -euo pipefail
[[ "${ANDROID_SERIAL:-}" == emulator-* ]] || { echo "Expected a disposable emulator" >&2; exit 1; }
cd "$(dirname "$0")"
(
    cd ../../../editor
    npm ci --ignore-scripts --no-audit
    npm run lint
    npm test
    npm run build
)
bash build.sh
package=org.commonplace.writing.preview
adb install --no-incremental -r ../../../editor/dist/Commonplace-W1.apk
adb shell am start -W -n "$package/.WritingActivity"
python3 - <<'PY'
import re
import subprocess
import time
import xml.etree.ElementTree as ET

def adb(*args):
    return subprocess.check_output(["adb", *args], timeout=20)

def wait_for(label, document_text=None):
    # WebView accessibility can take an extra traversal to expose HTML nodes.
    deadline = time.monotonic() + 75
    path = "/data/local/tmp/w1-window.xml"
    while time.monotonic() < deadline:
        adb("shell", "rm", "-f", path)
        try:
            adb("shell", "uiautomator", "dump", path)
            tree = ET.fromstring(adb("exec-out", "cat", path))
        except (ET.ParseError, subprocess.CalledProcessError, subprocess.TimeoutExpired):
            time.sleep(1)
            continue
        finally:
            adb("shell", "rm", "-f", path)
        nodes = [n for n in tree.iter("node") if n.get("package") == "org.commonplace.writing.preview"]
        def name(node):
            return node.get("content-desc") or node.get("text", "")
        if any("Writing preview stopped" in name(n) for n in nodes):
            raise RuntimeError("Preview renderer exited")
        if document_text is None or any(document_text in n.get("text", "") for n in nodes):
            for node in nodes:
                if name(node) == label:
                    return node
        time.sleep(1)
    raise RuntimeError("WebView did not expose the expected W1 screen for " + label)

def tap(node):
    x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", node.get("bounds")))
    adb("shell", "input", "tap", str((x1+x2)//2), str((y1+y2)//2))

tap(wait_for("Document options", "morning ferry"))
tap(wait_for("Edit Markdown source"))
wait_for("Document options", "**thin line of white**")
print("Offline W1 document rendered and switched to Markdown source")
PY
