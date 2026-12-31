# Building a moon

A moon is a macOS bundle that Orbit downloads, loads into its own process and shows in its window. This guide covers what Orbit reads from that bundle, the code the bundle must have, and how to build, try and release one.

Orbit downloads moons only from a catalog signed with a key it trusts. The published Orbit trusts its author's key, and for now that catalog takes only the author's moons. Yours can run in an Orbit you build:

- To test on your Mac, use the development build in [Try it in Orbit](#try-it-in-orbit). It creates a key for you.
- To keep using it or share it, make [your own Orbit](#your-own-orbit), with your key and your catalog.

The examples use `octocat` as the GitHub username. Put yours in its place.

## Contents

- [How Orbit uses a moon](#how-orbit-uses-a-moon)
- [The contract](#the-contract)
- [Life of a moon](#life-of-a-moon)
- [Info.plist](#infoplist)
- [Icon](#icon)
- [Screen](#screen)
- [Rules](#rules)
- [Create a moon](#create-a-moon)
- [Try it in Orbit](#try-it-in-orbit)
- [Release](#release)
- [Your own Orbit](#your-own-orbit)
- [When something fails](#when-something-fails)
- [Checklist](#checklist)

## How Orbit uses a moon

A moon gives Orbit three things: values in `Info.plist`, an `Icon.png`, and one class that follows the `OrbitMoon` protocol. Orbit draws everything around them.

| Where | What Orbit shows | Where it comes from |
|---|---|---|
| Find Moons | Icon, name, version, one-line description and a link to the source | The catalog, which copies them from the moon's bundle when it is signed |
| Main screen | Icon and name, faded and marked "Off" when the moon is off | `Icon.png` and `CFBundleDisplayName` in the installed bundle |
| Menu-bar menu | Icon and name, only for moons that are on | The same two |
| Moon's screen | A header with the back button, icon, name and "…" menu | The same two |
| Moon's screen, below the header | The moon's own interface | `makeViewController()` |

The menu-bar menu takes only the icon and the name. A moon can't add items to it or show its state there. Choosing a moon in that menu does the same as clicking its icon on the main screen, and also brings Orbit's window to the front.

When someone opens a moon that is on:

1. Orbit switches its window to that moon's screen and resizes it to the size in the moon's `Info.plist`.
2. It asks the running moon for its view controller. The first time, this calls `makeViewController()`. After that, Orbit reuses the same controller until the moon stops.
3. It places the controller's view under the header.

If the moon is off, Orbit shows its own "is off" screen with a Turn On button and calls nothing in the moon.

The code behind this is in [`OrbitApp.swift`](Orbit/App/OrbitApp.swift) (the menu), [`OrbitModel.swift`](Orbit/App/OrbitModel.swift) (names, icons and states), [`MoonView.swift`](Orbit/UI/MoonView.swift) (the screen) and [`MoonRunner.swift`](Orbit/System/MoonRunner.swift) (loading and running).

## The contract

The whole contract is [`Moon/OrbitMoon.swift`](Moon/OrbitMoon.swift):

```swift
import AppKit

@MainActor @objc(OrbitHost) public protocol OrbitHost: NSObjectProtocol {
    var defaults: UserDefaults { get }
    var folder: URL { get }
    func log(_ message: String)
}

@MainActor @objc(OrbitMoon) public protocol OrbitMoon: NSObjectProtocol {
    init(host: any OrbitHost)
    func start()
    func stop()
    func cleanUp()
    func makeViewController() -> NSViewController
}
```

Copy this file into your project without changing it. Orbit and the moon each compile their own copy, and the names in `@objc(...)` are how the two copies match at run time.

Your moon is one class that inherits from `NSObject`, follows `OrbitMoon` and has an explicit Objective-C name:

```swift
@objc(AwakeMoon) final class AwakeMoon: NSObject, OrbitMoon { ... }
```

All moons share Orbit's process, so that name must be unique among them. Name it after your moon.

`OrbitHost` is what Orbit gives you in return:

| Member | What it is |
|---|---|
| `defaults` | Your settings, kept apart from Orbit's and from other moons' under your moon's ID |
| `folder` | A folder for your files, `~/Library/Application Support/Orbit/Data/<your ID>`. It exists before `init` runs |
| `log(_:)` | Writes a line with your moon's name to Orbit's log |

## Life of a moon

Orbit calls every method on the main thread.

| Method | When Orbit calls it | What to do |
|---|---|---|
| `init(host:)` | Before every `start()`, and before a `cleanUp()` after a problem | Keep the host. Change nothing on the Mac yet |
| `start()` | After the download, when the user turns the moon on, and when Orbit opens with the moon on | Begin the moon's work |
| `makeViewController()` | The first time the screen opens after a start | Return the interface |
| `stop()` | When the user turns the moon off or removes it, and when Orbit quits | Undo everything the moon changed on the Mac |
| `cleanUp()` | When Orbit opens after a crash or freeze that turned the moon off | Undo what a previous run left behind |

Some consequences to plan for:

- The moon's work belongs in `start()`. The user may never open the screen, and closing it doesn't stop the moon.
- Turning a moon off and on creates a new instance from code that is already loaded, so global and static variables keep their values.
- `cleanUp()` runs on a new instance that was never started. It can't count on anything `start()` kept in memory. If undoing something needs information, save it in `defaults` or `folder` before making the change.
- If everything your moon does ends with the process, `cleanUp()` can be empty.
- Orbit doesn't call `cleanUp()` after a force quit or a power cut. The moon starts again as usual, so `start()` must cope with what the last run left behind.
- `start()` can't return an error. Log the problem and show it in your screen.

### Crashes and freezes

A crash in a moon takes Orbit down with it. Orbit reopens, turns off the moon whose code was running, calls its `cleanUp()` once and tells the user which moon it was. If Orbit can't tell which one failed, it does this for every moon that was on.

After 10 seconds without an answer from the main thread, Orbit records a freeze. If the user then has to force quit, the moon found in that record is off the next time Orbit opens. Keep slow work off the main thread, in `start()` and `stop()` too.

### New versions

Loaded code can't be replaced in a running process. If the old version ran since Orbit opened, the new one waits until Orbit reopens. If it didn't, the new one is ready at once. Settings and files stay in both cases, so a new version must be able to read what the old one saved.

## Info.plist

| Key | Type | Example | Used for |
|---|---|---|---|
| `CFBundleIdentifier` | String | `com.octocat.orbit.awake` | The moon's ID: `com.<your GitHub username>.orbit.<moon's name>`. The name has only letters, numbers and hyphens. Never change the ID: settings and files depend on it |
| `CFBundleDisplayName` | String | `Awake` | The name on every screen. Long names are cut with "…" |
| `CFBundleShortVersionString` | String | `0.0.1` | The version, always `x.y.z`: three numbers, so `1.0` and `1.0.0-beta` are refused |
| `NSPrincipalClass` | String | `AwakeMoon` | The name in your class's `@objc(...)` |
| `OrbitContract` | Integer | `1` | The version of the contract the moon was built for. Orbit accepts only `1` today |
| `OrbitScreenWidth` | Number | `380` | Width of your screen, in points. Values under 380 become 380 |
| `OrbitScreenHeight` | Number | `396` | Height of your screen, without the header. Values under 396 become 396 |
| `OrbitSummary` | String | `Keeps your Mac awake` | The one-line description in Find Moons |
| `OrbitMinimumVersion` | String | `0.0.1` | The oldest Orbit that can download the moon, also `x.y.z` |
| `OrbitPermissions` | Array | empty | The macOS permissions the moon needs. Leave it empty for now, as explained in [Rules](#rules) |

All of them are required. The app reads the first seven from the bundle. The catalog script checks the bundle too, and it is the one that reads `OrbitSummary` and `OrbitMinimumVersion`.

## Icon

Add an image called `Icon.png` to the bundle's resources, at least 144 × 144 px. Orbit shows it from 16 to 72 points and adds no frame, so let the drawing fill the image without an empty border. Any shape and color works. Orbit removes the color itself when the moon is off.

## Screen

Return any `NSViewController`. For SwiftUI, use `NSHostingController`.

Orbit gives your view at least the size in `Info.plist`, and sometimes a little more, because the window is never smaller than 380 × 440 with the header. Let the view stretch, for example with `.frame(maxWidth: .infinity, maxHeight: .infinity)`. On a display too small for that size, Orbit makes the screen scroll.

The user can't resize the window, and the size is the same every time the moon opens. The header already has the moon's name and icon, along with Turn Off and Remove, so leave those out of your view.

## Rules

A moon has the same access to the Mac as Orbit, with no sandbox around it. These rules keep moons from getting in the way of Orbit and of each other.

1. `stop()` leaves the Mac as if the moon had never run.
2. Settings go in `host.defaults` and files in `host.folder`. When the user removes a moon and chooses to delete its data, these are the two places Orbit erases. In SwiftUI, give `@AppStorage` a `store`. Without one, it writes to Orbit's own settings.
3. Images and texts come from the moon's bundle. `Bundle.main` is Orbit, so use `Bundle(for: AwakeMoon.self)`, and pass that bundle to SwiftUI's `Image` and `Text` when they load resources.
4. A moon has no Dock icon, menu-bar icon, login setting, About window or Quit button. Orbit has those. A moon may open its own floating windows, and must close them in `stop()`.
5. A moon doesn't take over things macOS allows once per app, such as `NSApp.delegate` or the notification center's delegate. Orbit has no way to share them with moons yet.
6. Errors and connections to servers go in `host.log(_:)`. Personal data never does, including what the user types.
7. macOS asks for permissions in Orbit's name, and Orbit declares none today. A moon that needs the camera, the microphone or anything else that requires a usage description needs a change in Orbit first.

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

`Info.plist` stays outside the `Awake` folder so that Xcode doesn't also copy it as a resource. `OrbitMoon.swift` is the copy of the contract.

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

macOS drops this kind of activity when the process ends, so `cleanUp()` has nothing to do. For a moon that leaves something behind, see [`TroubleMoon.swift`](Samples/Trouble/TroubleMoon.swift), which creates a file in `start()` and deletes it in both `stop()` and `cleanUp()`.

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

The catalog is signed by [`scripts/catalog.sh`](scripts/catalog.sh), which needs `openssl` 3 or newer, `curl`, `jq`, `unzip` and `python3`. It runs on Linux and macOS. It is made to run in Git Bash on Windows too, but is not tested there yet. The `openssl` that comes with macOS is too old:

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

An entry in the catalog has the moon's ID, name, description, version, minimum Orbit version, icon, repository and the SHA-256 of the zip. [`scripts/catalog.sh`](scripts/catalog.sh) reads all of it from the zip, except for the repository's address, which you pass to it. The file is signed with a private key, and Orbit ignores a catalog whose signature doesn't match the public key it was built with. It also refuses a zip whose SHA-256 is different from the one in the catalog, so never replace the file of a release that is already listed. Publish a new version.

The zip can have up to 200 MB. The repository's address must use `https`, or `http` on `localhost`.

## Your own Orbit

The published Orbit trusts one catalog, signed with its author's key, so it won't offer your moon. Orbit has the MIT license: you can fork it, point it at a catalog of yours and sign that catalog with your own key. Keep the `LICENSE` file, with its copyright notice, in your copy.

You don't need this to test a moon on your Mac. [Try it in Orbit](#try-it-in-orbit) does the same with a local key and server. This section is for an Orbit you want to keep using or give to other people.

First publish your moon as described in [Release](#release), and fork Orbit on GitHub. The fork must be public for the catalog's address to work. Run the commands below in your clone of the fork, with your username in place of `octocat`.

1. Create your signing key. The command saves the private key in the file and prints the public one, which you need in step 5:

   ```bash
   scripts/catalog.sh key ~/orbit-catalog.pem
   ```

   The key is an unencrypted Ed25519 PEM, so one made with `openssl` also works. `scripts/catalog.sh public <file>` prints its public key. The script needs the tools listed in [Try it in Orbit](#try-it-in-orbit).

   Keep a copy of the file somewhere safe and never commit it. Anyone who has it can sign moons that your Orbit will run. If you lose it, you have to build a new Orbit with another key.

2. In Xcode, select the **Orbit** target and change the **Release** value of `ORBIT_CATALOG_URL` in its build settings:

   ```
   https://raw.githubusercontent.com/octocat/orbit/catalog/catalog.json
   ```

3. Create an empty `catalog` branch, in a folder next to your clone:

   ```bash
   git worktree add --orphan -b catalog ../orbit-catalog
   ```

   If your fork copied the author's `catalog` branch, delete it first, on GitHub and in your clone.

4. Sign the catalog and publish it. Use the same zip you uploaded to the moon's release:

   ```bash
   scripts/catalog.sh sign ~/orbit-catalog.pem ../orbit-catalog/catalog.json \
       https://github.com/octocat/awake ~/Awake/build/awake.zip
   git -C ../orbit-catalog add catalog.json
   git -C ../orbit-catalog commit -m "Publish the catalog"
   git -C ../orbit-catalog push -u origin catalog
   ```

   Each run writes the whole catalog again. With more than one moon, list all of them, as pairs of repository and zip.

5. Build the installer with your public key in place of `<public key>`:

   ```bash
   ORBIT_CATALOG_KEY="<public key>" scripts/build-dmg.sh 0.0.1
   ```

   It creates `build/Orbit-0.0.1.dmg`. Install it as the [README](README.md#install) describes. Your moon is in **Find Moons**.

For a new version of a moon, publish its release and repeat step 4. Orbit itself doesn't need to be built again.

Your Orbit and the published one have the same bundle ID and use the same folder, so keep only one of them installed. If you give yours to other people, make it a separate app: change `PRODUCT_BUNDLE_IDENTIFIER` in the Orbit target, both folder names in [`Folders.swift`](Orbit/System/Folders.swift), and the bundle ID in [`CrashLogTests.swift`](OrbitTests/CrashLogTests.swift), which must match the app's. Also change the address behind the Get Orbit button, in [`CatalogRowView.swift`](Orbit/UI/CatalogRowView.swift), to your fork's releases.

The `Catalog` workflow can do step 4 for you, and look for new versions of your moons every hour. Set it up like this:

1. Bring the workflow into your `catalog` branch and list your moons in `moons.txt`, one repository address per line:

   ```bash
   git -C ../orbit-catalog fetch https://github.com/joaocasarin/orbit catalog
   git -C ../orbit-catalog checkout FETCH_HEAD -- .github
   echo https://github.com/octocat/awake >../orbit-catalog/moons.txt
   git -C ../orbit-catalog add .github moons.txt
   git -C ../orbit-catalog commit -m "Publish the catalog automatically"
   ```

2. In your fork's `main` branch, change `joaocasarin` to your username in the `uses:` line of [`.github/workflows/catalog.yml`](.github/workflows/catalog.yml). Commit it.
3. Under **Settings › Secrets and variables › Actions**, save the content of `~/orbit-catalog.pem` as the secret `ORBIT_CATALOG_PRIVATE_KEY` and the public key as the variable `ORBIT_CATALOG_KEY`. Without the variable the job is skipped.
4. In the **Actions** tab, enable the workflows, which GitHub keeps off in a fork. Enable the **Catalog** workflow itself there too, or its schedule doesn't run. GitHub also turns schedules off in any public repository after 60 days without activity. **Enable workflow** brings it back.
5. Give your fork a release of its own, not a pre-release, with a tag such as `v0.0.1`. The Release workflow publishes one when you push to a `release` branch. Its **Run workflow** button only makes pre-releases. Commit the change to `ORBIT_CATALOG_URL` from step 2 of the list above first, or that Orbit gets the author's catalog address.

   ```bash
   git push origin main
   git push origin main:release
   ```

6. When the release is published, push the `catalog` branch. Before that, the workflow would replace the catalog you made by hand with an empty one:

   ```bash
   git -C ../orbit-catalog push -u origin catalog
   ```

The workflow is in two files. The one in the `catalog` branch does the work, and runs at once when you push a change to `moons.txt`. GitHub runs schedules only from the default branch, so the one in `main` calls it every hour, after each run of the Release workflow and from its **Run workflow** button. Both sign with `scripts/catalog.sh` from `main`.

The workflow reads the GitHub releases described in [Release](#release) and lists the newest version of each moon that your Orbit can run. A moon's release must have only one `.zip`, and pre-releases are ignored. A moon is listed only when your newest release is at least its `OrbitMinimumVersion`.

After the workflow publishes, `../orbit-catalog` is behind. Run `git -C ../orbit-catalog pull` before you edit `moons.txt` there.

The catalog always matches `moons.txt`, so an empty file publishes an empty catalog. The workflow writes `catalog.json` only when what it lists changes. After you change the key, delete `catalog.json` from the branch, so that it is signed again.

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
