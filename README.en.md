# Vlog Library

**One local Mac library for iPhone and DJI footage from the same trip.**

[简体中文](README.md) · [Try the demo](#try-eight-shots) · [Optional editing skill](skills/vlog-roughcut/SKILL.md) · [Apache-2.0](LICENSE)

![Vlog Library showing eight locally generated travel scenes from four example devices, grouped by shooting date](docs/previews/library.png)

The same clip can arrive on a camera card and again through your phone. Vlog Library checks the original bytes, keeps a single entry for identical files, and preserves your picks. Find that train by the sea again by date, device or label, and trace it to the cut where you used it.

- **Import** by date from Apple Photos or from mounted cameras, cards and folders. The library verifies copied camera originals with SHA-256.
- **Select** favorites, alternates and rejects. Correct device labels in bulk without moving the originals.
- **Hand off** an explicit selection to the optional `vlog-roughcut` skill. The app stores drafts, shot lists and movie versions linked to their sources.

## Try eight shots

Use **macOS 15 or newer** and Command Line Tools with macOS SDK 15 or newer. If needed, run `xcode-select --install` and finish the installation first. The app interface and skill instructions are in Simplified Chinese.

```sh
git clone https://github.com/Ethan-NYT3/vlog-library.git
cd vlog-library
zsh demo.sh
```

The demo draws and imports five clips, three stills and one duplicate on your Mac. Eight unique items remain. You can reproduce the screenshot without a camera, Photos permission, FFmpeg or an AI account.

Choose **我的精选** (Favorites), then **交给粗剪** (Hand off). Check that only the sailboat, train and mountain lake are selected. Try searching for `灯塔` (lighthouse) or filtering by device. The demo uses a disposable directory under `.build`. Keep your originals elsewhere and quit with `⌘ Q`.

<details>
<summary>See the three-shot handoff</summary>

![The handoff dialog shows exactly three selected video clips and their camera families](docs/previews/handoff.png)

A local receipt records the selected IDs. Creating it sends nothing to a chat. With the optional skill installed on the same Mac, specify the receipt code when asking for a draft. [Handoff examples in Chinese](skills/vlog-roughcut/references/library.md)

</details>

## Bring in your own footage

Run these commands in the checkout to build and open the regular app. The default library is `~/Movies/我的影像库`.

```sh
zsh build.sh
open "./我的影像库.app"
```

Choose **导入素材** (Import). Give related batches the same event name.

| Source | Workflow |
| --- | --- |
| iPhone / iCloud Photos | Grant Photos permission, set the date range and preview the count. The default filter takes videos beginning with `IMG_`. PhotoKit may download originals from iCloud |
| DJI Pocket, Action or Nano | Use USB file transfer mode or a card reader. Select the mounted volume containing `DCIM`. Preview the count before copying. For custom prefixes, verify the source before including other names |
| Other cameras or disks | Choose 本地文件夹 (Local folder) and an optional device name. Disable reference mode for removable media or temporary folders. Back up originals separately |

A `DJI_` filename alone leaves the model unconfirmed. You can correct device labels later. Pocket and Action tests use simulated cards and metadata. Actual USB access depends on the model and firmware. See [DJI transfer guidance](https://repair.dji.com/help/content?customId=01700009294&lang=en&paperDocType=ARTICLE&re=US&spaceId=17).

Supported formats include MP4, MOV, M4V, JPEG, HEIC, HEIF, PNG and TIFF, subject to macOS decoders. The app skips LRF, THM and subtitle sidecars. It does not provide wireless camera control, RAW development or 360° stitching.

## Optional tools

- Import, manual selection and handoff use native Mac frameworks. Optional ffprobe improves model detection for some QuickTime files.
- Movie export requires Python 3 and FFmpeg with ffprobe, libx264, AAC and scale filter support for `reset_sar`. FFmpeg 8 is recommended. With Homebrew, use `brew install python ffmpeg`.
- Use `zsh Scripts/install-skill.sh` to link the optional editing skill into Codex. Existing installations are preserved. The skill needs Python 3.9+. Contact sheets use Pillow and video frame extraction uses FFmpeg.
- Run `python3 -B Scripts/doctor.py` to check capabilities. Run `zsh Tests/run.sh` with Python 3.11+, libx265 and an active graphical session for the full test suite.

## CLI and privacy

```sh
APP="$PWD/我的影像库.app/Contents/MacOS/FilmLibrary"
"$APP" help
"$APP" devices
```

Use an absolute `VLOG_LIBRARY_HOME` or pass `--library` to select a library. Set `VLOG_LIBRARY_FFMPEG_DIR` to the directory containing ffmpeg and ffprobe if needed. To locate a build outside this checkout, set `VLOG_LIBRARY_APP` to the bundle or executable.

The app is locally signed. Rebuilding may require granting Photos access again. The app has no telemetry or project uploads. Keep originals, project data, receipts and working directories outside this checkout. Review your assistant’s data handling before sharing footage. [Privacy notes](SECURITY.md)

If the library saves you time, please **star the repository**. Tried a real camera? [Share the model and connection result](https://github.com/Ethan-NYT3/vlog-library/issues/new?template=camera.yml), including successful imports. Leave out footage, serial numbers, filenames and local paths.

[Contributing](CONTRIBUTING.md) · [Changes](CHANGELOG.md) · Licensed under [Apache-2.0](LICENSE), including the patent grant in section 3. External tools have their own licenses. This independent project has no affiliation with Apple or DJI.
