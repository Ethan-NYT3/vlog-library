#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
umask 077
export MACOSX_DEPLOYMENT_TARGET=15.0
if (( $# > 1 )) || [[ $# == 1 && "$1" != "--test" ]]; then
    print -u2 'Usage: zsh build.sh [--test]'
    exit 2
fi
dest="$PWD/我的影像库.app"
if [[ "${1:-}" == "--test" ]]; then
    dest="$PWD/.build/验收/我的影像库.app"
    mkdir -p "$PWD/.build/验收"
fi
mkdir -p .build/cache .build/FilmLibrary.iconset
stage="$(mktemp -d "$PWD/.build/package.XXXXXXXX")/我的影像库.app"
mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Resources/Web"
if [[ ! -f .build/FilmLibrary.icns || Scripts/icon.swift -nt .build/FilmLibrary.icns ]]; then
    swiftc -module-cache-path .build/cache Scripts/icon.swift -o .build/Icon
    .build/Icon .build/FilmLibrary.iconset
fi
cp Info.plist "$stage/Contents/"
cp .build/FilmLibrary.icns Scripts/render.py LICENSE "$stage/Contents/Resources/"
cp Web/{index.html,app.js,cameras.js,handoff.js,style.css} "$stage/Contents/Resources/Web/"
sources=(Sources/{Cameras,Commands,Core,Handoff,Host,Ingest,Photos,Render,Scenes,Search,main}.swift)
key="$({ swiftc --version; xcrun --sdk macosx --show-sdk-version; shasum -a 256 build.sh $sources; } | shasum -a 256)"
if [[ ! -x .build/FilmLibrary || ! -f .build/build-key || "$(<.build/build-key)" != "$key" ]]; then
    swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path .build/cache -suppress-warnings $sources -o .build/FilmLibrary
    print -r -- "$key" > .build/build-key
fi
cp .build/FilmLibrary "$stage/Contents/MacOS/"
plutil -lint "$stage/Contents/Info.plist"
codesign --force --sign - --identifier local.film.PersonalLibrary "$stage"
codesign --verify --strict "$stage"
backup=""
if [[ -e "$dest" || -L "$dest" ]]; then
    [[ ! -L "$dest" && -f "$dest/Contents/MacOS/FilmLibrary" ]] || { print -u2 'Unexpected destination. Stopping.'; exit 1; }
    backup="$(mktemp -d "$PWD/.build/previous.XXXXXXXX")/我的影像库.app"
    mv "$dest" "$backup"
fi
if ! mv "$stage" "$dest"; then
    if [[ -n "$backup" && ! -e "$dest" ]]; then mv "$backup" "$dest"; fi
    exit 1
fi
rmdir "${stage:h}"
print -r -- "$dest"
