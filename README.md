<p align="center"><img src="docs/images/icon.png" width="128" alt="Orbit icon"></p>

<h1 align="center">Orbit</h1>

<p align="center">One small Mac app that holds your small tools.</p>

Orbit started because its author wanted a handful of small tools and didn't want to download, open and keep track of a separate app for each one. So there is one app, and each tool is a **moon** inside it.

You pick the moons you want from a list. A moon opens in Orbit's window and works in the background while Orbit is running. You can turn it off or remove it at any time, and turning it off keeps its settings. Orbit lives in the menu bar, where its menu lists the moons that are on, and shows in the Dock only while its window is open.

## Contents

- [Install](#install)
- [How it works](#how-it-works)
- [Develop](#develop)
- [Build a moon](#build-a-moon)
- [Documentation](#documentation)
- [License](#license)

## Install

You need a Mac with Apple silicon and macOS 15 or later.

1. Open the [latest release](https://github.com/joaocasarin/orbit/releases/latest) and download the file that ends in `.dmg`, under **Assets**.
2. Open the downloaded file. In the window that appears, drag the **Orbit** icon onto the **Applications** folder.

   <img src="docs/images/installer.png" width="560" alt="Installer window with the Orbit icon on the left and the Applications folder on the right">

3. Close that window and open your **Applications** folder. In Finder, choose **Go › Applications**.
4. Open **Orbit** from there, not from the installer window. macOS blocks it the first time, because the app isn't notarized by Apple. Click **Done**.
5. Open **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to the message about Orbit. Then confirm. You do this once for each version you download.
6. Orbit opens its window and adds its icon to the menu bar, at the top of the screen. Click **Find Moons** to add your first tool.

You can now eject the **Orbit** disk in Finder and delete the `.dmg` file.

Moons only work while Orbit is running. To have them back after a restart, open the **…** menu in Orbit's window and turn on **Open at Login**.

To install a newer version, quit Orbit and drag the new one over the old one. Your moons and settings stay.

## How it works

Each moon is a small macOS bundle. Orbit downloads it from a signed list, loads its code into its own process and shows its screen below Orbit's header. If a moon crashes, Orbit opens again without it and tells you which one it was.

[Running moons](docs/running-moons.md) and [Crashes and freezes](docs/crashes-and-freezes.md) explain this with the code.

## Develop

You need a Mac with Apple silicon, macOS 15 or later, and Xcode 27.3 or later. Open `Orbit.xcodeproj`, select the **Orbit** scheme and the **My Mac** destination, and press `Cmd+R`. Quit any open copy of Orbit first, because only one runs at a time.

[Developing Orbit](DEVELOP.md) covers the code, a development build with two sample moons, the tests and releases.

## Build a moon

A moon has its own Xcode project and its own releases. [Build a moon](docs/moons/build-a-moon.md) makes one from zero, and [The moon contract](docs/moons/contract.md) says what Orbit expects from it.

The Orbit published here downloads only the moons in its author's catalog. Orbit is open source, so you can also build [one that trusts your own catalog](docs/moons/own-orbit.md).

## Documentation

| Document | What it has |
|---|---|
| [Specification](docs/spec.md) | What Orbit must do, and its limits |
| [Build plan](docs/build-plan.md) | The steps that lead to a working Orbit |
| [Roadmap](docs/roadmap.md) | What is done, what comes next and known problems |
| [Developing Orbit](DEVELOP.md) | How to run, change, test and release it with Xcode |
| [Running moons](docs/running-moons.md) | How Orbit loads, shows, turns off and replaces a moon |
| [Crashes and freezes](docs/crashes-and-freezes.md) | How Orbit finds the moon that broke it, and reopens |
| [Window and menu bar](docs/window-and-menu-bar.md) | The menu, the Dock icon, the window and Open at Login |
| [Catalog](docs/catalog.md) | How moons are listed, signed, downloaded and published |
| [Design](docs/design.md) | Sizes, colors and text styles |
| [Moons](docs/moons/README.md) | The contract, how to build a moon, and the plan for OrbitKit |

## License

[MIT](LICENSE) © 2026 João Vitor Casarin
