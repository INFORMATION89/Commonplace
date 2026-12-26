#!/usr/bin/env bash
# Measures and photographs the test app on invented notes. The window stays behind every other window.
#   measure.sh [--dark] [--width 300] [--repeats 5] [--out FOLDER] [--no-build] SCENARIO... | all | --list
# Writes results.txt, results.json and the pictures into the folder it names at the end.
# Exit status: 0 all ran, 1 something failed, 2 something was not run.
set -euo pipefail
cd "$(dirname "$0")"
scenarios=(switch-tasks switch-deleted switch-deleted-200 switch-views switch-inspector switch-note sidebar widths
    scroll-notes scroll-tasks fades task-click task-delete task-menu hidden-keys task-draft
    toolbar-line toolbar-covered toolbar-inspector toolbar-fullscreen)
scheme=light width=300 repeats=5 out= build=1 chosen=()
while (($#)); do
    case $1 in
        --dark) scheme=dark ;;
        --light) scheme=light ;;
        --width) width=$2; shift ;;
        --repeats) repeats=$2; shift ;;
        --out) out=$2; shift ;;
        --no-build) build= ;;
        --list) printf '%s\n' "${scenarios[@]}"; exit 0 ;;
        all) chosen+=("${scenarios[@]}") ;;
        -*) echo "Unknown option $1" >&2; exit 2 ;;
        *) [[ " ${scenarios[*]} " == *" $1 "* ]] || { echo "Unknown scenario $1 (see --list)" >&2; exit 2; }
           chosen+=("$1") ;;
    esac
    shift
done
((${#chosen[@]})) || { echo "NOT RUN: name a scenario, or all (see --list)" >&2; exit 2; }

temporary=${TMPDIR:-/tmp}
temporary=${temporary%/}
# One test window at a time, across every checkout on this Mac.
lock="$(getconf DARWIN_USER_TEMP_DIR)commonplace-measure.lock"
if ! mkdir "$lock" 2>/dev/null; then
    owner=$(cat "$lock/pid" 2>/dev/null || true)
    if [[ -n $owner ]] && kill -0 "$owner" 2>/dev/null; then echo "NOT RUN: another measurement is running (process $owner)" >&2; exit 2; fi
    rm -f "$lock/pid"; rmdir "$lock"; mkdir "$lock"
fi
echo $$ > "$lock/pid"
# Keeps a lit display from sleeping during the run. It does not wake one that is asleep.
caffeinate -d -w $$ &
app_pid= data=
tidy() {
    if [[ -n $app_pid ]]; then kill "$app_pid" 2>/dev/null || true; fi
    if [[ -n $data ]]; then rm -rf "$data"; fi
    rm -f "$lock/pid"; rmdir "$lock" 2>/dev/null || true
}
trap tidy EXIT
trap 'exit 130' INT TERM

app="dist/Evaluation-selftest.app/Contents/MacOS/CommonplaceEvaluation"
if [[ -n $build ]]; then
    # Built again only when a source is newer than the app.
    if [[ ! -x $app || -n $(find Sources Info.plist build-app.sh ../../editor/dist/index.html build/core -newer "$app" -type f 2>/dev/null | head -1) ]]; then
        test -s ../../editor/dist/index.html || (cd ../../editor && npm ci && npm run build)
        ./build-app.sh --test --no-launch
    fi
fi
[[ -x $app ]] || { echo "NOT RUN: the test app is not built" >&2; exit 2; }

[[ -n $out ]] || out=$(mktemp -d "$temporary/commonplace-measure-results.XXXXXX")
mkdir -p "$out"
out=$(cd "$out" && pwd)
: > "$out/results.txt"
status=0
files=()
for scenario in "${chosen[@]}"; do
    data=$(mktemp -d "$temporary/commonplace-measure.XXXXXX")
    rm -f "$out/$scenario.json"
    echo "$scenario ($scheme, list $width)" | tee -a "$out/results.txt"
    COMMONPLACE_DATA_DIR=$data MEASURE=$scenario MEASURE_OUT=$out MEASURE_SCHEME=$scheme MEASURE_WIDTH=$width MEASURE_REPEATS=$repeats \
        "$app" -ApplePersistenceIgnoreState YES >> "$out/results.txt" 2>"$out/$scenario.log" &
    app_pid=$!
    # The app gives up by itself after 240 s; this is for one that cannot.
    for ((i = 0; i < 2700; i++)); do kill -0 "$app_pid" 2>/dev/null || break; sleep 0.1; done
    kill "$app_pid" 2>/dev/null || true
    code=0; wait "$app_pid" || code=$?
    app_pid=
    rm -rf "$data"; data=
    sed -n "/^$scenario (/,\$p" "$out/results.txt" | tail -n +2
    if [[ -s $out/$scenario.json ]]; then
        files+=("$out/$scenario.json")
    else
        echo "  NOT RUN $scenario: the app ended without a result (exit $code, see $scenario.log)" | tee -a "$out/results.txt"
        printf '{"scenario":"%s","status":"not run","failures":["the app ended without a result"]}' "$scenario" > "$out/$scenario.json"
        files+=("$out/$scenario.json")
        code=2
    fi
    if ((code == 1)); then status=1; elif ((code != 0 && status == 0)); then status=2; fi
done
{
    printf '{"commit":"%s","scheme":"%s","listWidth":%s,"runs":[' "$(git rev-parse HEAD 2>/dev/null || true)" "$scheme" "$width"
    separator=
    for file in "${files[@]}"; do printf '%s' "$separator"; cat "$file"; separator=,; done
    printf ']}\n'
} > "$out/results.json"
echo "Results and pictures: $out"
exit $status
