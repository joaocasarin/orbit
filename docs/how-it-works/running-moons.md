# Running moons

Orbit loads each moon's code into its own process with `Bundle`, from Foundation. This file follows a moon from the downloaded zip to its screen, and back to being turned off or removed. What a moon must have is in [the moon contract](../moons/contract.md).

## Contents

- [Who does what](#who-does-what)
- [Why moons run inside Orbit](#why-moons-run-inside-orbit)
- [On disk](#on-disk)
- [Load the code](#load-the-code)
- [Give the moon its place](#give-the-moon-its-place)
- [Show its screen](#show-its-screen)
- [On, off and waiting](#on-off-and-waiting)
- [Turn off and remove](#turn-off-and-remove)
- [New versions](#new-versions)
- [Testing it](#testing-it)

## Who does what

```mermaid
flowchart TD
    UI[Window and menu-bar menu] --> Model[OrbitModel]
    Model --> Client[CatalogClient: gets the zip]
    Model --> Store[MoonStore: what is on disk]
    Model --> Runner[MoonRunner: what is in memory]
    Runner --> Host[MoonHost: settings, folder and log]
    Runner --> Moon[The moon]
    Moon --> Host
```

[`OrbitModel`](../../Orbit/App/OrbitModel.swift) decides, and the other three don't know about each other. `MoonStore` never runs code, and `MoonRunner` never writes the list of moons.

## Why moons run inside Orbit

| Way | What it gives | What it costs |
|---|---|---|
| Bundles loaded into Orbit, the one in use | One window and one process. A moon's view is a normal view | A crash in a moon takes Orbit down, and a new version waits for Orbit to reopen |
| One hidden app per moon | A crash stays in the moon | Windows are harder to join, and each moon is a whole app |
| Apple's ExtensionKit | A crash stays in the moon | macOS keeps extensions that come from outside the app off until the user enables them in System Settings |

Orbit chose integration, and pays for the crashes with the work in [Crashes and freezes](crashes-and-freezes.md).

## On disk

Everything is in the user's Library, so replacing `Orbit.app` keeps it:

```
~/Library/Application Support/Orbit/
  moons.json                                 the list, in order of installation
  Moons/<ID>/<version>/<Name>.moon           the code
  Data/<ID>/                                 the moon's files, host.folder
  Session/                                   marks of the current run
  Staging/                                   installs and removals in progress
~/Library/Preferences/<ID>.plist             the moon's settings, host.defaults
```

Each entry in `moons.json` is a [`MoonRecord`](../../Orbit/Domain/MoonRecord.swift):

```swift
struct MoonRecord: Codable, Identifiable, Equatable {
    let id: String
    var version: AppVersion
    var nextVersion: AppVersion?
    var isOn: Bool
}
```

[`MoonStore.install`](../../Orbit/System/MoonStore.swift) unzips with `/usr/bin/ditto`, which keeps the bundle's signature and links intact:

```swift
let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", archive.path, unzipped.path])
```

The work happens in `Staging`. The bundle moves to its final place only after its ID and version match the catalog's, and `moons.json` is written last, in one atomic step. If something fails or Orbit quits halfway, the old version is still the one in the list.

If `moons.json` is damaged or missing, the store rebuilds it from the `Moons` folder with every moon off, and keeps the damaged file as `moons.damaged.json`.

## Load the code

[`MoonRunner`](../../Orbit/System/MoonRunner.swift) does this the first time a moon starts after Orbit opens. Before any code runs, it reads `Info.plist` and refuses a moon without a main class or with an unknown contract:

```swift
guard bundle.object(forInfoDictionaryKey: "NSPrincipalClass") is String else { throw MoonError.noPrincipalClass }
guard Self.contracts.contains(info.contract) else { throw MoonError.unsupportedContract(info.contract) }
```

Then it loads the bundle and gets its class:

```swift
try bundle.loadAndReturnError()
loaded[info.id] = (info.version, nil)
if let range = codeRange(of: bundle) { didLoad(info.id, range) }
loaded[info.id]?.type = bundle.principalClass as? any OrbitMoon.Type
```

`principalClass` is the class named in `NSPrincipalClass`. The cast to `OrbitMoon.Type` works even though the moon compiled its own copy of the protocol, because `@objc(OrbitMoon)` gives both copies the same name in the Objective-C runtime.

`codeRange(of:)` asks dyld, the part of macOS that loads code, for the addresses the moon's code takes in memory. It walks the loaded images with `_dyld_image_count()` and reads the `__TEXT` segment with `getsegmentdata`. Orbit saves that range, and uses it later to tell [which moon crashed](crashes-and-freezes.md#find-the-moon).

Two build settings make the loading possible. Orbit isn't sandboxed, and the hardened runtime is off. With it on, macOS refuses code signed by someone else unless the app has an entitlement for it. This is also why only bundles listed in a signed [catalog](catalog.md) are downloaded: once loaded, a moon can do everything Orbit can.

## Give the moon its place

Orbit creates the moon with a [`MoonHost`](../../Orbit/System/MoonHost.swift), which is all the moon gets from it:

```swift
init(id: String, folder: URL, log: @escaping (String) -> Void) {
    defaults = UserDefaults(suiteName: id)!
    self.folder = folder
    write = log
}
```

`UserDefaults(suiteName:)` with the moon's ID makes a separate settings file for each moon. Orbit can then erase one moon's settings without touching the others.

`start()` and `cleanUp()` are the two calls that can break Orbit before the user can do anything about it. Both go through one method in `MoonRunner`, which says what is about to run and when it ended:

```swift
willRun(action, info.id)
defer { didRun() }
```

`AppDelegate` connects these two closures to the [session record](crashes-and-freezes.md#what-orbit-writes-while-it-runs), so a moon that breaks Orbit while starting is known by name.

## Show its screen

The moon returns an AppKit `NSViewController`, and Orbit's window is in SwiftUI. [`MoonView`](../../Orbit/UI/MoonView.swift) joins them:

```swift
private struct MoonController: NSViewControllerRepresentable {
    let controller: NSViewController

    func makeNSViewController(context: Context) -> NSViewController { controller }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
}
```

`MoonRunner` asks for the controller once and keeps it until the moon stops. Leaving the screen and coming back shows the same controller, with its state.

The size comes from the moon's `Info.plist`. The window grows from its top center to fit it, and a `ScrollView` takes over when the display is too small. [Window and menu bar](window-and-menu-bar.md#the-window) has that part.

## On, off and waiting

`OrbitModel` works out a moon's state each time something changes, from the store and the runner:

| State | When | What the user sees |
|---|---|---|
| `on` | The moon is running | Its icon in color, its item in the menu-bar menu, its own screen |
| `off` | It isn't running | A faded icon with "Off", and a screen with **Turn On** |
| `waitsForReopening` | The version in memory isn't the one on disk | "is almost ready", with **Reopen Now** |
| `needsNewVersion` | It failed to load, or has an unknown contract | "needs a new version", with **Find Moons** |

The state isn't saved. Only the user's choice is, in `isOn`, and each moon with `isOn` starts when Orbit opens.

## Turn off and remove

Turning a moon off saves the choice first, then calls `stop()` and drops the instance and its controller:

```swift
func stop(_ id: String) {
    controllers[id] = nil
    running.removeValue(forKey: id)?.stop()
}
```

The code stays in memory. Swift and Objective-C code can't be unloaded safely, so turning the moon on again creates a new instance from the code that is already there.

Removing also deletes the bundle. Its settings and files go only if the user checks **Also delete its settings and data**. The store moves everything to `Staging` before saving the new list, and moves it back if the list can't be saved.

## New versions

What happens after a download depends on whether the moon's code ran since Orbit opened:

| Code in memory | What happens |
|---|---|
| None, for example because the moon was off | The new version replaces the old one and is ready at once |
| The same version, after the moon was removed and downloaded again | It starts at once |
| Another version | The new one is saved as `nextVersion` and waits for Orbit to reopen |

In the last case Orbit shows the notice "Reopen Orbit to load it". The next time it opens, `applyNextVersions()` turns `nextVersion` into `version` and deletes the old bundle, before any moon starts.

## Testing it

[`MoonRunnerTests`](../../OrbitTests/MoonRunnerTests.swift) loads the real `Counter.moon` and `Trouble.moon`, built by the same project. Some tests copy `Counter`, change its `Info.plist` and sign it again, to check what Orbit refuses:

```swift
@Test func anUnknownContractThrows() throws {
    let moon = try copyOfCounter(setting: "OrbitContract", to: 99)
    runner.willRun = { _, _ in Issue.record("a refused moon never runs") }
    #expect { try runner.start(moon) } throws: {
        if case MoonError.unsupportedContract(99) = $0 { true } else { false }
    }
    #expect(Bundle(url: moon)?.isLoaded == false)
}
```

[`MoonStoreTests`](../../OrbitTests/MoonStoreTests.swift) covers the disk, including lists that can't be saved and removals that fail halfway.
