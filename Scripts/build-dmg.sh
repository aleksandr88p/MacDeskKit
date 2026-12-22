#!/bin/sh
set -eu

root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$root"

version="$(tr -d '[:space:]' < "$root/VERSION")"
if [ -z "$version" ]; then
    printf 'ERROR: VERSION file is empty\n' >&2
    exit 1
fi

sh "$root/Scripts/build-app.sh"

app="$root/build/MacDeskKit.app"
dmg="$root/build/MacDeskKit-${version}.dmg"

if [ ! -d "$app" ]; then
    printf 'ERROR: App bundle not found at %s\n' "$app" >&2
    exit 1
fi

archs="$(/usr/bin/lipo -archs "$app/Contents/MacOS/MacDeskKit")"
case " $archs " in
    *" arm64 "*) ;;
    *)
        printf 'ERROR: Expected arm64 architecture, got: %s\n' "$archs" >&2
        exit 1
        ;;
esac

staging="$(mktemp -d "${TMPDIR:-/tmp}/macdeskkit-dmg.XXXXXX")"
trap 'rm -rf "$staging"' EXIT INT TERM

/usr/bin/ditto "$app" "$staging/MacDeskKit.app"
ln -s /Applications "$staging/Applications"

rm -f "$dmg"
/usr/bin/hdiutil create \
    -volname "MacDeskKit ${version}" \
    -srcfolder "$staging" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$dmg"

/usr/bin/hdiutil verify "$dmg"

printf '\nDMG: %s\n' "$dmg"
/usr/bin/shasum -a 256 "$dmg"
