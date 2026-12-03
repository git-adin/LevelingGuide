#!/usr/bin/env python3
"""Build LevelingGuide's optional Forever-added outdoor quest index.

Source: the installed ForeverDB Companion data (QuestForever.lua and
QuestGuide.lua), credited under GPL-3.0 section 7(b). Run with
  python tools/build_forever_quests.py
or pass --data-dir to another ForeverDB Data directory.
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DATA = Path(r"E:\World of Warcraft\_forever_\Interface\AddOns\ForeverDB\Data")
OUTPUT = ROOT / "LevelingGuide" / "ForeverQuests.lua"

# Outdoor zones covered by the present Alliance and Horde route modules. The
# two Forever-only areas are included as optional zone preferences as well.
ZONES = {
    "Ashenvale", "Arathi Highlands", "Badlands", "Blasted Lands", "Darkshore",
    "Desolace", "Dun Morogh", "Durotar", "Dustwallow Marsh", "Eastern Plaguelands",
    "Duskwood", "Elwynn Forest", "Feralas", "Felwood", "Hillsbrad Foothills", "Loch Modan",
    "Moonglade", "Mulgore", "Redridge Mountains", "Searing Gorge", "Silithus",
    "Silverpine Forest", "Stonetalon Mountains", "Stranglethorn Vale", "Swamp of Sorrows",
    "Tanaris", "Teldrassil", "The Barrens", "The Hinterlands", "Thousand Needles",
    "Tirisfal Glades", "Un'Goro Crater", "Western Plaguelands", "Westfall",
    "Wetlands", "Winterspring", "Riverglades", "Mount Hyjal", "Zephras Isle",
}


def lua_unquote(value: str) -> str:
    # Decode Lua escapes without round-tripping Unicode text through a legacy
    # code page (titles may contain non-ASCII characters).
    escapes = {'"': '"', "\\": "\\", "n": "\n", "r": "\r", "t": "\t"}
    return re.sub(r'\\(["\\nrt])', lambda m: escapes[m.group(1)], value)


def parse(data_dir: Path) -> dict[str, list[dict[str, object]]]:
    quests_text = (data_dir / "QuestForever.lua").read_text(encoding="utf-8")
    guide_text = (data_dir / "QuestGuide.lua").read_text(encoding="utf-8")
    questie_text = (data_dir / "QuestQuestie.lua").read_text(encoding="utf-8")
    classic_text = (data_dir / "QuestClassic.lua").read_text(encoding="utf-8")
    dungeons_text = (data_dir / "Dungeons.lua").read_text(encoding="utf-8")
    zones_text = guide_text.split("ns.qgS = {", 1)[1].split("}", 1)[0]
    zone_names = [lua_unquote(s) for s in re.findall(r'"((?:\\.|[^"\\])*)"', zones_text)]
    guide_block = guide_text.split("ns.qgQuests = {", 1)[1].split("\n}", 1)[0]
    guide = {}
    for match in re.finditer(r'^\[(\d+)\]="((?:\\.|[^"\\])*)"', guide_block, re.M):
        fields = lua_unquote(match.group(2)).split("|")
        try:
            zi = int(fields[0])
            if 0 < zi <= len(zone_names):
                guide[int(match.group(1))] = zone_names[zi - 1]
        except (ValueError, IndexError):
            continue

    removed_block = quests_text.split("ns.qfRemoved = {", 1)[1].split("\n}", 1)[0]
    removed = {int(x) for x in re.findall(r'^\[(\d+)\]=', removed_block, re.M)}
    qq_block = questie_text.split("ns.qqQuests = {", 1)[1].split("\n}", 1)[0]
    qq: dict[int, list[str]] = {}
    for match in re.finditer(r'^\[(\d+)\]="((?:\\.|[^"\\])*)"', qq_block, re.M):
        qq[int(match.group(1))] = lua_unquote(match.group(2)).split("|")
    qc_block = classic_text.split("ns.qcQuests = {", 1)[1].split("\n}", 1)[0]
    qc: dict[int, list[str]] = {}
    for match in re.finditer(r'^\[(\d+)\]="((?:\\.|[^"\\])*)"', qc_block, re.M):
        qc[int(match.group(1))] = lua_unquote(match.group(2)).split("|")
    dungeon_quests: set[int] = set()
    for line in dungeons_text.splitlines():
        if 'kind="dungeon"' not in line:
            continue
        qm = re.search(r',q="([^"]*)"', line)
        if qm:
            dungeon_quests.update(int(x) for x in qm.group(1).split() if x.isdigit())

    block = quests_text.split("ns.qfQuests = {", 1)[1].split("\n}", 1)[0]
    result: dict[str, list[dict[str, object]]] = {}
    for match in re.finditer(r'^\[(\d+)\]="((?:\\.|[^"\\])*)"', block, re.M):
        quest_id = int(match.group(1))
        fields = lua_unquote(match.group(2)).split("|")
        if len(fields) < 13 or fields[7] != "1" or quest_id in removed or quest_id in dungeon_quests:
            continue
        if quest_id in {94968, 94982, 94983, 94984, 94975, 94972}:
            continue
        if re.search(r"\b(?:in|within|from) Krol'dok Stronghold\b", fields[3], re.I):
            continue
        zone = guide.get(quest_id)
        if zone not in ZONES:
            continue
        qfields = qq.get(quest_id, [])
        title = fields[0].strip() or (qfields[0].strip() if qfields else "")
        # Missing/placeholder titles cannot produce useful route suggestions.
        if not title or title.startswith("("):
            continue
        try:
            level = int(fields[1])
        except ValueError:
            continue
        side = fields[10] if fields[10] in ("a", "h") else ""
        if not side and len(qfields) > 10 and qfields[10] in ("a", "h"):
            side = qfields[10]
        row: dict[str, object] = {"id": quest_id, "title": title, "level": level, "side": side}
        min_level = 0
        for candidate in (fields[2], qfields[2] if len(qfields) > 2 else "",
                          qc.get(quest_id, ["", "", ""])[2]):
            if candidate.isdigit() and int(candidate) > 0:
                min_level = int(candidate)
                break
        if min_level:
            row["minLevel"] = min_level
        class_mask = fields[12] if fields[12].isdigit() and int(fields[12]) else (
            qfields[8] if len(qfields) > 8 and qfields[8].isdigit() else "")
        if class_mask:
            row["classes"] = int(class_mask)
        # QuestieDB supplies race masks, including Forever's added races.
        if len(qfields) > 3 and qfields[3].isdigit() and int(qfields[3]):
            row["races"] = int(qfields[3])
        if fields[8].isdigit() and int(fields[8]) > 0:
            row["prev"] = int(fields[8])
        result.setdefault(zone, []).append(row)
    return {zone: sorted(rows, key=lambda row: (row["level"], row["id"]))
            for zone, rows in sorted(result.items())}


def lua_string(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def render(data: dict[str, list[dict[str, object]]]) -> str:
    out = ["-- Data: ForeverDB.net (https://foreverdb.net), ForeverDB Companion build data.",
           "-- Reuse requires this credit; ForeverDB is GPL-3.0, section 7(b).",
           "-- Generated by tools/build_forever_quests.py. Do not edit by hand.",
           "local _, ns = ...", "", "ns.foreverQuests = {"]
    for zone, rows in data.items():
        out.append(f"    [{lua_string(zone)}] = {{")
        for row in rows:
            attrs = [f"id = {row['id']}", f"title = {lua_string(str(row['title']))}",
                     f"level = {row['level']}", f"side = {lua_string(str(row['side']))}"]
            for key in ("minLevel", "races", "classes", "prev"):
                if key in row:
                    attrs.append(f"{key} = {row[key]}")
            out.append("        { " + ", ".join(attrs) + " },")
        out.append("    },")
    out.extend(["}", ""])
    return "\n".join(out)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, default=DEFAULT_DATA,
                        help="ForeverDB Data directory (defaults to the installed Forever client)")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    data = parse(args.data_dir)
    if args.output.is_file():
        # An empty source field means unknown. Keep the previous index's
        # faction for that quest unless the new source gives an explicit side.
        prior = args.output.read_text(encoding="utf-8")
        known_sides = dict(re.findall(
            r'^\s*\{ id = (\d+), title = "(?:\\.|[^"\\])*", level = -?\d+, side = "([ah])"',
            prior, re.M,
        ))
        for rows in data.values():
            for row in rows:
                if not row["side"]:
                    row["side"] = known_sides.get(str(row["id"]), "")
    payload = render(data)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(payload, encoding="utf-8", newline="\n")
    count = sum(len(rows) for rows in data.values())
    print(f"Wrote {args.output} ({count} quests)")


if __name__ == "__main__":
    main()
