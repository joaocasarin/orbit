# Roadmap

What is done, what comes next, and what is known to be wrong. The steps are the ones in the [build plan](build-plan.md).

## Contents

- [How to use this file](#how-to-use-this-file)
- [Now](#now)
- [Next](#next)
- [Later](#later)
- [Done](#done)
- [Known problems](#known-problems)

## How to use this file

1. An idea goes in [Later](#later), with one line on why.
2. When it is the next thing to build, it moves to [Next](#next) with a way to tell when it is done. If it changes what Orbit does, it also gets a requirement in the [specification](spec.md).
3. When work starts, it moves to [Now](#now). Keep one or two lines there at most.
4. When it is in `main`, it moves to [Done](#done) with the date, and with the version once it is released.

A bug that won't be fixed right away goes in [Known problems](#known-problems). Delete the line in the commit that fixes it.

## Now

Nothing is in progress.

## Next

In no fixed order.

| What | Why | Done when |
|---|---|---|
| [Moons in a grid](build-plan.md#12-ring-or-grid), step 12 | The ring is the only layout up to 12 moons. Some people find a grid, with moons side by side and in rows, quicker to read | An item in the "…" menu of the main screen changes between the two, and Orbit remembers the choice |
| [OrbitKit](../moons/orbitkit.md), step 11 | Each moon copies the contract by hand, and nothing says which Orbit a copy came from | A moon adds Orbit's repository and a version in Xcode, and no longer has `OrbitMoon.swift` |

## Later

In no fixed order.

| What | Why | What it needs |
|---|---|---|
| Keyboard and VoiceOver on the ring | Arrows don't move between moons, and Esc doesn't go back | The behavior in [Design](design.md#keyboard-and-voiceover) |
| macOS permissions for moons | A moon that needs the camera, the microphone or screen recording can't work today | Orbit has to declare each one. First decide if moons on disk must be checked again before they load, because a permission given to Orbit is given to every moon |
| Things macOS allows once per app | Two moons can't both receive notification clicks | Orbit receives them and passes each to the right moon, through a new part of the [contract](../moons/contract.md#changing-the-contract) |
| A signing certificate | Each new Orbit needs **Open Anyway**, and macOS may ask for permissions again | Try one when the first moon needs a permission |

These are out of scope for now, with no decision to build them: moons from other people in the published catalog, Orbit installing its own new versions, a moon's state in the menu-bar menu, and an uninstaller.

## Done

| Step | What | Date | Version |
|---|---|---|---|
| 1 | Menu-bar app | 2026-12-30 | 0.0.1 |
| 2 | Contract, and moons loaded from bundles | 2026-12-30 | 0.0.1 |
| 3 | Moons stored, replaced and removed | 2026-12-30 | 0.0.1 |
| 4 | Reopening after a crash or freeze, with the suspect moon off, and log files | 2026-12-30 | 0.0.1 |
| 5 | Signed catalog and checked downloads | 2026-12-30 | 0.0.1 |
| 6 | Model | 2026-12-30 | 0.0.1 |
| 7 | Screens, and the link to each moon's source | 2026-12-30 | 0.0.1 |
| 8 | Development build with two sample moons | 2026-12-30 | 0.0.1 |
| 9 | Tests on GitHub, disk image and release workflow | 2026-12-31 | 0.0.1 |
| 9 | Moons from any GitHub user, in an Orbit of their own | 2026-12-31 | 0.0.1 |
| 10 | Catalog built from `moons.txt` and signed with OpenSSL | 2027-01-01 | 0.0.1 |
| 9 | First release of Orbit | 2027-01-02 | 0.0.1 |
| 10 | Prism in the published catalog | 2027-01-02 | Prism 0.0.2 |

## Known problems

### App

- With 8 moons, the "Off" label of the one at the upper left covers the top of the icon below it.
- With 8 or 12 moons, every name is cut at 60 points, even where there is room for more.
- Esc doesn't close the Remove alert. Return presses Cancel.
- Closing an alert moves the window back into the display if the user had dragged it partly out.
- If a new catalog starts to require a newer Orbit during a download, and that download fails, **Try Again** does nothing until the list is read again.
- Quitting during a download leaves the partial file, of up to 200 MB, in the temporary folder until macOS clears it.

### Crashes and freezes

- After a freeze with no suspect, if one moon crashes while cleaning up, the other moons stay off but aren't cleaned up. The notice then names only that moon.
- A second crash within about 3 seconds of the first can get the first one's macOS report in its log. The suspect, the date and the events are right.
- The 20 newest logs are chosen by the time in their names, so a clock set back can delete a new one.

### Moons and the catalog

- A wrong name in `NSPrincipalClass` can load another class of the same bundle when it should fail.
- `catalog.sh` reads only the 100 newest releases of each repository.
- `catalog.sh` is made to run in Git Bash on Windows, but that isn't tested.
