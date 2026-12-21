#!/usr/bin/env python3
"""Local review sheets only. No downloads. Requires Pillow, plus ffmpeg for a movie."""
import argparse
import json
import os
import subprocess
import shutil
from io import BytesIO
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps

os.umask(0o077)
p = argparse.ArgumentParser(description=__doc__)
p.add_argument("pool", type=Path)
p.add_argument("--out", type=Path, required=True)
p.add_argument("--plan", type=Path, help="抽查每段原片的首、中、尾")
p.add_argument("--movie", type=Path, help="配合 plan，改用实际输出时间线抽查")
args = p.parse_args()
pool = json.loads(args.pool.read_text())
items = pool["items"]
if args.movie and pool.get("custom"):
    p.error("定制成片可能存在叠化、变速或额外画面。请根据实际时间线检查切点。")
if args.movie and not args.plan:
    p.error("--movie 需要 --plan")
if args.out.resolve().is_relative_to(Path(pool["library"])):
    p.error("请把检查图放在影像库外")
args.out.mkdir(parents=True, exist_ok=False)


def frames():
    if not args.plan:
        for key, a in items.items():
            for j, s in enumerate(a["shots"]):
                yield f'{key[:10]} #{j}  {s["time"]:.2f}s', Path(s["thumb"]), None, False
        return
    cursor = 0
    for i, cut in enumerate(json.loads(args.plan.read_text())["cuts"], 1):
        key = cut["id"]
        a = items[key]
        duration = cut["end"] - cut["start"]
        count = max(1, round(duration * 30))
        if a["kind"] == "照片" and not args.movie:
            yield f"{i:03d}  {key[:10]}  photo", Path(a["shots"][cut["shot"]]["thumb"]), None, False
        else:
            for offset in (0, count//2, count-1):
                t = (cursor+offset)/30 if args.movie else cut["start"]+min(offset/30, duration-.001)
                yield f"{i:03d}  {key[:10]}  {t:.2f}s", args.movie or Path(a["file"]), t, bool(a.get("usePixels") and not args.movie)
        cursor += count


def picture(file, t, raw_angle):
    if t is None:
        src = file
    else:
        folder = os.environ.get("VLOG_LIBRARY_FFMPEG_DIR")
        if folder and not os.path.isabs(folder):
            p.error("VLOG_LIBRARY_FFMPEG_DIR 需要绝对路径")
        binary = str(Path(folder)/"ffmpeg") if folder else shutil.which("ffmpeg")
        if not binary or not os.path.isabs(binary) or not os.access(binary, os.X_OK):
            p.error("请安装 FFmpeg 或指定 VLOG_LIBRARY_FFMPEG_DIR")
        src = BytesIO(subprocess.check_output([binary, "-nostdin", "-protocol_whitelist", "file", "-v", "error", "-ss", f"{t:.6f}",
                  *(["-noautorotate"] if raw_angle else []), "-i", str(file.resolve()), "-frames:v", "1", "-vf", "scale=480:270:force_original_aspect_ratio=decrease",
                  "-f", "image2pipe", "-vcodec", "mjpeg", "pipe:1"], timeout=120))
    with Image.open(src) as im:
        return ImageOps.contain(ImageOps.exif_transpose(im).convert("RGB"), (476, 268))


def write(n):
    page.crop((0, 0, 1440, (1+(n % 12)//3)*300)).save(args.out/f"{1+n//12:03d}.jpg", quality=92)


n = -1
for n, (label, path, time, raw_angle) in enumerate(frames()):
    if n % 12 == 0:
        page = Image.new("RGB", (1440, 1200), "#111111")
    x, y = n % 3 * 480, n % 12 // 3 * 300
    im = picture(path, time, raw_angle)
    page.paste(im, (x+(480-im.width)//2, y+(270-im.height)//2))
    ImageDraw.Draw(page).text((x+10, y+274), label, fill="white", font_size=17)
    if n % 12 == 11:
        write(n)
if n >= 0 and n % 12 != 11:
    write(n)
print(f"{n+1} 帧 · {args.out}")
