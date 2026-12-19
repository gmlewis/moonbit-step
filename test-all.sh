#!/bin/bash
set -euo pipefail

# `moon.work` is a local, gitignored workspace manifest. When present, a bare
# `moon fmt|info|check|test` here also runs and rewrites the sibling repos.
# This suite tests only this module (as CI does), so hide the manifest for the
# duration of the run. Run `moon test` from the workspace root explicitly when
# you do want cross-repo integration tests.
restore_work_manifest() {
  if [ -f .moon.work.test-all ]; then
    mv .moon.work.test-all moon.work
  fi
}
if [ -f moon.work ]; then
  mv moon.work .moon.work.test-all
  trap restore_work_manifest EXIT
  trap 'restore_work_manifest; exit 130' INT
  trap 'restore_work_manifest; exit 143' TERM
elif [ -f .moon.work.test-all ]; then
  mv .moon.work.test-all moon.work
fi

run_quiet() {
  local log
  log="$(mktemp /tmp/test-all-step-XXXXXX)"
  if ! "$@" >"$log" 2>&1; then
    cat "$log" >&2
    rm -f "$log"
    return 1
  fi
  rm -f "$log"
}

run_quiet moon fmt
run_quiet moon info
test_log="$(mktemp /tmp/test-all-step-XXXXXX)"
if ! moon test -j 12 --deny-warn >"$test_log" 2>&1; then
  cat "$test_log" >&2
  rm -f "$test_log"
  exit 1
fi
grep '^Total tests:' "$test_log" || true
rm -f "$test_log"
run_quiet moon doc
run_quiet moon run --quiet scripts/check-doc-coverage --all
echo "Done."

# `moon run scripts/check-doc-links` (documentation, help-text and release
# hygiene) runs in CI; it scans every tracked file and is kept out of this
# fast local gate.
