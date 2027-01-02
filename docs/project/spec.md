# Orbit specification

Orbit is a small Mac app that holds small tools. Each tool is a moon: a bundle that Orbit downloads, runs in its own process and shows in its window.

## Contents

- [Problem](#problem)
- [Scope](#scope)
- [Requirements](#requirements)
- [Saved data](#saved-data)
- [Platform](#platform)
- [Known limits](#known-limits)

## Problem

A small tool usually comes as a whole app. It has to be found, downloaded, opened, allowed by macOS and remembered, and it adds one more icon to the menu bar or the Dock. With five of them, looking after the tools becomes a task of its own.

Orbit does that work once. It has the window, the menu-bar icon, the downloads and the login setting, and a tool has only what makes it useful.

## Scope

- Adding a tool takes one click, with no account and no new app in the Dock.
- A new moon can be published without a new Orbit, unless it needs something Orbit doesn't have yet.
- Every moon follows the same [contract](../moons/contract.md). Nothing in Orbit is made for one moon.

These are out of scope for now:

- Moons from other people in the published catalog. They can run in [an Orbit of their own](../moons/own-orbit.md).
- Orbit installing its own new versions.
- A moon's state or actions in the menu-bar menu.
- An uninstaller.

Three things would make Orbit a failure even if everything else worked: having to change it for each new moon, losing moons or settings when it is replaced by a newer version, and one bad moon keeping it from opening.

## Requirements

The last column has the tests that cover each requirement. An empty one is checked by hand, with the [development build](../../DEVELOP.md#run-it-with-moons).

### App

| # | Requirement | Test |
|---|---|---|
| A1 | Closing the window leaves Orbit in the menu bar, with its moons running. Quitting stops every moon. | |
| A2 | The Dock icon shows only while the window is open. | |
| A3 | The menu-bar menu lists the moons that are on. Choosing one opens its screen. | |
| A4 | Opening by hand shows the window. Opening at login doesn't, unless there is a problem to tell. | `argumentsWinOverLogin` covers the reason |
| A5 | Open at Login is off until the user turns it on, and always shows the real state in macOS. | |
| A6 | Only one copy of Orbit runs. Opening it again shows the window of the first one. | |
| A7 | The window takes the size of the moon on the screen, grows from its top center and stays on the display. | `theWindowFollowsTheScreen`, `growsFromItsTopCenter`, `staysOnTheDisplay` |
| A8 | The user can choose between the ring and a grid in the "…" menu, and Orbit remembers it. With 13 moons or more, it is always a grid. | Planned, [step 12](build-plan.md#12-ring-or-grid). The grid with 13 or more exists |

[Window and menu bar](../how-it-works/window-and-menu-bar.md) explains how.

### Find Moons

| # | Requirement | Test |
|---|---|---|
| F1 | Each moon shows its icon, name, version, description, a link to its source and one state. | `rowTexts`, `RowStateTests` |
| F2 | A moon that needs a newer Orbit can't be downloaded, and says which version it needs. | `aMoonThisOrbitIsTooOldForIsNotDownloaded` |
| F3 | Orbit never offers a version older than the installed one. | `anOlderCatalogOffersNothing` |
| F4 | A dot shows when there is a moon or version the user hasn't seen. Opening the list clears it. | `openingTheListClearsTheMark`, `aNewVersionBringsTheMarkBack` |
| F5 | A failed search shows a message with Try Again. Being offline has its own message. A list that was already loaded stays. | `offlineIsToldApart`, `aQuietFailureChangesNothing` |
| F6 | Leaving the screen doesn't stop a download. Removing the moon does. | `removingWhileDownloadingCancelsIt` |

### Life of a moon

| # | Requirement | Test |
|---|---|---|
| M1 | A downloaded moon starts at once. | `aDownloadedMoonStartsAtOnce` |
| M2 | Moons that were on start again when Orbit opens. Moons that are off aren't loaded. | |
| M3 | Turning a moon off calls its `stop()` and keeps its settings and files. Turning it on doesn't need Orbit to reopen. | `aMoonLeavesNoTraceWhenItStops`, `turningOnNeedsNoReopening` |
| M4 | Removing a moon keeps its settings and files unless the user asks to delete them. | `removingKeepsDataUnlessAsked` |
| M5 | A new version waits for Orbit to reopen only if another version is in memory. | `aLoadedMoonWaitsForReopening`, `aMoonThatIsNotLoadedChangesAtOnce` |
| M6 | A new version keeps the moon's settings. | `runsAMoonAndKeepsItsSettings` covers a restart of the moon |
| M7 | A moon that can't be loaded doesn't stop the others, and its screen says it needs a new version. | `aBrokenMoonDoesNotStopTheOthers` |
| M8 | A change that can't be saved changes nothing. | `aChangeThatCannotBeSavedChangesNothing`, `aRemoveThatCannotBeSavedChangesNothing` |
| M9 | A damaged list of moons doesn't lose them. They come back turned off. | `aDamagedListBringsMoonsBackOff` |

[Running moons](../how-it-works/running-moons.md) explains how.

### Crashes and freezes

| # | Requirement | Test |
|---|---|---|
| R1 | After a crash, Orbit reopens by itself with the suspect moon off, and says which one it was. | `theFirstAddressInsideAMoonIsTheSuspect`, `onlyTheSuspectIsTurnedOff` |
| R2 | If it can't tell which moon failed, all moons are off and the notice says so. | `withoutASuspectAllAreTurnedOff` |
| R3 | After a freeze of 10 seconds that ends in a force quit, the moon that was running is off the next time. | `theBusiestPathNamesTheMoon`, `aBlockedMainThreadIsNoticedAndForgotten` |
| R4 | The suspect is asked once to clean up. If that breaks Orbit too, it isn't asked again. | `cleanUpUndoesWithoutStarting`, `aFailedCleanUpIsNotRepeated` |
| R5 | A second crash within a minute of reopening leaves Orbit closed. | |
| R6 | Quitting, a force quit and logging out never make Orbit reopen. | `aForceQuitIsNotAProblem` covers the record |
| R7 | Each crash or freeze makes one log file, with what is needed to understand it. The 20 newest are kept. | `theLogHasWhatIsNeededToDebug`, `onlyTwentyLogsAreKept` |
| R8 | Logs never have personal data, and nothing is sent anywhere. | `theHomeFolderIsHidden`, `aFailedDownloadKeepsItsAddressOutOfTheLog` |

[Crashes and freezes](../how-it-works/crashes-and-freezes.md) explains how.

### Catalog

| # | Requirement | Test |
|---|---|---|
| C1 | Orbit accepts only a catalog signed with its key. | `aSignedCatalogOpens`, `aChangedPayloadIsRefused`, `anotherKeyIsRefused` |
| C2 | A download whose SHA-256 isn't the one in the catalog is never opened. | `aWrongChecksumIsRefused` |
| C3 | One bad entry doesn't hide the other moons. | `oneBadMoonDoesNotHideTheOthers`, `unsafeOrRepeatedMoonsAreDropped` |
| C4 | A download has a size limit, and a failed one leaves no file. | `anEndlessDownloadIsRefused`, `aFailedDownloadLeavesNothing` |
| C5 | New versions of listed moons reach the catalog without work by hand. | `scripts/test-catalog.sh` |

[Catalog](../how-it-works/catalog.md) explains how.

## Saved data

| What | Where |
|---|---|
| The list of moons, and which are on | `~/Library/Application Support/Orbit/moons.json` |
| Moons and their files | `Moons` and `Data`, in the same folder |
| A moon's settings | The settings of its ID, such as `com.joaocasarin.orbit.prism` |
| The moons the user has already seen in the list | `seenMoons`, in Orbit's settings |
| Crash and freeze logs | `~/Library/Logs/Orbit` |

Nothing is inside `Orbit.app`, so replacing the app keeps everything. Moving Orbit to the Trash leaves these files, and installing it again brings the moons back.

## Platform

| Item | Value |
|---|---|
| Mac | Apple silicon, macOS 15 or later |
| Bundle ID | `com.joaocasarin.orbit` |
| Contract with moons | Version 1, in [`Moon/OrbitMoon.swift`](../../Moon/OrbitMoon.swift) |
| macOS permissions | None |
| Language | English |
| Distribution | A `.dmg` on GitHub Releases. The app isn't notarized, so each new version needs **Open Anyway** once |

## Known limits

- A moon can do everything Orbit can. The signed catalog is the only barrier.
- A moon that freezes also freezes Orbit, until the user force quits it.
- macOS would ask for permissions in Orbit's name, and Orbit declares none. A moon that needs one needs a change in Orbit first.
- Orbit doesn't go back to an older version of a moon when a new one crashes. The moon stays off until there is another version or the user turns it on.
- Keyboard and VoiceOver support is what the native controls give. The ring has nothing of its own yet.

The problems that should be fixed are in the [roadmap](roadmap.md#known-problems).
