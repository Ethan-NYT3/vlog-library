#!/usr/bin/env python3
"""Thin local FilmLibrary adapter. Codex chooses images, story, rhythm and sound."""
import argparse
import hashlib
import json
import math
import os
import re
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
APP = "我的影像库.app/Contents/MacOS/FilmLibrary"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def save(path, obj):
    with path.open("x", encoding="utf-8") as fp:
        json.dump(obj, fp, ensure_ascii=False, indent=2, allow_nan=False)
        fp.write("\n")


def cli(*params):
    p = subprocess.run([str(x) for x in (app, *params, "--library", root)],
                       stdin=subprocess.DEVNULL, stdout=subprocess.PIPE)
    require(p.returncode == 0, f"影像库 {params[0]} 未完成，请检查上方错误")
    return json.loads(p.stdout)


def asset(key):
    require(re.fullmatch("[a-f0-9]{64}", key), "素材标识格式异常")
    a = cli("inspect", "--id", key)
    require(a["id"] == key, "素材标识不一致")
    return a


def available(a):
    try:
        st = Path(a["file"]).stat()
        return st.st_size == a["bytes"] and abs(st.st_mtime - a["modified"]) < .001
    except OSError:
        return False


def collect(args):
    before = cli("status")
    pins, excluded = [], set()
    filters = []
    for attr in ("query", "from", "until", "event", "device", "status"):
        value = getattr(args, attr)
        if value:
            filters.extend(["--" + attr, value])
    source, review, custom = None, {}, None
    if args.receipt or args.handoff or args.last_import:
        require(not filters, "按交接单或入库回执接片时不叠加检索条件")
        if args.receipt:
            batch = read(args.receipt)
        else:
            require(before.get("bridge", 0) >= 2, "请使用支持交接单的影像库，或按日期、草稿、版本取回")
            flags = ["--last-import"] if args.last_import else (
                ["--latest"] if args.handoff == "latest" else ["--id", args.handoff])
            batch = cli("receipt", *flags)
        require(batch.get("library", str(root)) == str(root), "回执属于另一座影像库")
        require(not batch.get("countOnly"), "素材计数不是入库回执")
        require(not batch.get("failed"), "这批有入库失败项，请核对后只交接已入库的部分")
        ids = list(dict.fromkeys(batch["matching"]))
        require(ids, "这批没有可用的原片标识")
        custom = batch.get("custom")
        source = batch.get("plan")
        review = batch.get("review") or {}
        if source:
            require(list(dict.fromkeys(c["id"] for c in source["cuts"])) == ids, "交接单与工程范围不符")
            hits = source["cuts"]
        else:
            hints = batch.get("hits", {})
            hits = [{"id": k, "shot": hints.get(k)} for k in ids]
    elif args.draft or args.version:
        require(not filters, "续剪以所选工程为范围，请单独查找补充镜头")
        if args.draft and "draftReview" in before:
            source, review = before["draft"], before["draftReview"]
            custom = before.get("draftCustom")
        else:
            editions = cli("history")
            if args.draft:
                source = before["draft"]
                entry = next((e for e in editions if e["plan"] == source), None)
            else:
                entry = next((e for e in editions if e["version"] == args.version), None)
                source = entry and entry["plan"]
            if entry:
                custom = entry.get("custom")
                review = entry.get("review")
                if review is None:  # v1.0 stored the choices in a sidecar only.
                    side = Path(entry["path"]) / "粗剪取舍.json"
                    require(side.resolve().is_relative_to(root), "历史版本位置已变化，请核对")
                    review = {}
                    if side.is_file():
                        review = read(side)
                        require(review["version"] == entry["version"], "取舍记录与版本不一致")
        require(source and source["cuts"], "找不到指定版本或当前草稿为空")
        hits = source["cuts"]
    else:
        require(filters, "请限定日期、事件、查询或工程范围")
        hits = cli("search", *filters)["results"]
    if source:
        for cut in hits:
            cut.pop("thumb", None)  # display-only field in v1.0, never a source path
    pins += review.get("locks", [])
    excluded.update(review.get("exclude", []))
    items, skipped = {}, {}
    for h in hits:
        key = h["id"]
        if key in items or key in skipped:
            continue
        if key in excluded:
            skipped[key] = "本片排除"
            continue
        a = asset(key)
        if a["status"] == "拒选" or not available(a):
            skipped[key] = "拒选" if a["status"] == "拒选" else "离线或已变化"
            continue
        row = {k: a[k] for k in ("name", "date", "event", "device", "kind", "duration",
                                  "width", "height", "file", "status", "pick", "labels", "notes")}
        hit = h.get("shot")
        if type(hit) is not int or not 0 <= hit < len(a["shots"]):
            hit = a["pick"]
        row.update(hit=hit, deviceSource=a.get("deviceSource", "历史记录"), manual=a.get("manual", any(" · 人工选片 · " in s for s in a["history"])),
                   manualPick=a.get("manualPick", any(" · 人工指定片段" in s for s in a["history"])),
                   usePixels=bool(a.get("usePixels")), used=len(a["used"]), shots=[])
        for s in a["shots"]:
            shot = {k: s[k] for k in ("time", "start", "end", "tags", "reason")}
            shot["thumb"] = str(root / "全局索引/画格" / Path(s["thumb"]).name)
            row["shots"].append(shot)
        items[key] = row
    require(cli("status")["revision"] == before["revision"], "查找期间素材库有更新，请重新查找")
    print(f"可用 {len(items)} 项，排除或未命中 {len(skipped)} 项，锁定 {len(pins)} 段")
    args.out.mkdir(parents=True, exist_ok=False)
    save(args.out / "pool.json", dict(library=str(root), revision=before["revision"], soundtrack=review.get("soundtrack"),
         items=items, skipped=skipped, locks=pins, exclude=sorted(excluded), custom=custom))
    if source:
        save(args.out / "edit.json", source)
    if custom:
        save(args.out / "delivery.json", custom)
        print("定制版本，实际规格和制作说明见 delivery.json，原片入出点未折算为成片时间线")
    require(all(k in items for k, _, _ in pins), "锁定段不可用，检查 pool.json，先解决冲突")
    require(items, "没有可用素材，查看 pool.json 中的 skipped，请勿擅自扩大范围")


