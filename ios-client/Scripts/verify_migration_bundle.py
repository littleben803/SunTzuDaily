#!/usr/bin/env python3
"""Check the built iOS app and its calendar content against this repository."""

import argparse
import csv
import hashlib
import json
import struct
import subprocess
import re
from datetime import date, timedelta
import plistlib
from pathlib import Path


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(f"FAIL: {message}")


def digest(path: Path) -> bytes:
    return hashlib.sha256(path.read_bytes()).digest()


def avif_size(path: Path) -> tuple:
    # Our single-image AVIF exports have one ispe property before the media data.
    with path.open("rb") as f:
        header = f.read(4096)
    prop = header.find(b"\x00\x00\x00\x14ispe")
    require(header[4:12] == b"ftypavif" and 0 < prop < header.find(b"mdat"), f"AVIF header: {path}")
    return struct.unpack_from(">II", header, prop + 12)


def verify_catalog(app: Path, resources: Path) -> None:
    root = resources / "Brand.xcassets/StrategyComics"
    pages = json.loads((root / "StrategyIndex.dataset/index.json").read_text())
    names = {"Comic-" + panel["id"] for page in pages for panel in page["panels"]}
    assets = json.loads(subprocess.check_output(["xcrun", "assetutil", "--info", str(app / "Assets.car")]))
    sizes = {item["Name"]: item["Data Length"] for item in assets if "Name" in item and "Data Length" in item}
    # These two backgrounds are standalone assets, outside the HD originals archive.
    for name, filename in (("IntroBeach", "intro-beach.avif"), ("WidgetBeautyStratagem", "BeautyStratagem.avif")):
        image = resources / "Brand.xcassets" / (name + ".dataset") / filename
        require(image.is_file() and sizes.get(name) == image.stat().st_size,
                f"missing or mismatched background: {name}")
    print("PASS: onboarding and Widget backgrounds")
    require(len(names) == 2017 and {name for name in sizes if name.startswith("Comic-")} == names,
            "comic asset coverage")
    require({p.stem for p in root.glob("Comic-*.dataset")} == names, "extra or missing comic datasets")
    for name in names:
        folder = root / (name + ".dataset")
        file = folder / (name[6:] + ".avif")
        meta = json.loads((folder / "Contents.json").read_text())
        require([item["filename"] for item in meta["data"]] == [file.name], f"comic metadata: {name}")
        require({p.name for p in folder.iterdir() if not p.name.startswith(".")} == {file.name, "Contents.json"},
                f"stale files: {name}")
        width, height = avif_size(file)
        require(0 < width <= 1224 and height > 0 and sizes[name] == file.stat().st_size, name)
    print("PASS: 2017 AVIF comic panels, dataset references, width and compiled sizes")


def executable_bytes(bundle: Path, executable: str) -> bytes:
    # Xcode can put the implementation of either target in a debug dylib.
    binary = (bundle / executable).read_bytes()
    library = bundle / (executable + ".debug.dylib")
    return binary + library.read_bytes() if library.is_file() else binary


def verify_readings(cards: dict, path: Path) -> None:
    readings = json.loads(path.read_text(encoding="utf-8"))
    ids = {c["sourceID"] for c in cards.values()}
    require(len(ids) == 366 and set(readings) == ids, "expected one reading per quotation")
    seen = set()
    for card in cards.values():
        code = card["number"]
        quote = "".join(card["lines"])
        reading = readings[card["sourceID"]]
        require(reading["quoteHash"] == hashlib.sha256(quote.encode()).hexdigest()
                and reading["source"] == card["source"], f"quote or attribution changed: {code}")
        start, end = reading["span"]
        han = re.sub("[^一-鿿]", "", quote)
        require(reading["edition"] and reading["locator"] and reading["citation"] and start >= 1 and
                end - start + 1 == len(han), f"source location: {code}")
        require(not reading.get("legacyDraft"), f"unreviewed legacy draft: {code}")
        if "original" in reading:
            original = reading["original"]
            require(han in re.sub("[^一-鿿]", "", original["zh"]) and original["en"].strip(),
                    f"source excerpt does not cover quotation: {code}")
        for section in ("meaning", "modern", "example"):
            for lang in ("zh", "en"):
                value = reading[section][lang].strip()
                require(value and value != quote and not any(term in value for term in ("待补", "待校", "TODO")),
                        f"missing or placeholder {section}/{lang}: {code}")
                require(value not in seen, f"repeated text: {code}/{section}/{lang}")
                seen.add(value)
    print("PASS: 366 source-matched bilingual readings, all three sections, no legacy drafts")


