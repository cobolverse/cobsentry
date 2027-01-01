#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Run the test suites and write machine-readable results.
#
#   scripts/test.sh                 all suites: unit property golden
#   scripts/test.sh unit golden     just those
#   PROP_CASES=50000 scripts/test.sh property
#
# Results: build/test-results/<suite>.json (and unit.xml, JUnit), plus
# build/test-results/summary.json. tools/agent_report.py reads them.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

# Tests build with runtime checks: an out-of-range subscript or reference
# modification stops the program instead of reading a neighbour's bytes.
TEST_COBFLAGS=${TEST_COBFLAGS:--debug}
export COB_CFLAGS=${COB_CFLAGS:--pipe -std=gnu17}
OUT=build/test-results
mkdir -p "$OUT" build/bin
suites=("$@")
[ ${#suites[@]} -eq 0 ] && suites=(unit property golden)

failed_suites=0

record() { # suite passed failed seconds
  printf '{"suite": "%s", "passed": %d, "failed": %d, "seconds": %s}\n' \
    "$1" "$2" "$3" "$4" > "$OUT/$1.json"
  if [ "$3" -ne 0 ]; then failed_suites=$((failed_suites + 1)); fi
}

run_unit() {
  local start=$SECONDS log=$OUT/unit.log
  timeout 15s python3 third_party/cutlass/cutlass.py tests/unit -I src/copy \
    --cobc-flags="$TEST_COBFLAGS" --junit "$OUT/unit.xml" 2>&1 \
    | grep -v -e _FORTIFY_SOURCE -e 'previous definition' | tee "$log"
  local summary passed failed errors
  summary=$(grep -E '^[0-9]+ tests: ' "$log" | tail -1)
  if [ -z "$summary" ]; then
    echo "unit: cutlass did not finish"
    record unit 0 1 $((SECONDS - start))
    return
  fi
  passed=$(sed -E 's/.* ([0-9]+) passed.*/\1/' <<<"$summary")
  failed=$(sed -E 's/.* ([0-9]+) failed.*/\1/' <<<"$summary")
  errors=$(sed -E 's/.* ([0-9]+) errors.*/\1/' <<<"$summary")
  record unit "$passed" $((failed + errors)) $((SECONDS - start))
}

run_host() {
  local start=$SECONDS suite=$1 file=$2
  if make --no-print-directory -s build build/sdkdrive build/faultdrive && \
      PYTHONPATH=tests/integration python3 "$file"; then
    record "$suite" 1 0 $((SECONDS - start))
  else
    record "$suite" 0 1 $((SECONDS - start))
  fi
}
run_property() { run_host property tests/property/model.py; }
run_golden() { run_host golden tests/golden/sessions.py; }

for s in "${suites[@]}"; do
  case $s in
    unit) run_unit ;;
    property) run_property ;;
    golden) run_golden ;;
    *) echo "scripts/test.sh: no suite '$s' (unit, property, golden)"; exit 2 ;;
  esac
done

python3 - "$OUT" "${suites[@]}" <<'PY'
import json, pathlib, sys
out = pathlib.Path(sys.argv[1])
suites = [json.loads((out / f"{name}.json").read_text()) for name in sys.argv[2:]]
(out / "summary.json").write_text(json.dumps({"suites": suites}, indent=2) + "\n")
for s in suites:
    print(f"{s['suite']:>9}: {s['passed']} passed, {s['failed']} failed")
PY

if [ "$failed_suites" -ne 0 ]; then
  echo "test: FAILED ($failed_suites suite(s)). Fix the code or the test;"
  echo "never skip, weaken or delete a test to get past this."
  exit 1
fi
echo "test: ok"
