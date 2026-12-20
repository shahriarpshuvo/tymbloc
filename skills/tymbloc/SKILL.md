---
name: tymbloc
description: Adds and changes tasks, time blocks, reminders, events and notes in Tymbloc, the user's personal time block planner, through the tymbloc MCP tools. Use in any project whenever the user says "add this to my time block", "add a task to Tymbloc", "put this in my day", "plan my day", "block 2 hours for X", "move X to tomorrow", "remind me at 5", "brain dump this", "what is next today", "start the timer", "mark X done", or briefs several things to do and wants them planned. Also for voice dictated spellings such as time block, timeblock, T-I-M-E block, timbloc or tym block. Not for coding work to do now, the session's own to-do list, or issues in GitHub, Linear or Notion.
---

# Tymbloc

Do the action in Tymbloc, then say what changed. Do not answer with a plan or a list the user has to add by hand.

## Steps

1. If the `mcp__tymbloc__*` tools are not loaded, load them with ToolSearch, query `tymbloc`.
2. Call `get_day` for the date the user means. It gives the current time, blocks, tasks, projects and tags.
3. Make the change with the tools below.
4. Reply in one to three short lines: what was added, in which block, and at what time.

Act without asking when the request is clear. Ask one short question only if a wrong guess would be hard to undo.

## Which tool

| The user wants | Use |
| --- | --- |
| A thing to do | `add_tasks` |
| Time set aside, such as "block 2 to 4 for writing" | `add_block` |
| "Remind me at 5 to call Sam" | `add_log`, block `journal`, kind `reminder`, text `Call Sam at 5 PM` |
| A meeting or event at a time | `add_log`, block `journal`, kind `event`, with the time in the text |
| A thought or note | `add_log`, block `journal`, kind `note` |
| Move, finish, rename or reprioritize a task | `update_tasks` |
| Change a block's time, title or project | `update_block` |
| Timer | `focus` |
| How a work block went | `check_block` |
| Streak, hours, time by project | `get_progress` |

## Tasks

- "Add it to my time block" means a task for today. Send `when: today`. Name a `block` only if the user did. Otherwise leave it out and Tymbloc picks the next free block that matches the project.
- "This block" or "now" means `current_block` from `get_day`.
- "Later", "someday", "brain dump" or no clear day for a vague idea means `when: brain_dump`.
- Write a short title that starts with a verb. Put detail in `note` and parts in `steps`.
- For a long brief, split it into separate tasks and send them in one `add_tasks` call.
- Set `project` only when it matches a name from `get_day`. A new name creates a project, so do that only when the user asks for one. In a code repository, use the project that matches the repository, if there is one.
- Set priority, minutes and tags only when the user says them or they are obvious.
- Before adding, check that day's tasks for the same thing. Update it instead of adding it twice.
- A day runs past midnight. A block at 1 AM belongs to the day before. Trust the blocks from `get_day`.

## Blocks

- `add_block` takes time from the blocks it lands on. Say which blocks got shorter.
- Types are `deep_work`, `shallow_work` and `routine`. Focused work is `deep_work`.
- `update_block` and `delete_block` change one day by default. Use `future` or `all` only when the user says every day, from now on, or always.

## Be careful

- Find the exact id before `update_tasks` or `delete_tasks`. Use `list_tasks` with `search` if it is not in `get_day`.
- Delete only what the user named. Confirm first for more than one item, or for scope `future` or `all`.
- Never mark a task done because the code for it is finished, unless the user asks.
- Never put passwords or keys in a task.

## If it fails

- Tymbloc not open: run `open -g -a Tymbloc`, wait 3 seconds and try once more.
- Tools missing after ToolSearch: tell the user to run the command below and start a new session.

```sh
claude mcp add --scope user tymbloc -- /Applications/Tymbloc.app/Contents/MacOS/Tymbloc --mcp
```

Never say something was added unless the tool said so.
