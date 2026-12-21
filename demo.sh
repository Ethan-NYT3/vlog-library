#!/bin/zsh
# Create a throwaway catalog of original sample clips. Keep the normal app and library untouched.
set -euo pipefail
cd "$(dirname "$0")"
umask 077
if (( $# > 1 )) || [[ $# == 1 && "$1" != "--prepare-only" ]]; then
    print -u2 'Usage: zsh demo.sh [--prepare-only]'
    exit 2
fi
unset VLOG_LIBRARY_HOME VLOG_LIBRARY_APP VLOG_LIBRARY_FFMPEG_DIR
print '正在构建演示应用 · Building a separate demo app…'
zsh build.sh --test
app="$PWD/.build/验收/我的影像库.app/Contents/MacOS/FilmLibrary"
session="$(mktemp -d "$PWD/.build/demo.XXXXXXXX")"
print '正在生成示例片段 · Drawing the sample clips…'
swiftc -swift-version 5 -module-cache-path .build/cache Scripts/Demo.swift -o "$session/Sample"
if ! "$session/Sample" "$app" "$session" 2>"$session/demo.log"; then
    cat "$session/demo.log" >&2
    exit 1
fi
print '这是独立演示库，试试「我的精选」和「交给粗剪」。请勿将真实原片导入这个临时目录。'
print 'This temporary demo is separate. Try the ★ picks and handoff. Keep real originals elsewhere.'
print -r -- "$session/Library"
if [[ "${1:-}" != "--prepare-only" ]]; then
    exec "$app" --library "$session/Library"
fi
