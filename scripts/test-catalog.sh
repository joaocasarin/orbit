#!/bin/sh
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
server=
trap '[ -z "$server" ] || { kill "$server" && wait "$server"; } 2>/dev/null || :; rm -rf "$work"' EXIT
catalog=$root/scripts/catalog.sh

fail() {
    echo "$1" >&2
    exit 1
}

# make_zip <folder> <name> <version> <minimum Orbit>
make_zip() {
    moon=$1/$2.moon
    rm -rf "$moon" "$1/$2.zip"
    mkdir -p "$moon/Contents/Resources"
    cp "$root/Samples/Counter/Info.plist" "$moon/Contents/"
    cp "$root/Samples/Counter/Icon.png" "$moon/Contents/Resources/"
    set_keys "$moon/Contents/Info.plist" CFBundleIdentifier "\"com.joaocasarin.orbit.$2\"" \
        CFBundleShortVersionString "\"$3\"" OrbitMinimumVersion "\"$4\""
    zip_moon "$1/$2.zip" "$moon"
}

# zip_moon <zip> <folder or file>...
zip_moon() {
    rm -f "$1"
    python3 -I -m zipfile -c "$@"
}

# set_keys <Info.plist> [<key> <JSON value>]...
set_keys() {
    python3 -I -c '
import json, plistlib, sys
path, pairs = sys.argv[1], sys.argv[2:]
with open(path, "rb") as file:
    info = plistlib.load(file)
for key, value in zip(pairs[::2], pairs[1::2]):
    info[key] = json.loads(value)
with open(path, "wb") as file:
    plistlib.dump(info, file)
' "$@"
}

# refuses <text> <command>...
refuses() {
    text=$1
    shift
    if message=$("$@" 2>&1 >/dev/null); then fail "Not refused: $text"; fi
    case $message in
        *"$text"*) ;;
        *) fail "Expected \"$text\", got: $message" ;;
    esac
}

sign() {
    "$catalog" sign "$work/key" "$work/catalog.json" "$@"
}

# moons <catalog> <jq filter>: reads the signed list
moons() {
    jq -r ".payload | @base64d | fromjson | .moons$2" "$1"
}

# A missing tool is named. The others are only stubs: nothing runs before the check.
for missing in openssl curl jq unzip python3; do
    mkdir "$work/without-$missing"
    for tool in openssl curl jq unzip python3; do
        [ "$tool" = "$missing" ] && continue
        printf '#!/bin/sh\nexit 1\n' >"$work/without-$missing/$tool"
        chmod +x "$work/without-$missing/$tool"
    done
    refuses "This needs $missing" env PATH="$work/without-$missing" /bin/sh "$catalog" public "$work/key"
done
# An openssl that can't make or use an Ed25519 key, like macOS's own.
mkdir "$work/old"
printf '#!/bin/sh\nexit 1\n' >"$work/old/openssl"
chmod +x "$work/old/openssl"
refuses "This needs OpenSSL 3 or newer" env PATH="$work/old:$PATH" "$catalog" key "$work/key"
[ ! -e "$work/key" ] || fail "An old openssl left a key"

public=$("$catalog" key "$work/key")
[ "$("$catalog" public "$work/key")" = "$public" ] || fail "public differs from the key's"
[ "$(openssl pkey -in "$work/key" -pubout -outform DER | tail -c 32 | openssl base64 -A)" = "$public" ] ||
    fail "public is not the raw key"
case $(ls -l "$work/key") in -rw-------*) ;; *) fail "The key is readable by others" ;; esac
cp "$work/key" "$work/key.copy"
refuses "Cannot create" "$catalog" key "$work/key"
cmp -s "$work/key" "$work/key.copy" || fail "key overwrote a key"

