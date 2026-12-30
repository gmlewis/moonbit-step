#!/bin/sh
# Cross-platform `cc` wrapper for MoonBit's native backend that links the local SolidCore
# Rust bridge (native/solidcore_bridge) so CSG booleans and edge features evaluate in-process.
#
# MoonBit's moon.pkg has no per-OS link configuration, so this wrapper supplies the platform
# link flags and finds (or builds) libsolidcore_bridge.a.
#   options(link: { "native": { "cc": "tools/mooncc-solidcore.sh" } })
# Optional override: MOONBIT_SOLDCORE_BRIDGE=/path/to/libsolidcore_bridge.a or its directory.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

LINKING=1
for arg in "$@"; do
  case "$arg" in
    -dumpmachine|-dumpversion|--version|-v|-E|-c) LINKING=0 ;;
  esac
done

find_lib_dir() {
  if [ -n "${MOONBIT_SOLDCORE_BRIDGE:-}" ]; then
    if [ -f "$MOONBIT_SOLDCORE_BRIDGE" ]; then
      dirname -- "$MOONBIT_SOLDCORE_BRIDGE"
      return 0
    fi
    if [ -f "$MOONBIT_SOLDCORE_BRIDGE/libsolidcore_bridge.a" ]; then
      echo "$MOONBIT_SOLDCORE_BRIDGE"
      return 0
    fi
    echo "mooncc-solidcore: MOONBIT_SOLDCORE_BRIDGE has no libsolidcore_bridge.a" >&2
    return 1
  fi
  LIB_DIR="$ROOT/native/solidcore_bridge/target/release"
  if [ ! -f "$LIB_DIR/libsolidcore_bridge.a" ]; then
    if ! command -v cargo >/dev/null 2>&1; then
      echo "mooncc-solidcore: libsolidcore_bridge.a not found and cargo is not installed." >&2
      echo "mooncc-solidcore: install Rust (https://rustup.rs) or set MOONBIT_SOLDCORE_BRIDGE." >&2
      return 1
    fi
    echo "mooncc-solidcore: building native/solidcore_bridge (first run only; several minutes)" >&2
    (cd "$ROOT/native/solidcore_bridge" && cargo build --release >&2) || return 1
  fi
  echo "$LIB_DIR"
}

if [ "$LINKING" = 1 ]; then
  LIB_DIR=$(find_lib_dir) || exit 1
else
  LIB_DIR=/nonexistent
fi

case "$(uname -s)" in
  Darwin)
    exec cc "$@" -L"$LIB_DIR" -lsolidcore_bridge -liconv
    ;;
  Linux)
    exec cc "$@" -L"$LIB_DIR" -lsolidcore_bridge -lpthread -ldl -lm
    ;;
  *)
    echo "mooncc-solidcore: unsupported operating system '$(uname -s)'." >&2
    exit 1
    ;;
esac
