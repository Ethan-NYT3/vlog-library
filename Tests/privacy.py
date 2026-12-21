"""Test the source boundary with invented data in a throwaway Git repository."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile

BASE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BASE / "Scripts"))
import release


def refused(fn, *args):
    try:
        fn(*args)
    except (ValueError, OSError):
        return
    raise AssertionError("An unsafe export was accepted")


def test(tmp):
    data = release.read_sources(BASE)
    for preview in release.PREVIEWS:
        refused(release.check_bytes, preview, data[preview] + b"additional private data")
        refused(release.check_bytes, "docs/previews/another.png", data[preview])
        refused(release.check_bytes, preview, b"replacement")
    for bad in (
        b"\0binary", b"\xff", b"x" * (512 * 1024 + 1),
        b"/Use" + b"rs/fixture/Documents",
        b"%2Fho" + b"me%2Ffixture%2Ffiles",
        b"/Vol" + b"umes/Fixture/DCIM",
        b"C:" + b"\\Users\\Fixture",
        b"sample" + b"@" + b"example.invalid",
        b"gh" + b"p_" + b"x" * 32,
        b"password = " + b"t" * 15,
        b"-----BEGIN " + b"PRIVATE KEY-----",
        b"FL-" + b"20401001-000000", b"FL-" + b"1" * 16,
        b"a" * 64
    ):
        refused(release.check_bytes, "README.md", bad)
    refused(release.check_bytes, "LICENSE", data["LICENSE"] + b"\n")
    refused(release.check_bytes, ".gitignore", data[".gitignore"] + b"!*\n")

    root = tmp / "source copy"
    release.stage_copy(root, data)
    refused(release.stage_copy, root, data)
    env = {**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
    def git(*args):
        return subprocess.check_output(["git", "-C", root, *args], env=env, stderr=subprocess.PIPE)
    git("init", "-q", "-b", "main")
    fake = ["docs/previews/another.png", ".github/token", "outputs/photo.JPG", "context/notes.md", ".env", "private.txt", ".build/cache",
            "Tests/local.py", "Web/config.js", "Sources/Personal.swift", "skills/local/SKILL.md",
            "work/export.mp4", "release/preview.zip", "private.app/Contents/Info.plist"]
    for name in fake:
        p = root / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b"excluded")
    assert all(git("check-ignore", path).strip() for path in fake)
    git("add", "--", *release.FILES)
    release.check_index(root, data)
    assert release.read_sources(root) == data
    exported = tmp / "clean"
    release.stage_copy(exported, release.read_sources(root))
    assert set(p.relative_to(exported).as_posix() for p in exported.rglob("*") if p.is_file()) == set(data)
    git("add", "-f", "--", ".env")
    refused(release.check_index, root, data)
    git("update-index", "--force-remove", "--", ".env")
    (root / "README.md").write_text("Different")
    refused(release.check_index, root, release.read_sources(root))
    (root / "README.md").rename(root / "saved")
    (root / "README.md").symlink_to(root / "saved")
    refused(release.read_sources, root)
    (root / "README.md").unlink()
    (root / "saved").rename(root / "README.md")
    (root / "Web").rename(root / "saved-Web")
    (root / "Web").symlink_to(root / "saved-Web", target_is_directory=True)
    refused(release.read_sources, root)

    install = ["zsh", str(exported / "Scripts/install-skill.sh")]
    home = tmp / "isolated skills"
    env["CODEX_HOME"] = str(home)
    target = home / "skills/vlog-roughcut"
    for _ in range(2):
        subprocess.run(install, env=env, check=True, stdout=subprocess.PIPE)
        assert target.is_symlink() and target.resolve() == (exported / "skills/vlog-roughcut").resolve()
    target.unlink()
    target.mkdir()
    sentinel = target / "SKILL.md"
    sentinel.write_text("Existing")
    assert subprocess.run(install, env=env, capture_output=True).returncode != 0
    assert sentinel.read_text() == "Existing"
    print("PASS · source list, ignored files, index mismatches, credentials, links, non-overwriting skill install")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Tests require assertions")
    argparse.ArgumentParser(description=__doc__).parse_args()
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix="library-privacy-") as folder:
        test(Path(folder).resolve())