def verify_comic_links(cards: dict, resources: Path) -> None:
    comic_path = resources / "Brand.xcassets/StrategyComics/StrategyIndex.dataset/index.json"
    comics = {p["id"]: p for p in json.loads(comic_path.read_text(encoding="utf-8"))}
    links = [card for card in cards.values() if card.get("comicID")]
    for card in links:
        page = comics.get(card["comicID"])
        require(page and page["panels"], f"missing comic destination: {card['number']}")
    print(f"PASS: {len(links)} optional comic links")


def verify_analytics(app, info, widget, app_binary, widget_binary, configuration):
    configs = list(app.rglob("GoogleService-Info.plist"))
    config = app / "GoogleService-Info.plist"
    release = configuration == "Release"
    require(configs == ([config] if release else []), f"{configuration} Firebase config placement")
    if release:
        service = plistlib.loads(config.read_bytes())
        require(service.get("BUNDLE_ID") == info["CFBundleIdentifier"], "Firebase Bundle ID mismatch")
        require(all(service.get(k) for k in ("GOOGLE_APP_ID", "PROJECT_ID", "API_KEY")), "incomplete Firebase config")
        # Short Swift strings can be inlined as machine instructions in optimized builds.
        for marker in (b"FIRAnalytics", b"purchase_restore_started", b"purchase_succeeded"):
            require(marker in app_binary, f"Release analytics missing {marker}")
    # SwiftPM can link SDK code in Debug. Only Release compiles the event call sites.
    require((b"logEventWithName:parameters:" in app_binary) == release, "unexpected analytics event path")
    for key in ("FIREBASE_ANALYTICS_COLLECTION_ENABLED", "FirebaseAutomaticScreenReportingEnabled",
                "GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED", "GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS",
                "GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED"):
        require(info.get(key) is False, f"expected {key} disabled before startup")
    require(not any(k.upper().startswith(("FIREBASE", "GOOGLE_ANALYTICS")) for k in widget),
            "unexpected Widget analytics settings")
    require(not any(marker in widget_binary for marker in (b"FirebaseAnalytics", b"FIRAnalytics", b"FIRApp")),
            "unexpected Widget analytics linkage")
    print(f"PASS: {configuration} analytics configuration, event linkage and Widget isolation")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--configuration", choices=("Debug", "Release"))
    parser.add_argument("--reference", type=Path, help="HD originals archive or a reference DailyArtwork directory")
    args = parser.parse_args()
    app = args.app.resolve()
    repo = Path(__file__).resolve().parents[2]
    resources = repo / "ios-client/Native/Resources"

    info = plistlib.loads((app / "Info.plist").read_bytes())
    require(info["CFBundleIdentifier"] == "com.ideaboxapps.suntzudaily", "App Bundle ID")
    require(info["CFBundleURLTypes"] == [{
        "CFBundleTypeRole": "Viewer", "CFBundleURLName": "com.ideaboxapps.suntzudaily.date",
        "CFBundleURLSchemes": ["suntzudaily"]
    }], "date route")
    widgets = list((app / "PlugIns").glob("*.appex"))
    require(len(widgets) == 1, "expected one iOS Widget")
    widget = plistlib.loads((widgets[0] / "Info.plist").read_bytes())
    require(widget["CFBundleIdentifier"] == "com.ideaboxapps.suntzudaily.widgets", "Widget Bundle ID")
    for key in ("CFBundleShortVersionString", "CFBundleVersion"):
        require(info[key] == widget[key], f"App/Widget {key} mismatch")
    configuration = args.configuration or app.parent.name.split("-")[0]
    require(configuration in ("Debug", "Release"), "pass --configuration Debug or Release for a relocated app")
    for bundle, metadata in ((app, info), (widgets[0], widget)):
        require(metadata["CFBundleDevelopmentRegion"] == "en", "development language")
        for lang, name in (("zh-Hans", "孙子兵法日历"), ("zh-Hant", "孫子兵法日曆"), ("en", "Sun Tzu Daily")):
            strings = plistlib.loads((bundle / f"{lang}.lproj/InfoPlist.strings").read_bytes())
            require(strings.get("CFBundleDisplayName") == name, f"{bundle.name} display name in {lang}")
    entitlements = plistlib.loads((repo / "ios-client/Native/Configuration/Shared.entitlements").read_bytes())
    require(entitlements.get("com.apple.security.application-groups") ==
            ["group.com.ideaboxapps.suntzudaily"], "App Group entitlement")
    app_binary = executable_bytes(app, info["CFBundleExecutable"])
    widget_binary = executable_bytes(widgets[0], widget["CFBundleExecutable"])
    verify_analytics(app, info, widget, app_binary, widget_binary, configuration)
    require(b"com.ideaboxapps.suntzudaily.fullaccess" in app_binary, "IAP Product ID missing from App binary")
    for binary in (app_binary, widget_binary):
        for kind in (b"SunTzuDaily.Desktop", b"SunTzuDaily.LockScreen"):
            require(kind in binary, f"Widget kind missing: {kind}")
        require(b"group.com.ideaboxapps.suntzudaily" in binary, "App Group missing from executable")

    content = app / "DailyArtwork"
    for name in ("calendar.sqlite3", "poems-en.json", "title-colors.json"):
        require(not any(app.rglob(name)), f"retired calendar resource: {name}")
    expected = {"StrategyPortraits/index.json", "StrategyPortraits/readings.json"}
    cards = json.loads((content / "StrategyPortraits/index.json").read_text(encoding="utf-8"))
    lookup = {(row["month"], row["day"]): key for key, row in cards.items()}
    require(len(cards) == len(lookup) == 366, "366 unique month/day records")
    verify_readings(cards, content / "StrategyPortraits/readings.json")
    verify_comic_links(cards, resources)
    quotes = set()
    quotes_en = set()
    images = set()
    for (month, day), key in lookup.items():
        number = f"Q{date(2028, month, day).timetuple().tm_yday:03}"
        record = cards[key]
        require(number == key == record["number"], f"unexpected date mapping for {key}")
        rel = f"StrategyPortraits/{number}-V.avif"
        expected.add(rel)
        require((content / rel).is_file(), rel)
        require(avif_size(content / rel) == (record["width"], record["height"]), f"AVIF size: {key}")
        require(digest(content / rel).hex() == record["avifSHA256"], f"portrait bytes: {key}")
        images.add(record["avifSHA256"])
        require(all(record.get(k) for k in ("sourceID", "title", "book", "source", "lines", "quoteEn", "sourceEn", "titleEn")), key)
        require(not re.search("[\u4e00-\u9fff]", record["quoteEn"] + record["sourceEn"] + record["titleEn"]), f"CJK in English portrait metadata: {key}")
        require(record["quoteEn"].strip().lower() not in quotes_en, f"duplicate English quote: {key}")
        quotes_en.add(record["quoteEn"].strip().lower())
        require(all(record[k] in ("left", "right") for k in ("align", "titleAlign", "wallAlign")), key)
        require(all(0 <= record[k] <= 1 for k in ("topWash", "bottomShade", "wallShade", "lift", "wallInset"))
                and abs(record["cropBias"]) <= 0.5 and record["font"] > 0, f"layout: {key}")
        quote = re.sub("[^一-鿿]", "", "".join(record["lines"]))
        require(quote and not any(quote in other or other in quote for other in quotes), f"split/repeated: {key}")
        quotes.add(quote)
    require(len(images) == 366, "duplicate portrait")
    require("共敌不如分敌敌阳不如敌阴" in quotes, "missing complete 围魏救赵 quote")
    print("PASS: 366 unique strategy portraits, full quotations, layouts and leap-calendar mapping")
    actual = {str(p.relative_to(content)) for p in content.rglob("*") if p.is_file()}
    require(actual == expected, "artwork file coverage or stale bundled assets")
    require(len(list(app.rglob("*.avif"))) == 366, "unexpected duplicate AVIF resources")
    require(not list(app.rglob("id??????.jpg")), "legacy JPEG in app or widget")
    verify_catalog(app, resources)
    references = [resources / "DailyArtwork"]
    if args.reference and (args.reference / "index.tsv").is_file():
        with (args.reference / "index.tsv").open(encoding="utf-8", newline="") as handle:
            originals = list(csv.DictReader(handle, delimiter="\t"))
        portraits = set((resources / "DailyArtwork/StrategyPortraits").rglob("*.avif"))
        comics = set((resources / "Brand.xcassets/StrategyComics").rglob("*.avif"))
        require(len(originals) == 2383 and len(portraits) == 366 and len(comics) == 2017
                and {repo / row["app_avif"] for row in originals} == portraits | comics,
                "incomplete original / AVIF mapping")
        for row in originals:
            avif = repo / row["app_avif"]
            portrait = avif.parent.name == "StrategyPortraits"
            folder = "StrategyPortraits" if portrait else "StrategyComics"
            source = Path(folder) / avif.with_suffix(".png" if portrait else ".jpg").name
            require(str(source) == row["original"], f"original path: {source}")
            require(digest(args.reference / source).hex() == row["sha256"] and
                    digest(avif).hex() == row["avif_sha256"], f"image pair: {source}")
        print("PASS: 2383 archived originals and their AVIF counterparts")
    elif args.reference:
        references.append(args.reference)
    for directory in references:
        paths = {str(p.relative_to(directory)) for p in directory.rglob("*") if p.is_file() and p.name != ".DS_Store"}
        if directory != references[0] and "portraits/layout.json" in paths:
            # An optional pre-AVIF backup contains different image formats and retired placeholders.
            original = directory / "StrategyPortraits"
            require(original.is_dir(), "reference must contain strategy portraits")
            for record in cards.values():
                png = original / (record["number"] + "-V.png")
                require(digest(png).hex() == record["sha256"], f"source PNG: {png}")
            continue
        require(paths == expected, f"file set mismatch in {directory}")
        for rel in sorted(expected):
            require(digest(content / rel) == digest(directory / rel), f"SHA-256 mismatch: {directory / rel}")
    print(f"PASS: {len(expected)} bundled artwork files match the project, reference checks passed")
    for year in (2027, 2028, 2100):
        day = date(year, 1, 1)
        while day.year == year:
            md = (day.month, day.day)
            ordinal = day.replace(year=2028).timetuple().tm_yday
            require(lookup.get(md) == f"Q{ordinal:03}", str(day))
            day += timedelta(days=1)
    require(not (app / "OnboardingPreview").exists(), "legacy onboarding art")
    print("PASS: 366 strategy IDs and portraits, all calendar dates in 2027, 2028 and 2100")

    for directory in ("Theme/fonts", "Theme/licenses", "Legal"):
        for file in (resources / directory).iterdir():
            if file.is_file():
                bundled = (app / "Legal" if directory == "Legal" else app) / file.name
                require(bundled.is_file() and digest(bundled) == digest(file), f"mismatch: {file.name}")
    print("PASS: bundled fonts, independent App/Widget/Group/IAP identifiers")
    print("Scope: package integrity only; not content rights, visual approval, Sandbox purchase or App Review.")


if __name__ == "__main__":
    main()