# A PEM pasted into a secret: CRLF and blank space around it.
{ printf '\r\n  '; sed 's/$/  \r/' "$work/key"; printf '\r\n\r\n'; } >"$work/key.pasted"
[ "$("$catalog" public "$work/key.pasted")" = "$public" ] || fail "public differs for the pasted key"
openssl genpkey -algorithm x25519 -out "$work/x25519"
refuses "is not a private key" "$catalog" public "$work/x25519"
openssl genpkey -algorithm ed25519 -aes256 -pass pass:secret -out "$work/encrypted"
refuses "is not a private key" "$catalog" public "$work/encrypted"
echo 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=' >"$work/raw"
refuses "is not a private key" "$catalog" public "$work/raw"

# A space in the path, as in many home folders.
mkdir "$work/a folder"
make_zip "$work/a folder" counter 1.0.0 0.0.1
"$catalog" sign "$work/key" "$work/a folder/catalog.json" https://example.com/counter "$work/a folder/counter.zip" >"$work/out"
[ "$(cat "$work/out")" = "Counter 1.0.0" ] || fail "Wrong output: $(cat "$work/out")"
signed=$work/a\ folder/catalog.json
[ "$(moons "$signed" '[0].id')" = com.joaocasarin.orbit.counter ] || fail "Wrong ID"
expected=$(openssl dgst -sha256 -r <"$work/a folder/counter.zip")
[ "$(moons "$signed" '[0].sha256')" = "${expected%% *}" ] || fail "Wrong SHA-256"
[ "$(moons "$signed" '[0] | keys | join(" ")')" = "icon id minimumOrbit name repository sha256 summary version" ] ||
    fail "Wrong fields"

# Orbit checks the signature over the payload's exact bytes.
openssl pkey -in "$work/key" -pubout -out "$work/key.public"
jq -j .payload "$signed" | openssl base64 -d -A >"$work/payload"
jq -j .signature "$signed" | openssl base64 -d -A >"$work/signature"
openssl pkeyutl -verify -pubin -inkey "$work/key.public" -rawin -in "$work/payload" -sigfile "$work/signature" >/dev/null ||
    fail "Wrong signature"

sign >/dev/null
[ "$(moons "$work/catalog.json" '')" = "[]" ] || fail "The catalog is not an empty one"
cp "$work/catalog.json" "$work/good.json"

# refused <text>: signing counter.zip fails and leaves the catalog as it was
refused() {
    refuses "$1" sign https://example.com/counter "$work/counter.zip"
    cmp -s "$work/good.json" "$work/catalog.json" || fail "A failed run changed the catalog: $1"
}

# change <key> <JSON value>: a counter.zip with that Info.plist value
change() {
    make_zip "$work" counter 1.0.0 0.0.1
    set_keys "$moon/Contents/Info.plist" "$1" "$2"
    zip_moon "$work/counter.zip" "$moon"
}

make_zip "$work" counter 1.0.0 0.0.1
refuses "com.joaocasarin.orbit.counter is listed twice" \
    sign https://example.com/a "$work/counter.zip" https://example.com/b "$work/counter.zip"
for address in http://example.com/counter ftp://example.com/counter https:///counter counter; do
    refuses "must be https, or http on localhost" sign "$address" "$work/counter.zip"
done
sign http://localhost:8787/counter "$work/counter.zip" >/dev/null
cp "$work/catalog.json" "$work/good.json"

for key in NSPrincipalClass CFBundleIdentifier CFBundleDisplayName CFBundleShortVersionString \
    OrbitMinimumVersion OrbitSummary OrbitPermissions; do
    change "$key" 1
    refused "$key"
done
change OrbitPermissions '[1]'
refused OrbitPermissions
for key in OrbitScreenWidth OrbitScreenHeight OrbitContract; do
    for value in '"1"' true; do
        change "$key" "$value"
        refused "$key"
    done
done
change OrbitContract 1.5
refused OrbitContract
change OrbitScreenWidth 460.5
sign https://example.com/counter "$work/counter.zip" >/dev/null || fail "A real width is refused"
cp "$work/catalog.json" "$work/good.json"

