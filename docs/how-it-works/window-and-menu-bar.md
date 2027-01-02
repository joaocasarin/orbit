# Window and menu bar

Orbit lives in the menu bar and has one window. The menu is in SwiftUI, and the window is an AppKit `NSWindow` with SwiftUI inside.

## Contents

- [The menu-bar menu](#the-menu-bar-menu)
- [The Dock icon](#the-dock-icon)
- [The window](#the-window)
- [The ring](#the-ring)
- [Open at Login](#open-at-login)
- [How Orbit was opened](#how-orbit-was-opened)
- [One copy at a time](#one-copy-at-a-time)

## The menu-bar menu

`MenuBarExtra`, from SwiftUI, adds the icon and the menu. In [`OrbitApp.swift`](../../Orbit/App/OrbitApp.swift), the moons that are on become menu items:

```swift
let moons = delegate.model?.moons.filter { $0.state == .on } ?? []
if !moons.isEmpty {
    ForEach(moons) { moon in
        Button {
            delegate.open(.moon(moon.id))
        } label: {
            Label { Text(moon.name) } icon: { Image(nsImage: menuIcon(moon.icon)) }
                .labelStyle(.titleAndIcon)
        }
    }
    Divider()
}
```

`OrbitModel` is `@Observable`, so turning a moon on or off changes the menu without more code. `menuIcon` makes a copy of the icon at 16 × 16 points, because a menu shows an image at its own size.

Orbit's own symbol is a template image, which macOS recolors to match the menu bar. The moons' icons keep their colors.

## The Dock icon

`LSUIElement` in the build settings makes Orbit start as a menu-bar app, with no Dock icon. The window changes that while it is open:

```swift
func show() {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    Task { await model.look(quietly: true) }
}

func windowWillClose(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
}
```

`.regular` gives the app a Dock icon and a menu of its own. `.accessory` takes them away, and Orbit keeps running with its moons.

## The window

[`OrbitWindow`](../../Orbit/App/OrbitWindow.swift) creates the `NSWindow` instead of using a SwiftUI scene, because its size depends on the screen it shows:

| Screen | Content size, in points |
|---|---|
| Main | 380 × 440, plus the height of a notice |
| Find Moons | 380 × 440 |
| A moon that is on | The moon's size plus the header, and never under 380 × 440 |
| A moon that is off or waiting | 380 × 440 |

`contentSize(noticeHeight:)` gives that size, and [`WindowFrame.fitting`](../../Orbit/Domain/WindowFrame.swift) turns it into a position. The window grows from its top center, and moves only when it would leave the display:

```swift
x: min(max(frame.midX - width / 2, visible.minX), visible.maxX - width),
y: min(max(frame.maxY - height, visible.minY), visible.maxY - height),
```

The title bar is transparent and the content goes under it, so Orbit's header sits in line with the red, yellow and green buttons. The header asks AppKit how tall that bar is, because the height changes between versions of macOS:

```swift
static var height: CGFloat { NSWindow.frameRect(forContentRect: .zero, styleMask: .titled).height }
```

While an alert is open, the window doesn't change size. AppKit puts the window back in its old corner when the alert closes, so Orbit waits for `windowDidEndSheet` and resizes then.

Screens replace each other inside the window. `OrbitModel.screen` says which one is showing: `.main`, `.find` or `.moon(id)`.

## The ring

[`OrbitRing`](../../Orbit/UI/OrbitRing.swift) is a SwiftUI `Layout` that puts up to 12 moons around a circle. The first is at -62 degrees and the others follow clockwise, evenly spaced:

```swift
let angle = Angle.degrees(-62 + 360 / Double(count) * Double(index)).radians
let radius = radius(for: count)
return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
```

With 9 moons or more the circle gets wider and the icons smaller. With 13, [`MainView`](../../Orbit/UI/MainView.swift) changes to a grid. [Step 12 of the build plan](../project/build-plan.md#12-ring-or-grid) will let the user choose the grid with any number of moons. The measures are in [Design](../project/design.md).

## Open at Login

[`LoginItem`](../../Orbit/System/LoginItem.swift) uses `SMAppService`, from the ServiceManagement framework:

```swift
static var isOn: Bool { SMAppService.mainApp.status == .enabled }

static func toggle() {
    let service = SMAppService.mainApp
    do {
        try isOn ? service.unregister() : service.register()
    } catch {
        Logger.orbit.error("Open at Login: \(error.localizedDescription, privacy: .public)")
    }
    if service.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
    }
}
```

Orbit doesn't save this choice. The user can change it in System Settings, so the menu reads the real state from macOS each time it opens.

## How Orbit was opened

Opening at login must not show the window, and opening by hand must. macOS says which one it was in the Apple event that starts the app:

```swift
let event = NSAppleEventManager.shared().currentAppleEvent
let startedAsLoginItem = event?.eventID == kAEOpenApplication
    && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
```

[`LaunchReason`](../../Orbit/System/LaunchReason.swift) joins that with the arguments from the [helper shell](crashes-and-freezes.md#reopen):

| Reason | How Orbit knows | Window |
|---|---|---|
| `hand` | None of the others | Opens |
| `login` | The Apple event | Stays closed, unless there is a problem to tell |
| `crash` | `--after-crash` | Opens, with the notice |
| `reopened` | `--reopened` | Opens |

## One copy at a time

Two copies would run every moon twice. When Orbit starts, it looks for another process with the same bundle ID. If there is one, the new copy asks macOS to open it, which shows its window, and quits. This happens before anything touches the session folder.
