# Build a moon

This guide makes a small moon, tries it in Orbit and releases it. [The moon contract](contract.md) has the full rules behind each step.

The published Orbit trusts only its author's catalog, and for now that catalog takes only the author's moons. Yours can run in an Orbit you build:

- To test on your Mac, use the development build in [Try it in Orbit](#try-it-in-orbit). It creates a key for you.
- To keep using it or share it, make [your own Orbit](own-orbit.md), with your key and your catalog.

The examples use `octocat` as the GitHub username. Put yours in its place.

## Contents

- [Create a moon](#create-a-moon)
- [Try it in Orbit](#try-it-in-orbit)
- [Release](#release)
- [When something fails](#when-something-fails)
- [Checklist](#checklist)

## Create a moon

The example is Awake, a moon that keeps the Mac from sleeping while it is on. You need a Mac with Apple silicon, macOS 15 or later, and Xcode 27.3 or later.

### 1. Set up the project

Create a macOS project in Xcode with the **Bundle** template and call it `Awake`. Then set these build settings on its target:

| Setting | Value |
|---|---|
| `WRAPPER_EXTENSION` | `moon` |
| `PRODUCT_BUNDLE_IDENTIFIER` | `com.octocat.orbit.awake` |
| `MARKETING_VERSION` | `0.0.1` |
| `INFOPLIST_FILE` | `Info.plist` |
| `GENERATE_INFOPLIST_FILE` | `YES` |
| `ARCHS` | `arm64` |
| `MACOSX_DEPLOYMENT_TARGET` | `15.0` |
| `CODE_SIGN_STYLE` | `Manual` |
| `CODE_SIGN_IDENTITY` | `-` |
| `SWIFT_VERSION` | `6.0` |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | `MainActor` |
| `SWIFT_APPROACHABLE_CONCURRENCY` | `YES` |

The files end up like this:

```
Awake.xcodeproj
Info.plist
Awake/
  AwakeMoon.swift
  Icon.png
  OrbitMoon.swift
```

`Info.plist` stays outside the `Awake` folder so that Xcode doesn't also copy it as a resource. `OrbitMoon.swift` is a copy of [Orbit's file](../../Moon/OrbitMoon.swift).

### 2. Write Info.plist

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDisplayName</key>
	<string>Awake</string>
	<key>CFBundleIdentifier</key>
	<string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
	<key>CFBundleShortVersionString</key>
	<string>$(MARKETING_VERSION)</string>
	<key>NSPrincipalClass</key>
	<string>AwakeMoon</string>
	<key>OrbitContract</key>
	<integer>1</integer>
	<key>OrbitMinimumVersion</key>
	<string>0.0.1</string>
	<key>OrbitPermissions</key>
	<array/>
	<key>OrbitScreenHeight</key>
	<integer>396</integer>
	<key>OrbitScreenWidth</key>
	<integer>380</integer>
	<key>OrbitSummary</key>
	<string>Keeps your Mac awake</string>
</dict>
</plist>
```

### 3. Write the moon

`AwakeMoon.swift`:

```swift
import SwiftUI

@objc(AwakeMoon) final class AwakeMoon: NSObject, OrbitMoon {
    private let host: any OrbitHost
    private var activity: (any NSObjectProtocol)?

    init(host: any OrbitHost) {
        self.host = host
    }

    func start() {
        let keepsDisplayOn = host.defaults.bool(forKey: "keepsDisplayOn")
        activity = ProcessInfo.processInfo.beginActivity(
            options: keepsDisplayOn ? .idleDisplaySleepDisabled : .idleSystemSleepDisabled,
            reason: "The Awake moon is on"
        )
        host.log("Keeping the \(keepsDisplayOn ? "display" : "Mac") awake")
    }

    func stop() {
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    func cleanUp() {}

    func makeViewController() -> NSViewController {
        NSHostingController(rootView: AwakeView(defaults: host.defaults) { [weak self] in
            self?.stop()
            self?.start()
        })
    }
}

private struct AwakeView: View {
    @AppStorage private var keepsDisplayOn: Bool
    private let restart: () -> Void

    init(defaults: UserDefaults, restart: @escaping () -> Void) {
        _keepsDisplayOn = AppStorage(wrappedValue: false, "keepsDisplayOn", store: defaults)
        self.restart = restart
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Your Mac stays awake while this moon is on.")
            Toggle("Keep the display on too", isOn: $keepsDisplayOn)
                .toggleStyle(.switch)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: keepsDisplayOn) { restart() }
    }
}
```

macOS drops this kind of activity when the process ends, so `cleanUp()` has nothing to do. For a moon that leaves something behind, see [`TroubleMoon.swift`](../../Samples/Trouble/TroubleMoon.swift), which creates a file in `start()` and deletes it in both `stop()` and `cleanUp()`.

### 4. Build and pack it

From the moon's folder:

```bash
xcodebuild -project Awake.xcodeproj -scheme Awake -configuration Release -derivedDataPath build build
```

```bash
ditto -c -k --keepParent build/Build/Products/Release/Awake.moon build/awake.zip
```

The zip must have exactly one `.moon` at its top level. Its name is the last part of the moon's ID, `awake.zip` here.

## Try it in Orbit

`scripts/run-dev.sh` creates a signing key for your Mac, builds an Orbit that trusts it, and serves a catalog with the two sample moons at `http://localhost:8787`. You add your moon to that server.

The catalog is signed by [`scripts/catalog.sh`](../../scripts/catalog.sh), which needs `openssl` 3 or newer, `curl`, `jq`, `unzip` and `python3`. It runs on Linux and macOS. It is made to run in Git Bash on Windows too, but is not tested there yet. The `openssl` that comes with macOS is too old:

```bash
brew install openssl@3
export PATH="$(brew --prefix openssl@3)/bin:$PATH"
```

Run the `export` line in each Terminal window where you use the scripts, or add it to `~/.zshrc`.

This Orbit uses the same moons and settings as an installed one, in `~/Library/Application Support/Orbit`. The signature is checked when a moon is downloaded, so a moon you install this way also runs in any other Orbit on your Mac. Remove it when you finish testing if you don't want that.

1. Quit Orbit if it is open. In Orbit's folder, start the development build and leave it running:

   ```bash
   scripts/run-dev.sh
   ```

2. In another Terminal window, also in Orbit's folder, put your zip where Orbit will look for it and sign a catalog that lists it. Change the first line to your zip's path:

   ```bash
   zip=~/Awake/build/awake.zip
   site="${TMPDIR%/}/orbit-dev/site"
   release="$site/awake/releases/download/v0.0.1"
   mkdir -p "$release"
   cp "$zip" "$release/awake.zip"
   scripts/catalog.sh sign build/dev.pem "$site/catalog.json" \
       http://localhost:8787/awake "$release/awake.zip"
   ```

3. In Orbit, open **Find Moons**. If it was already open, go back and open it again. Click **Download** next to your moon.

The catalog now lists only your moon. Sample moons you already downloaded keep working, and running the script again brings back its own catalog.

To try a change, raise `MARKETING_VERSION`, build and pack again, and repeat step 2 with the new version in the `release` path. Orbit doesn't offer the same version twice. You can also remove the moon and download it again, but if its code already ran, reopen Orbit before you do, or it will keep running the old code.

Go through these before you call the moon finished:

- Turn it off and on from the main screen, and check that turning it off undoes its changes.
- Quit Orbit and open it again. The moon should start by itself with its settings.
- Force quit Orbit while the moon is on, then open it. The moon must cope with starting again without `stop()` having run.
- Remove it with the box to delete its data checked.

## Release

Each moon has its own repository. Orbit builds the download address from three things in the catalog: the repository's address, the version and the last part of the ID.

```
<repository>/releases/download/v<version>/<last part of the ID>.zip
```

For Awake 0.0.1, that means a GitHub release with the tag `v0.0.1` and a file called `awake.zip`. The version in the tag, in the catalog and in the bundle must be the same.

An entry in the catalog has the moon's ID, name, description, version, minimum Orbit version, icon, repository and the SHA-256 of the zip. [`scripts/catalog.sh`](../../scripts/catalog.sh) reads all of it from the zip, except for the repository's address, which you pass to it. The file is signed with a private key, and Orbit ignores a catalog whose signature doesn't match the public key it was built with. It also refuses a zip whose SHA-256 is different from the one in the catalog, so never replace the file of a release that is already listed. Publish a new version.

The zip can have up to 200 MB. The repository's address must use `https`, or `http` on `localhost`.

## When something fails

Orbit writes what happened to the Terminal window that runs `scripts/run-dev.sh`. The same lines are in the Console app, under the subsystem `com.joaocasarin.orbit`. After a crash or freeze, there is also a file in `~/Library/Logs/Orbit`.

| What you see | Likely cause |
|---|---|
| "Couldn't load moons" | Nothing is being served at the catalog's address, or the catalog was signed with a key this Orbit doesn't trust |
| The moon isn't in the list | The catalog was signed without it. If the workflow signs yours, the summary or the log of its run can say why |
| "Download failed" and the log says `badChecksum` | The zip changed after the catalog was signed. Sign it again |
| "Download failed" and the log says `wrongMoon` | The zip doesn't have exactly one `.moon` at the top level, or its ID or version differs from the catalog's |
| "Download failed" and the log says `badInfo` | The key named in the log is missing from `Info.plist` or has the wrong type or format |
| "Download failed" and the log says `status 404` | The zip isn't at the address described in [Release](#release) |
| "Awake needs a new version" and the log says `noPrincipalClass` | `NSPrincipalClass` is missing or doesn't match the name in `@objc(...)`, or the class doesn't follow `OrbitMoon` |
| "Awake needs a new version" and the log says `unsupportedContract` | `OrbitContract` isn't a version this Orbit supports |
| "Awake is almost ready" | Another version of the moon's code is still loaded. Reopen Orbit |
| `catalog.sh` refuses the zip | The message names the problem, such as a missing key, a small icon or the zip's name |

## Checklist

- [ ] The ID is `com.<your GitHub username>.orbit.<name>`, and the zip is `<name>.zip`.
- [ ] All ten keys are in `Info.plist`, and `OrbitContract` is `1`.
- [ ] `NSPrincipalClass` matches the class's `@objc(...)` name, which no other moon uses.
- [ ] `OrbitMoon.swift` is an exact copy.
- [ ] `Icon.png` is at least 144 × 144 px and has no empty border.
- [ ] The view stretches to fill its area.
- [ ] `start()` returns quickly and works without the screen being opened.
- [ ] `stop()` undoes everything, and `cleanUp()` does the same without `start()` having run.
- [ ] Settings and files are only in `host.defaults` and `host.folder`.
- [ ] Nothing loads resources from `Bundle.main`.
- [ ] The log has errors and connections, and no personal data.
