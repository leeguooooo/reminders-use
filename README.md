# reminders-use

English · [中文](README.zh-CN.md) · [日本語](README.ja.md) · [Español](README.es.md)

Apple Reminders from the command line, for you and for AI agents. Part of the [*-use family](https://github.com/leeguooooo/plugins).

```bash
reminders-use add "Reply to Kim: book the venue" --due 2026-03-13 --key mail:42
reminders-use today
reminders-use done r7kmbktw
reminders-use rm r7kmbktw                   # restorable for 30 days
reminders-use changes --since 12 --json     # what you ticked off, moved or deleted
reminders-use --help
```

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/leeguooooo/reminders-use/main/install.sh | sh
reminders-use authorize
```

macOS 14 or later. macOS asks once, in the name of reminders-use, and the answer holds for every caller: a terminal, a launchd job, another app. Upgrades keep it. No Full Disk Access, no administrator password, no private API.

## What it touches

- **Only lists it made.** To let it into one of yours, run `reminders-use lists open NAME`: the app asks you in a window of its own. `lists close NAME` takes that back. Of your other lists it does not even tell the names.
- **Not what you decided.** Given the same `--key`, `add` updates the reminder it wrote before. If you changed, completed or deleted that one, it stays as you left it.
- **`rm` keeps a copy for 30 days**, on this Mac. Place alarms, tags, subtasks, sections and attachments are not in the copy: Apple's public API does not give them.
- **`changes` reports a deletion a minute late**, ten if the whole list is gone, because a reminder may only be syncing.

## Privacy

Reminders sync through iCloud to your other devices and may show on a lock screen. Titles and notes that look like they hold a code, password or key are refused. This is a filter, not a guarantee.

The Reminders grant belongs to reminders-use, so any program running as you can use it, within the lists above. It is no barrier against malware on your Mac.

What it wrote is noted in `~/Library/Group Containers/6ZPXG4KVVS.com.leeguooooo.reminders-use/`. From macOS 15 on, the system asks you before another program gets into that folder. A program with Full Disk Access is not held back: it can read the record, and change it to let itself into more of your lists. Nothing is sent anywhere; only `upgrade` contacts GitHub.

## For programs

Every command takes `--json`. `add` answers with `created`, `updated`, `unchanged` or `kept` and the reason. `--if-untouched` makes `edit`, `done`, `undo` and `rm` skip what the user changed. Exit codes: 1 system, 2 wrong command or date, 3 no access, 4 not found, 5 refused.

The command passes requests over a socket that only your user can open to a small app without a window. macOS starts the app when needed; it quits after a minute without work.

## Uninstall

```sh
reminders-use quit
rm -rf ~/.local/bin/reminders-use ~/Library/Application\ Support/reminders-use
```

Your reminders stay.

## Prior art

An app of its own that holds the permission: the idea is from [RemCTL](https://github.com/viticci/remctl), which does far more, with Full Disk Access. See also [rem](https://github.com/BRO3886/rem) and [remindctl](https://github.com/openclaw/remindctl). No code was taken from them.

MIT
