# Tymbloc

A personal planner for macOS that lives in the menu bar. It shows the time block you are in, tells you out loud when the next one is close, and keeps your tasks inside the blocks where you will do them.

![The board with a task open](docs/board.png)

## What it does

- **Menu bar:** the first word of the current block and the time left, such as `Deep, 42m`, or your focus timer. Click it for the focus timer, your music, and the tasks of this block.
- **Board:** the main view, with Brain Dump, To Do, Doing, Done and Cancelled. Add tasks in any list, drag them between lists, and set their priority on the card. Each project has its own board and lists. Projects can have sub-projects.
- **Calendar:** Day, 3 Days, Week and Month. Drag a block or its edges, and the blocks around it adjust so the day never has gaps or overlaps.
- **Repeating:** a block or a task can happen once, every day, on chosen weekdays, every 2 weeks or monthly. An extra block takes its time from the blocks it lands on, and your routine returns on the other days.
- **Inbox:** dump thoughts in the sidebar and drag them onto a block, or let the assistant plan them.
- **Journal:** one Bullet Journal page for each day. Type `/` or `[` to choose a task, reminder, event, note, voice note or file. Tasks become real tasks, events show on the calendar, and reminders are spoken at their time.
- **Focus timer:** 1 hour of focus and a 15 minute break by default. Time is saved to the task and its project.
- **Music:** paste your Spotify playlist links in Settings, and one plays while you focus and pauses on breaks. This needs the Spotify app, installed and signed in.
- **Streak:** set a daily deep work target, 8 hours by default. Focus time inside a block counts by itself, and finishing all tasks of a block marks it done. Otherwise Tymbloc asks once when the block ends: Done, Partly or Missed. A day counts when its deep work reaches the target.
- **Assistant:** type a list of thoughts and it plans them into your blocks. Works with Claude, OpenAI, or any service with an OpenAI-style API.

![The calendar](docs/calendar.png)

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

Add `#project`, `@tag`, a priority and a time to any task: `Fix the login page #product @bug !!! 30m`. One `!` is low, two is medium, three is high.

## Journal shortcuts

| Type | To get |
| --- | --- |
| `/` or `[` | A menu with every option |
| `[] ` or `. ` | Task |
| `[r] ` | Reminder, such as `[r] Call Sam at 5 PM` or `[r] Stretch in 20 minutes` |
| `[e] ` or `o ` | Event |
| `- ` | Note |
| `* ` | Important |

## The assistant

Open Assistant in the sidebar, choose Claude, OpenAI or another service, and paste an API key. The key is kept in your Keychain. Without one, each line you type becomes a task in Brain Dump.

## Use it from Claude Code

```sh
claude mcp add --scope user tymbloc -- /Applications/Tymbloc.app/Contents/MacOS/Tymbloc --mcp
```

Then ask things like "put these three things in my deep work blocks today". It works with any MCP client that can run a local command.

## The voice

Tymbloc speaks with [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an open speech model that runs on your Mac through [FluidAudio](https://github.com/FluidInference/FluidAudio). The model is downloaded once from Hugging Face. Until it is ready, reminders use the basic Mac voice.

## Your data

There is no account and no server. Your plan is in `~/Library/Application Support/Tymbloc/tymbloc.json`.

To sync your Macs, install Tymbloc on each one and sign in to the same Apple Account. Sync through iCloud Drive is on by default, and you can turn it off in Settings. Every Mac keeps its own file in iCloud Drive and merges the others about once a minute. Tasks, notes, recordings, files, projects, tags and days merge one by one, so work from two Macs is kept. If the same item was changed on both, the newer change wins. Your API key is not synced.

Tymbloc goes online only to download the voice model once, to look up the name of a playlist you add, and to reach your chosen AI service when you use the assistant.

To see Google Calendar events beside your blocks, add your Google account in System Settings, Internet Accounts, and turn on "Show events from the Calendar app".

## Good to know

- Nothing shows or speaks while the Mac is asleep.
- Focus modes hide notifications, but the voice still plays. To see the notifications too, allow Tymbloc in System Settings, Focus.

## Development

`swift test` runs the tests. The rules are in `Sources/TymblocCore` and the app is in `Sources/Tymbloc`.

## License

[MIT](LICENSE)
