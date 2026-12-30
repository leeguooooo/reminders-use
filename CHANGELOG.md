# Changelog

## 0.2.0

- `claim` takes over a reminder that another program wrote, in a list you opened. If you changed it since, it stays yours.
- `changes` and `show` say when you ticked a reminder off (`completedAt`), not only when this Mac heard of it.
- `upgrade --check` answers in the form the `use` manager reads. With the Claude Code plugin installed, no second copy of the skill is written.

## 0.1.0

- First version: `add`, `show`, `edit`, `done`, `undo`, `rm`, `restore`, `trash`, `search`, `today`, `overdue`, `changes`, `lists`, `status`, `authorize`.
- One Reminders grant, in its own name, for every caller: a terminal, a launchd job, another app.
- `--key` never adds twice and leaves alone what you changed, completed or deleted.
- Messages in English, Chinese, Japanese and Spanish.
