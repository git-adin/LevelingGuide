# Leveling Guide

Leveling Guide selects an outdoor leveling route using your character's race and faction. Humans start in Northshire, dwarves and gnomes in Coldridge Valley, night elves in Shadowglen, orcs and trolls in the Valley of Trials, undead in Deathknell, tauren in Camp Narache, and both Skyborne in Thendal Grove on Zephras Isle. The guide then follows your faction's quest hubs and optional dungeon visits through level 60.

## Install and play

Extract the ZIP into `_forever_/Interface/AddOns/`. Enable **Leveling Guide** at character selection. Type `/levelingguide` to show or hide the panel. The old `/skyguide` command also works.

**Upgrading from SkyborneGuide on another installation:** Close the game, disable the old addon, and copy each character's `WTF/Account/<account>/<realm>/<character>/SavedVariables/SkyborneGuide.lua` to `LevelingGuide.lua` in the same directory if that destination does not exist. Keep the original as a backup. On first login the new addon imports matching Horde stops and deferred dungeons. Alliance characters start on their own faction's route at the appropriate level.

Read each stop before leaving town. Its suggested level tells you when to consider the trip. If a quest is unavailable, check your level, earlier quests, and whether you already turned it in. While looking for a party, continue the outdoor objectives. Defer a dungeon if you want to move on and revisit it when a party forms. Progress is saved separately for each character.

Use **Next** when you finish a stop and **Back** to review the preceding one. **Defer** saves a dungeon and continues the itinerary. **Revisit** cycles through your deferred dungeons. On a revisited dungeon, **Next** finishes that visit and returns to your saved place. **Defer** there returns you to that same place and keeps the dungeon available. Scroll within the panel to see longer quest lists.

## Route and quest sources

**Forever content is preferred by default.** Follow the Riverglades route from Rog'mar on Horde or Farholde Keep on Alliance. Krol'dok Stronghold is a group detour you can defer. Both factions visit Mount Hyjal in the final leveling stretch. Outdoor steps also show nearby-level Forever quests recorded for the step's zone. Complete an earlier quest to reveal linked follow-ups. A listed quest can still require an in-game condition the database does not record.

