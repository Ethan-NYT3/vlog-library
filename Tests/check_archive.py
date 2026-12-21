"""Read-only cross-check of the event tables, original links and edition packages."""
import argparse
import csv
import json
import hashlib
import subprocess
from collections import defaultdict
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def check_table(path, items, column):
    records = rows(path)
    assert len(records) == len(items), path
    assert {row["SHA-256"] for row in records} == set(items), path
    for row in records:
        item = items[row["SHA-256"]]
        assert row[column] == item["file"], path
        if "选片" in row:
            assert row["选片"] == item["status"], path
            if "旧版建议" in row:
                assert row["旧版建议"] == item.get("legacySuggestion", ""), path
            shot = item["shots"][item["pick"]]
            assert abs(float(row["入点秒"]) - shot["start"]) < 1e-5, path
            assert abs(float(row["出点秒"]) - shot["end"]) < 1e-5, path


def check_package(directory, plan, items, decode):
    edition = read(directory / "剪辑工程.json")
    assert Path(edition["path"]).resolve() == directory, directory
    assert edition["plan"] == plan, directory
    if "review" in edition:
        review = edition["review"]
        assert not set(review["exclude"]).intersection(c["id"] for c in plan["cuts"])
        assert all(edge in [[c["id"], c["start"], c["end"]] for c in plan["cuts"]]
                   for edge in review["locks"])
        if review["locks"] or review["exclude"] or review.get("soundtrack"):
            assert read(directory / "粗剪取舍.json") == dict(review, version=edition["version"])
    report = read(directory / "校验.json")
    records = rows(directory / "剪辑清单.csv")
    assert report["decoded"] and report["clips"] == len(records), directory
    assert len(records) == len(plan["cuts"])
    custom = edition.get("custom")
    if custom:
        assert report["custom"] and all(report[k] == v for k,v in custom.items())
        with (directory / "成片.mp4").open("rb") as src:
            assert hashlib.file_digest(src,"sha256").hexdigest() == custom["sha256"]
    else:
        if "review" in edition:
            assert bool(report.get("music")) == bool(edition["review"].get("soundtrack"))
        assert len(records) == len(list((directory / "clips").glob("*.mp4")))
    files = [directory / "成片.mp4"]
    for number, (row, cut) in enumerate(zip(records, plan["cuts"]), 1):
        assert int(row["顺序"]) == number and row["SHA-256"] == cut["id"], directory
        assert cut["id"] in items, directory
        assert abs(float(row["原片入点秒"]) - cut["start"]) < 1e-5, directory
        assert abs(float(row["原片出点秒"]) - cut["end"]) < 1e-5, directory
        # A historical edition may predate a verified relink of its source.
        if row["原片路径"] != items[cut["id"]]["file"]:
            print(f"片段 {number} 的历史路径与当前原片位置不同，请按指纹确认。")
        if custom:
            continue
        clip = (directory / row["片段"]).resolve()
        assert clip.parent == (directory / "clips").resolve() and clip.suffix == ".mp4", directory
        files.append(clip)
    for movie in files:
        assert movie.is_file() and movie.stat().st_size > 0, movie
        if decode:
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-i", movie,
                            "-map", "0:V:0", "-map", "0:a?" if custom else "0:a:0", "-f", "null", "-"], check=True)


def audit(root, sample, decode):
    index = root / "全局索引"
    db = read(index / "影像库.json")
    assert read(index / "当前剪辑.json") == db["draft"]
    items = db["items"]
    check_table(index / "全部素材.csv", items, "原片位置")
    groups = defaultdict(dict)
    for key, item in items.items():
        assert key == item["id"] and Path(item["file"]).is_file()
        directory = (root / item["date"][:4] / item["event"]).resolve()
        assert directory.is_relative_to(root)
        groups[directory][key] = item
    for directory, group in groups.items():
        check_table(directory / "01 原片/原片位置.csv", group, "实际路径")
        check_table(directory / "02 素材索引/素材清单.csv", group, "原片位置")
        for label in ["精选", "备选", "待选", "拒选"]:
            matches = {k: v for k, v in group.items() if v["status"] == label}
            check_table(directory / "03 选片" / (label + ".csv"), matches, "原片位置")
        assert all((directory / d).is_dir() for d in ("04 剪辑工程", "05 成片"))
    for edition in db["editions"]:
        directory = Path(edition["path"]).resolve()
        assert directory.is_relative_to(root)
        project = directory.parents[2] / "04 剪辑工程" / directory.parent.name
        assert read(project / (edition["version"] + ".json")) == edition
        assert all(edition["version"] in items[c["id"]]["used"] for c in edition["plan"]["cuts"])
        check_package(directory, edition["plan"], items, decode)
    if sample:
        check_package(sample.resolve(), db["draft"], items, decode)
    assert db["revision"] == read(index / "影像库.json")["revision"], "校验期间索引已更新，请重试"
    print(f'一致 · {len(items)} 项原片 · {len(groups)} 个事件 · {len(db["editions"])} 个正式版本'
          + (" · 当前草稿与试看片一致" if sample else "") + (" · 音视频已完整解码" if decode else ""))


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("请使用普通 Python 模式运行，以启用全部校验。")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("library", type=Path)
    parser.add_argument("--draft-sample", type=Path, help="与当前草稿比对的试看片目录")
    parser.add_argument("--decode", action="store_true", help="完整解码成片及编号片段")
    args = parser.parse_args()
    audit(args.library.resolve(), args.draft_sample, args.decode)
