# OrbitKit

Status: planned, not built. Its place in the order of work is in the [roadmap](../project/roadmap.md).

OrbitKit is the [moon contract](contract.md) as a dependency. Each release of Orbit offers it, and a moon adds it to its Xcode project in place of a copied `OrbitMoon.swift`.

## Contents

- [Why](#why)
- [What goes in it](#what-goes-in-it)
- [Three ways to ship it](#three-ways-to-ship-it)
- [The package](#the-package)
- [Use it in a moon](#use-it-in-a-moon)
- [Versions](#versions)
- [Steps](#steps)
- [When to move to a framework](#when-to-move-to-a-framework)

## Why

Today every moon has its own copy of `OrbitMoon.swift`. It works, because Orbit and the moon match by the names in `@objc(...)`, but nothing says which Orbit a copy came from, and a copy can be edited by mistake. When the contract grows, each moon has to find the new file and paste it.

With a dependency, the moon states a version of Orbit and Xcode gets the right file.

## What goes in it

The first version has one file, [`Moon/OrbitMoon.swift`](../../Moon/OrbitMoon.swift), with the two protocols. Both are already `public` and depend only on AppKit.

What a moon needs from Orbit and what Orbit needs from a moon are in the same file:

| Protocol | Who writes the class | Who calls it |
|---|---|---|
| `OrbitHost` | Orbit, in [`MoonHost.swift`](../../Orbit/System/MoonHost.swift) | The moon |
| `OrbitMoon` | The moon | Orbit, in [`MoonRunner.swift`](../../Orbit/System/MoonRunner.swift) |

The `Info.plist` keys and the icon are also part of the contract, but they are data that Orbit reads from the bundle. They stay in the moon's project.

## Three ways to ship it

| | Swift package with the source | Dynamic framework | Static framework |
|---|---|---|---|
| What a release has | The tag, and nothing else to build | An `OrbitKit.xcframework.zip` | An `OrbitKit.xcframework.zip` |
| How a moon adds it | By the repository's address and a version | By the address of the zip and its checksum, or by hand with **Do Not Embed** | The same, by hand |
| Where the code is at run time | Inside each moon | Once, inside `Orbit.app` | Inside each moon |
| Runs in Orbit 0.0.1 | Yes | No. The moon fails to load, because that Orbit doesn't have the framework | Yes |
| Changes in Orbit | A `Package.swift` | A new target, the framework inside the app, library evolution turned on, and a build step in the release | A new target and a build step in the release |
| Can have classes | No, as explained in [The package](#the-package) | Yes | No |

The package is the one to build first. The contract has only protocols, so there is no compiled code worth sharing. A package is also tied to a release without any extra step: Xcode reads the version from the same `v0.0.2` tag that the release creates.

A small trial outside this project, with Xcode 27.3, confirmed the parts that decide this:

- A package made from the `Moon` folder builds, and another project can ask for it by a tag that starts with `v`.
- Two moons that each contain OrbitKit run in the same process, and the program that loads them can keep compiling its own copy of the protocols.
- With a dynamic framework, a moon that uses it and a moon with the old copy run side by side. In a program without the framework, the first one doesn't load: `Library not loaded: @rpath/OrbitKit.framework/OrbitKit`.

The trial used small command-line programs. Adding the package to a real moon's Xcode target is the first thing to check, in step 2 of [Steps](#steps).

## The package

`Package.swift`, at the root of Orbit's repository:

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OrbitKit",
    platforms: [.macOS(.v15)],
    products: [.library(name: "OrbitKit", targets: ["OrbitKit"])],
    targets: [.target(name: "OrbitKit", path: "Moon")]
)
```

Orbit's own targets keep compiling the `Moon` folder as they do now. There is one file, used by the app, the samples and the package.

Two rules keep the package safe to have inside every moon:

1. Only `@objc` protocols, each with an explicit name such as `@objc(OrbitHost)`. That name is what the two sides share.
2. No classes. All moons are in Orbit's process, and two of them would bring the same class twice. The Objective-C runtime uses only one of the two and doesn't say which.

## Use it in a moon

1. In Xcode, choose **File › Add Package Dependencies…** and enter `https://github.com/joaocasarin/orbit`.
2. Choose **Exact Version** and the oldest Orbit the moon should work with.
3. Add `OrbitKit` to the moon's target, and delete the copied `OrbitMoon.swift`.
4. Import it:

   ```swift
   import OrbitKit
   import SwiftUI

   @objc(AwakeMoon) final class AwakeMoon: NSObject, OrbitMoon {
       // The same code as before.
   }
   ```

5. Check `OrbitMinimumVersion` in `Info.plist`. It is the version from step 2, or an older one if the moon uses nothing that came after it. The first OrbitKit has the same contract as Orbit 0.0.1, so moons that use it can still state `0.0.1`.

Nothing else changes: the bundle, the zip, the catalog and the way Orbit loads the moon stay the same.

## Versions

| Number | Says | Changes when |
|---|---|---|
| OrbitKit's version | The Orbit release the contract came from. It is the same number | Every Orbit release, also when the contract didn't change |
| `OrbitMinimumVersion` | The oldest Orbit that can download the moon | The moon starts to use something newer |
| `OrbitContract` | The shape of the protocols | A change would break moons already installed |

A moon takes a newer OrbitKit only when it wants something new from it. An exact version makes that a choice. It also gives a safe value for `OrbitMinimumVersion`: a moon that compiles with OrbitKit 0.0.2 can't call anything Orbit 0.0.2 doesn't have.

[Changing the contract](contract.md#changing-the-contract) has the rules for adding to the protocols.

## Steps

1. Add `Package.swift`, and `.build/` to `.gitignore`. Done when `swift build` passes in the repository's root, Orbit's tests pass, and `.github/workflows/tests.yml` also builds the package.
2. Try it in a moon before any release, with the package added from a folder on the Mac. Done when that moon, without its copied file, downloads, starts, stops and shows its screen in the development build.
3. Release Orbit. Done when a new Xcode project can add `OrbitKit` by the repository's address and that version.
4. Move Prism to it. Done when its new version is in the catalog and runs in Orbit 0.0.1 and in the newest one.
5. Change [Build a moon](build-a-moon.md) and [the contract](contract.md) to use the dependency. The copied file stays valid for moons that already have it.

## When to move to a framework

A dynamic framework is worth its cost when Orbit has to share something that only works as one copy: a class, a ready-made view, or a value all moons see. Moons built with the package would keep working, as long as the `@objc(...)` names stay the same. Moons built with the framework need an Orbit that has it, so their `OrbitMinimumVersion` goes up.

An app that stands in for Orbit while a moon is being developed, like `PrismRunner` in Prism's project, could also be shared. It has classes, so it would be a second product of the package, used only by the moon's test app and never by the moon.
