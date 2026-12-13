"""Generate quest action locations and prerequisites from installed ForeverDB."""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / ".tools"))
from lupa.lua51 import LuaRuntime

# Player-verified farming spots take precedence over broad quest map points.
YETI_CAVE = (1452, 0.684, 0.428)
HYJAL_BONE_FIELD = (2482, 0.256, 0.514)
OBJECTIVE_OVERRIDES = {
    3783: YETI_CAVE, 93406: YETI_CAVE,
    96957: HYJAL_BONE_FIELD, 90865: HYJAL_BONE_FIELD,
    92317: HYJAL_BONE_FIELD,
    93952: (2482, 0.307, 0.687),  # Deadwood Den Guardian, Malorne's Retreat
}
LOCAL_COVERAGE = {95026: (HYJAL_BONE_FIELD,), 92449: (HYJAL_BONE_FIELD,),
                  # East spawn and the southern highlighted pocket in Malorne's Retreat.
                  93952: ((2482, 0.380, 0.680), (2482, 0.332, 0.819))}
OBJECTIVE_NEAR_TURNIN = {96931}  # Crow Effigy approach, near Jereman
PREREQUISITE_OVERRIDES = {96991: 96979}  # Sacred Refreshment unlocks Trail Assist.
ALL_PREREQUISITE_OVERRIDES = {
    94483: (93786, 93787),  # Krom'rosh's two Meadowsbrook quests.
    94672: (94483,),  # Tran'gul's Sunnyglade pickups follow Krom'rosh's patrol.
    94680: (94483,),
    92422: (356, 99156),
    95216: (451,),
    95248: (92592, 94782, 95026),
}


