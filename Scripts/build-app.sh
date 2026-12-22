#!/bin/sh
set -eu

root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$root"

version="$(tr -d '[:space:]' < "$root/VERSION")"
if [ -z "$version" ]; then
    printf 'ERROR: VERSION file is empty\n' >&2
    exit 1
fi

export CLANG_MODULE_CACHE_PATH="$root/.build/ModuleCache"
swift build --disable-sandbox --configuration release --product MacDeskKit
bin_path="$(swift build --disable-sandbox --configuration release --show-bin-path)"

mkdir -p "$root/build"
app="$root/build/MacDeskKit.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin_path/MacDeskKit" "$app/Contents/MacOS/MacDeskKit"
install -m 644 "$root/Assets/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
install -m 644 "$root/Assets/MenuMark.pdf" "$app/Contents/Resources/MenuMark.pdf"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>MacDeskKit</string>
    <key>CFBundleIdentifier</key><string>local.macdeskkit.app</string>
    <key>CFBundleName</key><string>MacDeskKit</string>
    <key>CFBundleDisplayName</key><string>MacDeskKit</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${version}</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
/usr/bin/plutil -lint "$app/Contents/Info.plist"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict "$app"
/usr/bin/touch "$app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" >/dev/null 2>&1 || true
/usr/bin/mdimport "$app" >/dev/null 2>&1 || true
printf '\n%s\n' "$app"