def number(v):
    return type(v) in (int, float) and math.isfinite(v)


def music_reference(path):
    require(path.is_file(), "配乐已离线，请接回原曲或明确更改声音要求")
    sha = hashlib.sha256()
    with path.open("rb") as src:
        for chunk in iter(lambda: src.read(1024 * 1024), b""):
            sha.update(chunk)
    return {"file": str(path.resolve()), "sha256": sha.hexdigest()}


def compose(args):
    pool, edit = read(args.pool), read(args.edit)
    prev = read(args.base) if args.base else {}
    if pool.get("custom") and (args.export or args.save_draft):
        require(args.native, "上版是定制成片。按原规格重做后用 --register，明确改为原生规格时再加 --native")
    require(pool["library"] == str(root) == prev.get("library", str(root)), "工作文件来自另一座影像库")
    items = pool["items"]
    require(set(edit) <= {"name", "aspect", "style", "cuts", "exclude"}, "请检查剪辑单多余字段")
    require(edit["aspect"] in ("横屏", "竖屏", "方形"), "影像库暂不支持这个画幅，请按特殊交付流程处理")
    require(all(isinstance(edit[k], str) and edit[k].strip() for k in ("name", "style")), "请写片名与风格")
    require(1 <= len(edit["cuts"]) <= 180, "镜头数须为 1–180")
    status = cli("status")
    modern = status.get("bridge", 0) >= 2
    track = prev.get("soundtrack") or pool.get("soundtrack")
    if args.register or args.original_sound:
        track = None
    elif args.music:
        track = music_reference(args.music) if modern else None
    elif track and args.export:
        # A path copied into a loose JSON file alone is not authority to open an audio file.
        require(track == (status.get("draftReview") or {}).get("soundtrack") or
                any(track == (e.get("review") or {}).get("soundtrack") for e in cli("history")),
                "配乐引用未在影像库核实，请用 --music 指定本片的实际音源")
        args.music = Path(track["file"])
        require(music_reference(args.music) == track, "原配乐指纹已变化，请核对音源")
    def resolve(key):
        matches = [h for h in items if h.startswith(key)]
        require(len(key) >= 10 and len(matches) == 1, f"不在候选内或标识不唯一 · {key}")
        return matches[0]
    excluded = set(pool.get("exclude", [])) | set(prev.get("exclude", [])) | {resolve(k) for k in edit.get("exclude", [])}
    locks = {tuple(p) for p in pool["locks"] + prev.get("locks", [])}
    cuts, ranges, checked = [], [], {}
    for c in edit["cuts"]:
        require(set(c) <= {"id", "start", "end", "shot", "reason", "lock"}, "请检查镜头多余字段")
        key, start, end = resolve(c["id"]), c["start"], c["end"]
        require(key not in excluded, f"该素材已在本片排除 · {key[:10]}")
        if key not in checked:
            a = checked[key] = asset(key)
            require(a["status"] != "拒选" and available(a), f"已拒选、离线或文件变化 · {a['name']}")
            row = items[key]
            require(all(a[k] == row[k] for k in ("file", "duration", "status", "pick", "notes", "labels", "event", "device"))
                    and bool(a.get("usePixels")) == bool(row.get("usePixels"))
                    and [s["time"] for s in a["shots"]] == [s["time"] for s in row["shots"]],
                    f"选片或索引已更新，请刷新候选 · {a['name']}")
        a = checked[key]
        require(number(start) and number(end) and 0 <= start and start+.05 <= end <= a["duration"],
                f"原片区间无效 · {a['name']}")
        require(isinstance(c["reason"], str) and c["reason"].strip(), "请写下这个镜头在片中的作用")
        require(type(c.get("lock", False)) is bool, "lock 须为布尔值")
        span = (key, start, end)
        require(span not in ranges, "同一段重复使用，请检查剪辑单")
        ranges.append(span)
        if c.get("lock"):
            locks.add(span)
        shot = c.get("shot", min(range(len(a["shots"])), key=lambda i: abs(a["shots"][i]["time"] - (start+end)/2)))
        require(type(shot) is int and 0 <= shot < len(a["shots"]), "采样画格序号无效")
        cuts.append(dict(id=key, start=start, end=end, shot=shot, reason=c["reason"].strip()))
    require(locks.issubset(ranges), "缺少锁定段或更改了锁定段入出点，请先核对原要求")
    plan = {k: edit[k] for k in ("name", "style", "aspect")}
    plan["cuts"] = cuts
    seconds = sum(max(1, round((end-start)*30)) for _, start, end in ranges)/30
    if args.limit is not None:
        require(number(args.limit) and args.limit > 0, "时长限制无效")
    if args.limit is not None and not args.register:
        require(seconds <= args.limit, f"预计 {seconds:.3f} 秒，超过要求")
    folder = args.out
    folder.mkdir(parents=True, exist_ok=False)
    save(folder / "plan.json", plan)
    review = dict(library=str(root), locks=sorted(locks), exclude=sorted(excluded))
    if track:
        review["soundtrack"] = track
    save(folder / "review.json", review)
    print(f"已生成 {folder/'plan.json'} · {len(cuts)} 段" +
          (" · 定制版以实测时长为准" if args.register else f" · 预计 {seconds:.3f} 秒"))
    if not (args.export or args.save_draft or args.register):
        return
    require(modern or not (args.save_draft or args.keep_draft or args.register), "此影像库暂不支持独立草稿操作")
    draft = status["draft"]
    if draft["cuts"] and draft != plan:
        save(folder / "previous-draft.json", draft)
        if status.get("draftReview"):
            save(folder / "previous-review.json", dict(status["draftReview"], library=str(root)))
        if status.get("draftCustom"):
            save(folder / "previous-delivery.json", status["draftCustom"])
        require(args.keep_draft or args.switch_draft or any(e["plan"] == draft for e in cli("history")),
                "当前草稿未归档，已留副本。另出成片可用 --keep-draft，明确要替换草稿时再用 --switch-draft")
    require(cli("status")["revision"] == status["revision"], "检查期间素材库有更新，请刷新后重新检查")
    extra = ["--review", (folder / "review.json").resolve(),
             "--expected-revision", str(status["revision"])] if modern else []
    if args.save_draft:
        saved = cli("draft", "--plan", (folder / "plan.json").resolve(), *extra)
        require(saved["draft"] == plan, "草稿已写入，请核对当前内容")
        print("已保存至当前草稿，尚未生成成片")
        return
    if args.keep_draft:
        extra.append("--keep-draft")
    if args.music:
        require(args.music.is_file(), "音乐文件不存在")
        extra.extend(["--music", args.music.resolve()])
    if modern and args.limit is not None:
        extra.extend(["--limit", str(args.limit)])
    if args.register:
        require(args.register.is_file() and args.register.suffix.lower() == ".mp4", "请选择已经完成的本地 MP4 文件")
        extra.extend(["--movie", args.register.resolve()])
        if args.production_notes:
            extra.extend(["--notes", args.production_notes])
    edition = cli("register" if args.register else "export", "--plan", (folder / "plan.json").resolve(), *extra)
    save(folder / "edition.json", edition)
    path = Path(edition["path"])
    require(path.resolve().is_relative_to(root) and path.name == edition["version"], "导出位置异常，请核对影像库")
    report = read(path / "校验.json")
    require(edition["plan"] == plan and report["decoded"] and report["clips"] == len(cuts)
            and (bool(report.get("custom")) if args.register else abs(report["length"]-seconds) < .15)
            and (path / "成片.mp4").is_file()
            and (path / "剪辑清单.csv").is_file() and (path / "剪辑工程.json").is_file()
            and any(e == edition for e in cli("history")), "已执行导出，交付或历史记录需核验，勿直接重复导出")
    print(f"已入库 · {edition['version']} · {edition['length']:.3f} 秒 · {path/'成片.mp4'}")
    if locks or excluded or track:
        expected = dict(version=edition["version"], locks=[list(x) for x in sorted(locks)], exclude=sorted(excluded))
        if track:
            expected["soundtrack"] = track
        if modern:
            require(read(path / "粗剪取舍.json") == expected, "版本已生成，取舍记录需要核对")
        else:
            save(path / "粗剪取舍.json", expected)
    if args.limit is not None:
        require(edition["length"] <= args.limit, "实际封装时长超限，保留已导出版本，给输出留几帧余量后另出新版")


