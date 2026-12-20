<p align="center">
  <a href="https://shahriarpshuvo.github.io/tymbloc/"><img src="docs/images/banner.png" alt="Tymbloc with the board, the calendar and the menu bar panel. Plan your day in blocks. Track the work you really do."></a>
</p>

<h3 align="center">A free planner for your Mac menu bar</h3>

<p align="center">
  Plan your day in time blocks, hear a voice before the next one,<br>and see how long you really worked.
</p>

<p align="center">
  <a href="https://github.com/shahriarpshuvo/tymbloc/releases/latest/download/Tymbloc.zip"><img src="docs/images/button-download.svg" alt="Download for Mac" height="46"></a>
  <a href="https://github.com/shahriarpshuvo/tymbloc/stargazers"><img src="docs/images/button-star.svg" alt="Star on GitHub" height="46"></a>
  <a href="https://shahriarpshuvo.github.io/tymbloc/"><img src="docs/images/button-website.svg" alt="Visit the website" height="46"></a>
</p>

<p align="center">
  <a href="https://github.com/shahriarpshuvo/tymbloc/actions/workflows/test.yml"><img src="https://github.com/shahriarpshuvo/tymbloc/actions/workflows/test.yml/badge.svg" alt="Tests"></a>
  <img src="https://img.shields.io/badge/macOS-15%20or%20later-3b5bdb" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon-3b5bdb" alt="Apple silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-3b5bdb" alt="MIT license"></a>
  <a href="https://github.com/shahriarpshuvo/tymbloc/stargazers"><img src="https://img.shields.io/github/stars/shahriarpshuvo/tymbloc?style=flat&color=ffc53d" alt="GitHub stars"></a>
</p>

<p align="center">
  <a href="#install">Install</a> |
  <a href="#every-feature">Every feature</a> |
  <a href="#bullet-journal-shortcuts">Shortcuts</a> |
  <a href="#use-it-from-claude-code">Claude Code</a> |
  <a href="#your-data">Your data</a> |
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

![The board with Brain Dump, To Do, Doing, Done and Cancelled](docs/images/shot-board.png)

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/images/tile-timer.png" alt="The timer at 25 minutes of 1 hour worked">
      <h3>A timer that counts real work</h3>
      <p>An hour block is not an hour of work. Press play, pause when you stop, and see the time add up. It locks when the block ends.</p>
    </td>
    <td width="50%" valign="top">
      <img src="docs/images/tile-journal.png" alt="Today's journal page with the menu open">
      <h3>A bullet journal, one page a day</h3>
      <p>Type / and choose. Tasks land in your blocks, events show on the calendar, and reminders are spoken at their time.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/images/tile-assistant.png" alt="A plan from the assistant, ready to be added">
      <h3>An assistant that asks first</h3>
      <p>Write what you need to do in your own words. It makes a plan, you change it, and nothing is added until you say so.</p>
    </td>
    <td width="50%" valign="top">
      <img src="docs/images/tile-calendar.png" alt="The day view with time blocks">
      <h3>A calendar with no gaps</h3>
      <p>Day, 3 Days, Week and Month. Drag a block and the ones around it adjust by themselves.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/images/tile-progress.png" alt="Progress with today's goal and a heat map of the year">
      <h3>A goal, a streak and your whole year</h3>
      <p>Set your deep work goal for a day. Days that reach it build your streak and fill the heat map.</p>
    </td>
    <td width="50%" valign="top">
      <img src="docs/images/tile-music.png" alt="Four Spotify playlists, with one ready to play">
      <h3>Your Spotify playlists, one click away</h3>
      <p>Add your playlists once. One starts with your timer and pauses when you rest. Switch or skip from the menu bar.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/images/tile-sync.png" alt="The same plan on two Macs, with iCloud between them">
      <h3>iCloud sync between your Macs</h3>
      <p>Change your plan on one Mac and the other one follows, with voice notes and files. It uses your own iCloud Drive, so there is no new account.</p>
    </td>
    <td width="50%" valign="top">
      <img src="docs/images/tile-claude.png" alt="Claude Code moves a task to tomorrow in Tymbloc">
      <h3>Plan from Claude Code</h3>
      <p>Ask Claude Code to add tasks, move blocks or check your progress. It needs no API key in the app.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/images/tile-voice.png" alt="A voice says that Deep Work 2 starts in 5 minutes">
      <h3>A voice before the next block</h3>
      <p>It runs on your Mac with no internet. Choose up to 5 alerts for every block, and write your own words for each.</p>
    </td>
    <td width="50%" valign="top">
      <img src="docs/images/tile-typing.png" alt="One typed line becomes a task with a project, tag, priority and time">
      <h3>One line is enough</h3>
      <p>Type the project, tag, priority and time with the task. Tymbloc puts each in its place.</p>
    </td>
  </tr>
