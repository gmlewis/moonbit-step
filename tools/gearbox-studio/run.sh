#!/usr/bin/env bash
set -euo pipefail
CALLER_DIR="$(pwd)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      cat <<'EOF'
Gearbox Studio — interactive designer for 6 coaxial gearbox topologies.

Usage:
  tools/gearbox-studio/run.sh [options]

Options:
  -h, --help              Show this help and exit
  --kind <topology>       planetary, stepped, wolfrom, cycloidal, harmonic, or flat-harmonic
  --angle <radians>       Initial input angle in radians
  --export-step <file>    Write assembled ISO 10303-21 STEP
  --export-3mf <file>     Write OrcaSlicer-ready 3MF
  --export-mbtx <file>    Write standalone MoonBit .mbtx script
  --export-svg <file>     Write canvas SVG
  --export-gifs           Capture and export topology GIFs (requires a GUI session)
  --out-dir <dir>         Output directory for --export-gifs
  --target-mb <mb>        GIF size budget in MiB for --export-gifs
  --repo-root <dir>       Repository root (set automatically by run.sh)
  --export-dir <dir>      Initial save-dialog directory (set by run.sh to the caller's pwd)
EOF
      exit 0
      ;;
  esac
done

moon build . --target native

BIN="$SCRIPT_DIR/_build/native/debug/build/gmlewis/gearbox_studio/gearbox_studio.exe"
# Place the .app bundle outside _build/ so `moon clean`/`moon build` never
# deletes the bundle out from under a running process (which breaks macOS
# NSSavePanel XPC / com.apple.view-bridge).
APP_DIR="${XDG_CACHE_HOME:-$HOME/Library/Caches}/gearbox-studio"
APP="$APP_DIR/Gearbox Studio.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/gearbox_studio"
chmod +x "$APP/Contents/MacOS/gearbox_studio"
if [[ -f "$SCRIPT_DIR/assets/AppIcon.icns" ]]; then
  cp "$SCRIPT_DIR/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat >"$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>Gearbox Studio</string>
  <key>CFBundleDisplayName</key>
  <string>Gearbox Studio</string>
  <key>CFBundleIdentifier</key>
  <string>com.gmlewis.gearbox-studio</string>
  <key>CFBundleVersion</key>
  <string>1.0</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleExecutable</key>
  <string>gearbox_studio</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

# Resolve relative export paths and default save dialogs against the caller's
# working directory, not the repository root.
cd "$CALLER_DIR"

# Run synchronously for headless CLI exports; launch in the background for GUI mode.
for arg in "$@"; do
  case "$arg" in
    -h|--help|--export-*)
      exec "$APP/Contents/MacOS/gearbox_studio" --repo-root "$REPO_ROOT" --export-dir "$CALLER_DIR" "$@"
      ;;
  esac
done

LOG="/tmp/gearbox-studio.log"
nohup "$APP/Contents/MacOS/gearbox_studio" --repo-root "$REPO_ROOT" --export-dir "$CALLER_DIR" "$@" >"$LOG" 2>&1 &
echo "Started Gearbox Studio (PID $!) — logs: $LOG"
