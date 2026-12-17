#!/bin/bash -ex

# `moon.work` is a local, gitignored workspace manifest. When present, a bare
# `moon fmt|info|check|test` here also runs and rewrites the sibling repos.
# This suite tests only this module (as CI does), so hide the manifest for the
# duration of the run. Run `moon test` from the workspace root explicitly when
# you do want cross-repo integration tests.
if [ -f moon.work ]; then
  mv moon.work .moon.work.test-all
  trap 'mv .moon.work.test-all moon.work' EXIT
fi

moon fmt
moon info
moon test -j 12 --deny-warn

# Public `///` docs feed `moon doc` / IDE hover; the coverage gate below
# must stay at zero problems repo-wide.
moon check
moon doc
moon run scripts/check-doc-coverage --all

# `moon run scripts/check-doc-links` (documentation, help-text and release
# hygiene) runs in CI; it scans every tracked file and is kept out of this
# fast local gate.