</table>

## Install

You need macOS 15 or later and a Mac with Apple silicon.

**Download.**

1. [Download Tymbloc for Mac](https://github.com/shahriarpshuvo/tymbloc/releases/latest/download/Tymbloc.zip) and open the zip.
2. Drag Tymbloc to your Applications folder and open it.
3. The first time, macOS stops it, because it is not signed with a paid Apple developer account. Open System Settings, Privacy & Security, scroll down, and click **Open Anyway**. You do this once.

Look for Tymbloc in the menu bar.

**Or build it yourself.** You need Xcode 26 or later. Paste this in Terminal:

```sh
git clone https://github.com/shahriarpshuvo/tymbloc.git
cd tymbloc
./scripts/build.sh install
```

It builds the app, puts it in Applications and opens it.

<details>
<summary><b>How to remove it</b></summary>
<br>

Quit Tymbloc and delete it from Applications. Your plan stays in `~/Library/Application Support/Tymbloc` until you delete that folder too.

</details>

> [!TIP]
> If Tymbloc helps you, press **Star** at the top of this page. It helps other people find it.

## Every feature

### Menu bar

- The current block and the time left, such as `Deep, 42m`, or your work time while the timer runs
- A panel with the timer, today's goal, this block's tasks, a box to add a task, and your music
- What comes next, and at what time
- Make the block 15 minutes longer, start the next one now, take the day off, or mute the voice

### Board and tasks

- Brain Dump, To Do, Doing, Done and Cancelled, with a separate board and your own lists for each project
- Projects inside projects, tags, colors, and filters for tag and priority
- Priority, time estimate, steps and notes on every task
- Drag tasks between lists, into blocks, and to other days
- Type `Fix the login page #product @bug !!! 30m` to set the project, tag, priority and time at once
- Repeating tasks: every day, chosen weekdays, every 2 weeks or monthly
- Unfinished tasks go back to Brain Dump the next day, and you can undo changes

### Calendar and blocks

- Day, 3 Days, Week and Month
- Drag a block or its edges, and the day never has gaps or overlaps
- Deep work, shallow work and routine blocks, each with its own project, notes and description
- Blocks that repeat, and changes for one day, from now on, or for all days
- Split a block in two, or take a whole day off
- Events from the Calendar app, including Google Calendar, beside your blocks

### Timer

- Counts up your real work time and shows it against the block, such as `45:00 of 1h`
- Counts down with breaks instead, if you prefer
- Stops and locks when the block ends, and opens again with the next work block
- Starts by itself with each deep work block, if you turn that on
- Reminds you to rest after an hour without a break
- Stops when your Mac sleeps, so idle time is not counted

### Bullet Journal

- One page for each day, with tasks, events, reminders, notes and important lines
- Voice notes, photos and files on the page
- Tasks are real tasks on your board, and finishing one anywhere marks it here too

### Voice and reminders

- A natural voice says what is next. It runs on your Mac with no internet
- Up to 5 alerts for every block, such as 5 minutes before and when it starts
- Your own words for each block's reminder
- Notifications with buttons to start the timer or to say how a block went

### Goal and progress

- A daily deep work goal, from 30 minutes to 16 hours
- Finished sessions today, current streak and best streak
- A heat map of the year, deep work for each day, and time by project
- Days off do not break your streak

### Assistant

- Turns plain writing into tasks, reminders, events and blocks
- Shows the plan first, so you can change it, remove parts of it, or undo it later
- Plans your whole Brain Dump into today
- Works with Claude, OpenAI, or any service with an OpenAI-style API, using your own key

### Music

- As many Spotify playlists and albums as you like, and you can switch between them
- Starts with the timer, pauses on breaks, and repeats until you stop
- Needs the Spotify app, installed and signed in. Tymbloc tells you if it is missing

### Sync, privacy and look

- Sync between your Macs through your own iCloud Drive, with voice notes and files
- No account and no server. Your plan is a file on your Mac
- API keys stay in your Keychain
- Light, dark, or the same as your Mac
- Opens at login, if you want

## Bullet Journal shortcuts

The journal is inspired by the [Bullet Journal](https://bulletjournal.com) method by Ryder Carroll: short lines, each with a sign that says what it is. Type `/` or `[` for the menu, or start a line with a shortcut and a space.

| Start with | You get | What happens |
| :-- | :-- | :-- |
| `[]` or `.` | Task | Becomes a real task in one of your blocks |
| `[r]` | Reminder | `[r] Call Sam at 5 PM` is spoken at 5 PM |
| `[e]` or `o` | Event | Shows on the calendar, with alerts |
| `-` | Note | A plain line |
| `*` | Important | Puts a star beside the line |

A finished task gets a cross, and a task you move to another day gets an arrow.

## Use it from Claude Code

Tymbloc has a built-in MCP server. Run this once:

```sh
claude mcp add --scope user tymbloc -- /Applications/Tymbloc.app/Contents/MacOS/Tymbloc --mcp
```

Start a new session and ask things like:

- "Put these three things in my deep work blocks today"
- "Move the billing task to tomorrow"
- "Add gym every Monday at 6 PM"
- "How much deep work did I do this week?"

To make this work from any project, also add the [Tymbloc skill](skills/tymbloc/SKILL.md). It teaches Claude when to use Tymbloc and which tool fits, so "add this to my time block" is enough:

```sh
npx skills add shahriarpshuvo/tymbloc --global --agent claude-code
```

Or copy it by hand:

```sh
mkdir -p ~/.claude/skills/tymbloc
curl -fsSL https://raw.githubusercontent.com/shahriarpshuvo/tymbloc/main/skills/tymbloc/SKILL.md -o ~/.claude/skills/tymbloc/SKILL.md
```

This needs no API key in Tymbloc. Keep Tymbloc open while you use it. It works with any MCP client that can run a local command.

## Your data

Your plan is a file on your Mac: `~/Library/Application Support/Tymbloc/tymbloc.json`.

To use more than one Mac, install Tymbloc on each and sign in to the same Apple Account. Sync through iCloud Drive is on by default, and you can turn it off in Settings. If the same item was changed on two Macs, the newer change wins. Your API key is not synced.

Tymbloc goes online only to download the voice once, to look up the name of a playlist you add, and to reach your AI service when you use the assistant.

## Good to know

- Nothing shows or speaks while the Mac is asleep.
- Focus modes hide notifications, but the voice still plays. To see the notifications too, allow Tymbloc in System Settings, Focus.
- To see Google Calendar events, add your Google account in System Settings, Internet Accounts, and turn on "Show events from the Calendar app".

## Help and contribute

Found a problem or have an idea? [Open an issue](https://github.com/shahriarpshuvo/tymbloc/issues/new/choose). To work on the code, read [CONTRIBUTING.md](CONTRIBUTING.md). Changes are listed in the [changelog](CHANGELOG.md).

The voice is [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an open speech model that runs through [FluidAudio](https://github.com/FluidInference/FluidAudio).

Tymbloc is free under the [MIT license](LICENSE).