change CFBundleIdentifier '"com.joaocasarin.counter"'
refused 'must be com.<GitHub username>.orbit.<name>'
change CFBundleIdentifier '"com.joaocasarin.orbit.other"'
refused "must be named other.zip"
make_zip "$work" counter 1.0 0.0.1
refused 'CFBundleShortVersionString "1.0" must be x.y.z'
make_zip "$work" counter 1.0.0 1.0
refused 'OrbitMinimumVersion "1.0" must be x.y.z'
change CFBundleShortVersionString '"1.0.0\n"'
refused CFBundleShortVersionString
make_zip "$work" counter 1000000000000000000.0.0 0.0.1
refused 'must be x.y.z'
make_zip "$work" counter 999999999999999999.0.0 0.0.1
sign https://example.com/counter "$work/counter.zip" >/dev/null || fail "A number of 18 digits is refused"
cp "$work/catalog.json" "$work/good.json"

# Xcode can write a binary Info.plist.
make_zip "$work" counter 1.0.0 0.0.1
python3 -I -c '
import plistlib, sys
with open(sys.argv[1], "rb") as file:
    info = plistlib.load(file)
with open(sys.argv[1], "wb") as file:
    plistlib.dump(info, file, fmt=plistlib.FMT_BINARY)
' "$moon/Contents/Info.plist"
zip_moon "$work/counter.zip" "$moon"
sign https://example.com/counter "$work/counter.zip" >/dev/null || fail "A binary Info.plist is refused"
cp "$work/catalog.json" "$work/good.json"

# png <file> <width> <height>: noise, so that a large one stays large
png() {
    python3 -I -c '
import os, struct, sys, zlib
width, height = int(sys.argv[2]), int(sys.argv[3])
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
rows = b"".join(b"\0" + os.urandom(width * 3) for _ in range(height))
with open(sys.argv[1], "wb") as file:
    file.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
               + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
' "$@"
}

# icon <command>...: a counter.zip whose Icon.png the command writes
icon() {
    make_zip "$work" counter 1.0.0 0.0.1
    "$@"
    zip_moon "$work/counter.zip" "$moon"
}

resources=$work/counter.moon/Contents/Resources
icon png "$resources/Icon.png" 143 144
refused "Icon.png must be a PNG of at least 144 x 144 px"
icon png "$resources/Icon.png" 144 143
refused "Icon.png must be"
icon cp "$root/README.md" "$resources/Icon.png"
refused "Icon.png must be"
icon rm "$resources/Icon.png"
refused "missing Icon.png"
# Larger than an argument can be.
png "$work/large.png" 300 300
icon cp "$work/large.png" "$resources/Icon.png"
sign https://example.com/counter "$work/counter.zip" >/dev/null
moons "$work/catalog.json" '[0].icon' | openssl base64 -d -A | cmp -s - "$work/large.png" || fail "Wrong large icon"
cp "$work/catalog.json" "$work/good.json"

make_zip "$work" counter 1.0.0 0.0.1
cp -R "$moon" "$work/second.moon"
zip_moon "$work/counter.zip" "$moon" "$work/second.moon"
refused "expected one .moon"
zip_moon "$work/counter.zip" "$moon/Contents"
refused "expected one .moon"
echo garbage >"$work/counter.zip"
refused "cannot unzip"
python3 -I -c 'import sys; open(sys.argv[1], "wb").truncate(200000001)' "$work/counter.zip"
refused "larger than 200 MB"

# A link could point at the key, and what it points at would be published.
# macOS's unzip already refuses an absolute one, so this one is relative.
# link <path in the zip>: a counter.zip where that path is a symbolic link
link() {
    make_zip "$work" counter 1.0.0 0.0.1
    python3 -I -c '
import os, sys, zipfile
source, target, linked = sys.argv[1:]
with zipfile.ZipFile(target, "w") as archive:
    for folder, _, files in os.walk(source):
        for name in files:
            path = os.path.join(folder, name)
            inside = os.path.relpath(path, os.path.dirname(source)).replace(os.sep, "/")
            if inside != linked and not inside.startswith(linked + "/"):
                archive.write(path, inside)
    entry = zipfile.ZipInfo(linked)
    entry.create_system = 3
    entry.external_attr = 0o120777 << 16
    archive.writestr(entry, "elsewhere")
' "$moon" "$work/counter.zip" "$1"
    refused "symbolic link"
}
link counter.moon
link counter.moon/Contents/Info.plist
link counter.moon/Contents/Resources/Icon.png
link counter.moon/Contents/Resources

