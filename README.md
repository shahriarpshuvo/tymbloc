# Tymbloc

A personal planner for macOS that lives in the menu bar. It shows the time block you are in, tells you out loud when the next one is close, and keeps your tasks inside the blocks where you will do them.

![The calendar with a task open](docs/calendar.png)

## What it does

- **Menu bar:** the current block and the time left, or your focus timer. Click it for what is now, what is next, and your tasks.
- **Reminders:** a notification and a spoken message before each block, as many as you like.
- **Calendar:** day and week views. Drag a block or its edges, and the blocks around it adjust so the day never has gaps or overlaps.
- **Brain Dump:** type a thought, then drag it onto a block when you are ready to do it.
- **Board:** planned, doing and done, filtered by project.
- **Tasks:** project, estimate, subtasks, notes and time spent.
- **Focus timer:** 25 minutes of focus and a 5 minute break. The time is saved to the task.
- **Progress:** your streak, a heat map of every day, and focus time by project.
- **Assistant:** write everything on your mind, and Claude turns it into tasks in your blocks.

![The board](docs/board.png)

![Streak, heat map and time by project](docs/progress.png)

## Install

You need macOS 15 or later on Apple silicon, and Xcode 26 or later.

```sh
git clone https://github.com/shahriarpshuvo/tymbloc.git
cd tymbloc
./scripts/build.sh install
```

This builds the app, puts it in Applications and opens it.

## Type tasks quickly

Add `#project` and a time to any task: `Fix the login page #product 30m`.

## The assistant

Open Settings, Assistant, and paste a Claude API key or import `ANTHROPIC_API_KEY` from your shell. The key is kept in your Keychain. Without a key, each line you type becomes a task in Brain Dump.

## Use it from Claude Code

```sh
claude mcp add --scope user tymbloc -- /Applications/Tymbloc.app/Contents/MacOS/Tymbloc --mcp
```

Then ask things like "put these three things in my deep work blocks today". It works with any MCP client that can run a local command.

## The voice

Tymbloc speaks with [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an open speech model that runs on your Mac through [FluidAudio](https://github.com/FluidInference/FluidAudio). The model is downloaded once from Hugging Face. Until it is ready, reminders use the basic Mac voice.

## Your data

There is no account and no server. Your plan is in `~/Library/Application Support/Tymbloc/tymbloc.json`. You can keep a copy in iCloud Drive to sync your Macs. The newest change wins, so avoid editing on two Macs at the same moment.

Tymbloc goes online only to download the voice model once, and to reach Claude when you use the assistant.

To see Google Calendar events beside your blocks, add your Google account in System Settings, Internet Accounts, and turn on "Show events from the Calendar app".

## Good to know

- Nothing shows or speaks while the Mac is asleep.
- Focus modes hide notifications, but the voice still plays. To see the notifications too, allow Tymbloc in System Settings, Focus.

## Development

`swift test` runs the tests. The rules are in `Sources/TymblocCore` and the app is in `Sources/Tymbloc`.

## License

[MIT](LICENSE)
