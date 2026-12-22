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

# Seconds a --ci run may take: after ci_limit the watcher ends the tests with a report, and after ci_end everything that is
# left is killed (test-unit-limit.py). Between them is the time for the report, the stop, the results and the cleanup; the
# rest of the Unit tests step's limit in .github/workflows/ci.yml is spare. TEST_UNIT_END is for this script's tests.
ci_limit=2580 ci_end=2820
if (( ci )) && [[ -z "${TEST_UNIT_BOUNDED:-}" ]]; then
    TEST_UNIT_BOUNDED=1 exec python3 scripts/test-unit-limit.py "${TEST_UNIT_END:-$ci_end}" bash scripts/test-unit.sh "$@"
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

# The filters of shard K of N, one per line (scripts/test-unit-shards.py): the timing tests are in none.
shard_filters() {
    local test left_out=()
    while IFS= read -r test; do
        if [[ -n "$test" ]]; then left_out+=("$test"); fi
    done < <(timing_tests "$1")
    python3 scripts/test-unit-shards.py "$1" "$shard" "$shards" ${left_out[@]+"${left_out[@]}"}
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
    # The watcher goes when xcodebuild has gone, or when it has ended it: one stuck in the kernel is not waited for.
    if [[ -n "$watcher" ]]; then
        wait "$watcher" || true
        watcher=''
    fi
    if [[ -e "$log.stopped" ]]; then
        kill -KILL "$child" 2>/dev/null || true
    else
        wait "$child" || status=$?
    fi
    child=''
    # A run the watcher ended fails, whatever xcodebuild said as it went; the watcher marks it before its first signal.
    if [[ -e "$log.stopped" ]]; then
        echo "$app: $(cat "$log.stopped") (ended by test-unit-watch.py)"
        status=124
        booted=0                                                                # the watcher shut the simulator down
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
        # simulator boots. The build is reused by a rerun.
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
                # The tests don't wait for the machine to calm down: it stays busy for longer than there is time.
                local began=$SECONDS boot=booted
                python3 scripts/bounded_run.py "$patience" xcrun simctl bootstatus "$udid" -b >/dev/null &
                child=$!
                wait "$child" || boot='not booted'
                child=''
                echo "Simulator $boot after $((SECONDS - began)) s"
            fi
            booted=1
        fi
        set -- -enableCodeCoverage NO "$@"
    fi
    run_xcodebuild "$app" "$action" "$log" -resultBundlePath "$bundle" -parallel-testing-enabled NO \
        -collect-test-diagnostics never "$@"
}

mkdir -p build/test-unit
udid='' owned=0 child='' watcher='' summary='' built=0 booted=0
locks=()
delete_simulator() {
    if (( ci )); then
        python3 scripts/bounded_run.py 60 xcrun simctl delete "$udid"
    else
        xcrun simctl delete "$udid"
    fi
}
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
        if (( ! owned )); then
            :                                                                   # the machine's own
        elif (( keep )); then
            echo "Kept simulator: $udid"
        elif ! delete_simulator >/dev/null; then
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
simulator=$(python3 scripts/test-unit-simulator.py)
IFS='|' read -r udid owned simulator <<< "$simulator"
if (( owned )); then echo "Simulator: $simulator (new)"; else echo "Simulator: $simulator (the machine's own)"; fi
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
python3 - "$summary" "$simulator" <<'PY'
import json, sys
with open(sys.argv[1]) as file:
    rows = [json.loads(line) for line in file]
flaky = sum(r.get('flaky', 0) for r in rows)
print(f"Total: {sum(r['tests'] for r in rows)} tests, {sum(r['failures'] for r in rows)} failures, "
      f"{sum(r['duration'] for r in rows):.2f}s; {sum(not r['ok'] for r in rows)} app runs failed; {sys.argv[2]}"
      + (f"; {flaky} flaky (passed on a rerun)" if flaky else ""))
PY
rm "$summary"
exit "$failed"
