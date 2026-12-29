# Stint

[![License](https://img.shields.io/github/license/barrynauta/stint)](LICENSE) ![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey?logo=apple) ![Swift](https://img.shields.io/badge/Swift-5.10-F05138?logo=swift&logoColor=white)

A small macOS menu bar timer for focus periods and breaks, that any app can drive. One timer at a time: a focus
period, then a break, with a tomato in the menu bar that follows the clock and a small panel that stays on top of
your windows without taking the keyboard away.

Stint does not plan. The app that starts it says what you work on and for how long; Stint runs the clock, shows
it and plays the sounds. [CONTRACT.md](CONTRACT.md) describes how an app does that: a `stint://` link, the
`stint` command, and a status file to read.

The repository also holds [Marble Jar](#marble-jar), a small separate app that shows the focus periods you finished
as marbles in a jar.

## Where it comes from

Stint is the Pomodoro timer of [Focus Board](https://github.com/barrynauta/focus-board), taken out on
21 Dec 2026 so that more than one app can use the same timer (Focus Board, and the new Quadrant focus app).
The timer rules, the focus panel, the tomato and the settings moved here unchanged. Focus Board now starts and
stops Stint through the contract and shows the running timer by reading the status file. The buttons that tick a
task off or move it to the end of the day stayed in Focus Board, because they are about tasks, not about time.

## What it does

- **Menu bar:** the tomato and the time left. Click it for the timer, the settings and Quit.
- **Panel:** opens when a timer starts and when a phase ends: the task, the time left, pause or resume (or start
  the next phase) and stop. The dots count the focus periods you did today.
- **Pomodoro cycle:** 25 minutes of focus, 5 minutes of break, a long break of 15 after four rounds (the gear
  menu changes them; a caller can give its own lengths). After each phase the timer waits for you to start the
  next one.
- **Until a time:** a caller can start one focus period that ends at a set time (a planned block), with no break. When it reaches its end it counts as one focus period.
- **Sounds:** *Hero* when a focus period ends (or the end time is reached), *Glass* when a break ends. Other
  macOS sound names can go in `settings.json` (`focusEndSound`, `breakEndSound`).
- **Done for today:** after 6 focus periods the panel says *Done for today* (the gear menu changes the number or
  switches it off). It is a sign, not a lock: you can still start another one.
- **Eye breaks:** every 20 minutes of screen time, a small panel at the top of the screen says *Look away* for
  20 seconds, with a soft *Tink* at the start and *Pop* at the end, and closes by itself (or press Skip). They run
  whenever you use the Mac, with or without a timer. Five minutes without keyboard or mouse, a Stint break, or the
  Mac asleep count as rest. While a camera or microphone is in use (a call) the eye break waits and shows when the
  call ends. The gear menu switches them off, changes both lengths and the call rule. Switched off, nothing is
  counted or checked. No permission is needed: Stint only asks whether a device is in use.
- **Restarts:** start and end times are stored, so quitting Stint or restarting the Mac does not lose the timer.

The tomato follows the timer: determined, with a headband, while you focus; a blank look when paused; dozing
during a break; cheering when a focus period is done; eyes wide when the break is over.

<img src="docs/tomato.png" width="660" alt="The tomato's five moods: focusing, paused, on a break, focus period done, break over">

## Use it from another app

```sh
open "stint://start?task=Write%20the%20decision%20note&focus=25&break=5&from=my-app"
stint start Write the decision note --until 15:30
stint status --json
cat ~/Library/Application\ Support/Stint/status.json
```

A second start while a timer is active is refused. See [CONTRACT.md](CONTRACT.md) for every link, command and
field.

## Marble Jar

A second, separate app in this repository: a jar in the menu bar that gets one marble for every focus period you
finish. At the daily cap, set in Stint, it says *Done for today*. Under it are the last seven days. It has no timer;
it only reads Stint's status file, and never changes it. Without Stint the jar stays empty. A focus period that you
stop early gives no marble.

<img src="docs/marble-jar.png" width="560" alt="Marble Jar after three of six focus periods, and full after six">

```sh
./make_jar.sh       # builds Marble Jar.app and installs it in ~/Applications
```

**Your own pictures.** *Pictures* in the jar's menu takes a picture of an empty jar and one or more marbles (PNG,
JPEG, HEIC, WebP or TIFF); two sliders fit the pile to the jar. A plain background is cut away, and a marble
without transparency is cut to a circle. The pictures are copied to `~/Library/Application Support/Marble Jar/`
(`jar.png`, `marble-01.png` and so on, `look.json` for the fit); files put there by hand work too. What works best:
the jar straight from the front, empty, with a closed outline, and everything on plain white or with real
transparency.

The picture above shows the glass look in [`looks/glass`](looks/glass) (pictures made with Gemini, the jar made
see-through afterwards). Without pictures the app draws a simple jar itself. To use the glass look:

```sh
mkdir -p ~/Library/Application\ Support/Marble\ Jar
cp looks/glass/* ~/Library/Application\ Support/Marble\ Jar/
```

## Files

`~/Library/Application Support/Stint/`: `status.json` (the contract), `settings.json` (lengths, `dailyCap`, the tomato on or
off, sounds, the eye breaks: `eyeBreaks`, `eyeEveryMinutes`, `eyeSeconds`, `eyeSkipInCalls`, `eyeStartSound`, `eyeEndSound`) and `.lock`. `STINT_HOME` moves the folder.

## Build

Needs macOS 14 or later and Swift 5.10 or later (Xcode or the command line tools).

```sh
swift test          # the timer rules, the status file, the links and the jar
./make_app.sh       # builds Stint.app, signs it, installs it in ~/Applications and links ~/.local/bin/stint
./make_app.sh --no-install   # only builds build/Stint.app
```

`make_app.sh` signs with the local certificate "Barry Local Code Signing" when it is in the keychain (or the one
in `SIGN_IDENTITY`), as Focus Board does, and ad hoc otherwise; `make_jar.sh` does the same. `make_app.sh` registers
the `stint://` scheme with macOS.

The code: `Sources/StintCore` (timer rules, status file, links; shared by the app and the command),
`Sources/StintApp` (menu bar, panel, tomato), `Sources/stint` (the command), `Sources/MarbleJar` (the jar).

## Licence

MIT, see [LICENSE](LICENSE).
