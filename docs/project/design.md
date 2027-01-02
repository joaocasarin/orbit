# Design

Measures are in points. Menus, alerts, switches, progress bars and buttons are the native ones, and keep the look each version of macOS gives them.

## Contents

- [Window](#window)
- [Main screen](#main-screen)
- [Find Moons](#find-moons)
- [A moon's screen](#a-moons-screen)
- [Notices](#notices)
- [Colors](#colors)
- [Text](#text)
- [Under the pointer](#under-the-pointer)
- [Keyboard and VoiceOver](#keyboard-and-voiceover)
- [Icons](#icons)

## Window

| Part | Value |
|---|---|
| Size | 380 × 440. The user can't resize it. [The window](../how-it-works/window-and-menu-bar.md#the-window) says when it changes |
| Header | As tall as the title bar of that macOS |
| Header buttons | 28 × 28, with a radius of 7 |

## Main screen

| Moons | Layout | Icon | Icon to name | Name |
|---|---|---|---|---|
| None | An empty ring and a short message | | | |
| 1 to 8 | Ring, radius 124 | 60 | 5 | Body |
| 9 to 12 | Ring, radius 142 | 40 | 2 | Callout |
| 13 or more, and fewer once [the grid can be chosen](build-plan.md#12-ring-or-grid) | Scrolling grid, 4 columns, cells of 86 × 97 | 56 | 5 | Body |

- The center of the ring is at x 190, y 232, from the window's top left corner. The center of each icon is on the line.
- The center button is a circle of 104. In the grid, Find Moons moves to the header.
- The dot for something new is 12 on the ring and 7 on the grid, in the Mac's accent color.
- A moon that is off has no color, 42% opacity and "Off" under its name.
- A long name is cut with "…", and the full one is in the tooltip.

## Find Moons

| Part | Value |
|---|---|
| Group | 12 from the sides, radius 10 |
| Row | 52 high, or 70 with an extra line |
| Icon | 36, and 10 from the text |
| Line between rows | 1, starting under the text |

| State | Extra line | On the right |
|---|---|---|
| Not downloaded | | `Download` |
| Downloading | Progress bar | Percentage |
| Installed | | `Installed` |
| New version | | `Download 0.0.2` |
| Downloaded, not loaded | `Ready after reopening` | |
| Needs a newer Orbit | `Requires Orbit 0.2.0`, or `0.0.2 requires Orbit 0.2.0` when an older version is installed | `Get Orbit` |
| Failed | `Download failed` | `Try Again` |

The interface never says "update" for a moon, because it sounds as if Orbit changed.

## A moon's screen

The header has the back button, the moon's icon at 20, its name and the "…" menu. The rest is the moon's. When there is no moon to show, for example because it is off, Orbit fills that space with the icon at 72, a title, a line of text and one button.

## Notices

A notice sits at the bottom of the main screen, and the window grows to make room for it. It has a margin of 12, a padding of 12 and a radius of 12. Only one shows at a time, and the one about a problem comes first.

## Colors

They are in `Assets.xcassets`, each with a light and a dark value.

| Name | Light | Dark | Used for |
|---|---|---|---|
| `OrbitWindow` | `#F8F8F9` | `#2A2B2E` | The window |
| `OrbitCenter` | `#1D1E20` | `#F3F3F5` | The center button |
| `OrbitCenterHover` | `#3A3C40` | `#CCCCCE` | The center button under the pointer |
| `OrbitCenterLabel` | `#FFFFFF` | `#1D1E20` | The center button's text |
| `OrbitRingLine` | `#C4C5CB` | `#5C5D64` | The ring |
| `OrbitGroup` | `#FFFFFF` | `#36373B` | The list and the notices |
| `OrbitSeparator` | `#E4E4E7` | `#48494E` | Lines between rows, and borders in light mode |
| `OrbitSecondary` | `#5F6067` | `#B0B1B8` | Secondary text |
| `OrbitError` | `#C4261D` | `#FFAAA2` | `Download failed` |
| `OrbitHover` | Black, 8% | White, 13% | Header buttons and the source arrow under the pointer |

Main text uses `.primary`, and progress bars use the Mac's accent color. State never depends on color alone: a moon that is off also says "Off", and a failed download says so.

## Text

The system font, in macOS's own text styles.

| Use | Style |
|---|---|
| Titles | `.title3`, bold |
| Moon names in Find Moons, and the center button | `.body`, semibold |
| Moon names on the ring and the grid | `.body` or `.callout`, medium |
| Descriptions | `.callout` |
| Extra line in Find Moons | `.callout`, medium |
| Versions and "Off" | `.subheadline` |

## Under the pointer

Everything Orbit draws that can be clicked shows the pointing hand and changes a little. Header buttons get a background. Native buttons get a light layer on top. A moon's icon goes to 84% of its brightness, or 60% when it is off.

Orbit changes nothing inside a moon's own screen.

## Keyboard and VoiceOver

Planned, not built. Today there is only what the native controls give.

| Key or setting | Result |
|---|---|
| Tab | Goes from the center button to the ring, then to the "…" menu |
| Arrows on the ring | → and ↓ go clockwise, ← and ↑ go back. They work even when keyboard navigation is off in macOS |
| Arrows on the grid | Follow the direction of the arrow |
| Return or Space | Opens the moon in focus |
| Control-Return | Opens the menu of the moon in focus, like a right-click |
| Esc or ⌘[ | Goes back to the main screen |
| VoiceOver on a moon | Reads the name, then "On" or "Off" |
| VoiceOver on Find Moons | Adds "new versions available" when the dot shows |
| VoiceOver on a notice | Reads it when it appears |
| Increase Contrast | The ring and the lines use the color of secondary text |

## Icons

| Use | File |
|---|---|
| App | `Orbit/AppIcon.icon` |
| Menu bar | `MenuBarIcon`, in `Assets.xcassets`. It is a template image, so macOS chooses its color |
| Disk image | `dmg/VolumeIcon.icns`, drawn from `dmg/VolumeIcon.svg` |

A moon's icon has [its own rules](../moons/contract.md#icon).
