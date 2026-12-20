#!/bin/sh
set -e
cd "$(dirname "$0")/../docs"
for file in style.css page.js images/*; do
  stamp=$(shasum "$file" | cut -c1-8)
  sed -i '' -E "s#$file(\\?v=[a-z0-9]+)?\"#$file?v=$stamp\"#" index.html
done
