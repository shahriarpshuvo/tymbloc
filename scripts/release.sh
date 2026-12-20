#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
./scripts/build.sh
version="$(defaults read "$PWD/build/Tymbloc.app/Contents/Info.plist" CFBundleShortVersionString)"
rm -f build/Tymbloc.zip build/notes.md
ditto -c -k --keepParent build/Tymbloc.app build/Tymbloc.zip
awk -v v="## $version" 'index($0, "## ") == 1 { on = index($0, v) == 1; next } on' CHANGELOG.md > build/notes.md
echo "Ready: build/Tymbloc.zip for version $version"
echo "Publish with: gh release create v$version build/Tymbloc.zip --title \"Tymbloc $version\" --notes-file build/notes.md"
