#!/bin/sh
set -eu

version=${1:-0.0.1}
root=$(cd "$(dirname "$0")/.." && pwd)
# Outside ~/Desktop: an Orbit built there makes macOS ask for Desktop access and hang.
tmp=${TMPDIR:-/tmp}
work=${tmp%/}/orbit-dev
data=$work/DerivedData
site=$work/site
products=$data/Build/Products/Debug
key=$root/build/dev.key
running=orbit-dev/DerivedData/Build/Products/Debug/Orbit.app/Contents/MacOS/Orbit

fail() {
    echo "$1" >&2
    exit 1
}

check_no_orbit() {
    if pgrep -f 'Orbit.app/Contents/MacOS/Orbit' >/dev/null; then fail "Another Orbit is running. Quit it first."; fi
}

check_no_orbit
if lsof -iTCP:8787 -sTCP:LISTEN >/dev/null 2>&1; then fail "Port 8787 is taken."; fi

mkdir -p "$root/build" "$site"
[ -f "$key" ] || swift "$root/scripts/catalog.swift" key "$key" >/dev/null
public=$(KEY=$key swift -e 'import CryptoKit; import Foundation
let raw = Data(base64Encoded: try String(contentsOfFile: ProcessInfo.processInfo.environment["KEY"]!, encoding: .utf8))!
print(try Curve25519.Signing.PrivateKey(rawRepresentation: raw).publicKey.rawRepresentation.base64EncodedString())')

for scheme in Orbit Counter Trouble; do
    xcodebuild -project "$root/Orbit.xcodeproj" -scheme "$scheme" -configuration Debug \
        -destination "platform=macOS,arch=arm64" -derivedDataPath "$data" \
        ORBIT_CATALOG_KEY="$public" -quiet build
done

rm -rf "$work/Counter.moon"
ditto "$products/Counter.moon" "$work/Counter.moon"
plutil -replace CFBundleShortVersionString -string "$version" "$work/Counter.moon/Contents/Info.plist"
codesign --force --sign - "$work/Counter.moon"
counter=$site/counter/releases/download/v$version
trouble=$site/trouble/releases/download/v0.0.1
mkdir -p "$counter" "$trouble"
ditto -c -k --keepParent "$work/Counter.moon" "$counter/counter.zip"
ditto -c -k --keepParent "$products/Trouble.moon" "$trouble/trouble.zip"
swift "$root/scripts/catalog.swift" sign "$key" "$site/catalog.json" \
    http://localhost:8787/counter "$counter/counter.zip" \
    http://localhost:8787/trouble "$trouble/trouble.zip"

check_no_orbit
python3 -m http.server 8787 --bind 127.0.0.1 --directory "$site" >"$work/server.log" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
trap 'exit 130' INT TERM
until lsof -a -p "$server" -iTCP:8787 -sTCP:LISTEN >/dev/null 2>&1; do
    kill -0 "$server" 2>/dev/null || fail "Port 8787 is taken."
    sleep 0.1
done

echo "Serving $site"
# Run from the work folder: the instrumented build leaves a coverage file where it starts.
cd "$work"
"$products/Orbit.app/Contents/MacOS/Orbit" || true
# Orbit reopens itself after a crash or for a new version, so serve until no copy of this build is left.
# Two misses in a row: one can fall between the old process ending and the new one starting.
misses=0
while [ "$misses" -lt 2 ]; do
    sleep 3
    if pgrep -f "$running" >/dev/null; then misses=0; else misses=$((misses + 1)); fi
done
