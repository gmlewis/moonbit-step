# Contributing

## Build and test

`./test-all.sh` is the whole gate: `moon fmt`, `moon info`, the MoonBit suite,
`moon check`, `moon doc`, the documentation coverage check, and the
documentation link check. When it passes locally, CI passes.

```sh
./test-all.sh                                       # everything
moon test --filter '*blender*'                      # while iterating
moon run tools/inspect -- --gearbox planetary       # fast, needs no OCCT
moon run scripts/validate-step -- --no-mesh /tmp/x.step
```

`./test-all.sh` hides `moon.work` for its run, so `moon` tests this module alone
even when the sibling `step` or `cad` checkouts are workspace members.

`moon test` needs Open CASCADE (`DRAWEXE`/`occt-draw`) and Python OCP installed;
CI installs both. Every evaluated-export test runs unconditionally, so do not add
availability guards that skip OCCT work.

## Where a test belongs

Write the failing test before the fix.

- `*_test.mbt` beside the package: public behavior.
- `*_wbtest.mbt`: private helpers, golden strings, and offsets.
- `mbt check` fences in `README.md` (also `README.mbt.md`) and
  `docs/*.mbt.md`: anything a reader copies, compiled by `moon test`.
- `scripts/<name>/main_wbtest.mbt`: a repository script's own rules, such as the
  changelog rules in `scripts/check-doc-links`.

## Documentation

`README.md`, `components/README.md`, `examples/*/README.md`, and
`tools/README.md` are user-facing; `docs/*.md` holds the architecture boundary
notes, and agent-only guidance goes in `AGENTS.md`. `CHANGELOG.md` needs an entry
under `## [Unreleased]` for anything a user would notice.

Three gates enforce the split: `moon run scripts/check-doc-coverage --all`
requires a `///` doc on every public declaration, `moon run scripts/check-doc-links`
fails on a dead helper command or a stale changelog, and `moon doc` builds the
site from those `///` comments. Never restate generated values (masses, sizes,
counts): they come from the code.

## Conventions that bite

- The library is kernel-free by design: booleans stay nominal and edge features
  are reported, not approximated. Trimming belongs to the engine path
  (`Design::to_step_evaluated()`, `scripts/csg_eval.py`, SolidCraft); read
  `docs/boundaries.md` before "fixing" it here.
- Run `moon fmt` and `moon info` before committing; CI fails on either diff.
  `pkg.generated.mbti` is generated — never hand-edit it.
- No generated artifacts in git (`_build/`, `components/examples/output/`,
  `components/testdata/golden/matrix.json`). Scratch STEP, PNG, and STL files go
  to `/tmp`.
- Never run `./update.sh`: it is the maintainer's dependency refresh, not a build
  step.
- New automation is a MoonBit `.mbtx` script or a `scripts/<name>/` package run
  with `moon run`, not a new Python or shell driver.
- American spelling, `///|` between MoonBit blocks, and a trailing newline in
  every file.
