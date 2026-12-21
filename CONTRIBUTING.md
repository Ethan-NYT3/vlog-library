# Contributing · 参与开发

保持原片可追溯、导入范围明确、界面操作可复核。应用管理素材和版本，粗剪 Skill 负责编排。新增设备应提供可复现的文件布局或合成元数据，在证据不足时回退到通用标签。避免写入个人目录、设备序列号和真实样片。

## Local checks

```sh
python3 -B Scripts/doctor.py --tests
python3 -B Scripts/release.py --check
zsh Tests/run.sh
```

Tests require a Mac with the build tools, Python 3.11+ and FFmpeg including libx265. Use `--no-ui` to omit the WebKit interaction test. Import tests still need macOS Vision. The suite uses isolated libraries and generated media. It never requests PhotoKit permission or imports a physical card. The local app may enumerate mounted camera directories during status checks.

- `Tests/cameras.py` covers simulated DCIM layouts, model hints, duplicate imports, metadata, scope selection and corrections.
- `Tests/regression.py` covers import, search, preservation of originals and movie export.
- `Tests/integration.py` and `Tests/BridgeUI.swift` cover the library, the optional skill, handoffs, drafts, retained constraints, final movies and UI state.
- `Tests/privacy.py` checks the source boundary, Git index, symlinks, fake credentials and installation conflicts.

Please mention the macOS version, synthetic reproduction steps and which checks ran. For a physical camera, report the family, connection type and observed behavior. Omit volume names, serial numbers, file names and raw device logs. See [SECURITY.md](SECURITY.md).

## Demo and previews

`zsh demo.sh --prepare-only` creates original sample videos and stills in a new temporary library. `Tests/run.sh` exercises that library in a native test window and saves candidate previews beside it under `.build`. Review every pixel and the file metadata before changing a preview. Only the two exact PNGs listed in `PREVIEWS` can enter the source package. Never substitute screenshots of a personal catalog.

## Source boundary

`Scripts/release.py` contains the explicit source list. New files are ignored until listed. For a new public source file, update `FILES`, regenerate the rules, and review the staged paths and content.

```sh
python3 -B Scripts/release.py --print-ignore > .gitignore
python3 -B Scripts/release.py --check
# After staging only the intended source changes
python3 -B Scripts/release.py --index
git diff --cached --stat
```

To prepare a fresh source-only review copy, use `python3 -B Scripts/release.py --stage "$NEW_DIR"` with a new directory. The command refuses an existing destination. It copies the approved UTF-8 files and two reviewed screenshots pinned by SHA-256. It never uploads, includes local Git history, or publishes a repository. The checks catch common mistakes. Before sharing, review content, commit authors, history and any separate release attachments by hand.

Contributions are submitted under the project’s [Apache-2.0 license](LICENSE). Keep external tools separate from the source tree. Use synthetic examples that can be generated locally.