# update, against a local server that stands in for GitHub
host=http://127.0.0.1:8788
export GITHUB_API_URL=$host GITHUB_REPOSITORY=o/orbit
mkdir -p "$work/server" "$work/site"
ready=${work##*/}
touch "$work/server/$ready"
python3 -I -m http.server 8788 --bind 127.0.0.1 --directory "$work/server" >"$work/server.log" 2>&1 &
server=$!
tries=0
# The file's name is new each run, so another server on the port cannot answer for this one.
until curl -fs --max-time 1 -o /dev/null "$host/$ready"; do
    kill -0 "$server" 2>/dev/null || fail "Cannot start the test server: is port 8788 taken?"
    tries=$((tries + 1))
    [ "$tries" -lt 100 ] || fail "The test server does not answer"
    sleep 0.1
done

# zip_url <name> <version> [<minimum Orbit>]: makes the zip and prints its address
zip_url() {
    mkdir -p "$work/server/zips/$1-$2"
    make_zip "$work/server/zips/$1-$2" "$1" "$2" "${3:-0.0.1}"
    echo "$host/zips/$1-$2/$1.zip"
}

# release <tag> [<zip address>...]
release() {
    tag=$1
    shift
    printf '%s\n' "$@" | jq -Rn --arg tag "$tag" '{tag_name: $tag, draft: false, prerelease: false,
        assets: [inputs | select(. != "") | {name: split("/")[-1], browser_download_url: .}]}'
}

# publish <repository> [<release>...]
publish() {
    mkdir -p "$work/server/repos/o/$1"
    file=$work/server/repos/o/$1/releases
    shift
    printf '%s\n' "$@" | jq -s . >"$file"
}

# update [<moons.txt, as a printf format>]
update() {
    printf "${1-https://github.com/o/counter\n}" >"$work/site/moons.txt"
    "$catalog" update "$work/key" "$work/site"
}

# lists <name and version>...
lists() {
    expected=$(printf '%s\n' "$@")
    actual=$(jq -r '.payload|@base64d|fromjson|.moons[]|"\(.id|split(".")[-1]) \(.version)"' "$work/site/catalog.json")
    [ "$actual" = "$expected" ] || fail "Expected $expected, got: $actual"
}

# empty: the catalog is signed and lists no moon
empty() {
    jq -e '.signature != "" and (.payload|@base64d|fromjson) == {moons: []}' "$work/site/catalog.json" >/dev/null ||
        fail "The catalog is not an empty one"
}

# says <text>: the last update's output has it
says() {
    case $out in
        *"$1"*) ;;
        *) fail "Expected \"$1\", got: $out" ;;
    esac
}

one=$(zip_url counter 0.0.1)
two=$(zip_url counter 0.0.2)

publish orbit
publish counter "$(release v0.0.1 "$one")"
out=$(update)
says "- counter 0.0.1 needs Orbit 0.0.1, not released yet"
says "No moon to list."
says "Catalog updated."
empty

publish orbit "$(release v0.0.1)"
publish counter "$(release v0.0.1 "$one")" "$(release v0.0.2 "$two")"
out=$(update)
says "Catalog updated."
lists "counter 0.0.2"

cp "$work/site/catalog.json" "$work/good.json"
out=$(update)
says "Nothing changed."
cmp -s "$work/good.json" "$work/site/catalog.json" || fail "An unchanged catalog was rewritten"

# unchanged <text> <moons.txt>: refused, and the catalog stays
unchanged() {
    refuses "$1" update "$2"
    cmp -s "$work/good.json" "$work/site/catalog.json" || fail "A failed run changed the catalog: $1"
}

