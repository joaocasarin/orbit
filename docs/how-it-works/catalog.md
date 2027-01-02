# Catalog

The catalog is the signed list of moons that Orbit offers in Find Moons. A moon runs with the same access to the Mac as Orbit, so the signature is what decides which code gets in.

## Contents

- [From a release to the user](#from-a-release-to-the-user)
- [The file](#the-file)
- [Check the signature](#check-the-signature)
- [Download a moon](#download-a-moon)
- [When Orbit looks](#when-orbit-looks)
- [Publish it](#publish-it)
- [The key](#the-key)
- [Testing it](#testing-it)

## From a release to the user

```mermaid
flowchart LR
    R[A moon's GitHub release] --> W[Catalog workflow, every hour]
    L[moons.txt] --> W
    W --> C[catalog.json, signed]
    C --> O[Orbit checks the signature]
    O --> D[Downloads the zip from the release]
    D --> H[Compares its SHA-256]
    H --> I[Installs and starts the moon]
```

Adding a moon is one line in `moons.txt`. After that, each new release of the moon reaches users without a change in Orbit.

## The file

`catalog.json` is in the `catalog` branch of Orbit's repository. It has two values in Base64:

```json
{ "payload": "…", "signature": "…" }
```

The payload is a JSON document with a `moons` array. Each entry is a [`CatalogMoon`](../../Orbit/Domain/Catalog.swift): ID, name, summary, version, minimum Orbit version, icon, repository and SHA-256. The download address isn't in it. Orbit works it out from the rest:

```swift
var download: URL {
    repository.appending(path: "releases/download/v\(version)/\(id.split(separator: ".").last ?? "").zip")
}
```

The signature covers the payload's exact bytes. That is why the payload travels as Base64 text: reading and writing JSON again could change a space or the order of the keys, and the signature would no longer match.

## Check the signature

Orbit uses Ed25519, through CryptoKit. The public key is in the app's `Info.plist`, put there when it is built:

```swift
guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
      key.isValidSignature(file.signature, for: file.payload) else { throw CatalogError.badSignature }
```

A bad signature refuses the whole list. With a good one, an entry that Orbit can't read, a repeated ID or an address that isn't `https` is left out, and the others stay. `http` is accepted only for `localhost`, for development.

Without a key, Orbit refuses every catalog. That is the case for a build made with `Cmd+R`.

## Download a moon

[`CatalogClient`](../../Orbit/System/CatalogClient.swift) reads the zip as it arrives, with `URLSession.bytes(for:)`, and does three things with each block of 64 KB: writes it to a temporary file, adds it to the SHA-256 and reports progress.

```swift
guard written <= limit else { throw tooLarge }
try handle.write(contentsOf: buffer)
hash.update(data: buffer)
```

The limits are 200 MB for a moon and 10 MB for the catalog, checked against what was announced and again against what arrives. If the SHA-256 isn't the one in the catalog, the file is deleted and nothing is unzipped.

[`RowState.of`](../../Orbit/Domain/RowState.swift) decides what each row of Find Moons shows, from the catalog, the installed version, the version in memory, the download and Orbit's own version. It is a plain function with no access to disk or network.

## When Orbit looks

Orbit reads the catalog when it starts, when its window opens and when Find Moons opens. The first two fail in silence. Several requests at the same time share one.

A blue dot on Find Moons means there is a moon, or a new version of an installed one, that the user hasn't seen in the list. Opening the list clears it. Orbit saves what was seen as `<ID>@<version>`, under `seenMoons` in its settings.

If a list was already loaded, it stays on the screen while Orbit looks again, and also if that fails.

## Publish it

[`scripts/catalog.sh`](../../scripts/catalog.sh) does all the work. It is a shell script that uses OpenSSL 3, so it runs on Linux, where GitHub's machines are quick to get, and doesn't depend on Xcode.

| Command | What it does |
|---|---|
| `key <file>` | Creates a private key and prints its public half |
| `public <key file>` | Prints the public half of a key |
| `sign <key file> <output> [<repository> <zip>]...` | Checks the zips and writes a signed catalog |
| `update <key file> <folder>` | Reads `moons.txt`, finds the newest release of each moon, and signs |

Two workflows call `update`:

| File | Branch | Runs |
|---|---|---|
| `.github/workflows/catalog.yml` | `catalog` | When `moons.txt` changes, and when the other one calls it. It does the work |
| [`.github/workflows/catalog.yml`](../../.github/workflows/catalog.yml) | `main` | Every hour, after an Orbit release, and by hand. It only calls the first |

There are two because GitHub runs schedules only from the default branch. The list is in its own branch so that adding a moon doesn't run Orbit's tests, which need a machine with Xcode 27.

`update` follows these rules:

- A release counts if its tag is `v` and three numbers, it isn't a draft or a pre-release, and it has a `.zip`.
- A version that needs an Orbit not released yet is held back, and the newest one that works is listed in its place. The run's summary says so.
- `catalog.json` changes only if what it lists changes. Each signature would otherwise make a new commit every hour.
- If anything fails, the published file stays as it was.

GitHub turns schedules off in a public repository after 60 days without activity. **Enable workflow**, in the Actions tab, turns this one on again.

## The key

| Half | Where it is |
|---|---|
| Private | The secret `ORBIT_CATALOG_PRIVATE_KEY`, in Orbit's repository. GitHub never shows a secret again, so keep a copy somewhere else |
| Public | The variable `ORBIT_CATALOG_KEY`, which the release workflow puts in the app |

Whoever has the private key can sign code that runs on the Mac of everyone who uses Orbit. Losing it means a new Orbit with another key, because the old one would refuse the new catalog.

After changing the key, delete `catalog.json` from the `catalog` branch. The workflow compares only the content, so it would otherwise keep the old signature.

## Testing it

| Where | What it covers |
|---|---|
| [`CatalogTests`](../../OrbitTests/CatalogTests.swift) | Signatures, and entries that must be left out |
| [`CatalogClientTests`](../../OrbitTests/CatalogClientTests.swift) | Downloads, limits, cancelling and being offline, with a fake network |
| [`RowStateTests`](../../OrbitTests/RowStateTests.swift) | Each state of a row |
| [`scripts/test-catalog.sh`](../../scripts/test-catalog.sh) | The script, with a local server in place of GitHub |

`scripts/run-dev.sh` signs a catalog with a key of its own, in `build/dev.pem`, and serves it at `http://localhost:8787`. [Developing Orbit](../../DEVELOP.md#run-it-with-moons) shows how to use it.
