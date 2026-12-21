# Vlog Library · 我的影像库

[简体中文](README.md) · [Usage guide in Chinese](docs/guide.md) · [Contributing](CONTRIBUTING.md) · [Privacy](SECURITY.md)

Organize iPhone, camera and disk footage together on a Mac. Import originals into events, find duplicates by SHA-256, keep manual picks, and trace a finished movie back to the shots it used. The app works on its own. The optional [vlog-roughcut skill](skills/vlog-roughcut/SKILL.md) selects and sequences shots from an explicit handoff. The library stores the plan and handles rendering or registration of the finished MP4.

## Build

Use macOS 15 or newer and Command Line Tools with macOS SDK 15 or newer. The app interface and skill instructions are in Simplified Chinese. From a downloaded source tree, run the following commands.

```sh
# Run xcode-select --install first if you need the developer tools.
zsh build.sh
open "./我的影像库.app"
```

The build is locally signed. You may need to grant Photos access again after rebuilding. No cloud account or AI assistant is required to use the library.

- Import and catalog functions use native frameworks. Optional ffprobe improves model detection for some QuickTime files.
- Movie export requires Python 3 and FFmpeg with ffprobe, libx264, AAC and scale filter support for `reset_sar`. FFmpeg 8 is recommended. With Homebrew, use `brew install python ffmpeg`.
- The skill requires Python 3.9+. Contact sheets use Pillow. Video frame extraction uses FFmpeg.
- Run `python3 -B Scripts/doctor.py` to check capabilities. Run `zsh Tests/run.sh` with Python 3.11+, libx265 and an active graphical session to test against generated fixtures.

## Bring in footage

Choose **导入素材** (Import) and assign the same event name to related batches.

| Source | Workflow |
| --- | --- |
| iPhone 照片 | Set both dates and preview the count. By default the app takes videos whose names start with `IMG_`. PhotoKit may download originals from iCloud |
| DJI 相机 | Connect a Pocket, Action or Nano in file transfer mode, or use a card reader. Select the mounted volume containing `DCIM`. Preview the count before copying |
| 本地文件夹 | Pick a folder from another camera or drive. Set a device name. Disable reference mode for removable cards or temporary folders |

Camera discovery requires a locally mounted filesystem. Default name filters cover DJI and OSMO prefixes. Only opt in to other names after checking the source. Ambiguous DJI footage stays under `DJI` until corrected. Pocket and Action tests use simulated cards and metadata. Actual USB availability depends on the model and firmware. See [DJI transfer guidance](https://repair.dji.com/help/content?customId=01700009294&lang=en&paperDocType=ARTICLE&re=US&spaceId=17).

Supported extensions include MP4, MOV, M4V, JPG, JPEG, HEIC, HEIF, PNG, TIF and TIFF, subject to macOS decoder support. The scanner skips LRF, THM and subtitle sidecars. The app does not implement wireless camera control, RAW development or 360° stitching.

## Try a disposable library

```sh
APP="$PWD/我的影像库.app/Contents/MacOS/FilmLibrary"
DEMO="$(mktemp -d)"
zsh Tests/generate.sh "$DEMO/card"
export VLOG_LIBRARY_HOME="$DEMO/library"
"$APP" dji --folder "$DEMO/card" --count
"$APP" import --folder "$DEMO/card" --event Walk
"$APP" verify --hash
"$APP" --library "$DEMO/library"
```

The example requires the test dependencies and launches the app with generated media. After quitting, run `unset VLOG_LIBRARY_HOME` in that terminal. Use `"$APP" help` for CLI options. `"$APP" devices` lists mounted camera sources. The default library is `~/Movies/我的影像库`. Use an absolute `VLOG_LIBRARY_HOME` or pass `--library` to choose another location. Set `VLOG_LIBRARY_FFMPEG_DIR` to the absolute directory containing ffmpeg and ffprobe if needed.

Use the optional `zsh Scripts/install-skill.sh` to link the skill into Codex. It leaves an existing installation alone. Pass a handoff code to the skill on the same Mac, or run `python3 skills/vlog-roughcut/scripts/vlog.py find --help`. To locate a build outside this checkout, set `VLOG_LIBRARY_APP` to the app bundle or executable.

Keep libraries and editing directories outside this repository. Original files, paths, thumbnails, project data and receipts are private. Referenced originals must stay available and need their own backup. Review any assistant's data handling before sharing footage.

Licensed under [Apache-2.0](LICENSE), including the patent grant in section 3. External tools are installed separately under their respective licenses. This independent project has no affiliation with Apple or DJI.
