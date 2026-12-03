# LevelingGuide

A race-aware, faction-specific 1–60 quest and dungeon guide for WoW Forever. Each character begins in their racial starting area and can continue solo when a dungeon group is unavailable.

[Download LevelingGuide.zip](https://github.com/git-adin/LevelingGuide/releases/latest/download/LevelingGuide.zip)

## Install

Build or extract `dist/LevelingGuide.zip` and follow the [player guide](LevelingGuide/README.md).

## Develop

From the repository root, run the offline behavior and package checks with Python 3.12:

```text
python -m pip install --target .tools -r tests/requirements.txt
python tests/test_addon.py
python tests/test_package.py
python tools/package.py
```

To verify the route's quest IDs, titles, faction, and availability flags against a local ForeverDB snapshot, run `python tests/check_route_database.py "<WoW installation>/_forever_/Interface/AddOns/ForeverDB"`.

The build outputs the stable ZIP, a versioned ZIP, and checksums under `dist/`. For a release, update the TOC version and `.github/RELEASE_NOTES.md`, then tag the release commit with the matching version prefixed by `v`.

Rebuild the outdoor quest index after a ForeverDB update with `python tools/build_forever_quests.py --data-dir "<WoW installation>/_forever_/Interface/AddOns/ForeverDB/Data"`. Regeneration retains a quest's previous faction when both current inputs omit it. Run the route database check before packaging.
