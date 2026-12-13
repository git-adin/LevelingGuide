"""Compare the guide's quest links with an installed ForeverDB snapshot."""

import argparse
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / ".tools"))
from lupa.lua51 import LuaRuntime

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("foreverdb", type=Path)
    args = parser.parse_args()
    lua = LuaRuntime()
    database = lua.table()
    for name in ("QuestClassic", "QuestForever", "QuestQuestie"):
        source = args.foreverdb / "Data" / f"{name}.lua"
        lua.execute(source.read_text(encoding="utf-8-sig"), "ForeverDB", database)
    guide = lua.table()
    for name in ("Route", "Starts", "Alliance", "ForeverZones", "ForeverQuests", "Preference", "Routes"):
        lua.execute((ROOT / "LevelingGuide" / f"{name}.lua").read_text(encoding="utf-8-sig"),
                    "LevelingGuide", guide)
    count = 0
    errors = set()
    indexed = 0
    for zone, rows in guide.foreverQuests.items():
        seen = set()
        for row in rows.values():
            fields = (database.qfQuests[row.id] or "").split("|")
            if len(fields) < 8 or fields[7] != "1" or row.id in seen or database.qfRemoved[row.id]:
                errors.add(f"{zone}: invalid Forever-added quest {row.id}")
            seen.add(row.id)
            indexed += 1
    for zone in ("Riverglades", "Mount Hyjal"):
        if not guide.foreverQuests[zone] or not len(guide.foreverQuests[zone]):
            errors.add(f"{zone}: no Forever-added quests")
    factions = {1:"Alliance", 2:"Horde", 3:"Alliance", 4:"Alliance", 5:"Horde",
                6:"Horde", 7:"Alliance", 8:"Horde", 95:"Alliance", 96:"Horde"}
    for race, faction in factions.items():
        steps = list(guide.routeFor(race, faction).values())
        steps.extend(step for step in guide.routeFor(race, faction, True, "b").values() if step.regionalMap)
        for step in steps:
            for quest in (step.quests or {}).values():
                forever = (database.qfQuests[quest.id] or "").split("|")
                classic = (database.qcQuests[quest.id] or "").split("|")
                questie = (database.qqQuests[quest.id] or "").split("|")
                title = forever[0] or questie[0] or classic[0]
                label = f"{step.id}: {quest.id}"
                if title != quest.title:
                    errors.add(f"{label}: {quest.title!r}, database {title!r}")
                side = (forever[10] if len(forever) > 10 else "") or (classic[3] if len(classic) > 3 else "")
                if side in {"a", "h"} and side != faction[0].lower():
                    errors.add(f"{label} unavailable for {faction}")
                bit = 256 if race == 95 else 512 if race == 96 else 1 << (race - 1)
                if len(questie) > 9 and "r" in questie[9] and questie[3]:
                    mask = int(questie[3])
                    if mask and not mask & bit:
                        errors.add(f"{label} has a race restriction excluding {race}")
                if database.qfRemoved is not None and database.qfRemoved[quest.id]:
                    errors.add(f"{label} is recorded as unavailable")
                count += 1
    if errors or not count:
        raise SystemExit("\n".join(sorted(errors)) or "No quest links found")
    print(f"Verified {count} route quest links across {len(factions)} playable starts "
          f"and {indexed} zone quest entries.")


if __name__ == "__main__":
    main()
