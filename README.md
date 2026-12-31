<p align="center"><img src="docs/images/icon.png" width="128" alt="Orbit icon"></p>

<h1 align="center">Orbit</h1>

<p align="center">One small Mac app that holds your small tools.</p>

Orbit started because its author wanted a handful of small tools and didn't want to download, open and keep track of a separate app for each one. So there is one app, and each tool is a **moon** inside it.

You pick the moons you want from a list. A moon opens in Orbit's window and works in the background while Orbit is running. You can turn it off or remove it at any time, and turning it off keeps its settings. Orbit lives in the menu bar, where its menu lists the moons that are on, and shows in the Dock only while its window is open.

## Contents

- [Install](#install)
- [Run in Xcode](#run-in-xcode)
- [Build a moon](#build-a-moon)
- [License](#license)

## Install

> [!NOTE]
> Orbit has no release yet, so the link below doesn't have a file to download. Until the first one is out, you can [run it in Xcode](#run-in-xcode).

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

## Run in Xcode

You need a Mac with Apple silicon, macOS 15 or later, and Xcode 27.3 or later.

1. Open `Orbit.xcodeproj` in Xcode.
2. Select the **Orbit** scheme and the **My Mac** destination.
3. Press `Cmd+R`.

Only one copy of Orbit runs at a time. Quit any open copy before you press `Cmd+R`, or that copy will show up instead of your build.

A build from Xcode looks for moons on your own Mac, so **Find Moons** shows an error when nothing is being served there. To try Orbit with two sample moons, quit it and run this in Terminal, from the project's folder:

```bash
scripts/run-dev.sh
```

The script builds Orbit and the samples, serves a test list of moons and opens Orbit. It uses the same moons and settings as an installed Orbit.

To run the tests, press `Cmd+U`.

## Build a moon

A moon is a small macOS bundle with its own Xcode project. [DEVELOP.md](DEVELOP.md) explains what Orbit expects from it, with a complete example and the steps to try it on your Mac.

The Orbit published here downloads only the moons in its author's catalog. Orbit is open source, so you can also build one that trusts your own catalog. [DEVELOP.md](DEVELOP.md#your-own-orbit) covers that too.

## License

[MIT](LICENSE) © 2026 João Vitor Casarin
