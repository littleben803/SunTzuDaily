#!/usr/bin/env python3
"""
Rebuild or verify font subsets for SunTzuDaily.

Usage:
  python3 scripts/rebuild_font_subsets.py --check
  python3 scripts/rebuild_font_subsets.py

Requirements:
  - Python 3 + fonttools (`pip3 install fonttools`)
  - macOS `swift` CLI (used for native CFStringTransform Simplified -> Traditional expansion)
"""

from __future__ import annotations

import argparse
import pathlib
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import zlib

from fontTools.ttLib import TTFont

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent

DEFAULT_ZH_MASTER = REPO_ROOT / "docs/fonts/masters/SourceHanSerifSC-Bold.otf"
DEFAULT_EN_MASTER = REPO_ROOT / "docs/fonts/masters/SourceSerif4.ttf"

BUNDLED_ZH_FONT = REPO_ROOT / "ios-client/Native/Resources/Theme/fonts/SourceHanSerifSC-Bold.otf"
BUNDLED_EN_FONT = REPO_ROOT / "ios-client/Native/Resources/Theme/fonts/SourceSerif4.ttf"

SCAN_DIRS = [
    REPO_ROOT / "ios-client/Native",
    REPO_ROOT / "ios-client/Packages/SunTzuDailyCore/Sources",
]
SCAN_EXTS = ("*.json", "*.swift", "*.html", "*.strings")


def find_pyftsubset() -> str:
    found = shutil.which("pyftsubset")
    if found:
        return found
    local_bin = pathlib.Path.home() / ".local/bin/pyftsubset"
    if local_bin.exists():
        return str(local_bin)
    raise RuntimeError(
        "未找到 pyftsubset 命令，请先安装 fonttools：pip3 install --user fonttools"
    )


def collect_app_characters() -> set[str]:
    chars: set[str] = set()
    for directory in SCAN_DIRS:
        if not directory.exists():
            continue
        for pattern in SCAN_EXTS:
            for path in directory.rglob(pattern):
                try:
                    chars.update(path.read_text(encoding="utf-8", errors="ignore"))
                except OSError:
                    continue
        for zpath in directory.rglob("*.zlib"):
            try:
                raw = zpath.read_bytes()
                try:
                    text = zlib.decompress(raw).decode("utf-8", errors="ignore")
                except zlib.error:
                    text = zlib.decompress(raw, -zlib.MAX_WBITS).decode("utf-8", errors="ignore")
                chars.update(text)
            except OSError:
                continue
        for db_path in directory.rglob("*.sqlite3"):
            try:
                conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
                cur = conn.cursor()
                tables = [row[0] for row in cur.execute("SELECT name FROM sqlite_master WHERE type='table'")]
                for table in tables:
                    for row in cur.execute(f'SELECT * FROM "{table}"'):
                        for cell in row:
                            if isinstance(cell, str):
                                chars.update(cell)
                conn.close()
            except sqlite3.Error:
                continue
    return {c for c in chars if ord(c) >= 0x20}


def expand_simplified_to_traditional(text: str) -> str:
    with tempfile.TemporaryDirectory() as tmp:
        src = pathlib.Path(tmp) / "in.txt"
        dst = pathlib.Path(tmp) / "out.txt"
        src.write_text(text, encoding="utf-8")
        swift_script = f"""
import Foundation
let text = try String(contentsOfFile: "{src}", encoding: .utf8)
let mutable = NSMutableString(string: text)
CFStringTransform(mutable, nil, "Simplified-Traditional" as CFString, false)
try (text + (mutable as String)).write(toFile: "{dst}", atomically: true, encoding: .utf8)
"""
        subprocess.run(["swift", "-e", swift_script], check=True)
        return dst.read_text(encoding="utf-8")


def build_zh_charset(include_gb2312: bool) -> str:
    chars = collect_app_characters()
    if include_gb2312:
        for b1 in range(0xA1, 0xF8):
            for b2 in range(0xA1, 0xFF):
                try:
                    chars.update(bytes([b1, b2]).decode("gb2312"))
                except UnicodeDecodeError:
                    pass
    for cp_range in (
        range(0x0020, 0x00FF),
        range(0x2000, 0x2070),
        range(0x3000, 0x3040),
        range(0xFF00, 0xFFF0),
    ):
        for cp in cp_range:
            chars.add(chr(cp))
    expanded = expand_simplified_to_traditional("".join(sorted(chars)))
    return "".join(sorted(set(c for c in expanded if ord(c) >= 0x20)))


def build_en_charset() -> str:
    chars: set[str] = set()
    for cp in list(range(0x0020, 0x0250)) + list(range(0x2000, 0x2070)) + [0x2190, 0x2192, 0x25CF, 0x2605]:
        chars.add(chr(cp))
    for c in collect_app_characters():
        if ord(c) < 0x4E00:
            chars.add(c)
    return "".join(sorted(chars))


