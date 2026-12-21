#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
if (( $# > 1 )) || [[ $# == 1 && "$1" != "--no-ui" ]]; then
    print -u2 'Usage: zsh Tests/run.sh [--no-ui]'
    exit 2
fi
unset VLOG_LIBRARY_HOME VLOG_LIBRARY_APP PYTHONOPTIMIZE
if [[ -n "${VLOG_LIBRARY_FFMPEG_DIR:-}" ]]; then
    [[ "$VLOG_LIBRARY_FFMPEG_DIR" == /* ]] || { print -u2 'VLOG_LIBRARY_FFMPEG_DIR must be absolute.'; exit 2; }
    export PATH="$VLOG_LIBRARY_FFMPEG_DIR:$PATH"
fi
export PYTHONDONTWRITEBYTECODE=1
python3 Scripts/doctor.py --tests
python3 Scripts/release.py --check
python3 Tests/privacy.py
zsh build.sh --test
app="$PWD/.build/验收/我的影像库.app/Contents/MacOS/FilmLibrary"
python3 Tests/cameras.py --app "$app"
python3 Tests/regression.py --app "$app"
ui=()
if [[ "${1:-}" != "--no-ui" ]]; then
    zsh Tests/build_ui.sh
    ui=(--ui "$PWD/.build/BridgeUI")
fi
python3 Tests/integration.py --app "$app" $ui
if [[ "${1:-}" != "--no-ui" ]]; then
    catalog="$(zsh demo.sh --prepare-only | tail -n 1)"
    .build/BridgeUI --demo "$catalog" "${app:h:h}/Resources"
fi
