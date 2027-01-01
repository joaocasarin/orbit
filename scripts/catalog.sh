#!/bin/sh
# Signs the list of moons that Orbit reads. Runs on Linux, macOS and Windows (Git Bash).
set -eu

usage() {
    cat >&2 <<USAGE
Usage: catalog.sh key <file>
       catalog.sh public <key file>
       catalog.sh sign <key file> <output> [<repository> <zip>]...
       catalog.sh update <key file> <folder>
USAGE
    exit 1
}

fail() {
    echo "$1" >&2
    exit 1
}

case ${1:-} in
    key | public) [ $# = 2 ] || usage ;;
    sign) [ $# -ge 3 ] && [ $(($# % 2)) = 1 ] || usage ;;
    update) [ $# = 3 ] || usage ;;
    *) usage ;;
esac

for tool in openssl curl jq unzip python3; do
    command -v "$tool" >/dev/null || fail "This needs $tool, which is not installed."
done
# jq on Windows ends its lines with CRLF unless it is told not to.
case $(uname -s) in
    MINGW* | MSYS*) jq() { command jq -b "$@"; } ;;
esac

work=$(mktemp -d)
partial=
trap 'rm -rf "$work" ${partial:+"$partial"}' EXIT
trap 'exit 130' HUP INT TERM

# macOS's own openssl, LibreSSL, can't use Ed25519 keys, and neither can OpenSSL before 3.
{ openssl genpkey -algorithm ed25519 -out "$work/probe" &&
    openssl pkeyutl -sign -rawin -inkey "$work/probe" -in "$work/probe" -out "$work/probe.signature"; } >/dev/null 2>&1 ||
    fail 'This needs OpenSSL 3 or newer. On macOS, with Homebrew:
    brew install openssl@3
    export PATH="$(brew --prefix openssl@3)/bin:$PATH"'

hex() {
    od -An -v -tx1 | tr -d ' \n'
}

# put <file> <output>: the output is the old file or the whole new one, never half of it
put() {
    [ ! -d "$2" ] || fail "$2 is a folder"
    partial=$(mktemp "$2.XXXXXX")
    cat "$1" >"$partial"
    chmod 644 "$partial"
    mv "$partial" "$2"
    partial=
}

# read_key <file>: writes a clean copy of it to $work/key.pem and sets $public.
# The key only ever goes from file to file, never into an argument or a message.
read_key() {
    # A PEM pasted into a secret may have CRLF line ends and blank space.
    { tr -d ' \t\r\n' <"$1" && echo; } >"$work/compact" || fail "Cannot read $1"
    {
        echo '-----BEGIN PRIVATE KEY-----'
        sed -n 's|^-----BEGINPRIVATEKEY-----\([A-Za-z0-9+/=]*\)-----ENDPRIVATEKEY-----$|\1|p' "$work/compact"
        echo '-----END PRIVATE KEY-----'
    } >"$work/key.pem"
    # The public half of an Ed25519 key is these 12 bytes and the 32 of the key.
    openssl pkey -in "$work/key.pem" -pubout -outform DER -out "$work/public" </dev/null >/dev/null 2>&1 &&
        [ "$(head -c 12 "$work/public" | hex)" = 302a300506032b6570032100 ] ||
        fail "$1 is not a private key"
    public=$(tail -c 32 "$work/public" | openssl base64 -A)
}

# Each value goes with its type, as {"int": 1}, so that jq can tell them apart.
plist_json() {
    python3 -I -c '
import json, plistlib, sys
def typed(value):
    if type(value) is list:
        return {"list": [typed(item) for item in value]}
    return {type(value).__name__: value if type(value) in (str, int, float, bool) else None}
with open(sys.argv[1], "rb") as file:
    print(json.dumps({key: typed(value) for key, value in plistlib.load(file).items()}))
' "$1" 2>/dev/null
}

