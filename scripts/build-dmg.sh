#!/bin/bash
# Builds Orbit and packs it into build/Orbit-<version>.dmg: scripts/build-dmg.sh 1.0.1
# The release workflow runs this same script; BUILD_NUMBER sets the build number.
# ORBIT_CATALOG_KEY is the public key that scripts/catalog.swift prints; without it Orbit refuses every catalog.
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:-}"
fail() { echo "error: $*" >&2; exit 1; }
[[ "$version" =~ ^[0-9]+(\.[0-9]+){1,2}(-beta\.[0-9]+)?$ ]] || fail "version must look like 1.0.1 or 1.0.1-beta.1, got '$version'"
[[ "${ORBIT_CATALOG_KEY:-}" =~ ^[A-Za-z0-9+/]{43}=$ ]] || fail "ORBIT_CATALOG_KEY must be the catalog's public key"

# Orbit compares its version with the one each moon needs, so the app gets only the numbers: no -beta.1.
#
# A plain build signs the app with com.apple.security.get-task-allow, for the debugger, which lets other processes
# take over the app. The app built here goes without it, as an archive does.
xcodebuild -project Orbit.xcodeproj -scheme Orbit -configuration Release -destination "generic/platform=macOS" \
  -derivedDataPath build/DerivedData -quiet build CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  MARKETING_VERSION="${version%-beta.*}" CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-1}" ORBIT_CATALOG_KEY="$ORBIT_CATALOG_KEY"

work=$(mktemp -d)
stage="$work/stage"
mount="$work/mount"
mkdir "$stage" "$mount"
trap 'hdiutil detach -quiet "$mount" 2>/dev/null || true; rm -rf "$work"' EXIT
ditto build/DerivedData/Build/Products/Release/Orbit.app "$stage/Orbit.app"
ln -s /Applications "$stage/Applications"
# dmg/DS_Store holds the window layout Finder saved: size, icon positions and background.
# It finds the background by volume name, so the volume must be called Orbit.
mkdir "$stage/.background"
cp dmg/background.tiff "$stage/.background/"
cp dmg/DS_Store "$stage/.DS_Store"
cp dmg/VolumeIcon.icns "$stage/.VolumeIcon.icns"

dmg="build/Orbit-$version.dmg"
draft="$work/draft.dmg"
rm -f "$dmg"
# hdiutil sometimes fails with "Resource busy" on CI machines; retries spaced out get through.
for attempt in 1 2 3 4 5; do
  hdiutil create -ov -volname Orbit -srcfolder "$stage" -fs HFS+ -format UDRW "$draft" > /dev/null && break
  [ "$attempt" -lt 5 ] || fail "hdiutil could not create the disk image"
  sleep $((attempt * 10))
done

# The volume shows its own icon only with this attribute, which hdiutil does not copy from the folder.
hdiutil attach -quiet -nobrowse -mountpoint "$mount" "$draft"
xcrun SetFile -a C "$mount"
hdiutil detach -quiet "$mount" || { sleep 5; hdiutil detach -quiet -force "$mount"; }
hdiutil convert -quiet "$draft" -format UDZO -o "$dmg"

hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mount" "$dmg"
codesign --verify --deep --strict "$mount/Orbit.app" || fail "the app inside the disk image has a broken signature"
[ "$(readlink "$mount/Applications")" = /Applications ] || fail "the disk image has no Applications shortcut"
[[ "$(xcrun GetFileInfo -a "$mount")" == *C* ]] || fail "the disk image has no icon"
echo "Done: $dmg"