def verify_coverage(zh_master: pathlib.Path, en_master: pathlib.Path) -> bool:
    app_text = expand_simplified_to_traditional("".join(sorted(collect_app_characters())))
    app_chars = {c for c in app_text if ord(c) >= 0x20}

    zh_master_cmap = TTFont(zh_master).getBestCmap() or {}
    zh_bundled_font = TTFont(BUNDLED_ZH_FONT)
    zh_bundled_cmap = zh_bundled_font.getBestCmap() or {}
    zh_ps = zh_bundled_font["name"].getDebugName(6)

    en_master_cmap = TTFont(en_master).getBestCmap() or {}
    en_bundled_font = TTFont(BUNDLED_EN_FONT)
    en_bundled_cmap = en_bundled_font.getBestCmap() or {}
    en_ps = en_bundled_font["name"].getDebugName(6)

    missing_zh = sorted(c for c in app_chars if ord(c) in zh_master_cmap and ord(c) not in zh_bundled_cmap)
    missing_en = sorted(
        c for c in app_chars if ord(c) < 0x4E00 and ord(c) in en_master_cmap and ord(c) not in en_bundled_cmap
    )

    print(
        f"[ZH] {BUNDLED_ZH_FONT.name}: {BUNDLED_ZH_FONT.stat().st_size / 1024 / 1024:.2f} MB "
        f"(PS={zh_ps}, glyphs={len(zh_bundled_cmap)}, missing_in_app={len(missing_zh)})"
    )
    print(
        f"[EN] {BUNDLED_EN_FONT.name}: {BUNDLED_EN_FONT.stat().st_size / 1024 / 1024:.2f} MB "
        f"(PS={en_ps}, glyphs={len(en_bundled_cmap)}, missing_in_app={len(missing_en)})"
    )

    if missing_zh:
        print(f"ERROR: SourceHanSerifSC-Bold.otf 缺少 {len(missing_zh)} 个文案字符: {''.join(missing_zh[:40])}")
    if missing_en:
        print(f"ERROR: SourceSerif4.ttf 缺少 {len(missing_en)} 个英文字符: {''.join(missing_en[:40])}")

    return not missing_zh and not missing_en


def rebuild(zh_master: pathlib.Path, en_master: pathlib.Path) -> None:
    pyftsubset = find_pyftsubset()
    zh_chars = build_zh_charset(include_gb2312=False)
    en_chars = build_en_charset()
    cjk_count = sum(1 for c in zh_chars if "\u4e00" <= c <= "\u9fff")
    print(f"Rebuilding subsets (ZH chars={len(zh_chars)}, CJK={cjk_count}; EN chars={len(en_chars)})...")

    with tempfile.TemporaryDirectory() as tmp:
        zh_txt = pathlib.Path(tmp) / "zh.txt"
        en_txt = pathlib.Path(tmp) / "en.txt"
        zh_txt.write_text(zh_chars, encoding="utf-8")
        en_txt.write_text(en_chars, encoding="utf-8")

        subprocess.run(
            [
                pyftsubset,
                str(zh_master),
                f"--text-file={zh_txt}",
                f"--output-file={BUNDLED_ZH_FONT}",
                "--layout-features=kern,liga,palt,vpal,vert,vrt2",
                "--name-IDs=*",
                "--name-legacy",
                "--notdef-glyph",
                "--notdef-outline",
                "--recommended-glyphs",
            ],
            check=True,
        )

        subprocess.run(
            [
                pyftsubset,
                str(en_master),
                f"--text-file={en_txt}",
                f"--output-file={BUNDLED_EN_FONT}",
                "--layout-features=kern,liga",
                "--name-IDs=*",
                "--name-legacy",
                "--notdef-glyph",
                "--notdef-outline",
                "--recommended-glyphs",
            ],
            check=True,
        )


def main() -> int:
    parser = argparse.ArgumentParser(description="Check or rebuild SunTzuDaily bundled font subsets.")
    parser.add_argument("--check", action="store_true", help="Only verify glyph coverage without rewriting fonts.")
    parser.add_argument("--zh-master", type=pathlib.Path, default=DEFAULT_ZH_MASTER)
    parser.add_argument("--en-master", type=pathlib.Path, default=DEFAULT_EN_MASTER)
    args = parser.parse_args()

    for label, path in (("ZH master", args.zh_master), ("EN master", args.en_master)):
        if not path.exists():
            print(f"ERROR: Missing {label} font at {path}", file=sys.stderr)
            return 2

    if not args.check:
        rebuild(args.zh_master, args.en_master)

    ok = verify_coverage(args.zh_master, args.en_master)
    if not ok:
        print("请运行 `python3 scripts/rebuild_font_subsets.py` 重新生成字体子集。", file=sys.stderr)
        return 1
    print("OK: All bundled font subsets cover 100% of current Simplified, Traditional, and English app copy.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
