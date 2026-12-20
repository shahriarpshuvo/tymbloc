# Contributing

Thank you for helping. Bug reports, ideas and pull requests are all welcome.

## Report a problem

Open an [issue](https://github.com/shahriarpshuvo/tymbloc/issues/new/choose). Say what you did, what happened, and what you expected. Please do not paste your plan file or an API key.

## Work on the code

You need macOS 15 or later on Apple silicon, and Xcode 26 or later.

```sh
swift test
./scripts/build.sh
```

The app is built in `build/Tymbloc.app`. Add `install` to put it in Applications.

To try changes without touching your own plan, give the app another data folder:

```sh
TYMBLOC_DATA=/tmp/tymbloc build/Tymbloc.app/Contents/MacOS/Tymbloc
```

| Folder | What is in it |
| --- | --- |
| `Sources/TymblocCore` | The rules: blocks, tasks, timer, streak, sync. No interface code. |
| `Sources/Tymbloc` | The app: windows, menu bar, voice, assistant, MCP server. |
| `Tests/TymblocCoreTests` | Tests for the rules. |
| `scripts` | Build, icon and release scripts. |
| `skills` | The skill that teaches Claude Code to use Tymbloc. |
| `docs` | The website. After a change to `style.css`, `page.js` or a picture, run `./scripts/site.sh` so browsers load the new file. |

## Pull requests

- Keep each one about a single change.
- Open an issue first if it is a big change, so we can agree on it.
- Add a test when you change a rule in `TymblocCore`.
- Run `swift test` before you send it.
- Add a screenshot in light and dark if it changes how something looks.
