#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT_DIR="${EVEROS_TEST_ROOT:-/Users/alexlan/ai-lab/everos-test}"
APP_NAME="EverOS Memory Studio.app"
BUILD_APP="$PROJECT_DIR/build/$APP_NAME"
DESKTOP_APP="$HOME/Desktop/$APP_NAME"
ROOT_APP="$ROOT_DIR/$APP_NAME"

cd "$PROJECT_DIR"
swift build -c release

rm -rf "$BUILD_APP"
mkdir -p "$BUILD_APP/Contents/MacOS" "$BUILD_APP/Contents/Resources"

cp "$PROJECT_DIR/.build/release/EverOSMemoryStudio" "$BUILD_APP/Contents/MacOS/EverOSMemoryStudio"
cp "$ROOT_DIR/app-icon/AppIcon.icns" "$BUILD_APP/Contents/Resources/AppIcon.icns"
cp "$ROOT_DIR/tools/_everos_common.py" "$BUILD_APP/Contents/Resources/_everos_common.py"
cp "$ROOT_DIR/tools/everos_import_memory_file.py" "$BUILD_APP/Contents/Resources/everos_import_memory_file.py"
cp "$ROOT_DIR/tools/codex_pull_everos_memory.py" "$BUILD_APP/Contents/Resources/codex_pull_everos_memory.py"

cat > "$BUILD_APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>EverOS Memory Studio</string>
  <key>CFBundleDisplayName</key>
  <string>EverOS Memory Studio</string>
  <key>CFBundleIdentifier</key>
  <string>local.everos.memory-studio</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleExecutable</key>
  <string>EverOSMemoryStudio</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleShortVersionString</key>
  <string>1.5.0</string>
  <key>CFBundleVersion</key>
  <string>10</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

chmod +x "$BUILD_APP/Contents/MacOS/EverOSMemoryStudio"
codesign --force --deep --sign - "$BUILD_APP" >/dev/null
codesign --verify --deep --strict "$BUILD_APP"

rm -rf "$DESKTOP_APP" "$ROOT_APP"
cp -R "$BUILD_APP" "$DESKTOP_APP"
cp -R "$BUILD_APP" "$ROOT_APP"
touch "$DESKTOP_APP" "$ROOT_APP"
qlmanage -r cache >/dev/null 2>&1 || true
osascript -e "tell application \"Finder\" to update POSIX file \"$DESKTOP_APP\"" >/dev/null 2>&1 || true

echo "$BUILD_APP"
echo "$DESKTOP_APP"
echo "$ROOT_APP"
