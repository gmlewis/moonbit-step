#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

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

# Run synchronously for headless CLI exports; launch in the background for GUI mode.
for arg in "$@"; do
  case "$arg" in
    --export-*)
      exec "$APP/Contents/MacOS/gearbox_studio" --repo-root "$REPO_ROOT" "$@"
      ;;
  esac
done

LOG="/tmp/gearbox-studio.log"
nohup "$APP/Contents/MacOS/gearbox_studio" --repo-root "$REPO_ROOT" "$@" >"$LOG" 2>&1 &
echo "Started Gearbox Studio (PID $!) — logs: $LOG"