def parser():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--library", type=Path, default=os.environ.get("VLOG_LIBRARY_HOME") or HOME / "Movies/我的影像库")
    p.add_argument("--app", type=Path, default=os.environ.get("VLOG_LIBRARY_APP") or None, help="应用包或 FilmLibrary 可执行文件")
    commands = p.add_subparsers(dest="command", required=True)
    f = commands.add_parser("find", help="查询缩略图、原片和人工选片，仅写本次工作目录")
    for k in ("query", "from", "until", "event", "device", "status"):
        f.add_argument("--" + k)
    group = f.add_mutually_exclusive_group()
    group.add_argument("--handoff", help="影像库交接单编号，或 latest 指最近一次明确交接")
    group.add_argument("--last-import", action="store_true", help="最近一批导入，含已在库文件")
    group.add_argument("--draft", action="store_true")
    group.add_argument("--version")
    group.add_argument("--receipt", type=Path, help="本次导入的原生 JSON 回执，按 matching 精确接片")
    c = commands.add_parser("cut", help="校验并生成原生计划，显式保存草稿或导出时才写库")
    c.add_argument("pool", type=Path)
    c.add_argument("edit", type=Path)
    c.add_argument("--base", type=Path, help="继承前一版 review.json 的锁定和排除")
    c.add_argument("--limit", type=float, help="预计成片时长上限，秒")
    write = c.add_mutually_exclusive_group()
    write.add_argument("--export", action="store_true")
    write.add_argument("--register", type=Path, help="原样归档已渲染的定制 MP4 与原片清单")
    c.add_argument("--production-notes", help="定制版的构图、时间线、音源与字幕等制作说明，最多 4000 字")
    c.add_argument("--native", action="store_true", help="确认从定制版改用原生输出规格")
    write.add_argument("--save-draft", action="store_true", help="只保存当前草稿及本片取舍")
    switch = c.add_mutually_exclusive_group()
    switch.add_argument("--switch-draft", action="store_true")
    switch.add_argument("--keep-draft", action="store_true", help="登记成片，保留当前草稿")
    sound = c.add_mutually_exclusive_group()
    sound.add_argument("--music", type=Path, help="指定或更换本地原声混乐的音乐文件")
    sound.add_argument("--original-sound", action="store_true", help="明确取消原有配乐，只保留原声")
    for cmd in (c, f):
        cmd.add_argument("--out", type=Path, required=True, help="本次新工作目录")
    return p


