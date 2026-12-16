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

# Documentation, help text, and comments must quote helpers this repository
# actually ships, so every copied command still runs. The same check keeps
# release hygiene: CHANGELOG.md must exist, carry exactly one `## [Unreleased]`
# heading, and head every `v0.2.*` tag newer than its oldest section.
moon run scripts/check-doc-links
