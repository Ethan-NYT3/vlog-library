#!/bin/zsh
# Link a checkout so updates and its local app stay together. Never overwrite a skill.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
src="$PWD/skills/vlog-roughcut"
home="${CODEX_HOME:-$HOME/.codex}"
[[ "$home" == /* && -f "$src/SKILL.md" && -f "$src/scripts/vlog.py" ]] || { print -u2 'Check the checkout and CODEX_HOME.'; exit 2; }
target="$home/skills/vlog-roughcut"
if [[ -e "$target" || -L "$target" ]]; then
    if [[ -L "$target" && "${target:A}" == "${src:A}" ]]; then
        print 'vlog-roughcut is already linked.'
        exit 0
    fi
    print -u2 'An existing vlog-roughcut was left untouched. Use the scripts in this checkout directly.'
    exit 1
fi
mkdir -p "$home/skills"
ln -s "$src" "$target"
print 'Linked vlog-roughcut. Keep the checkout in this location.'
