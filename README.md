# Tymbloc

A small macOS menu bar app for people who plan the whole day in time blocks. It shows the block you are in, tells you out loud when the next one is close, and stays out of the way.

![The calendar with the block editor open](docs/calendar.png)

## What it does

- **Menu bar:** the current block and the time left.
- **Panel:** what is happening now, what is next, and a note for the current block.
- **Reminders:** a notification and a spoken message before each block. Set as many as you like, for example 30 minutes before, 5 minutes before, and when it starts.
- **Calendar:** day and week views. Drag a block or its edges, and the blocks around it adjust so the day never has gaps or overlaps.
- **Today or every day:** an edit changes one day only. Click "Use Every Day" to make it part of your routine.
- **Days that end after midnight:** a block at 1:30 AM still belongs to the day before.

## Install

You need macOS 15 or later on Apple silicon, and Xcode 26 or later.

```sh
git clone https://github.com/shahriarpshuvo/tymbloc.git
cd tymbloc
./scripts/build.sh install
```

This builds the app, puts it in Applications and opens it.

## The voice

Tymbloc speaks with [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an open speech model that runs on your Mac through [FluidAudio](https://github.com/FluidInference/FluidAudio). The model is downloaded once from Hugging Face. Until it is ready, reminders use the basic Mac voice.

## Your data

There is no account and no server. Your routine and notes are in `~/Library/Application Support/Tymbloc/tymbloc.json`. The only network request is the voice model download.

## Good to know

- Nothing shows or speaks while the Mac is asleep.
- Focus modes hide notifications, but the voice still plays. To see the notifications too, allow Tymbloc in System Settings, Focus.

## Development

`swift test` runs the scheduling tests. The rules are in `Sources/TymblocCore` and the app is in `Sources/Tymbloc`.

## License

[MIT](LICENSE)