# read_moon <repository> <zip>: adds the moon's entry to $work/moons
read_moon() {
    name=${2##*/}
    [ -f "$2" ] || fail "$2: no such file"
    # The two size limits are the ones in Orbit's CatalogClient.
    [ $(($(wc -c <"$2"))) -le 200000000 ] || fail "$name: larger than 200 MB"
    rm -rf "$work/zip"
    unzip -q -n "$2" -d "$work/zip" </dev/null >/dev/null 2>&1 || fail "$name: cannot unzip"
    [ $(($(find "$work/zip" -mindepth 1 -maxdepth 1 -name '*.moon' ! -name '._*' | wc -l))) = 1 ] ||
        fail "$name: expected one .moon"

    set -- "$1" "$2" "$work"/zip/*.moon
    plist=$3/Contents/Info.plist
    icon=$3/Contents/Resources/Icon.png
    # A link could point at any file, the key included, and that file would be published.
    for part in "$3" "$3/Contents" "$plist" "$3/Contents/Resources" "$icon"; do
        [ ! -L "$part" ] || fail "$name: ${part##*/} is a symbolic link"
    done

    [ -f "$plist" ] && plist_json "$plist" >"$work/plist.json" || fail "$name: cannot read Info.plist"
    problem=$(jq -r --arg zip "$name" '
        . as $info
        | def bad($key; $types):
            (($info[$key] // {none: null}) | keys[0]) as $type
            | select($types | index($type) | not)
            | "missing or wrong \($key) in Info.plist";
        first(
            bad("NSPrincipalClass", "CFBundleIdentifier", "CFBundleDisplayName", "CFBundleShortVersionString",
                "OrbitMinimumVersion", "OrbitSummary"; ["str"]),
            bad("OrbitScreenWidth", "OrbitScreenHeight"; ["int", "float"]),
            bad("OrbitContract"; ["int"]),
            (select(($info.OrbitPermissions.list // null) as $list | $list == null or any($list[]; has("str") | not))
                | "missing or wrong OrbitPermissions in Info.plist"),
            ($info.CFBundleIdentifier.str
                | select(test("\\Acom\\.[A-Za-z0-9-]+\\.orbit\\.[A-Za-z0-9-]+\\z") | not)
                | "CFBundleIdentifier \"\(.)\" must be com.<GitHub username>.orbit.<name>"),
            ($info.CFBundleIdentifier.str | split(".")[-1] + ".zip" | select(. != $zip) | "must be named \(.)"),
            (("CFBundleShortVersionString", "OrbitMinimumVersion") as $key
                | $info[$key].str
                # Up to 18 digits always fit in the 64-bit integers Orbit reads.
                | select(test("\\A[0-9]{1,18}(\\.[0-9]{1,18}){2}\\z") | not)
                | "\($key) \"\(.)\" must be x.y.z")
        )' "$work/plist.json")
    [ -z "$problem" ] || fail "$name: $problem"

    # A PNG starts with its signature and its size.
    [ -f "$icon" ] || fail "$name: missing Icon.png"
    small="$name: Icon.png must be a PNG of at least 144 x 144 px"
    header=$(head -c 24 "$icon" | hex)
    case $header in
        89504e470d0a1a0a0000000d49484452????????????????) ;;
        *) fail "$small" ;;
    esac
    size=${header#????????????????????????????????}
    [ $((0x${size%????????})) -ge 144 ] && [ $((0x${size#????????})) -ge 144 ] || fail "$small"

    # From a file: a large icon does not fit in an argument.
    openssl base64 -A -in "$icon" -out "$work/icon"
    sha256=$(openssl dgst -sha256 -r <"$2")
    jq -c --arg repository "$1" --rawfile icon "$work/icon" --arg sha256 "${sha256%% *}" '{
        id: .CFBundleIdentifier.str, name: .CFBundleDisplayName.str, summary: .OrbitSummary.str,
        version: .CFBundleShortVersionString.str, minimumOrbit: .OrbitMinimumVersion.str,
        icon: $icon, repository: $repository, sha256: $sha256
    }' "$work/plist.json" >>"$work/moons"
}

# sign <key file> <output> [<repository> <zip>]...
sign() {
    read_key "$1"
    output=$2
    shift 2
    : >"$work/moons"
    while [ $# != 0 ]; do
        case $1 in
            https://[!/?#:]* | http://localhost | http://localhost[:/]*) ;;
            *) fail "$1 must be https, or http on localhost" ;;
        esac
        read_moon "$1" "$2"
        shift 2
    done
    twice=$(jq -rs 'group_by(.id) | map(select(length > 1)) | .[0][0].id // empty' "$work/moons")
    [ -z "$twice" ] || fail "$twice is listed twice"

    # Orbit checks the signature over the payload's bytes, so sign exactly the file that goes in.
    jq -cs '{moons: .}' "$work/moons" >"$work/payload"
    openssl pkeyutl -sign -rawin -inkey "$work/key.pem" -in "$work/payload" -out "$work/signature"
    openssl base64 -A -in "$work/payload" -out "$work/payload64"
    openssl base64 -A -in "$work/signature" -out "$work/signature64"
    jq -nc --rawfile payload "$work/payload64" --rawfile signature "$work/signature64" \
        '{payload: $payload, signature: $signature}' >"$work/catalog"
    [ $(($(wc -c <"$work/catalog"))) -le 10000000 ] || fail "The catalog would be larger than 10 MB"
    put "$work/catalog" "$output"
    jq -r '"\(.name) \(.version)"' "$work/moons"
}

# releases <owner/name>: writes its versioned releases, newest first, to $work/releases
releases() {
    address=https://github.com/$1
    # curl leaves the old file behind when the answer is empty.
    rm -f "$work/response"
    # shortcut: reads one page, paginate when a repository passes 100 releases
    curl -fsS --retry 3 -H @"$work/auth" -o "$work/response" "$api/repos/$1/releases?per_page=100" ||
        fail "Cannot read the releases of $address"
    jq '[.[] | select((.draft or .prerelease) | not) | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))
         | {version: .tag_name[1:], zips: [.assets[] | select(.name | endswith(".zip")) | .browser_download_url]}]
        | sort_by(.version | split(".") | map(tonumber)) | reverse' "$work/response" >"$work/releases" &&
        [ -s "$work/releases" ] || fail "Cannot understand the releases of $address"
}

# value <key>: from the Info.plist of the release being looked at
value() {
    jq -er --arg key "$1" '.[$key].str // empty' "$work/plist.json" || fail "$release: missing $1 in Info.plist"
}

# update <key file> <folder>: signs <folder>/catalog.json from the newest releases of <folder>/moons.txt
update() {
    api=${GITHUB_API_URL:-https://api.github.com}
    folder=$2
    # A file keeps the token out of curl's arguments, which `ps` shows.
    : >"$work/auth"
    [ -z "${GH_TOKEN:-}" ] || printf 'Authorization: Bearer %s\n' "$GH_TOKEN" >"$work/auth"

    tr -d '\r' <"$folder/moons.txt" >"$work/list"
    releases "${GITHUB_REPOSITORY:-joaocasarin/orbit}"
    orbit=$(jq -r '.[0].version // ""' "$work/releases")

    key=$1
    set --
    count=0
    while read -r repository <&3 || [ -n "$repository" ]; do
        [ -n "$repository" ] || continue
        printf '%s\n' "$repository" | grep -Eq '^https://github\.com/[A-Za-z0-9-]+/[A-Za-z0-9._-]+$' &&
            [ "${repository%.git}" = "$repository" ] ||
            fail "$repository: not an address like https://github.com/<owner>/<name>"
        name=${repository##*/}
        releases "${repository#https://github.com/}"
        jq -r '.[] | select(.zips != []) | "\(.version) \(.zips | length) \(.zips[0])"' \
            "$work/releases" >"$work/candidates"
        [ -s "$work/candidates" ] || echo "- $name: no moon released yet"

        while read -r version zips url <&4; do
            release="$repository v$version"
            [ "$zips" = 1 ] || fail "$release: more than one .zip"
            count=$((count + 1))
            mkdir "$work/$count"
            # sign checks the zip's name, so it keeps the one it was published with.
            zip=$work/$count/${url##*/}
            curl -fsSL --retry 3 -o "$zip" "$url" || fail "$release: cannot download $url"
            unzip -p "$zip" '*.moon/Contents/Info.plist' >"$work/plist" || fail "$release: no moon in the .zip"
            # An unreadable plist leaves no keys, and value says which one is missing.
            plist_json "$work/plist" >"$work/plist.json" || :
            bundled=$(value CFBundleShortVersionString)
            [ "$bundled" = "$version" ] || fail "$release: the moon says version $bundled"
            minimum=$(value OrbitMinimumVersion)
            newest=$(printf '%s\n%s\n' "$minimum" "$orbit" | sort -V | tail -n 1)
            if [ "$newest" = "$orbit" ]; then
                set -- "$@" "$repository" "$zip"
                break
            fi
            echo "- $name $version needs Orbit $minimum, not released yet"
        done 4<"$work/candidates"
    done 3<"$work/list"

    sign "$key" "$work/catalog.json" "$@" >"$work/signed"
    sed 's/^/- /' "$work/signed"
    [ $# != 0 ] || echo "No moon to list."

    # Only the payloads are compared: what the catalog lists.
    new=$(jq -S '.payload | @base64d | fromjson' "$work/catalog.json")
    old=$(jq -S '.payload | @base64d | fromjson' "$folder/catalog.json" 2>/dev/null) || old=
    if [ "$new" = "$old" ]; then
        echo "Nothing changed."
    else
        put "$work/catalog.json" "$folder/catalog.json"
        echo "Catalog updated."
    fi
}

case $1 in
    key)
        openssl genpkey -algorithm ed25519 -out "$work/new.pem"
        # noclobber: never over a file that is there.
        (umask 077; set -C; cat "$work/new.pem" >"$2") 2>/dev/null || fail "Cannot create $2"
        read_key "$2"
        echo "$public"
        ;;
    public)
        read_key "$2"
        echo "$public"
        ;;
    sign)
        shift
        sign "$@"
        ;;
    update)
        shift
        update "$@"
        ;;
esac
