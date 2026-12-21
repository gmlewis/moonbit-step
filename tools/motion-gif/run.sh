#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PATH="$HOME/.moon/bin:$PATH"

BIN="$SCRIPT_DIR/_build/native/release/build/motion_gif.exe"

(
  cd "$SCRIPT_DIR"
  moon build --release . --target native >/dev/null
)

if [[ ! -x "$BIN" ]]; then
  BIN="$SCRIPT_DIR/_build/native/release/build/gmlewis/motion_gif/motion_gif.exe"
fi

exec "$BIN" "$@"
