<p align="center">
  <img src="docs/images/banner.png" alt="Tymbloc with the board, the calendar and the menu bar panel. Plan your day in blocks. Track the work you really do.">
</p>

<p align="center">
  <a href="https://github.com/shahriarpshuvo/tymbloc/actions/workflows/test.yml"><img src="https://github.com/shahriarpshuvo/tymbloc/actions/workflows/test.yml/badge.svg" alt="Tests"></a>
  <img src="https://img.shields.io/badge/macOS-15%20or%20later-3b5bdb" alt="macOS 15 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-3b5bdb" alt="MIT license"></a>
</p>

Tymbloc lives in your menu bar. It shows the time block you are in, tells you out loud when the next one is close, and tracks how long you really worked in each block.

It is free and open source. There is no account and no server.

[Website](https://shahriarpshuvo.github.io/tymbloc/) | [Install](#install) | [What it does](#what-it-does) | [Bullet Journal](#bullet-journal) | [Assistant](#the-assistant) | [Claude Code](#use-it-from-claude-code) | [Your data](#your-data) | [Contributing](CONTRIBUTING.md)

## Install

You need macOS 15 or later and a Mac with Apple silicon.

### Download

Version 1.0 is not published yet. Until then, build it yourself with the steps below. Once it is out:

1. Download `Tymbloc.zip` from [Releases](https://github.com/shahriarpshuvo/tymbloc/releases) and open it.
2. Drag Tymbloc to your Applications folder and open it.
3. macOS will say it cannot check the app, because it is not signed with a paid Apple developer account. Open System Settings, Privacy & Security, scroll down, and click **Open Anyway**. You do this once.

### Build it yourself

You need Xcode 26 or later.

```sh
git clone https://github.com/shahriarpshuvo/tymbloc.git
cd tymbloc
./scripts/build.sh install
```

This builds the app, puts it in Applications and opens it. Look for it in the menu bar.

### Remove it

Quit Tymbloc, then delete it from Applications. Your plan stays in `~/Library/Application Support/Tymbloc` until you delete that folder too.

## What it does

### Board

The main view. Brain Dump, To Do, Doing, Done and Cancelled, with a separate board for each project. Every list has the same width, its cards scroll inside it, and the board scrolls sideways. Type a task into any list, drag it between lists, and set its priority on the card.

![The board with a task open](docs/images/board.png)

### Calendar

Day, 3 Days, Week and Month. Drag a block or its edges, and the blocks around it adjust so the day never has gaps. Blocks and tasks can repeat.

![The calendar, with the journal beside it](docs/images/calendar.png)

### Timer

- Press play in a deep or shallow work block. The timer counts up and shows your real work time, such as `45:00 of 1h`.
- Pause and start again as often as you like. The time adds up.
- When the block ends, the timer stops and locks. It opens again with the next work block.
- In Settings you can make it count down instead, or start by itself when a deep work block begins.
- It also stops when your Mac sleeps.

### Bullet Journal

<img src="docs/images/journal.png" alt="Today's journal page with the menu open after typing a slash" width="300" align="right">

One page for each day, inspired by the [Bullet Journal](https://bulletjournal.com) method by Ryder Carroll: short lines, each with a sign that says what it is.

Type `/` or `[` to pick from the menu, or use a shortcut:

| Type | To get | What happens |
| --- | --- | --- |
| `[] ` or `. ` | Task | It becomes a real task in one of your blocks |
| `[r] ` | Reminder | `[r] Call Sam at 5 PM` is spoken at 5 PM |
| `[e] ` or `o ` | Event | It shows on the calendar, with alerts |
| `- ` | Note | A plain line |
| `* ` | Important | A star beside the line |

You can also add a voice note, a photo or a file. Finished tasks get a cross, and tasks you move to another day get an arrow.

<br clear="right">

### Progress

Set a daily goal for deep work, 8 hours by default. A day that reaches it counts for your streak. You also see your finished sessions, a heat map of the year, and time by project.

![Today, the heat map and deep work each day](docs/images/progress.png)

### And also

- **Music:** paste your Spotify playlist links in Settings and switch between them from the menu bar. This needs the Spotify app, installed and signed in.
- **Menu bar:** the first word of the block and the time left, such as `Deep, 42m`, or your work time while the timer runs.

## Type tasks quickly

Add `#project`, `@tag`, a priority and a time to any task:

```
Fix the login page #product @bug !!! 30m
```

One `!` is low, two is medium, three is high.

## The assistant

<img src="docs/images/assistant.png" alt="A plan from the assistant, ready to be added" width="300" align="right">

Write what you need to do in your own words, such as "finish the billing page, remind me to call Sam at 5 PM, and gym every Monday at 6 PM".

The assistant turns it into tasks, reminders and blocks, and shows you the plan first. Change or remove anything, then press **Add to My Day**. Nothing is added before that.

It works with Claude, OpenAI, or any service with an OpenAI-style API. Open Assistant in the sidebar and paste your API key. The key is kept in your Keychain. Without one, each line you write becomes a task in Brain Dump.

<br clear="right">

## Use it from Claude Code

```sh
claude mcp add --scope user tymbloc -- /Applications/Tymbloc.app/Contents/MacOS/Tymbloc --mcp
```

Start a new session and ask things like "put these three things in my deep work blocks today" or "move the billing task to tomorrow". This needs no API key in Tymbloc. Keep Tymbloc open while you use it. It works with any MCP client that can run a local command.

## Your data

Your plan is a file on your Mac: `~/Library/Application Support/Tymbloc/tymbloc.json`.

To use more than one Mac, install Tymbloc on each and sign in to the same Apple Account. Sync through iCloud Drive is on by default, and you can turn it off in Settings. If the same item was changed on two Macs, the newer change wins. Your API key is not synced.

Tymbloc goes online only to download the voice model once, to look up the name of a playlist you add, and to reach your AI service when you use the assistant.

## Good to know

- Nothing shows or speaks while the Mac is asleep.
- Focus modes hide notifications, but the voice still plays. To see the notifications too, allow Tymbloc in System Settings, Focus.
- To see Google Calendar events beside your blocks, add your Google account in System Settings, Internet Accounts, and turn on "Show events from the Calendar app".

## Thanks

The voice is [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an open speech model that runs on your Mac through [FluidAudio](https://github.com/FluidInference/FluidAudio).

## License

[MIT](LICENSE)