def best_cluster(points, anchor):
    """Choose a recorded point within the most concentrated group."""
    unique = list(dict.fromkeys(points))
    def distance(a, b):
        if not b or a[0] != b[0]:
            return float("inf")
        return (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2

    def rank(candidate):
        neighbors = [distance(candidate, point) for point in unique]
        nearby = [value for value in neighbors if value <= 0.045 ** 2]
        return -len(nearby), sum(nearby), distance(candidate, anchor)

    return min(unique, key=rank, default=None)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("data", type=Path)
    parser.add_argument("--availability-policy", type=Path,
                        default=ROOT.parents[1] / "QuestLite" / "AvailabilityPolicy.lua")
    args = parser.parse_args()
    lua = LuaRuntime()
    db = lua.table()
    for name in ("QuestForever", "QuestClassic", "QuestQuestie", "QuestGuide", "Quests"):
        lua.execute((args.data / f"{name}.lua").read_bytes(), "ForeverDB", db)
    policy = lua.table()
    lua.execute(args.availability_policy.read_bytes(), "QuestLite", policy)
    new_quests = {row[1]: row for row in db.newQuests.values()}
    observed_names = {}
    for key, row in new_quests.items():
        record = db.qfQuests[key]
        if record and row[8]:
            ref = record.split("|")[4]
            if re.fullmatch(r"n\d+", ref):
                observed_names.setdefault(int(ref[1:]), set()).add(row[8])
    addon = ROOT / "LevelingGuide"
    ids = set()
    for path in addon.glob("*.lua"):
        if path.name != "QuestActionsData.lua":
            ids.update(map(int, re.findall(r"\bid\s*=\s*(\d+)", path.read_text(encoding="utf-8-sig"))))

    def fields(table, key, length):
        values = (table[key] or "").split("|")
        return values + [""] * max(0, length - len(values))

    links = {}
    for key in set(db.qfQuests.keys()) | set(db.qcQuests.keys()) | set(db.qgQuests.keys()):
        f, c, g = (fields(table, key, size) for table, size in
                   ((db.qfQuests, 9), (db.qcQuests, 16), (db.qgQuests, 16)))
        # Exclude ambiguous branches, alternatives and exclusive groups.
        if c[7] or c[8] not in ("", "0") or "p" in c[13] or db.qfRemoved[key]:
            continue
        guide_prev = re.fullmatch(r"(\d+)f?", g[11])
        previous = {int(value) for value in (f[8], c[6], guide_prev[1] if guide_prev else "")
                    if value.isdigit() and int(value)}
        previous = {parent for parent in previous
                    if str(key) not in fields(db.qcQuests, parent, 16)[15].split()}
        if len(previous) == 1:
            links[key] = previous.pop()
    links.update(PREREQUISITE_OVERRIDES)
    reachable = set(ids)
    while True:
        added = {key for key, prev in links.items() if prev in reachable} - reachable
        if not added:
            break
        reachable.update(added)

    def point(spots):
        match = re.search(r"(?<!\S)[a-z0-9]{5,8}(?!\S)", spots or "")
        if not match:
            return None
        token = match[0]
        map_id, coords = divmod(int(token, 36), 1_000_000)
        x, y = divmod(coords, 1000)
        if not map_id or not x or not y:
            return None
        return map_id, x / 1000, y / 1000

    def npc(ref):
        match = re.match(r"n(\d+)", ref)
        if not match:
            return None, None
        key = int(match[1])
        classic = (db.qcNpc[key] or "").split("|")
        names = observed_names.get(key, set())
        name = db.qfNpcNames[key] or classic[0] or (next(iter(names)) if len(names) == 1 else None)
        return name, point(db.qfNpcSpots[key] or (classic[1] if len(classic) > 1 else ""))

    def quote(value):
        return json.dumps(value, ensure_ascii=False)

    rows = ["-- Data: ForeverDB.net (https://foreverdb.net). See ForeverDB-NOTICE.txt.",
            "-- Generated by tools/build_quest_actions.py.", "local _, ns = ...", "ns.questActions = {"]
    location_ids = set(db.qfSeen.keys()) | set(db.qfPoi.keys()) | set(db.qfInfer.keys())
    handoffs = []
    quick_by_map = {}
    audit = {"pickups": 0, "with_location": 0, "with_giver": 0, "with_gate": 0}
    for key in sorted(reachable | location_ids | OBJECTIVE_OVERRIDES.keys()
                      | set(db.qfQuests.keys()) | set(db.qcQuests.keys())):
        f = (db.qfQuests[key] or "").split("|")
        c = (db.qcQuests[key] or "").split("|")
        q = (db.qqQuests[key] or "").split("|")
        f += [""] * (13 - len(f))
        c += [""] * (16 - len(c))
        q += [""] * (11 - len(q))
        source, start = npc(f[4] or q[4] or c[9])
        row = new_quests.get(key)
        source = source or (row[8] if row and row[8] and row[8] != "" else None)
        target, finish = npc(f[5] or q[5] or c[10])
        seen = db.qfSeen[key]
        poi = db.qfPoi[key]
        start = point(seen.s if seen else None) or point(poi.s if poi else None) or start
        if not start:
            if row and row[5] > 0 and row[6] > 0 and row[7] > 0:
                start = (row[5], row[6] / 100, row[7] / 100)
        finish = point(seen.e if seen else None) or point(poi.e if poi else None) or finish
        if key in (1486, 1487):
            # Cave quest givers share the Barrens entrance map pin.
            start = finish = (1413, 0.460, 0.357)
        if key == 852:
            source, start = "Regthar Deathgate", (1413, 0.453, 0.284)
        objective = OBJECTIVE_OVERRIDES.get(key)
        for record in (seen, poi, db.qfInfer[key]):
            if objective:
                break
            if record and record.o:
                for _, value in sorted(record.o.items()):
                    points = [p for token in value.split() if (p := point(token))]
                    objective = best_cluster(points, finish or start)
                    if objective:
                        break
        if not objective and key in OBJECTIVE_NEAR_TURNIN:
            objective = finish
        prev = str(links[key]) if key in links else f[8] if f[8].isdigit() and int(f[8]) else c[6]
        if key in PREREQUISITE_OVERRIDES:
            prev = str(PREREQUISITE_OVERRIDES[key])
        minimum = next((int(v) for v in (f[2], q[2], c[2]) if v.isdigit() and int(v)), 0)
        attrs = []
        for name, value in (("source", source), ("target", target)):
            if value:
                attrs.append(f"{name}={quote(value)}")
        for name, value in (("start", start), ("finish", finish), ("objective", objective)):
            if value:
                attrs.append(f"{name}={{{','.join(map(str, value))}}}")
        coverage = set(LOCAL_COVERAGE.get(key, ()))
        for record in (seen, poi):
            if record and record.o:
                for _, value in record.o.items():
                    coverage.update(p for token in value.split() if (p := point(token)))
        coverage.discard(objective)
        if coverage:
            points = ",".join("{" + ",".join(map(str, p)) + "}" for p in sorted(coverage))
            attrs.append(f"coverage={{{points}}}")
        indexed = {}
        # Observations and client quest-map data both identify the log objective number.
        # Inferred points lack that level of confidence.
        for record in (seen, poi):
            if record and record.o:
                for index, value in sorted(record.o.items()):
                    indexed.setdefault(index, []).extend(p for token in value.split() if (p := point(token)))
        if indexed:
            entries = []
            for index, points in sorted(indexed.items()):
                if not points:
                    continue
                representative = best_cluster(points, finish or start)
                ordered = list(dict.fromkeys([representative, *points]))
                coords = ",".join("{" + ",".join(map(str, p)) + "}" for p in ordered)
                entries.append(f"[{index}]={{{coords}}}")
            if entries:
                attrs.append("objectivePoints={" + ",".join(entries) + "}")
        override = OBJECTIVE_OVERRIDES.get(key)
        if override:
            attrs.append("objectiveOverride={" + ",".join(map(str, override)) + "}")
        if minimum:
            attrs.append(f"minimum={minimum}")
        if prev.isdigit() and int(prev):
            attrs.append(f"prev={prev}")
        for field, value, verified in (
                ("requiresAll", c[6], policy.chainPrerequisiteOverrides[key]),
                ("requiresAny", c[7], policy.chainAlternativeOverrides[key])):
            audited = bool(verified)
            if verified:
                value = " ".join(map(str, verified.values()))
            if field == "requiresAll" and key in ALL_PREREQUISITE_OVERRIDES:
                value = " ".join(map(str, ALL_PREREQUISITE_OVERRIDES[key]))
                audited = True
            prerequisites = re.split(r"[ ,]+", value.strip())
            if all(part.isdigit() and int(part) > 0 for part in prerequisites) and (
                    audited or len(prerequisites) > 1 or field == "requiresAny"):
                attrs.append(f"{field}={{{','.join(prerequisites)}}}")
        rep = re.fullmatch(r"(\d+):(-?\d+)(?::(-?\d+))?", c[14])
        if rep:
            attrs.append("rep={" + ",".join(value for value in rep.groups() if value is not None) + "}")
        elif policy.questReputationRequirements[key]:
            minimum_rep = policy.questReputationRequirements[key].minimum
            attrs.append(f"rep={{{minimum_rep[1]},{minimum_rep[2]}}}")
        item_gate = policy.questPickupItemRequirements[key]
        if item_gate:
            attrs.append("requiresItems={" + ",".join(map(str, item_gate.items.values())) + "}")
        title = f[0] or q[0] or c[0]
        level = next((int(value) for value in (f[1], c[1]) if value.isdigit() and int(value) > 0), 0)
        side = (f[10] or q[10] or c[3]).lower()
        # Recommend short, same-map handoffs with explicit talk/delivery text.
        # Objective location density cannot establish effort or drop rates.
        quick = (key not in ids and not db.qfRemoved[key] and title and 1 <= level <= 60
                 and source and start and finish and start[0] == finish[0]
                 and 0 < (start[1] - finish[1]) ** 2 + (start[2] - finish[2]) ** 2 <= 0.16 ** 2
                 and not objective and not c[11] and not q[6] and not c[13] and not c[7]
                 and c[8] in ("", "0") and side in ("", "a", "h")
                 and re.match(r"^(Speak (?:to|with)|Report to|Deliver)\b", f[3], re.I))
        if quick:
            races = int(q[3]) if q[3].isdigit() and "r" in q[9] else 0
            classes = int(c[4]) if c[4].isdigit() else 0
            quick_by_map.setdefault(start[0], []).append(
                f"    {{id={key},title={quote(title)},level={level},side={quote(side)},"
                f"races={races},classes={classes},quick=true,deliver=true}},")
        if key in ids:
            audit["pickups"] += 1
            audit["with_location"] += bool(start)
            audit["with_giver"] += bool(source)
            audit["with_gate"] += any(attr.startswith(("prev=", "requires", "rep=")) for attr in attrs)
        if key not in reachable and not quick:
            attrs = [attr for attr in attrs if attr.startswith(
                ("objective=", "objectivePoints=", "objectiveOverride=", "coverage=", "finish=", "target="))]
        if key == 93404:
            # Rot and Regret's Woodwyrd point belongs to objective 2.
            # The water is in Maraudon, so keep only objective-indexed points.
            attrs = [attr for attr in attrs if not attr.startswith(("objective=", "coverage="))]
        if key in (3783, 93406):
            attrs.append("radius=275")
        if key == 93952:
            attrs.append("radius=160")
        if key == 92011:
            # Rubble Rummage spans the Dae'gun ruins and their western approach.
            attrs.append("radius=525")
        if key in (92960, 95793, 96971, 97009):
            # Shared Dae'gun objective area observed in the player's minimap.
            # This is tracker coverage, so it is kept separate from navigation pins.
            attrs.append("trackingArea={2482,0.59,0.34,525}")
        if key == 825:
            attrs = [attr for attr in attrs if not attr.startswith("minimum=")]
            attrs.append("minimum=7")
        if key == 95216:
            attrs = [attr for attr in attrs if not attr.startswith("minimum=")]
            attrs.append("minimum=18")
        if key == 93739:
            attrs.append("localObjectiveMaps={1454,1454,1456,1458}")
        if key == 96652:
            # The journal is not a confirmed quest offer.
            attrs = [attr for attr in attrs if not attr.startswith(("minimum=", "source="))]
            attrs[:0] = ["requiresLiveOffer=true", 'source="Lost Journal"']
            attrs.append("minimum=5")
        if key == 899:
            # The 60 tusks are optional work while passing quillboar camps.
            attrs.insert(0, "passiveObjectives={[1]=true}")
        if key == 95261:
            # Beast Entrails drop across Riverglades. Mushrooms have their own stops.
            attrs.append("passiveObjectives={[1]=true}")
        if attrs:
            rows.append(f"    [{key}]={{{', '.join(attrs)}}},")
        if key in reachable and key in links and title and (start or finish or objective):
            # Acceptance is authoritative for generated links. Their source
            # records can omit additional offer restrictions.
            handoffs.append(f"    {{id={key}, prev={links[key]}, title={quote(title)}}},")
    quick_rows = []
    for map_id, quests in sorted(quick_by_map.items()):
        quick_rows.extend([f"  [{map_id}]={{", *quests, "  },"])
    payload = [*rows, "}", "ns.recordedHandoffs = {", *handoffs, "}",
               "ns.quickQuestsByMap = {", *quick_rows, "}", ""]
    (addon / "QuestActionsData.lua").write_text("\n".join(payload), encoding="utf-8")
    print("Pickup audit:", ", ".join(f"{name}={value}" for name, value in audit.items()))
    print(f"Quick handoffs: {sum(map(len, quick_by_map.values()))} across {len(quick_by_map)} maps")


if __name__ == "__main__":
    main()
