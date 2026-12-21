#!/usr/bin/env python3
"""Export audited source only. No network, repository creation or publishing."""
import argparse
import base64
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import unicodedata
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
# These two reviewed screenshots are the only non-text inputs. Hash the entire file,
# including its metadata. A new image or a modified approved image needs review.
PREVIEWS = {
    "docs/previews/library.png": "Xzbk5T/My/tfyUTlpH93XhnU+lD6ibKBZ6/NYixzmIM=",
    "docs/previews/handoff.png": "ffctxgspr3Pjfb6aF+9FlbaMkixB3VtpIe9Cv1flttM=",
}
FILES = tuple(sorted("""
.github/ISSUE_TEMPLATE/camera.yml
.gitignore
CHANGELOG.md
CONTRIBUTING.md
Info.plist
LICENSE
README.en.md
README.md
SECURITY.md
Scripts/Demo.swift
Scripts/doctor.py
Scripts/icon.swift
Scripts/install-skill.sh
Scripts/release.py
Scripts/render.py
Sources/Cameras.swift
Sources/Commands.swift
Sources/Core.swift
Sources/Handoff.swift
Sources/Host.swift
Sources/Ingest.swift
Sources/Photos.swift
Sources/Render.swift
Sources/Scenes.swift
Sources/Search.swift
Sources/main.swift
Tests/BridgeUI.swift
Tests/DemoUI.swift
Tests/build_ui.sh
Tests/cameras.py
Tests/check_archive.py
Tests/generate.sh
Tests/integration.py
Tests/privacy.py
Tests/regression.py
Tests/run.sh
Web/app.js
Web/cameras.js
Web/handoff.js
Web/index.html
Web/style.css
build.sh
demo.sh
docs/guide.md
skills/vlog-roughcut/SKILL.md
skills/vlog-roughcut/agents/openai.yaml
skills/vlog-roughcut/references/library.md
skills/vlog-roughcut/scripts/board.py
skills/vlog-roughcut/scripts/vlog.py
""".split() + list(PREVIEWS)))
LICENSE_SHA = "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"
# Keep patterns generic. Local identities are deliberately absent from this module.
RULES = {
    "absolute personal path": r"/(?:users|home|volumes)/[\w.@+-]|/(?:private/)?var/folders/[\w-]|[a-z]:[/\\]users[/\\]\w",
    "email address": r"(?<![\w.-])[\w.+-]+@[\w.-]+\.[a-z]{2,}\b",
    "login in URL": r"\b(?:https?|ssh)://[^/\s]+@",
    "key material": r"-----BEGIN [A-Z ]*PRIVATE KEY-----|\b(?:gh[pousr]_|github_pat_|sk-(?:proj-)?|xox[bpar]-)[\w-]{16,}|\b(?:AKIA|ASIA)[0-9A-Z]{16}\b",
    "assigned credential": r"""(?:api[_-]?key|password|access[_-]?token|secret[_-]?key|authorization)["']?\s*[:=]\s*["']?(?:bearer\s+)?[\w./+=-]{8,}""",
    "opaque identifier": r"\b[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\b|\bFL-(?:\d{8}[-_]\w+|[0-9a-f]{16})\b|\b[0-9a-f]{40,}\b",
}


def ignore_text():
    dirs = sorted({p.as_posix() for f in FILES for p in Path(f).parents if p != Path(".")})
    lines = ["# Source allowlist. See Scripts/release.py and CONTRIBUTING.md.", "*"]
    lines += ["!/" + d + "/" for d in dirs]
    lines += ["!/" + f for f in FILES]
    return "\n".join(lines) + "\n"


def check_bytes(name, data):
    if name in PREVIEWS:
        if hashlib.sha256(data).digest() != base64.b64decode(PREVIEWS[name], validate=True):
            raise ValueError(f"Unexpected screenshot bytes for {name}")
        return
    if not data or len(data) > 512 * 1024 or b"\0" in data:
        raise ValueError(f"{name} is empty, binary or too large")
    try:
        text = data.decode("utf-8")
    except UnicodeError:
        raise ValueError(f"{name} is not UTF-8") from None
    if name == "LICENSE" and hashlib.sha256(data).hexdigest() != LICENSE_SHA:
        raise ValueError("Unexpected Apache-2.0 license text")
    if name == ".gitignore" and text != ignore_text():
        raise ValueError("Regenerate .gitignore with --print-ignore")
    normalized = unicodedata.normalize("NFKC", unquote(text)).replace(LICENSE_SHA, "")
    for rule, pattern in RULES.items():
        if re.search(pattern, normalized, flags=re.I):
            raise ValueError(f"{name} contains a possible {rule}. Inspect it locally.")


def read_sources(base):
    data = {}
    for name in FILES:
        path = base
        for part in Path(name).parts:
            path = path / part
            if path.is_symlink():
                raise ValueError(f"Symbolic link in {name}")
        if not path.is_file() or path.stat().st_size > 512 * 1024:
            raise ValueError(f"Expected a small regular file for {name}")
        raw = path.read_bytes()
        check_bytes(name, raw)
        data[name] = raw
    return data


def check_index(base, data):
    def git(*args):
        return subprocess.check_output(["git", "-C", str(base), *args])
    if Path(os.fsdecode(git("rev-parse", "--show-toplevel")).strip()).resolve() != base.resolve():
        raise ValueError("Run --index from an independent repository")
    records = git("ls-files", "--stage", "-z").rstrip(b"\0").split(b"\0")
    if len(records) != len(data):
        raise ValueError("Unexpected file count in Git index")
    seen = set()
    for row in records:
        meta, raw_name = row.split(b"\t", 1)
        mode, oid, stage = meta.split()
        name = os.fsdecode(raw_name)
        if name not in data or name in seen or stage != b"0":
            raise ValueError("Unapproved path or conflict in Git index")
        if mode != (b"100755" if name.endswith(".sh") else b"100644"):
            raise ValueError(f"Unexpected permissions for {name}")
        if git("cat-file", "blob", oid.decode("ascii")) != data[name]:
            raise ValueError(f"Staged bytes differ for {name}")
        seen.add(name)


def stage_copy(dest, data):
    dest.mkdir(mode=0o700, parents=True, exist_ok=False)
    for name, raw in data.items():
        out = dest / name
        out.parent.mkdir(parents=True, exist_ok=True)
        with out.open("xb") as f:
            f.write(raw)
        out.chmod(0o755 if name.endswith(".sh") else 0o644)
    if data != read_sources(dest):
        raise ValueError("Staged bytes differ")


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--print-ignore", action="store_true", help="print matching Git ignore rules")
    mode.add_argument("--check", action="store_true", help="validate local allowlisted files (default)")
    mode.add_argument("--index", action="store_true", help="also require an exact Git index")
    mode.add_argument("--stage", type=Path, metavar="NEW_DIR", help="write a new source-only directory")
    args = parser.parse_args()
    if args.print_ignore:
        print(ignore_text(), end="")
        return
    data = read_sources(ROOT)
    if args.index:
        check_index(ROOT, data)
    if args.stage:
        stage_copy(args.stage, data)
    print(f"PASS · {len(data)-len(PREVIEWS)} UTF-8 files · {len(PREVIEWS)} approved PNGs · Apache-2.0 · privacy checks"
          + (" · exact Git index" if args.index else ""))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(f"Source check failed · {exc}")
