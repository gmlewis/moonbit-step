#!/usr/bin/env bash
# publish-gh-pages.sh — Build and publish the static GitHub Pages catalog for
# gmlewis/moonbit-step onto an orphan `gh-pages` branch without touching the
# currently checked-out branch (`master`).
#
# Usage:
#   ./publish-gh-pages.sh                     # build all examples + components (smart-cached) & force-push gh-pages
#   ./publish-gh-pages.sh --local-only        # build _site/ locally without pushing
#   ./publish-gh-pages.sh --only 38,bearing   # build only selected examples/components
#   ./publish-gh-pages.sh --skip-components   # build only top-level examples/
#   ./publish-gh-pages.sh --jobs 6            # build up to 6 models in parallel
#   ./publish-gh-pages.sh --no-cache          # ignore gh-pages cache and rebuild everything
set -euo pipefail

cd "$(dirname "$0")"

die() { echo "error: $*" >&2; exit 1; }
note() { echo "==> $*"; }

LOCAL_ONLY=0
SKIP_COMPONENTS=0
STYLE_ONLY=0
NO_CACHE=0
NO_FETCH=0
JOBS=""
ONLY=""

CACHE_DIR=""
STAGE_DIR=""
cleanup() {
  if [[ -n "$CACHE_DIR" ]]; then
    rm -rf "$CACHE_DIR"
  fi
  if [[ -n "$STAGE_DIR" ]]; then
    rm -rf "$STAGE_DIR"
  fi
}
trap cleanup EXIT

usage() {
  cat <<'EOF'
publish-gh-pages.sh — Build and publish the GitHub Pages catalog (`gh-pages`).

Usage:
  ./publish-gh-pages.sh [options]

Options:
  --local-only, --no-push  Build `_site/` locally without pushing to GitHub
  --style-only             Refresh HTML/CSS/JS only (no model/STEP/GLB rebuilds)
  --only LIST              Comma-separated example/component names (e.g. 38,bearing)
  --skip-components        Build only top-level `examples/` (skip `components/`)
  --jobs N                 Number of models to build in parallel
  --no-cache, --force      Ignore cached gh-pages artifacts and rebuild all selected models
  --no-fetch               Skip fetching origin/gh-pages (still uses local `_site/` if present)
  -h, --help               Show this help and exit
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    --local-only | --no-push) LOCAL_ONLY=1; shift ;;
    --skip-components) SKIP_COMPONENTS=1; shift ;;
    --style-only) STYLE_ONLY=1; shift ;;
    --no-cache | --force) NO_CACHE=1; shift ;;
    --no-fetch) NO_FETCH=1; shift ;;
    --jobs) JOBS="${2:-}"; [[ -n "$JOBS" ]] || die "--jobs requires an argument"; shift 2 ;;
    --jobs=*) JOBS="${1#*=}"; shift ;;
    --only) ONLY="${2:-}"; shift 2 ;;
    --only=*) ONLY="${1#*=}"; shift ;;
    *) die "unknown option: $1" ;;
  esac
done

for cmd in git python3; do
  command -v "$cmd" >/dev/null 2>&1 || die "$cmd not found on PATH"
done

BUILD_ARGS=(--out _site)
if (( SKIP_COMPONENTS )); then
  BUILD_ARGS+=(--skip-components)
fi
if (( STYLE_ONLY )); then
  BUILD_ARGS+=(--style-only)
fi
if (( NO_CACHE )); then
  BUILD_ARGS+=(--no-cache)
fi
if [[ -n "$JOBS" ]]; then
  BUILD_ARGS+=(--jobs "$JOBS")
fi
if [[ -n "$ONLY" ]]; then
  BUILD_ARGS+=(--only "$ONLY")
fi

