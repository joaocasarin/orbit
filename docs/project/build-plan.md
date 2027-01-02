# Build plan

Orbit is built in twelve steps. Each one ends with something that can be checked, and the order puts the riskiest parts first: if macOS didn't let an app load a bundle from another project, or find out which one crashed, there would be no Orbit. The [specification](spec.md) has the requirements mentioned here, such as M1, and the [roadmap](roadmap.md) says which steps are done.

```mermaid
flowchart LR
    S1[1. Menu-bar app] --> S2[2. Load a moon]
    S2 --> S3[3. Store moons]
    S3 --> S4[4. Survive a bad moon]
    S3 --> S5[5. Signed catalog]
    S4 --> S6[6. Model]
    S5 --> S6
    S6 --> S7[7. Screens]
    S7 --> S8[8. Development build]
    S8 --> S9[9. Release Orbit]
    S9 --> S10[10. Publish moons]
    S10 --> S11[11. OrbitKit]
    S7 --> S12[12. Ring or grid]
```

## 1. Menu-bar app

An app that lives in the menu bar and can quit.

Files: `App/OrbitApp.swift`, `App/AppDelegate.swift`, `Assets.xcassets`.

Done when:

- Orbit shows its symbol in the menu bar and has no Dock icon.
- About Orbit and Quit Orbit work.

## 2. Load a moon

Define the contract, and run a bundle that was built separately.

Files: `Moon/OrbitMoon.swift`, `System/MoonRunner.swift`, `System/MoonHost.swift`, `Domain/MoonInfo.swift`, `Samples/Counter`, `Samples/Trouble`.

Done when:

- `Counter.moon` loads, starts, gives its view and stops.
- It keeps its settings under its own ID.
- A bundle without a main class, or with an unknown contract, is refused before its code runs.

[Running moons](../how-it-works/running-moons.md) has the details.

## 3. Store moons

Install, turn on and off, replace and remove moons on disk.

Files: `System/MoonStore.swift`, `System/Folders.swift`, `Domain/MoonRecord.swift`, `Domain/AppVersion.swift`.

Done when:

- A zip becomes an installed moon, or leaves nothing behind if it is wrong.
- A new version waits only if another one is in memory (M5).
- A list that is damaged or can't be saved doesn't lose moons (M8, M9).

## 4. Survive a bad moon

Record each run, find the moon that broke it, and reopen without it. This comes before any screen, because a moon that keeps Orbit from opening would make the rest useless.

Files: `System/Session.swift`, `System/CrashMark.c`, `System/Relauncher.swift`, `System/FreezeWatch.swift`, `System/EventLog.swift`, `System/CrashLog.swift`, `Domain/Recovery.swift`.

Done when:

- Each button in `Trouble` ends with Orbit open again, `Trouble` off and its name in the log (R1, R3).
- A moon that crashes at every start doesn't keep Orbit from opening.
- Quitting and a force quit don't reopen it (R6).

[Crashes and freezes](../how-it-works/crashes-and-freezes.md) has the details.

## 5. Signed catalog

Read a list of moons that can't be changed on the way, and download from it.

Files: `Domain/Catalog.swift`, `System/CatalogClient.swift`, `scripts/catalog.sh`.

Done when:

- A catalog signed by the script opens in Orbit, and any change to it is refused (C1).
- A download with the wrong SHA-256, or too large, is refused and leaves no file (C2, C4).

[Catalog](../how-it-works/catalog.md) has the details.

## 6. Model

Connect the store, the runner and the catalog in one place, which the screens can watch.

Files: `App/OrbitModel.swift`, `Domain/RowState.swift`, `Domain/Notice.swift`.

Done when:

- A download ends with the moon running (M1).
- Every state of a moon, a row and a notice comes from the model, and tests cover them without a window.

## 7. Screens

The window, the ring, Find Moons, a moon's screen, notices and the removal alert.

Files: `App/OrbitWindow.swift`, `Domain/WindowFrame.swift`, `System/LoginItem.swift`, and the `UI` folder.

Done when:

- The main screen looks right with 0, 1, 4, 8, 12 and 13 moons, in light and dark.
- The window follows the size of a moon and stays on the display (A7).
- Everything that can be clicked shows it under the pointer.
- The measures are the ones in [Design](design.md).

## 8. Development build

Try the whole path on one Mac, without publishing anything.

Files: `scripts/run-dev.sh`.

Done when:

- One command opens an Orbit that can download both samples.
- `scripts/run-dev.sh 0.0.2` offers a new version of `Counter`, and it loads after Orbit reopens.

## 9. Release Orbit

Turn the app into a file people can install.

Files: `scripts/build-dmg.sh`, the `dmg` folder, `.github/workflows/tests.yml`, `.github/workflows/release.yml`.

Done when:

- A push to `release` runs the tests and publishes a `.dmg` under the next version.
- A clean Mac can install it with the steps in the [README](../../README.md#install).
- Replacing it with a newer one keeps moons and settings.

## 10. Publish moons

Let new versions of moons reach users by themselves.

Files: `.github/workflows/catalog.yml` in `main` and in the `catalog` branch, `moons.txt`, `scripts/test-catalog.sh`.

Done when:

- A new line in `moons.txt` publishes that moon.
- A new release of a listed moon is in the catalog within about an hour (C5).
- An installed Orbit downloads the first real moon, Prism, and runs it.

## 11. OrbitKit

Give moons the contract as a dependency, in place of a copied file.

Files: `Package.swift`, `Moon/OrbitMoon.swift`.

Done when:

- A moon gets the contract by adding Orbit's repository and a version in Xcode.
- A moon built that way and one with a copied file run side by side.

[OrbitKit](../moons/orbitkit.md) has the choices and the smaller steps.

## 12. Ring or grid

Let the user choose how the main screen shows the moons. The ring stays the default. The grid puts them side by side, in rows of four, as it already does with 13 moons or more.

Files: `UI/MainView.swift`.

How it works:

- The "…" menu of the main screen gets **Show as Grid**, with a check mark when it is on. Orbit saves the choice in its own settings.
- In the grid, Find Moons moves from the center to the header, and the moons keep the order of installation.
- The ring has room for 12 moons. With more, the grid shows whatever the choice is, and the menu item is checked and can't be clicked. The choice comes back when there are 12 or fewer.
- With no moons, the empty ring and its message show in both cases.

The grid exists, and one line decides when it shows:

```swift
private var isGrid: Bool { model.moons.count > OrbitRing.capacity }
```

The step adds the saved choice to that line and the item to the menu.

Done when:

- Choosing the item changes the layout at once, without closing the window.
- The choice survives reopening Orbit.
- The grid looks right with 1, 4, 5 and 12 moons, in light and dark, and with a notice.
- Turning a moon on or off, removing it and the dot for something new work the same in both layouts (A8).
