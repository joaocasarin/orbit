# Developing Orbit

This guide covers how the code is organized and how to run, test and release Orbit. To make a tool that runs inside it, go to [Moons](docs/moons/README.md).

| Read | To |
|---|---|
| [Specification](docs/spec.md) | See what Orbit must do, and which test checks it |
| [Design](docs/design.md) | Find a size, a color or a text style |
| [Running moons](docs/running-moons.md) | See how Orbit loads, shows, turns off and replaces a moon |
| [Crashes and freezes](docs/crashes-and-freezes.md) | See how Orbit finds the moon that broke it, and reopens |
| [Window and menu bar](docs/window-and-menu-bar.md) | See how the menu, the Dock icon, the window and Open at Login work |
| [Catalog](docs/catalog.md) | See how moons are listed, signed, downloaded and published |
| [Moons](docs/moons/README.md) | Read the contract, build a moon, or see the plan for OrbitKit |
| [Build plan](docs/build-plan.md) | Follow the steps that lead to a working Orbit |
| [Roadmap](docs/roadmap.md) | See what is done, what comes next and what is known to be wrong |

## Contents

- [Set up](#set-up)
- [How the code is organized](#how-the-code-is-organized)
- [Make a change](#make-a-change)
- [Run it](#run-it)
- [Run it with moons](#run-it-with-moons)
- [Run the tests](#run-the-tests)
- [Release](#release)

## Set up

You need a Mac with Apple silicon, macOS 15 or later, and Xcode 27.3 or later. Open `Orbit.xcodeproj` and select the **Orbit** scheme and the **My Mac** destination. There are no packages to install.

The scripts that sign the catalog also need `curl`, `jq`, `unzip`, `python3` and `openssl` 3 or newer. The `openssl` that comes with macOS is too old:

```bash
brew install openssl@3
```

```bash
export PATH="$(brew --prefix openssl@3)/bin:$PATH"
```

Run the `export` line in each Terminal window where you use the scripts, or add it to `~/.zshrc`.

## How the code is organized

| Folder | What it has |
|---|---|
| `Moon` | The contract between Orbit and moons, in one file |
| `Orbit/Domain` | The rules: versions, the catalog, the state of each row, what to turn off after a problem |
| `Orbit/System` | The parts that talk to macOS, the disk and the network |
| `Orbit/App` | `OrbitModel`, which connects the rules to the system, the window and the start of the app |
| `Orbit/UI` | The screens, in SwiftUI |
| `Samples` | Two small moons for development, which are never published |
| `OrbitTests` | The tests |
| `scripts` | The development build, the disk image and the catalog |
| `dmg` | The files that give the installer window its look |

```mermaid
flowchart TD
    Delegate[AppDelegate] --> Model[OrbitModel]
    Delegate --> Window[OrbitWindow]
    Delegate --> Session[Session, Relauncher, FreezeWatch]
    Window --> UI[Screens in UI]
    UI --> Model
    Model --> Store[MoonStore]
    Model --> Runner[MoonRunner]
    Model --> Client[CatalogClient]
    Runner --> Moon[Moons]
```

The project has four targets. `Orbit` is the app, and the only one that is released. `Counter` and `Trouble` are the sample moons. `OrbitTests` runs inside the app and loads both samples. All of them except the tests compile the `Moon` folder.

[`AppDelegate`](Orbit/App/AppDelegate.swift) is the place to start reading. Its `start(_:)` method creates everything else, in order.

## Make a change

1. Write it down. A new behavior starts as a line in the [roadmap](docs/roadmap.md) and a requirement in the [specification](docs/spec.md).
2. Find the folder for it in the table above. Keep rules in `Domain` and calls to macOS in `System`.
3. Write the code and a test for the requirement.
4. Run the tests, then try the change in the app.
5. Update the document that explains that part, and move the line in the roadmap.

Code, comments and commits are in English. Names should explain the code, so leave comments for the reasons it can't show. Each commit is one change that builds and passes the tests, with a one-line message that starts with a prefix such as `feat:`, `fix:` or `docs:`.

Some things can't change without hurting people who already use Orbit:

- The bundle ID, `com.joaocasarin.orbit`, and the folder names in `Folders.swift`. Settings and moons depend on them.
- The names and methods in `Moon/OrbitMoon.swift`. [Changing the contract](docs/moons/contract.md#changing-the-contract) explains what is safe.
- The format of `catalog.json` and `moons.json`. New fields are fine, as long as an older file still opens.

## Run it

1. Quit Orbit if it is open. Only one copy runs at a time, and the open one would show up instead of your build.
2. Press `Cmd+R`. Orbit opens its window, with breakpoints and the console available.

This build has no catalog key, so **Find Moons** shows an error. Moons you already have work as usual. It uses the same moons and settings as an installed Orbit, in `~/Library/Application Support/Orbit`.

Leave **Open at Login** alone in a development build. It has the same bundle ID as the installed app, and macOS could open the wrong one.

## Run it with moons

`scripts/run-dev.sh` builds Orbit and the two samples, signs a catalog with a local key, serves it at `http://localhost:8787` and opens Orbit:

```bash
scripts/run-dev.sh
```

It keeps serving while Orbit reopens, and ends when you quit. Orbit's log shows up in the same Terminal window.

| To check | Do this |
|---|---|
| Downloading, turning off and removing | Use `Counter` |
| A new version | Download `Counter`, quit, and run `scripts/run-dev.sh 0.0.2` |
| A crash or a freeze | Use the buttons in `Trouble`, as in [Crashes and freezes](docs/crashes-and-freezes.md#testing-it) |
| A moon you are making | Follow [Try it in Orbit](docs/moons/build-a-moon.md#try-it-in-orbit) |

Remove the sample moons when you finish, or they stay in your usual Orbit too.

## Run the tests

Press `Cmd+U`, or run:

```bash
xcodebuild test -project Orbit.xcodeproj -scheme Orbit -destination "platform=macOS"
```

| Files | What they cover |
|---|---|
| `AppVersionTests`, `CatalogTests`, `RecoveryTests`, `RowStateTests`, `WindowFrameTests`, `LaunchReasonTests`, `CatalogRowTests` | The rules, without disk or network |
| `MoonRunnerTests`, `MoonStoreTests` | Loading real moons, and what is on disk |
| `CatalogClientTests`, `OrbitModelTests` | Downloads and the whole model, with a fake network |
| `SessionTests`, `CrashLogTests`, `EventLogTests`, `FreezeWatchTests` | The record of each run, logs and freezes |
| `MoonViewTests`, `OrbitWindowTests`, `ScreenSizeTests` | The window and a moon's screen |

The catalog script has its own tests, which don't need Xcode:

```bash
scripts/test-catalog.sh
```

On GitHub, each group runs when its files change, on pull requests to `main` and on pushes to it. Changes to documents run neither. The app's tests use the only GitHub machine that has Xcode 27, so they can wait in line. Their summary has the results and the coverage of each folder.

## Release

1. Merge `main` into the `release` branch and push it. GitHub Actions runs the tests, builds the disk image with [`scripts/build-dmg.sh`](scripts/build-dmg.sh) and publishes it.
2. Download the `.dmg` from the release, drag Orbit over the old one and open it. Your moons and settings must still be there.

The version is the first two numbers of `MARKETING_VERSION` in the project and the next free number, such as `0.0.1` and then `0.0.2`. To go to `0.1`, change `MARKETING_VERSION` to `0.1.0`. The build number is the number of the workflow run.

To publish a pre-release from `main`, open **Actions › Release › Run workflow** on GitHub. Its version ends in `-beta` and a number, such as `0.0.2-beta.1`. The catalog ignores pre-releases when it decides which moons this Orbit can run.

The release needs the repository variable `ORBIT_CATALOG_KEY`. [The key](docs/catalog.md#the-key) explains both halves.