if (( ! NO_CACHE && ! STYLE_ONLY )); then
  CACHE_SELECTED=""
  if (( ! NO_FETCH )); then
    ORIGIN_URL_CACHE="$(git remote get-url origin 2>/dev/null || true)"
    if [[ -n "$ORIGIN_URL_CACHE" ]]; then
      CACHE_DIR="$(mktemp -d /tmp/gh-pages-step-cache-XXXXXX)"
      note "Fetching remote gh-pages cache from ${ORIGIN_URL_CACHE} ..."
      if git fetch --depth=1 "$ORIGIN_URL_CACHE" gh-pages >/dev/null 2>&1 &&
         git archive FETCH_HEAD | tar -x -C "$CACHE_DIR"; then
        CACHE_SELECTED="$CACHE_DIR"
      else
        note "Remote gh-pages cache unavailable; falling back to local _site/ if present."
        rm -rf "$CACHE_DIR"
        CACHE_DIR=""
      fi
    fi
  fi
  if [[ -z "$CACHE_SELECTED" && -f "_site/manifest.json" ]]; then
    CACHE_SELECTED="_site"
  fi
  if [[ -n "$CACHE_SELECTED" ]]; then
    BUILD_ARGS+=(--cache-from "$CACHE_SELECTED")
  fi
fi

note "Generating GitHub Pages static site in _site/ ..."
moon run scripts/build-gh-pages -- "${BUILD_ARGS[@]}"

MAX_FILE_MB=30
note "Checking _site/ for files larger than ${MAX_FILE_MB} MiB ..."
if ! python3 - _site "$MAX_FILE_MB" <<'PY'
import sys
from pathlib import Path

root = Path(sys.argv[1])
max_mb = float(sys.argv[2])
max_bytes = int(max_mb * 1024 * 1024)
oversized = sorted(
    (
        (p.stat().st_size, p.relative_to(root))
        for p in root.rglob("*")
        if p.is_file() and p.stat().st_size > max_bytes
    ),
    reverse=True,
)
if oversized:
    print(
        f"error: refusing to publish — {len(oversized)} file(s) in {root}/ exceed {max_mb:.0f} MiB:",
        file=sys.stderr,
    )
    for sz, rel in oversized:
        print(f"  {sz / (1024 * 1024):6.2f} MiB  {rel}", file=sys.stderr)
    sys.exit(1)
PY
then
  if (( LOCAL_ONLY )); then
    echo "warning: local-only build has files exceeding ${MAX_FILE_MB} MiB (publishing will be blocked)." >&2
  else
    exit 1
  fi
fi

if (( LOCAL_ONLY )); then
  note "Local-only build complete. Preview with:"
  echo "  python3 -m http.server --directory _site 8080"
  echo "  open http://127.0.0.1:8080/"
  exit 0
fi

ORIGIN_URL="$(git remote get-url origin)"
VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -n 1)"
MODULE="$(sed -n 's/^name *= *"\([^"]*\)".*/\1/p' moon.mod | head -n 1)"
REPO_SLUG="$(printf '%s' "$ORIGIN_URL" | sed -E 's#^(git@github\.com:|https://github\.com/)##; s/\.git$//')"

STAGE_DIR="$(mktemp -d /tmp/gh-pages-step-XXXXXX)"

note "Staging orphan gh-pages commit in $STAGE_DIR (leaving master untouched) ..."
cp -R _site/. "$STAGE_DIR/"
touch "$STAGE_DIR/.nojekyll"

(
  cd "$STAGE_DIR"
  git init -q
  git checkout -q -b gh-pages
  git add -A
  git commit -q -m "Publish GitHub Pages for ${MODULE}@${VERSION}"
  note "Force-pushing gh-pages to ${ORIGIN_URL} ..."
  git push --force "$ORIGIN_URL" HEAD:refs/heads/gh-pages
)

if command -v gh >/dev/null 2>&1 && [[ -n "$REPO_SLUG" ]]; then
  note "Ensuring GitHub Pages is enabled for ${REPO_SLUG} (branch: gh-pages) ..."
  if ! gh api "repos/${REPO_SLUG}/pages" >/dev/null 2>&1; then
    gh api -X POST "repos/${REPO_SLUG}/pages" \
      -f "source[branch]=gh-pages" \
      -f "source[path]=/" >/dev/null ||
      echo "warning: could not auto-enable GitHub Pages via gh api; enable gh-pages in repo Settings -> Pages." >&2
  fi
fi

OWNER="${REPO_SLUG%%/*}"
REPO_NAME="${REPO_SLUG#*/}"
note "Published! Site will be live shortly at: https://${OWNER}.github.io/${REPO_NAME}/"
