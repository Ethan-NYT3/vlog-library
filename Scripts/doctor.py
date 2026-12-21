#!/usr/bin/env python3
"""Local capability checks. Never enumerate media, accounts, volumes or libraries."""
import argparse
import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path


def tool(name):
    override = os.environ.get("VLOG_LIBRARY_FFMPEG_DIR")
    if override:
        options = [Path(override) / name] if Path(override).is_absolute() else []
    else:
        options = [Path(d) / name for d in ("/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin")]
        found = shutil.which(name)
        if found:
            options.append(Path(found))
    return next((p for p in options if p.is_absolute() and p.is_file() and os.access(p, os.X_OK)), None)


def probe(*argv):
    if not argv[0]:
        return ""
    try:
        return subprocess.run(argv, input="", stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              check=True, text=True, errors="replace", timeout=25).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tests", action="store_true", help="also require the test suite dependencies")
    args = parser.parse_args()
    failed = []

    def check(label, ok, fix, required=True):
        print(("OK   " if ok else "FAIL " if required else "SKIP ") + label + ("" if ok else "  " + fix))
        if required and not ok:
            failed.append(label)

    darwin = sys.platform == "darwin"
    version = platform.mac_ver()[0] if darwin else "0"
    check("macOS 15+", int(version.split(".")[0]) >= 15, "Use a Mac with macOS 15 or newer.")
    sdk = probe("xcrun", "--sdk", "macosx", "--show-sdk-version").strip()
    check("Swift and macOS SDK 15+", "Swift version" in probe("xcrun", "swiftc", "--version")
          and re.match(r"^\d+", sdk) and int(sdk.split(".")[0]) >= 15,
          "Install current Command Line Tools with xcode-select --install.")
    check("Python 3.11+" if args.tests else "Python 3.9+", sys.version_info >= ((3, 11) if args.tests else (3, 9)),
          "Install a recent Python 3.", args.tests)
    ff, fp = tool("ffmpeg"), tool("ffprobe")
    hint = "Install FFmpeg with libx264 or set VLOG_LIBRARY_FFMPEG_DIR to its absolute bin directory."
    check("ffprobe", "ffprobe version" in probe(fp, "-version"), hint, args.tests)
    enc = probe(ff, "-hide_banner", "-encoders")
    scale = probe(ff, "-hide_banner", "-h", "filter=scale")
    check("FFmpeg export", all(name in enc for name in ("libx264 ", " aac "))
          and all(key in scale for key in ("reset_sar", "out_primaries", "out_transfer")),
          hint, args.tests)
    if args.tests:
        check("Test fixtures", "libx265 " in enc and shutil.which("ffmpeg") and shutil.which("ffprobe"),
              "Include ffmpeg and ffprobe in PATH. Tests need the libx265 encoder.")
        check("Git", "git version" in probe("git", "--version"), "Install Command Line Tools.")
    try:
        from PIL import Image, ImageOps
        pillow = hasattr(ImageOps, "contain") and hasattr(Image, "Resampling")
    except ImportError:
        pillow = False
    check("Optional review sheets", pillow, "Install Pillow in the Python environment used by board.py.", False)
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
