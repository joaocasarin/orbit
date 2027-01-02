# Crashes and freezes

Moons run inside Orbit, so a moon that crashes takes Orbit with it, and a moon that blocks the main thread freezes it. Orbit can't prevent either. It reopens, turns off the moon that caused the problem and says which one it was.

## Contents

- [From the crash to the notice](#from-the-crash-to-the-notice)
- [What Orbit writes while it runs](#what-orbit-writes-while-it-runs)
- [Catch a crash](#catch-a-crash)
- [Notice a freeze](#notice-a-freeze)
- [Find the moon](#find-the-moon)
- [Reopen](#reopen)
- [Turn it off and clean up](#turn-it-off-and-clean-up)
- [Logs](#logs)
- [Testing it](#testing-it)

## From the crash to the notice

```mermaid
sequenceDiagram
    participant M as Moon
    participant O as Orbit
    participant D as Session folder
    participant S as Helper shell
    O->>S: Starts it, with a pipe open between them
    O->>D: Saves where each moon's code is in memory
    M->>O: Crashes
    O->>D: The signal handler writes the addresses that were running
    O-->>S: Orbit ends and the pipe closes
    S->>D: Is there a crash file?
    S->>O: Opens Orbit with --after-crash
    O->>D: Reads the record of the last run
    O->>O: Finds the moon, turns it off, calls cleanUp()
    O->>O: Starts the other moons and shows the notice
```

## What Orbit writes while it runs

[`Session`](../../Orbit/System/Session.swift) keeps a few small files in `~/Library/Application Support/Orbit/Session`. A normal quit deletes them, so what is there when Orbit opens tells how the last run ended.

| File | Content | Written |
|---|---|---|
| `events.log` | The most recent events | On each event |
| `images` | Each loaded moon and the addresses of its code | When a moon loads |
| `busy` | `start` or `cleanUp`, and the moon's ID | Before that call. Deleted after it |
| `crash` | The addresses that were running | By the crash handler |
| `frozen`, `stack` | That Orbit stopped responding, and what it was running | By the freeze watch. Deleted if Orbit recovers |
| `reopen` | That the user chose Reopen Now | Before quitting |

After a force quit, `events.log` and `images` are still there. Orbit treats it as a problem only if `frozen` or `busy` is there too, which means that it had stopped responding or that a moon was starting or cleaning up.

## Catch a crash

Most crashes arrive as Unix signals. [`CrashMark.c`](../../Orbit/System/CrashMark.c) handles six of them: `SIGSEGV`, `SIGBUS`, `SIGILL`, `SIGTRAP`, `SIGABRT` and `SIGFPE`. It is in C because very little is safe to do in a process that is already broken. Memory can't be allocated, which rules out most of Swift.

The handler takes the program counter and the link register, then follows the chain of frames on the thread's stack:

```c
while (count < 256 && frame >= bottom && frame + 2 <= top) {
    frames[count++] = frame[1];
    if ((void **)frame[0] <= frame) break;
    frame = frame[0];
}
crash_mark_write(frames, count);
signal(number, SIG_DFL);
raise(number);
```

The last two lines give the signal back to macOS, which still writes its own crash report.

A stack overflow leaves no room for the handler itself. `sigaltstack` gives it another stack, but only for one thread, so Orbit sets one up in every new thread with `pthread_introspection_hook_install`.

Objective-C exceptions have their own way in, `NSSetUncaughtExceptionHandler`, which writes the same file from the exception's list of addresses.

## Notice a freeze

[`FreezeWatch`](../../Orbit/System/FreezeWatch.swift) is a thread that asks the main thread for an answer every 2 seconds:

```swift
DispatchQueue.main.async { answered.signal() }
if answered.wait(timeout: .now() + seconds) == .timedOut {
    changed(true)
    answered.wait()
    changed(false)
}
```

After 10 seconds without an answer, Orbit creates `frozen` and runs `/usr/bin/sample`, a tool that comes with macOS, on itself for one second. The result, in `stack`, shows what the main thread was doing.

Orbit doesn't quit by itself. If the main thread answers later, both files are deleted. If the user force quits, they are still there the next time Orbit opens.

## Find the moon

Both cases come down to one question: which moon's code has this address? The `images` file has the answer, because Orbit saved each moon's range when it loaded.

- After a crash, the suspect is the moon that has the first address found inside any moon, starting from the instruction that failed.
- After a freeze, Orbit reads the call graph from `sample`, follows the path where the main thread spent the most time, and takes the deepest moon on it.
- If no address matches, the suspect is the moon in `busy`.
- If that is empty too, there is no suspect, and every moon that was on is turned off.

Following only the busiest path keeps a moon that appears in a small part of the sample from being blamed for another one's work.

## Reopen

A process can't restart itself after it crashes. [`Relauncher`](../../Orbit/System/Relauncher.swift) starts a small shell when Orbit opens, and keeps a pipe to it:

```sh
read -r _; if [ -f "$1" ]; then exec open -n "$0" --args --after-crash;
elif [ -f "$2" ]; then exec open -n "$0" --args --reopened; fi
```

`read` waits until the pipe closes, which happens however Orbit ends. `$0` is the app, `$1` is the `crash` file and `$2` is the `reopen` file. With neither, the shell ends and Orbit stays closed. That covers quitting, a force quit and logging out.

Reopen Now uses the same shell: Orbit creates `reopen` and quits.

After a crash, the new Orbit waits 60 seconds before it starts another shell. If it crashes again within that minute, it stays closed, which avoids an endless loop.

## Turn it off and clean up

[`Recovery`](../../Orbit/Domain/Recovery.swift) turns the record of the last run into a decision:

```swift
static func after(_ run: LastRun, records: [MoonRecord]) -> Recovery {
    let turnOff = run.suspect.map { [$0] } ?? records.filter(\.isOn).map(\.id)
    return Recovery(turnOff: turnOff, cleanUp: turnOff.filter { $0 != run.failedCleanUp }, suspect: run.suspect)
}
```

Orbit turns those moons off, then calls `cleanUp()` on a new instance of each, so that it can undo what it left on the Mac. A moon whose `cleanUp()` was itself running when Orbit broke isn't asked again. Only after this do the other moons start.

The user sees "Orbit reopened after a problem and turned off Prism.", with the name of the moon. Turning it on again works at once.

## Logs

[`EventLog`](../../Orbit/System/EventLog.swift) sends each event to three places: the Console app through `Logger`, with the subsystem `com.joaocasarin.orbit`; the Terminal, if Orbit was started there; and `events.log`. It replaces the home folder's path with `~`.

After a crash or freeze, [`CrashLog`](../../Orbit/System/CrashLog.swift) writes a file in `~/Library/Logs/Orbit` with the Mac's model, the versions, the installed moons, the suspect and the last events. After a freeze it also has the call graph. After a crash, Orbit waits up to 30 seconds for the report that macOS writes and adds it to the end. The 20 newest files are kept.

Nothing is sent anywhere. Apple's report includes identifiers of the device, so look through a file before sharing it.

## Testing it

`scripts/run-dev.sh` serves the [`Trouble`](../../Samples/Trouble/TroubleMoon.swift) moon, which has a button for each kind of problem:

| Button or switch | What it checks |
|---|---|
| Crash | A Swift `fatalError` on the main thread |
| Crash in Background | A bad memory access on another thread |
| Raise Exception | An Objective-C exception |
| Freeze | A blocked main thread. Wait 10 seconds and force quit |
| Crash at start, Freeze at start | That a moon that breaks every time can't keep Orbit from opening |

The tests can't crash the app they run in. [`SessionTests`](../../OrbitTests/SessionTests.swift) write the files by hand and check who is named, and [`CrashLogTests`](../../OrbitTests/CrashLogTests.swift) check the log. After changing `CrashMark.c` or `Relauncher.swift`, go through the table by hand too.