if __name__ == "__main__":
    os.umask(0o077)
    args = parser().parse_args()
    try:
        root = args.library.expanduser().resolve()
        # Resolve the in-repository app beside this file or an installed app.
        # Never execute programs found in an arbitrary media/working directory.
        if args.app:
            app = args.app.expanduser().resolve()
            if app.suffix == ".app":
                app = app / "Contents/MacOS/FilmLibrary"
        else:
            repo = Path(__file__).resolve().parents[3]
            choices = [HOME / "Applications" / APP, Path("/Applications") / APP]
            if (repo / "Sources/main.swift").is_file() and (repo / "Info.plist").is_file():
                choices.insert(0, repo / APP)
            app = next((p for p in choices if p.is_file() and os.access(p, os.X_OK)), None)
        require(app and app.is_file() and os.access(app, os.X_OK),
                "未找到我的影像库，请用 --app 或 VLOG_LIBRARY_APP 指定已构建的应用")
        require((root / "全局索引/影像库.json").is_file(), "指定位置没有影像库，未创建空库")
        require(not args.out.resolve().is_relative_to(root), "请把工作目录放在影像库外")
        if args.command == "find":
            collect(args)
        else:
            require(args.export or not args.music, "--music 仅适用于 --export")
            require(not (args.register and args.original_sound), "定制成片使用已有的混音，不再变更声音")
            require(args.export or args.register or not args.keep_draft, "--keep-draft 用于保留草稿并登记成片")
            require((args.export or args.save_draft) or not args.native, "--native 需要原生导出或保存草稿")
            require(not args.production_notes or (args.register and len(args.production_notes) <= 4000),
                    "制作说明用于定制归档，最多 4000 字")
            require(args.export or args.register or args.save_draft or not args.switch_draft, "--switch-draft 需要保存或导出")
            compose(args)
    except (OSError, ValueError, TypeError, KeyError, IndexError, AttributeError) as e:
        sys.exit(f"未完成 · {e}")
