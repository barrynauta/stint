# Stint contract, version 1

How any app or script drives the Stint timer and shows what it is doing. This is the whole interface: an app
needs no library and no code from Stint, only a link, a command or a JSON file.

The planning stays with the caller. The caller says what you work on and for how long; Stint only runs the
clock, shows it and plays the sounds. There is one timer at a time.

## 1. Links: `stint://`

Open the link (`NSWorkspace.shared.open(url)` in Swift, `open "stint://..."` in a shell). macOS starts Stint if
it is not running. Query values are percent-encoded.

| Link | What it does |
|---|---|
| `stint://start?task=<title>&focus=<min>&break=<min>&from=<name>` | Starts the Pomodoro cycle: a focus period, then a break when you press play, and so on until stopped. Every parameter is optional: `focus` and `break` default to Stint's settings (25 and 5); every 4th break is a long break (15, Stint's settings). |
| `stint://start?task=<title>&until=<ISO time>&from=<name>` | One focus period that ends at `until` (ISO 8601, e.g. `2026-12-21T15:30:00+01:00`), no break: for a planned block. At least one minute. At the end the state becomes `finished`. |
| `stint://stop` | Stops the timer; the state becomes `idle`. |
| `stint://pause` | Pauses a running timer. |
| `stint://resume` | Carries on after a pause, or starts the next phase when one is waiting (break after focus, focus after a break). |
| `stint://task?task=<title>` | Changes what the running timer says you work on, without touching the clock (you ticked a task off and go on with the next). |

`from` is a short name of the caller (Focus Board sends `focus-board`). It comes back in the status file, so an
app can tell its own timer from one another app started.

**A start while a timer is active (running, paused or waiting) is refused.** The timer is left alone. The caller
decides what to do: leave it, or send `stop` and start again. A link gets no answer, so a refused or malformed
link is written to the status file as `lastError` and `lastErrorAt`. Check `state` in the status file before you
start if you need to know.

## 2. Command: `stint`

`make_app.sh` links it into `~/.local/bin`. It changes the status file itself, so it works whether the app runs
or not; `start` also opens the app in the background when it is not running, because the app plays the sounds.

```
stint start [<task>] [--focus <min>] [--break <min>] [--until <ISO time or HH:mm>] [--from <name>]
stint stop | pause | resume
stint task [<task>]
stint status [--json]
stint <command> --help    prints the usage, never an action
```

`--until 15:30` means today at 15:30 (tomorrow if that has passed). Exit codes: `0` done, `1` usage error,
An unknown option is a usage error (`1`), never part of the task title; a title that starts with `-` goes after `--`. `2` refused (for example a second start); the reason is on standard error. `stint status --json` prints the
status object below and never changes anything.

## 3. Status file

`~/Library/Application Support/Stint/status.json` (the environment variable `STINT_HOME` moves the folder).
Written atomically (a temporary file, then a rename), so a reader never sees half a file. Changes are made under
an exclusive lock on `.lock` in the same folder, so the app and the command never undo each other. No file means
`idle`. Read it as often as you like (Focus Board reads it every second); ignore fields you do not know.

```json
{
  "version" : 1,
  "state" : "running",
  "task" : "Write the decision note",
  "from" : "focus-board",
  "phase" : "focus",
  "started" : "2026-12-21T09:00:00Z",
  "ends" : "2026-12-21T09:25:00Z",
  "focusMinutes" : 25,
  "shortBreakMinutes" : 5,
  "longBreakMinutes" : 15,
  "longBreakEvery" : 4,
  "round" : 0,
  "doneToday" : 3,
  "day" : "2026-12-21",
  "days" : { "2026-12-20" : 6, "2026-12-21" : 3 },
  "dailyCap" : 6,
  "updated" : "2026-12-21T09:00:00Z"
}
```

| Field | Meaning |
|---|---|
| `version` | The contract version, `1`. A change that breaks readers raises it. |
| `state` | `idle` (no timer), `running`, `paused`, `waiting` (a phase ended; the next starts on resume) or `finished` (an `until` timer reached its end). A start is accepted in `idle` and `finished`. |
| `task` | The title the caller gave, if any. |
| `from` | The caller's name, if it gave one. |
| `phase` | `focus`, `shortBreak` or `longBreak`. In `waiting` it is the phase that just ended. |
| `started` | When the current phase started (ISO 8601). |
| `ends` | While `running`: when the current phase ends. Time left is `ends` minus now. |
| `remaining` | While `paused`: seconds left in the phase. |
| `until` | Set for a timer started with `until`. |
| `focusMinutes`, `shortBreakMinutes`, `longBreakMinutes`, `longBreakEvery` | The lengths of this run. |
| `round` | Focus periods finished in this run. |
| `doneToday`, `day` | Focus periods finished on `day` (local date). Count them as 0 when `day` is not today. |
| `days` | Focus periods finished per local date, today included, for the last 30 days that had any. A day that is not there had none. |
| `dailyCap` | The cap the user set in Stint (default 6). When `doneToday` reaches it, the day is done. A sign, never a lock: a start still works. Left out when there is no cap. |
| `updated` | When the file was last written. |
| `lastError`, `lastErrorAt` | The last refused command and when. |

Fields that do not apply are left out. Times are stored, never a countdown, so a restart of the app (or the Mac)
carries on where the clock is: a phase that ran out while Stint was closed is ended when it starts again.

## Versions

- **1** (21 Dec 2026): first version, the timer taken out of Focus Board. Added on 28 Dec 2026, without a new
  version because no reader breaks: `days` and `dailyCap`, and a timer started with `until` that reaches its end
  counts in `doneToday`, as every other focus period does.