For Rot and Regret, the Vial of Earth Song Water comes from the Earth Song
Splash below the stone bridge near Rotgrip in Maraudon. The guide uses
Woodwyrd's coordinates for his objective and turn-in.
[AllTheThings Forever Maraudon data](https://github.com/DFortun81/AllTheThings/blob/fa731a8420effbdda349ccf3471b23710b409723/.contrib/.db/forever/dungeons%20%26%20raids/maraudon.lua)

Use `/levelingguide forever off` to return to the previous itinerary and hide the extra quest suggestions on this character. Use `/levelingguide forever on` to restore the preference.

The route is a curated itinerary. Level targets are estimates and actual progress depends on completed quests, kills, and time spent grouping. Quest checklists highlight selected quests. Game quest names and identifiers belong to Blizzard Entertainment.

Data from ForeverDB.net (https://foreverdb.net). Quest action locations and taxi measurements were refreshed from ForeverDB 0.81.1 (2026-12-02.0685ccf6), client build 1.60.1.71139. Its Classic quest records draw on the [CMaNGOS classic-db project](https://github.com/cmangos/classic-db). See also Blizzard's [Skyborne overview](https://news.blizzard.com/en-us/article/24302071/wow-forever-meet-the-new-skyborne) and [Forever dungeon guide](https://worldofwarcraft.blizzard.com/en-us/news/24301455/).

## Compact tracker

The tracker shows the next pickup, objective, or turn-in and groups compatible nearby actions when coordinates are available. Open **Details** for the full checklist and route directions. Use **Map** to open the primary action's map. The client places a waypoint where supported and the guide prints the coordinates. Quest-log events update the action and advance completed outdoor stops. Use **Next** to move on when a stop has optional or unavailable quests.

The guide uses proximity and known prerequisites to suggest clusters. Terrain, spawn times, and incomplete quest records can affect which clusters work best.

Drag the compass arrow to move it independently of the tracker. The remaining distance appears beneath it. Open **LG** on the minimap to show or hide the arrow, restore the tracker, or switch layouts. You can also toggle the arrow with `/levelingguide arrow`. When the destination is on another map, the tracker names the destination zone and **Details** shows the route notes.

### Tracker layouts

**Slim** shows the next action or a **Do here** stack with live objective counts. Use **Preview** to show or hide the upcoming stops within Slim. Click **Route** for the full checklist and directions or **Slim** to return to the compact layout. The guide remembers your choices per character.

Drag the bottom-right corner to resize. The guide remembers separate sizes for Slim and the expanded route. Use `/levelingguide opacity 68` for background opacity (0–100) and `/levelingguide text 12` for objective text size (10–22).

### Walking directions

The arrow follows available terrain waypoints and shows the estimated walking distance. When the terrain data has no path from your current position, use **Map** to see the destination. The walking engine and terrain data are from ForeverDB.net (https://foreverdb.net). See the included ForeverDB notices.

For longer trips, the guide compares walking, eligible scheduled transfers, and flights whose endpoints the client confirms you know. **Map** follows the current leg. Board or select the flight yourself and the guide resumes toward your quest after landing. If a cross-continent service is unverified or no route is available, use the directions under **Route** to travel manually. You can disable transport planning from **LG** or open the same options with `/levelingguide settings`.

The arrow continues to update while the tracker is hidden. Use **LG** to restore either display or reset their positions.

### Resume from my quests

Choose **Resume from my quests** under **LG**, or type `/levelingguide resume`, to suggest an outdoor stop using active quests, ready turn-ins, and completed quests. New or invalid progress uses this check when the quest log arrives. Deferred dungeons stay available and an active dungeon visit keeps its place.

### Outdoor quest loops

The planner checks the full quest log, confirmed pickups, and available map evidence. It uses walking cost to add eligible stops along the way and keeps the resulting order while you move. **Preview** shows the planned sequence and any accepted quests whose locations are still unknown. Availability depends on what the client and bundled quest data can verify.

### A/B test build

Open **LG** on the minimap or type `/levelingguide settings` to choose a mode. The selection is saved per character. You can also use `/levelingguide mode current`, `/levelingguide mode a`, or `/levelingguide mode b`.

- **Current route** is the default and uses the existing guide behavior.
- **A · Committed hub loops** keeps the outdoor arrow pointed at the current stop while it remains actionable. Nearby activities are optional. Choose **Do nearby work** in **LG** to follow the suggestion, then **Return to pinned stop** to resume early. Completing the nearby activity also resumes the pinned stop.
- **B · Regional route** keeps Horde in the Barrens from levels 22–24 before Stonetalon. Alliance Humans stay in Redridge from levels 18–20 before Duskwood. The guide waits for the rejoin level, even if you finish the named quests early. Shadowfang Keep remains available from **Revisit** after the Horde rejoin. Other Alliance starts use the current itinerary. You can switch to **Current route** at any point to take the original branch.

### Playtest trace

Open **LG** and choose **Start playtest trace**, or type `/levelingguide trace start`. The trace timestamps guide targets, navigation changes, route decisions, quest-log progress, quest turn-ins, maps, and level and XP checkpoints. Recording starts off. If you leave it on, it resumes at your next login or `/reload`.

Click **Note** on the tracker or type `/lgn` to open a quick note box. Press **Enter** or click **Log note** to save it. The tracker briefly shows **Logged**, and chat confirms the event number. You can also type `/lgn <text>` to log it directly or use **LG → Add playtest note** while the tracker is hidden. Notes can be added when recording is stopped and are kept with the same trace.

Choose **Stop playtest trace** or type `/levelingguide trace stop` when finished. Choose **Copy playtest trace** or type `/levelingguide trace` to view it, then use **Ctrl+A** and **Ctrl+C** to copy it. The last 1,200 events are kept locally per character. After logging out or reloading, the same trace is in the `playTrace` field of that character's `SavedVariables/LevelingGuide.lua`. The guide records coarse in-game positions alongside decisions and only includes free-form text when you add a note. It keeps no continuous movement history and sends no trace data anywhere.

In the minimap **LG** menu, turn on **Dungeon reminders** to see upcoming dungeon prep while questing. **Show prep** opens the dungeon branch and saves your outdoor stop. **Keep questing** dismisses the reminder or leaves a selected dungeon branch. For a selected dungeon with accepted quests, **Run with current quests** lets you start before finishing all available prep.