unchanged https://github.com/o/gone 'https://github.com/o/counter\nhttps://github.com/o/gone\n'
unchanged 'https://github.com/o/counter/: not an address' 'https://github.com/o/counter/\n'
unchanged 'https://github.com/o/counter.git: not an address' 'https://github.com/o/counter.git\n'

publish broken "$(release v0.0.1 "$host/zips/missing/broken.zip")"
unchanged "https://github.com/o/broken v0.0.1" 'https://github.com/o/broken\n'
echo '<html>' >"$work/server/repos/o/broken/releases"
unchanged https://github.com/o/broken 'https://github.com/o/broken\n'
: >"$work/server/repos/o/broken/releases"
unchanged https://github.com/o/broken 'https://github.com/o/broken\n'

# A moon that only sign refuses: the error names its zip.
mkdir -p "$work/server/zips/bad"
make_zip "$work/server/zips/bad" counter 0.0.3 0.0.1
set_keys "$moon/Contents/Info.plist" OrbitSummary 1
zip_moon "$work/server/zips/bad/counter.zip" "$moon"
publish counter "$(release v0.0.3 "$host/zips/bad/counter.zip")"
unchanged "counter.zip: missing or wrong OrbitSummary" 'https://github.com/o/counter\n'

publish counter "$(release v0.0.2 "$one")"
unchanged v0.0.2 'https://github.com/o/counter\n'
publish counter "$(release v0.0.2 "$one" "$two")"
unchanged "more than one .zip" 'https://github.com/o/counter\n'

nine=$(zip_url counter 0.0.9)
ten=$(zip_url counter 0.0.10)
publish counter "$(release v0.0.10 "$ten")" "$(release v0.0.9 "$nine")" \
    "$(release v9.0.0 "$two" | jq '.draft = true')" \
    "$(release v9.0.1 "$two" | jq '.prerelease = true')" \
    "$(release windows-v9.0.0 "$two")" "$(release v9.0 "$two")"
out=$(update)
lists "counter 0.0.10"

publish counter "$(release v0.0.1 "$one")" "$(release v0.0.2 "$(zip_url counter 0.0.2 0.0.5)")"
publish prism "$(release v0.0.1)"
echo garbage >"$work/site/catalog.json"
out=$(update 'https://github.com/o/counter\nhttps://github.com/o/prism\n')
lists "counter 0.0.1"
says "- counter 0.0.2 needs Orbit 0.0.5, not released yet"
says "- prism: no moon released yet"

publish timer "$(release v0.0.1 "$(zip_url timer 0.0.1)")"
publish clock "$(release v0.0.1 "$(zip_url clock 0.0.1)")"
out=$(update 'https://github.com/o/counter\r\n\r\nhttps://github.com/o/timer\n\nhttps://github.com/o/clock')
lists "counter 0.0.1" "timer 0.0.1" "clock 0.0.1"

out=$(update 'https://github.com/o/counter\nhttps://github.com/o/timer\n')
lists "counter 0.0.1" "timer 0.0.1"
out=$(update)
lists "counter 0.0.1"

cp "$work/site/catalog.json" "$work/good.json"
rm "$work/site/moons.txt"
refuses moons.txt "$catalog" update "$work/key" "$work/site"
cmp -s "$work/good.json" "$work/site/catalog.json" || fail "A missing moons.txt changed the catalog"

out=$(update '')
says "No moon to list."
says "Catalog updated."
empty
cp "$work/site/catalog.json" "$work/good.json"
out=$(update '')
says "Nothing changed."
cmp -s "$work/good.json" "$work/site/catalog.json" || fail "An unchanged empty catalog was rewritten"

publish orbit "$(release v0.0.10)" "$(release v1.0)"
publish counter "$(release v0.0.1 "$(zip_url counter 0.0.1 0.0.9)")" "$(release v0.0.2 "$(zip_url counter 0.0.2 0.1.0)")"
out=$(update)
lists "counter 0.0.1"
says "- counter 0.0.2 needs Orbit 0.1.0, not released yet"

echo "All checks passed"
