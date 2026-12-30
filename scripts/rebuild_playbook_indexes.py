#!/usr/bin/env python3
"""Regenerate or verify the bundled Playbook indexes on macOS with Xcode."""
import argparse
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "ios-client/Packages/SunTzuDailyCore/Sources/SunTzuDailyCore"
ART = ROOT / "ios-client/Native/Resources/DailyArtwork"
OUTPUT = ART / "Playbook"
FILES = ("topics.json", "search-zh.zlib", "search-en.zlib")
LEGACY_FILES = ("search-zh-Hans.json", "search-zh-Hant.json", "search-en.json")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Fail on missing or stale files without writing")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="playbook-") as temp:
        tool = Path(temp) / "generate"
        subprocess.run(["xcrun", "swiftc", CORE / "CalendarDate.swift", CORE / "CalendarLocalization.swift",
                        CORE / "DataCompression.swift",
                        CORE / "Content/StrategyScenario.swift", CORE / "Content/PlaybookTopics.swift",
                        ROOT / "scripts/GeneratePlaybook.swift", "-o", tool], check=True)
        subprocess.run([tool, ART / "StrategyPortraits", temp], check=True)
        generated = {name: (Path(temp) / name).read_bytes() for name in FILES}
        stale = [name for name, data in generated.items()
                 if not (OUTPUT / name).is_file() or (OUTPUT / name).read_bytes() != data]
        leftovers = [name for name in LEGACY_FILES if (OUTPUT / name).exists()]
        if args.check and (stale or leftovers):
            raise SystemExit("Stale Playbook indexes: " + ", ".join(stale + leftovers)
                             + "\nRun python3 scripts/rebuild_playbook_indexes.py")
        if stale or leftovers:
            OUTPUT.mkdir(exist_ok=True)
            for name in stale:
                with tempfile.NamedTemporaryFile(dir=OUTPUT, delete=False) as f:
                    f.write(generated[name])
                path = Path(f.name)
                path.chmod(0o644)
                path.replace(OUTPUT / name)
                print("Updated", name)
            for name in leftovers:
                (OUTPUT / name).unlink()
                print("Removed legacy", name)
        print("Playbook indexes up to date.")


if __name__ == "__main__":
    main()
