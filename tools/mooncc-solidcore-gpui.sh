#!/bin/sh
# Cross-platform `cc` wrapper for MoonBit native executables that link both the
# local SolidCore Rust bridge (native/solidcore_bridge) and the gpui shim.
# It delegates to the gpui wrapper when present and appends the SolidCore
# library flags.
#   options(link: { "native": { "cc": "tools/mooncc-solidcore-gpui.sh" } })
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
    echo "mooncc-solidcore-gpui: MOONBIT_SOLDCORE_BRIDGE has no libsolidcore_bridge.a" >&2
    return 1
  fi
  LIB_DIR="$ROOT/native/solidcore_bridge/target/release"
  if [ ! -f "$LIB_DIR/libsolidcore_bridge.a" ]; then
    if ! command -v cargo >/dev/null 2>&1; then
      echo "mooncc-solidcore-gpui: libsolidcore_bridge.a not found and cargo is not installed." >&2
      echo "mooncc-solidcore-gpui: install Rust (https://rustup.rs) or set MOONBIT_SOLDCORE_BRIDGE." >&2
      return 1
    fi
    echo "mooncc-solidcore-gpui: building native/solidcore_bridge (first run only; several minutes)" >&2
    (cd "$ROOT/native/solidcore_bridge" && cargo build --release >&2) || return 1
  fi
  echo "$LIB_DIR"
}

find_gpui_cc() {
  for candidate in \
    "$ROOT/.mooncakes/gmlewis/gpui/tools/mooncc.sh" \
    "$ROOT/tools/actuator-studio/.mooncakes/gmlewis/gpui/tools/mooncc.sh" \
    "$ROOT/tools/gearbox-studio/.mooncakes/gmlewis/gpui/tools/mooncc.sh"; do
    if [ -f "$candidate" ]; then
      echo "$candidate"
      return 0
    fi
  done
  return 1
}

if [ "$LINKING" = 0 ]; then
  if GPUI_CC=$(find_gpui_cc); then
    exec "$GPUI_CC" "$@"
  fi
  exec cc "$@"
fi

GPUI_CC=$(find_gpui_cc) || {
  echo "mooncc-solidcore-gpui: gpui tools/mooncc.sh not found (run moon build once to fetch dependencies)" >&2
  exit 1
}
LIB_DIR=$(find_lib_dir) || exit 1

case "$(uname -s)" in
  Darwin)
    exec "$GPUI_CC" "$@" -L"$LIB_DIR" -lsolidcore_bridge -liconv
    ;;
  Linux)
    # libgpui_shim.a and libsolidcore_bridge.a each bundle Rust's std, so both
    # define rust_eh_personality (and other std runtime symbols). Prefer the
    # first definition rather than failing the link.
    exec "$GPUI_CC" "$@" -Wl,--allow-multiple-definition -L"$LIB_DIR" -lsolidcore_bridge -lpthread -ldl -lm
    ;;
  *)
    echo "mooncc-solidcore-gpui: unsupported operating system '$(uname -s)'." >&2
    exit 1
    ;;
esac
