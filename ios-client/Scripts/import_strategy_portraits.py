"""Refresh card metadata using verified AVIFs. Never copy source PNGs into the app."""
import argparse
from datetime import date, timedelta
from hashlib import sha256
import json
from pathlib import Path
import re

REPO = Path(__file__).resolve().parents[2]
RESOURCES = REPO / "ios-client/Native/Resources"
ART = RESOURCES / "DailyArtwork"
TARGET = ART / "StrategyPortraits"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def han(text):
    return re.sub("[^一-鿿]", "", text)


def english_fields(previous, row):
    # The artwork archive has no translations. Match the passage, not its calendar slot.
    card = previous.get(row["sourceID"])
    if (not card or "".join(card["lines"]) != row["quote"] or
            card["source"] != row["source"] or card["title"] != row["layout"]["title"]):
        raise ValueError(f"Missing or outdated English mapping for {row['number']} ({row['sourceID']})")
    fields = {key: card.get(key) for key in ("quoteEn", "sourceEn", "titleEn")}
    for key, text in fields.items():
        if not isinstance(text, str) or not text.strip() or han(text):
            raise ValueError(f"Invalid {key} for {row['number']}")
    return fields


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, nargs="?",
                        default=REPO.parent / "SunTzuDaily-Content/16-全年竖图制作")
    parser.add_argument("--avif-archive", type=Path,
                        help="Approved AVIF export containing manifest.json and DailyArtwork/StrategyPortraits")
    args = parser.parse_args()
    archive = args.archive.resolve()
    current = read(TARGET / "index.json")
    previous = {card["sourceID"]: card for card in current.values()}
    if len(previous) != len(current) or len(current) != 366:
        raise ValueError("Expected 366 unique source IDs in the bilingual index")
    if args.avif_archive:
        exports = read(args.avif_archive / "manifest.json")["files"]
        hashes = {r["id"]: (r["sourceSHA256"], r["sha256"]) for r in exports if r["kind"] == "art"}
        encoded = args.avif_archive / "DailyArtwork/StrategyPortraits"
    else:
        hashes = {key: (r["sha256"], r["avifSHA256"]) for key, r in current.items()}
        encoded = TARGET
    if len(hashes) != 366:
        raise ValueError("Expected 366 verified PNG/AVIF pairs")
    rows = read(archive / "共图清单.json")
    quotes = read(archive.parent / "11-今日金句366-v2/金句索引.json")
    comics = {p["id"]: p for p in read(RESOURCES / "Brand.xcassets/StrategyComics/StrategyIndex.dataset/index.json")}
    if not len(rows) == len(quotes) == 366:
        raise ValueError("Expected 366 dates, portraits and passages")
    cards, files = {}, []
    for i, (row, quote) in enumerate(zip(rows, quotes)):
        # Keep the reviewed leap calendar's month/day, including March in common years.
        day = date(2028, 1, 1) + timedelta(days=i)
        number = f"Q{i + 1:03}"
        layout = row["layout"]
        image = row["image"]
        src = (archive / image["path"]).resolve()
        if (row["number"] != number or quote["number"] != number or
                row["sourceID"] != quote["id"] or row["quote"] != quote["q"] or
                row["source"] != quote["ref"] or "".join(layout["lines"]) != row["quote"] or
                row["assetKey"] != number + "-V" or src.name != number + "-V.png" or
                not src.is_relative_to(archive.parent) or
                sha256(src.read_bytes()).hexdigest() != image["sha256"] or layout["hash"] != image["sha256"]):
            raise ValueError(f"Invalid source or layout for {number}")
        # The old calendar's date and short comic caption are not sources of daily text.
        matches = [comics[k] for k in row["relatedPages"]
                   if han(row["quote"]) in han((comics[k].get("original") or {}).get("zh", ""))]
        exact = next((p for p in matches if han(p["quote"]["zh"]) == han(row["quote"])), None)
        page = exact or (matches[0] if matches else None)
        fields = ("title", "lines", "font", "topWash", "bottomShade", "cropBias",
                  "align", "titleAlign", "lift", "wallInset")
        cards[number] = {
            "month": day.month, "day": day.day,
            "number": number, "sourceID": row["sourceID"], "book": row["book"], "source": row["source"],
            "topic": row["topic"], "kind": row["kind"], "scene": row["scene"] if number != "Q248"
            else "新兵垂首抱弓，远处同袍列队练射",
            "passage": quote["head"].removeprefix("所注位置　") if quote["head"].startswith("所注位置　") else None,
            "comicID": page["id"] if page else None,
            "sha256": image["sha256"], "width": image["width"], "height": image["height"],
            **{field: layout[field] for field in fields},
            "wallAlign": layout.get("wallAlign", layout["align"]),
            "wallShade": layout.get("wallShade", layout["bottomShade"]),
        }
        avif = encoded / (number + "-V.avif")
        data = avif.read_bytes()
        digest = sha256(data).hexdigest()
        if data[4:12] != b"ftypavif" or hashes.get(number) != (image["sha256"], digest):
            raise ValueError(f"Missing or mismatched AVIF export for {number}")
        cards[number]["avifSHA256"] = digest
        cards[number].update(english_fields(previous, row))
        if args.avif_archive:
            files.append((avif, TARGET / avif.name))
    if len({v["sha256"] for v in cards.values()}) != 366 or len({han("".join(v["lines"])) for v in cards.values()}) != 366:
        raise ValueError("Repeated image or quote")
    if len({v["quoteEn"].strip().lower() for v in cards.values()}) != 366:
        raise ValueError("Repeated English quote")
    TARGET.mkdir(exist_ok=True)
    for src, dest in files:
        data = src.read_bytes()
        if not dest.exists() or dest.read_bytes() != data:
            dest.write_bytes(data)
    (TARGET / "index.json").write_text(json.dumps(cards, ensure_ascii=False, indent=2) + "\n")
    print(f"Verified {len(cards)} AVIFs, {sum(bool(v['comicID']) for v in cards.values())} comic links")


if __name__ == "__main__":
    main()
