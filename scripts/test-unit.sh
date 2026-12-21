#!/bin/bash
# The same isolated simulator unit-test run locally and on GitHub. Bash 3.2 compatible.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
    echo 'Usage: bash scripts/test-unit.sh [--all | <App> ...] [--timing] [--ci] [--keep-simulator] [--shard=K/N <App>]'
}
apps=()
all=0 timing=0 keep=0 ci=0 sharded=0 shard=0 shards=0
for argument in "$@"; do
    case "$argument" in
        --all) all=1 ;;
        --shard=*/*)
            sharded=1 shard=${argument#--shard=}; shards=${shard#*/}; shard=${shard%%/*}
            [[ "$shard" =~ ^[1-9][0-9]?$ && "$shards" =~ ^[1-9][0-9]?$ ]] || { usage >&2; exit 2; } ;;
        --timing) timing=1 ;;
        --keep-simulator) keep=1 ;;
        --ci) ci=1 ;;
        -h|--help) usage; exit 0 ;;
        Aresium|Empire|Arestemis) apps+=("$argument") ;;
        *) usage >&2; exit 2 ;;
    esac
done
if (( all && ${#apps[@]} )); then usage >&2; exit 2; fi
if (( all || ${#apps[@]} == 0 )); then apps=(Aresium Empire Arestemis); fi
# A shard is one of N runs over one app's bundle, each on its own machine (CI); the runs together are the whole bundle.
if (( sharded )) && (( shards < 2 || shard > shards || ${#apps[@]} != 1 || timing )); then
    echo '--shard=K/N needs 1 <= K <= N, N >= 2, one app and no --timing.' >&2
    exit 2
fi

# Explicit inventory: keep budgets in the tests unchanged. Measurements run only with --timing.
timing_tests() {
    case "$1" in
        Arestemis) printf '%s\n' 'ArestemisTests/SpellingTests/timeoutReturnsWithinBudget()' ;;
        Aresium) printf '%s\n' \
            'AresiumTests/NameSearchTests/indexedSearchOfFiveThousandPaymentsStaysFast()' \
            'AresiumTests/PickerTimingTests' \
            'AresiumTests/LocalPlacesMeasurementTests' \
            'AresiumTests/EngineTests/timings()' \
            'AresiumTests/PhonePickerBatchTests/oneSortWithThe5000PaymentTimingSource()' \
            'AresiumTests/BatchChangesTests/fiveHundredRowsFromSixtyShopsStaysWithinBudget()' \
            'AresiumTests/FixedCostTimingTests' ;;
    esac
}

ci_skips() {
    case "$1" in
        Aresium) printf '%s\n' \
            'AresiumTests/ReceiptBookTests/theMadeUpReceiptIsReadByTheEngine()' \
            'AresiumTests/ReceiptCaptureTests/aLongReceiptInTwoPagesContinuesBelowTheFirst()' \
            'AresiumTests/ReceiptCaptureTests/readsAPickedPhoto()' \
            'AresiumTests/ReceiptCaptureTests/readsTheMadeUpReceipt()' \
            'AresiumTests/ReceiptCaptureTests/theSheetShowsTheReadingThenTheCheckWindow()' \
            'AresiumTests/ReceiptCaptureTests/turnsAPhotoUprightBeforeReading()' ;;
    esac
}

# The app's suite types, sorted: top-level types named ...Tests in its test files that hold tests. Only for dealing them
# over shards; a suite this misses still runs, in the last shard.
suites() {
    python3 - "$1/$1Tests" <<'PY'
import pathlib, re, sys
names = set()
for path in pathlib.Path(sys.argv[1]).glob('*.swift'):
    text = path.read_text()
    if '@Test' in text or 'func test' in text:
        names.update(re.findall(r'^(?:@\w+(?:\([^)\n]*\))?\s+)*(?:final\s+)?(?:struct|class|enum|actor)\s+(\w+Tests)\b', text, re.M))
print('\n'.join(sorted(names)))
PY
}

# Shard K of N: the sorted suites are dealt in turn; K < N runs its own, the last runs the whole bundle without the
# others' (so also any suite the list misses). Suites skipped whole for timing stay with the last, skipped there.
shard_filters() {
    local app="$1" suite index=0 list
    local mine=() others=()
    list=$(suites "$app") || return 1
    while IFS= read -r suite; do
        [[ -n "$suite" ]] || continue
        if timing_tests "$app" | grep -qx "${app}Tests/$suite"; then continue; fi
        if (( index % shards + 1 == shard )); then mine+=("$suite"); else others+=("$suite"); fi
        index=$((index + 1))
    done <<< "$list"
    if (( shard < shards )); then
        if (( ${#mine[@]} == 0 )); then echo "$app: shard $shard/$shards has no suites." >&2; return 1; fi
        echo "$app: shard $shard/$shards runs ${#mine[@]} suites: ${mine[*]}" >&2
        for suite in "${mine[@]}"; do echo "-only-testing:${app}Tests/$suite"; done
    else
        echo "$app: shard $shard/$shards runs the bundle without the other shards' ${#others[@]} suites." >&2
        echo "-only-testing:${app}Tests"
        for suite in ${others[@]+"${others[@]}"}; do echo "-skip-testing:${app}Tests/$suite"; done
    fi
}

# One xcodebuild run of an action (test, or on GitHub build-for-testing and test-without-building) for an app, added to
# its log. Sets status.
run_xcodebuild() {
    local app="$1" action="$2" log="$3"
    shift 3
    rm -f "$log.stopped"
    # Avoid a ten-minute simulator sysdiagnose after an assertion failure; test issues stay in the result bundle.
    # Ad-hoc signing preserves simulator entitlements (Keychain/App Groups) without an Apple account.
    env \
        TEST_RUNNER_PICKER_TIMINGS="$timing" TEST_RUNNER_FIXED_COST_TIMINGS="$timing" \
        TEST_RUNNER_LOCAL_PLACES_MEASURE="$timing" TEST_RUNNER_LOCAL_PLACES_PACKED=1 \
        TEST_RUNNER_LOCAL_PLACES_SCRIPT="$PWD/Aresium/Aresium/Engine/aresium-engine.js" \
        TEST_RUNNER_LOCAL_PLACES_GZIP="$PWD/Aresium/Aresium/Engine/de.places.bin.gz" \
        xcodebuild "$action" -project "$app/$app.xcodeproj" -scheme "$app" -configuration Debug \
        -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "build/test-unit/$app" \
        "$@" CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO \
        >>"$log" 2>&1 &
    child=$!
    if (( ci )); then
        # On GitHub a run that hangs is ended in time, with a report of what the app was doing (test-unit-watch.py).
        python3 scripts/test-unit-watch.py "$child" "$log" "$udid" "$app" "build/test-unit/$app.stall.txt" \
            "$((ci_limit - SECONDS))" &
        watcher=$!
    fi
    status=0
    wait "$child" || status=$?
    child=''
    if [[ -n "$watcher" ]]; then
        wait "$watcher" || true
        watcher=''
    fi
    # A run the watcher ended fails, whatever xcodebuild said as it went; the watcher marks it before its first signal.
    if [[ -e "$log.stopped" ]]; then
        echo "$app: $(cat "$log.stopped") (ended by test-unit-watch.py)"
        status=124
    fi
}

# One run of an app's tests into its own result bundle and log. Sets status.
run_tests() {
    local app="$1" bundle="$2" log="$3" action=test
    shift 3
    rm -rf "$bundle"
    : >"$log"
    if (( ci && ! timing )); then
        # A hosted runner is small: nothing collects what nobody reads (code coverage), and the app is built before the
        # simulator boots and the tests start only once that has settled. The build is reused by a rerun.
        action=test-without-building
        if (( ! built )); then
            run_xcodebuild "$app" build-for-testing "$log" -enableCodeCoverage NO
            if (( status )); then return; fi
            built=1
        fi
        if (( ! booted )); then
            # At most eight minutes, and never into the last ten of the run's time.
            local patience=$((ci_limit - SECONDS - 600))
            if (( patience > 480 )); then patience=480; fi
            if (( patience > 0 )); then
                python3 scripts/test-unit-boot.py "$udid" "$patience" &
                child=$!
                wait "$child" || true
                child=''
            fi
            booted=1
        fi
        set -- -enableCodeCoverage NO "$@"
    fi
    run_xcodebuild "$app" "$action" "$log" -resultBundlePath "$bundle" -parallel-testing-enabled NO \
        -collect-test-diagnostics never "$@"
}

mkdir -p build/test-unit
udid='' child='' watcher='' summary='' built=0 booted=0
# Seconds a --ci run may take in all: four minutes under the Unit tests step's limit in .github/workflows/ci.yml, so
# the steps after it still keep the results.
ci_limit=2760
locks=()
cleanup() {
    cleanup_status=$?
    trap - EXIT INT TERM
    if [[ -n "$watcher" ]]; then
        kill -TERM "$watcher" 2>/dev/null || true
        wait "$watcher" 2>/dev/null || true
    fi
    if [[ -n "$child" ]]; then
        kill -TERM "$child" 2>/dev/null || true
        wait "$child" 2>/dev/null || true
    fi
    if [[ -n "$udid" ]]; then
        if (( keep )); then
            echo "Kept simulator: $udid"
        elif ! xcrun simctl delete "$udid" >/dev/null; then
            echo "Could not delete owned simulator $udid." >&2
            if (( cleanup_status == 0 )); then cleanup_status=1; fi
        fi
    fi
    # Bash 3.2 treats expansion of an empty array as unbound under set -u.
    if (( ${#locks[@]} )); then
        for lock in "${locks[@]}"; do
            if ! rmdir "$lock" && (( cleanup_status == 0 )); then cleanup_status=1; fi
        done
    fi
    if [[ -n "$summary" ]]; then rm -f "$summary"; fi
    exit "$cleanup_status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# Protect results and derived data from concurrent runs.
for app in "${apps[@]}"; do
    lock="build/test-unit/.$app.lock"
    if ! mkdir "$lock" 2>/dev/null; then
        echo "$app: another run owns $lock (remove it only if that run has ended)." >&2
        exit 2
    fi
    locks+=("$lock")
done
runtime=$(xcrun simctl list runtimes --json | python3 -c '
import json, sys
runtimes = [r["identifier"] for r in json.load(sys.stdin)["runtimes"]
            if r.get("isAvailable") and r.get("version", "").split(".")[:2] == ["27", "0"] and r["name"].startswith("iOS ")]
if not runtimes:
    sys.exit("An available iOS 27.0 simulator runtime is required.")
print(sorted(runtimes)[0])')
udid=$(xcrun simctl create "test-unit-$(uuidgen)" 'iPhone 17' "$runtime")
failed=0
summary=$(mktemp "$PWD/build/test-unit/summary.XXXXXX")
for app in "${apps[@]}"; do
    filters=()
    if (( sharded )); then
        shard_list=$(shard_filters "$app")
        while IFS= read -r filter; do filters+=("$filter"); done <<< "$shard_list"
    elif (( ! timing )); then
        filters+=("-only-testing:${app}Tests")
    fi
    while IFS= read -r test; do
        [[ -n "$test" ]] || continue
        if (( timing )); then
            filters+=("-only-testing:$test")
        else
            echo "Skipping $test: speed/measurement test; use --timing."
            filters+=("-skip-testing:$test")
        fi
    done < <(timing_tests "$app")
    if (( ! timing )) && [[ "$app" == Arestemis || "$app" == Empire ]]; then
        filters+=("-skip-testing:${app}Tests/SharedLoginProbe")
    fi
    if (( ci && ! timing )); then
        while IFS= read -r test; do
            [[ -n "$test" ]] || continue
            echo "Skipping $test: needs Vision's barcode detection, which GitHub's virtual Macs lack (--ci)."
            filters+=("-skip-testing:$test")
        done < <(ci_skips "$app")
    fi
    if (( timing && ${#filters[@]} == 0 )); then
        echo "$app: 0 tests, 0 failures, 0.00s (no timing tests)"
        continue
    fi
    built=0                                                                     # each app has a build of its own
    result="build/test-unit/$app.xcresult"
    log="build/test-unit/$app.log"
    started=$SECONDS
    rm -f "build/test-unit/$app.stall.txt"*                                     # an earlier run's report
    run_tests "$app" "$result" "$log" "${filters[@]}"
    rerun_result='' rerun_log=''
    if (( ci && ! timing && ci_limit - SECONDS >= 300 )); then
        # On GitHub a test that failed runs once more on its own, while five minutes are left for it
        # (scripts/test-unit-result.py says why); one that then passes is reported as flaky. Many failures, a crash or
        # a broken build are not run twice.
        rerun_filters=()
        while IFS= read -r test; do
            [[ -n "$test" ]] || continue
            rerun_filters+=("-only-testing:${app}Tests/$test")
        done < <(python3 scripts/test-unit-result.py --rerunnable "$result" "$log" "$status")
        if (( ${#rerun_filters[@]} && ci_limit - SECONDS >= 300 )); then           # looking them up took time too
            echo "$app: ${#rerun_filters[@]} failed test(s); running them once more:"
            printf '  %s\n' "${rerun_filters[@]#-only-testing:}"
            first_status=$status
            rerun_result="build/test-unit/$app.rerun.xcresult"
            rerun_log="build/test-unit/$app.rerun.log"
            run_tests "$app" "$rerun_result" "$rerun_log" "${rerun_filters[@]}"
            rerun_status=$status
            status=$first_status
        fi
    fi
    if [[ -n "$rerun_result" ]]; then
        report=("$rerun_result" "$rerun_status")
    else
        report=()
    fi
    if ! python3 scripts/test-unit-result.py "$app" "$result" "$status" "$((SECONDS-started))" "$summary" \
        ${report[@]+"${report[@]}"}; then
        failed=1
    fi
done
python3 - "$summary" <<'PY'
import json, sys
with open(sys.argv[1]) as file:
    rows = [json.loads(line) for line in file]
flaky = sum(r.get('flaky', 0) for r in rows)
print(f"Total: {sum(r['tests'] for r in rows)} tests, {sum(r['failures'] for r in rows)} failures, "
      f"{sum(r['duration'] for r in rows):.2f}s; {sum(not r['ok'] for r in rows)} app runs failed"
      + (f"; {flaky} flaky (passed on a rerun)" if flaky else ""))
PY
rm "$summary"
exit "$failed"
