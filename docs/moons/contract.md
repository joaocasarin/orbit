# The moon contract

A moon is a macOS bundle that Orbit downloads, loads into its own process and shows in its window. This file says what each side must give the other. To write one from zero, follow [Build a moon](build-a-moon.md).

## Contents

- [Who gives what](#who-gives-what)
- [Where Orbit uses it](#where-orbit-uses-it)
- [The code](#the-code)
- [Life of a moon](#life-of-a-moon)
- [Info.plist](#infoplist)
- [Icon](#icon)
- [Screen](#screen)
- [Rules](#rules)
- [What Orbit checks, and when](#what-orbit-checks-and-when)
- [Changing the contract](#changing-the-contract)

## Who gives what

| A moon gives Orbit | Orbit gives a moon |
|---|---|
| Ten values in `Info.plist`: who it is, its version, what it needs | A place for settings, `host.defaults` |
| `Icon.png` | A folder for files, `host.folder` |
| One class that follows `OrbitMoon`: start, stop, clean up, and the view for its screen | A log, `host.log(_:)` |
| A `.zip` in a GitHub release, for the download | The window, header, menu-bar item, on and off switch, downloads, new versions and removal |

## Where Orbit uses it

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

The code behind this is in [`OrbitApp.swift`](../../Orbit/App/OrbitApp.swift) (the menu), [`OrbitModel.swift`](../../Orbit/App/OrbitModel.swift) (names, icons and states), [`MoonView.swift`](../../Orbit/UI/MoonView.swift) (the screen) and [`MoonRunner.swift`](../../Orbit/System/MoonRunner.swift) (loading and running).

## The code

The two protocols are in [`Moon/OrbitMoon.swift`](../../Moon/OrbitMoon.swift):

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

Copy this file into your project without changing it. Orbit and the moon each compile their own copy, and the names in `@objc(...)` are how the two copies match at run time. [OrbitKit](orbitkit.md) is the plan for replacing the copy with a dependency.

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

## What Orbit checks, and when

| When | What is checked | If it fails |
|---|---|---|
| The catalog is signed | All ten keys, the ID, both versions, the icon's size, the zip's name and size | `catalog.sh` stops and names the problem |
| The catalog is read | Its signature, each entry's ID and the address of its repository | A bad signature refuses the whole list. A bad entry is left out |
| The user clicks Download | `OrbitMinimumVersion` against this Orbit's version | The row says "Requires Orbit" with the version, and nothing is downloaded |
| The download ends | The SHA-256, one `.moon` in the zip, its ID and version, and the keys Orbit reads from the bundle | "Download failed" |
| The moon starts | `NSPrincipalClass`, `OrbitContract`, and that the class follows `OrbitMoon` | The moon's screen says it needs a new version |

`OrbitMinimumVersion` is checked only before the download. A moon already installed is not checked again.

## Changing the contract

Two numbers protect the users of a moon. `OrbitContract` says which shape of the protocols the moon was compiled with, and `MoonRunner.contracts` is the range this Orbit can run, `1...1` today. `OrbitMinimumVersion` says which Orbit has everything the moon calls.

Orbit can't assume that moons are compiled again. Every moon already installed keeps its old copy of the protocols, so each kind of change needs its own care:

| Change | Effect on installed moons | What to do |
|---|---|---|
| Add a member to `OrbitHost` | None. They never call it | Keep the contract number. A moon that uses the new member raises its `OrbitMinimumVersion`, because calling it in an older Orbit crashes |
| Add an `@objc optional` method to `OrbitMoon` | None. The call returns `nil` | Keep the number, and call it with `?` |
| Add a required method to `OrbitMoon` | They still load, and crash when Orbit calls it | New contract number. Orbit calls the method only on moons that state it |
| Rename, remove or change a member, or an `@objc(...)` name | They crash or stop loading | New contract number, with the old shape kept for old moons |

A required method is the easiest mistake to make, because nothing refuses the old moon. Orbit finds out whether a class follows `OrbitMoon` by the protocol's name, and that check doesn't compare the methods:

```swift
loaded[info.id]?.type = bundle.principalClass as? any OrbitMoon.Type
```

A moon compiled with the old protocol passes, and the call to the missing method ends in `unrecognized selector sent to instance`. Prefer optional methods, and change the number only when there is no other way.
