# LevelingGuide transport, catch-up, and compact UI

## Goal

Give players a short, readable next action, a movable navigation arrow, and convenient access to controls and XP pace. Choose usable travel across walking, known flight paths, and scheduled transports. Let an existing character resume from real quest progress. Use the offline 1–60 comparison to choose an algorithm and prioritize the release.

## Baseline and decisions

- Version 0.6.4 is the baseline. It includes the Mount Hyjal fix, visible XP/hr and next-level ETA in the slim layout, a detached draggable arrow with distance underneath, and a minimap menu for the arrow, tracker and layout. The arrow still follows the tracker when the whole tracker is hidden. Carry forward the existing per-level pace sample and per-character storage.
- Preserve the authored racial and faction routes, Forever preference, dungeon defer/revisit, existing progression and migration, and the quest loop's committed anchor and fallback. The arrow and map button consume the same navigation state. Position can advance terrain waypoints and travel handoffs. Quest log and turn-in evidence advance quest actions.
- Use Dijkstra over the small multimodal hub graph and the existing terrain A* for selected walking legs. Weight travel in seconds. Treat fare and safety as explicit eligibility constraints when selected. Retain a player's committed next action across ordinary movement and asynchronous refreshes.
- Keep the bounded insertion planner for normal local quest stops. Use exact three-quest ordering as an offline benchmark. Consider a bounded runtime lookahead only if event or field replays identify material cases and demonstrate it fits the current queue and frame budget. Avoid a global 1–60 search whose state would have to include quest prerequisites, live objectives, faction, level, travel unlocks, and group availability.
- Compare the proposed **Slim + preview**, **Quest stack**, and **Travel strip** mockups. The selected presentation should fit one glance and keep pace visible. Offer the other presentations as settings if the player selects multiple layouts for release. Keep the existing compact guide available through the layout transition.

## Acceptance criteria

- [ ] Travel recommends a reachable boarding point, station, or flight master and shows the current handoff and an estimate when available. Known taxi routes, boats, zeppelins, tram, portals, and lifts participate where source data supports them. On arrival, guidance resumes toward the same quest.
- [ ] Travel gating follows observed taxi discovery, direction, faction, configured fare and known requirements. Missing evidence, unavailable API, offgraph walking, and manual travel have a usable fallback.
- [ ] Anyone can choose a layout, read XP/hr and next-level ETA, use the minimap to open the guide and its options, hide the guide while continuing navigation, and hide and restore the arrow. The arrow moves independently and displays distance on the line beneath it. Positions and preferences survive relog.
- [ ] Catch-up uses completed and active quest IDs with the character's race, faction, level, and route preference. It recommends available work, retains meaningful accepted tasks, and preserves saved progress, manual navigation and optional dungeon state when evidence is incomplete.
- [ ] Normal TOC entry, simulated world events, fixtures, package, and Forever client smoke tests have direct evidence. The active plan records any still-unverified client behavior.

## Working context

- `Core.lua` owns `ADDON_LOADED`, `firstRelevantStep`, `statusFor`, `refreshGuide`, `itinerary`, `updatePace`, `walkDirection`, `navigate`, `applyLayout`, the event dispatcher, and `/levelingguide`. Inspect the current navigation update owner and tracker visibility handlers together so the detached arrow can update when the tracker is hidden.
- `Routes.lua` composes character routes and translates legacy cursors. `QuestEvidence.lua` and `QuestActions.lua` normalize live and curated quest inputs. `QuestLoop.lua` bounds directed local insertions. The existing `WalkGraph.lua` can use a single heuristic transfer through `pickLink`. Its `R.find` job queue already supports cancellation and time slices. `RouteMaps.lua` supplies existing endpoints and estimated scheduled-link wait and ride.
- Installed ForeverDB 0.80.0 supplies client-derived `Data/Travel.lua` and observed or estimated time inputs. `Trip.lua` and `FlightTimes.lua` describe its own API handling and demonstrate the same division between graph travel and walking. Treat that code as a reference for validating Forever APIs. A documented provider contract or a future public export may permit runtime integration. Otherwise package a minimal reproducible data subset with provenance and applicable GPL notices. Keep normal runtime functional without ForeverDB.
- Verify whether any bundled cross-transport endpoint is quest-gated, changed, one-way, or mislabeled before enabling it. In particular review each faction's Zephras departure and the Riverglades ferry. New unlock conditions must have client or licensed source evidence. A missing eligibility condition should produce a manual handoff for that service.
- The first transport implementation can use bounded terrain-backed connectors and minimum expected seconds on verified edges. Later independently measured statistics can refine walking and wait estimates without altering guide state.

## Work packets

### T1 — Transport graph and travel availability

Status is **Complete** for offline implementation. The worker owns `LevelingGuide/Transport.lua`, `LevelingGuide/TransportData.lua`, `tools/build_transport_inputs.py` if bundled data are needed, and `LevelingGuide/ForeverDB-NOTICE.txt` if evidence is incorporated. Initial context is AGENTS.md, the transport sections of `RouteMaps.lua` and `WalkGraph.lua`, and installed ForeverDB `Data/Travel.lua`, `Trip.lua`, and `FlightTimes.lua`.

1. Inventory the verified public sources or licensed data, classify directions, faction, access requirements, and coordinates, and reproducibly emit the smallest data needed. Preserve data build and license attribution. Use seconds for transit, expected wait, boarding time, and walk. If there is an optional fare cap, account for the cumulative fare when choosing a path.
2. Read guardable live Forever client taxi evidence per character. Confirm which taxi map metadata exposes discovered and current nodes, preserving the distinction among explicitly known, explicitly locked, and unavailable. Associate legacy labels with stable IDs only when the match is unambiguous. Require confirmation of a chain's allowed endpoints and evidence for how intermediates work. At boarding verify the offered destination; leave interaction with the flight master or transport to the player.
3. Export `ns.transport.plan(request, onReady)` and a cancellable generation. The request contains normalized origin/goal, faction, level, selected travel settings, known-node snapshot, and injected walk query. Results report pending, unavailable, or an ordered list of typed legs, including expected seconds and provenance. Use cacheable directed walk costs for shortlists, validate the chosen physical walk leg asynchronously, disable failed connectors and retry within a budget. Never use straight-line proximity as proof of reachability for travel endpoints.
4. Model `walk → board → transit → arrival → walk`, including manually entered transit, late world position, and transport interruptions. Keep the quest destination while temporarily pointing at a dock. Replan from the observed landing or authoritative destination change, debounced for duplicate events. Pass same-continent short local walks through the existing walking path without building a full transit graph each time.

Acceptance evidence is a route-cost trace with known and unknown taxi paths, waits, wrong faction, one-way links, finite fallback on disconnected vertices, a multi-hop alternative, intermediate boarding and landing, no module/provider, and stale job cancellation. Use normal and reversed legs for a boat, zep, tram, lift and portal fixture. Escalate if Forever exposes no trustworthy way to establish discovery or line eligibility for a specific service. Keep service manual while that dependency is unresolved.

### T2 — Catch-up recommendation

Status is **Complete** for offline implementation. The worker owns `LevelingGuide/CatchUp.lua`. Initial context is `Routes.lua`, `Core.lua` state and refresh functions, `QuestEvidence.lua`, `QuestActions.lua`, and `QuestLoop.lua`. This worker supplies pure decision logic and leaves subscription and persistence to T4.

1. Export `ns.catchUp(steps, context)` over current level, active and ready quest IDs, rewarded IDs, saved cursor, location and preference. Return a best-supported outdoor step, evidence counts and reason, and still-relevant active actions. Keep outdoor progress and dungeon revisit as distinct fields in the input.
2. Score actual active/ready work first within level-appropriate or nearby rows. Skip rows whose required curated work is already turned in. Treat an active objective, a ready turn-in and a completed quest as distinct evidence, and never mark work complete from level or location alone. Prefer the saved valid step when evidence ties. Use level-appropriate authored rows when API evidence is absent. An unlocated accepted quest remains visible. Duplicate shared IDs need deduplication and stable ownership.
3. Use catch-up for a new or invalid cursor after the live log is ready and on an explicit **Resume from my quests** selection for a valid cursor. Keep lower-level or previous-zone accepted work eligible for the short existing loop when safe and relevant. Catch-up never triggers protected actions, resets preferences, changes the faction route, or silently changes a player-picked dungeon or cursor.

Acceptance evidence includes a mid-level existing character, stale saved step, old active quest, ready turn-in, fully rewarded row, shared quest ID, missing APIs, faction and Forever preference differences, and a valid saved manual cursor with pending active work. Record the selected row and the preserved actions in every fixture.

### T3 — Guide, standalone arrow, and minimap

Status is **Complete** for offline implementation. The worker owns `LevelingGuide/GuideUI.lua` and any explicitly selected, attributable artwork. Initial context is the mockups and `Core.lua` sections that build the frame, arrow, pace and slash actions. Start once the chosen layouts and labels are recorded. The worker exposes frames and handlers through `ns.guideUI`. T4 wires them to authoritative runtime state.

1. Render one primary action and optionally limited upcoming actions in the collapsed panel. Put full authored text, objective detail, and optional dungeon controls under deliberate expansion while keeping existing manual controls available. Render XP/hr and ETA together at compact widths. Keep pace through no-position and hidden-arrow states, and display a clear measuring state when data are sparse.
2. Reuse the detached draggable arrow with distance immediately beneath it. Preserve independent clamped guide and arrow anchors and the existing minimap and `/levelingguide arrow` restore controls. Add a visible close or context hide affordance if the selected design requires one. Keep navigation updating while the main guide is closed whenever the arrow is visible. Clear the arrow and stale distance together when no destination exists.
3. Reuse the minimap button. Keep guide visibility and layout discoverable and extend options to the chosen travel and accessibility preferences. Include reset position and a slash route to settings for users who hide the button. Use the native settings panel if the Forever client supports it and preserve a usable in-addon fallback.

Acceptance evidence includes visible XP at minimum width, no clipped title or action text for both factions, selecting any shipped layout, independent movement and clamping, relog restore, arrow visibility with guide hidden, options access when either surface is hidden, normal dungeon controls, and no combat/protected-action error.

### T4 — Integration, tests, and release review

Status is **In progress** pending a Forever client smoke test. T4 depends on the accepted T1, T2, and T3 contracts. The integrator owns `LevelingGuide/Core.lua`, TOC, `tests/`, `LevelingGuide/README.md`, and release notes. Sol owns the plan and handoff.

1. Order new modules before Core in the TOC and preserve initialization on this add-on's `ADDON_LOADED`. Migrate existing UI settings and retained progress only through that entry. Wire travel into main navigation and keep the local quest loop intact. Invalidate stale transport and walk callbacks behind a different job tag and generation. Update map and arrow from the selected current leg while keeping underlying quest state independent.
2. Reuse quest snapshot and level events. Keep options and catch-up available through the new UI and existing slash command. Avoid re-ranking or rebuilding on unrelated XP events or on every arrow tick. Confirm the pace display continues tracking through normal level-up and relog boundaries.
3. Exercise the normal event entry instead of relying entirely on module tests. Include the previous Hyjal replay, a Barrens sample, an Alliance boat arrival, a Horde zeppelin or a known taxi, a mount change, future nodes locked, and a manual docking deviation. See `plans/QUEST_LOOP_PLAN.md` for the previous replay. Cover both factions, representative racial routes, Legacy and Forever preferences, no transport data, unavailable map APIs, taxi failure and relog, and committed-head stability.
4. Run `python tests/test_addon.py`, `python tests/test_package.py`, `python tools/package.py`, and `python tests/check_route_database.py "<installed ForeverDB folder>"` if source data, route data, or eligibility change. Rerun the simulation and inspect reproducibility, file inclusion, TOC order, notices, and digests. Capture a Forever smoke test with actual available API return states, distance and boarding behavior, landing handoff, option persistence, and correct Hyjal quest action. Keep deployment and publishing on their own authorization and reflect outstanding field checks.

## Executed 1–60 model

Run from this checkout on Node.js 24 with the installed ForeverDB data. The script reads the checked-in authored routes, transforms and quest points, plus installed `Data/QuestXP.lua` and `Data/Travel.lua`. It emits a JSON result with inputs, mode counts, fallback legs and every band checkpoint.

```powershell
node --check tools/simulate_leveling.mjs
node tools/simulate_leveling.mjs 'E:/World of Warcraft/_forever_/Interface/AddOns/ForeverDB'
```

The comparison holds both authored itineraries, XP bars, work and candidate quest phases fixed within each scenario. Each covers exactly 59 XP bars and 4,084,700 modeled XP. The XP bar curve is a Classic proxy. The local route sample uses 60 Horde and 42 Alliance curated quests whose start/end points, minimum level, and known prerequisites pass the sample filter. A representative objective point is used when supplied. Quest service time is modeled separately, using 6,500 + 1,050 × band start level XP/hour. The remaining XP uses 3,500 + 825 × character level XP/hour to represent other quests and kills. Only 4.23% and 3.08% of expected XP respectively are tied to explicit sampled quests. As a result, the comparisons of routing choices have more meaning than the total time estimates. [Classic proxy source](https://github.com/mangoszero/database/blob/master/World/Setup/FullDB/player_xp_for_level.sql)

Travel uses 1,390 walk hub pairs, 292 directed taxi links, and 20 scheduled links from these snapshots. Taxi times prefer observed times for the same directed edge, with length/32 yards per second otherwise and 10 seconds to board. The taxi model flags a compatible master known for subsequent bands when an authored sampled point comes within 750 yards. This is a simulated discovery assumption, while the release will require client evidence. Flights-disabled runs can still use scheduled links. Transfer walks use the packaged hub matrix with approximate endpoint connectors and local walks use 1.3× straight-line distance within a continent. Two central Horde Riverglades transfers around Rogmar, Riverbank and Twilight use flat 25-minute fallback estimates. No central Alliance transfer needs a fallback. The model assumes no explicit dungeon, XP boosts, rested bonus, bindstone, wipes, or individual class and gearing effects. The central case runs at 7 yd/s and mounts at level 40 for 11.2 yd/s, applying the bundled estimated wait. The favorable case uses 1.25× XP work pace and half the bundled wait. The conservative case uses 0.75× XP work pace, 1.5× wait, and no mount. These scenarios are sensitivity cases.

| Central modeled policy | Horde Skyborne | Alliance Human |
| --- | ---: | ---: |
| Authored local action order, Dijkstra without taxis | 119.69 h | 117.59 h |
| Authored local action order, Dijkstra with known taxis | 119.24 h | 117.36 h |
| Nearest eligible local action, Dijkstra with known taxis | 119.06 h | 117.11 h |
| Exact ordering within batches of three, Dijkstra with known taxis | 118.89 h | 117.00 h |

The model cuts travel by about 27 minutes Horde and 14 minutes Alliance with known taxis. Holding common travel and work fixed, nearest-action routing lowers sampled local walking from 257 to 247 minutes Horde and 155 to 140 minutes Alliance. Exact ordering lowers it to 237 and 133 minutes respectively, saving a further 10 and 7 minutes. The exact case spans 96.60–157.67 h Horde and 94.57–155.70 h Alliance across the sensitivity cases. Central Horde reaches level 22 at 16.14 h, 41 at 53.25 h, and 55 at 97.85 h. Central Alliance reaches level 20 at 13.08 h, 40 at 49.51 h, and 54 at 92.99 h. Quest/combat work assumptions dominate total time. The benchmark supports Dijkstra for travel and keeping local optimization bounded, with larger local reordering decisions based on live evidence.

The comparison uses the same start and return position and the same precedence constraints for each batch. This is an exhaustive batch benchmark and bounds nearest-action behavior for those inputs. A* with the existing graph is the appropriate runtime pathfinder for terrain. A* over the hub graph would need a heuristic that remains admissible through flight, boats and portals, while the compact graph makes Dijkstra straightforward to verify. Global quest search would need a much larger state space and richer evidence than this model covers. This estimate covers two demonstrations, Horde Skyborne and Alliance Human, rather than every playable start.

Observed input digests, first 12 SHA-256 characters, are travel `b218f4af3b14`, XP `2bac6fed1eeb`, route maps `f7ee558e5fc8`, quest points `f8c7e3e41f8b`, and combined authored route inputs `dc5dd630bc27`. The program validates the route spans all 59 XP bars, checks prerequisite completion and verifies the exact policy beats or ties the tested local heuristic orders. Two consecutive runs returned identical JSON.

## Execution checkpoint

- Version 0.7.0 is installed locally. The installed 26 files match the release ZIP. The guide retains the selected Slim quest stack and preview from 0.6.5 and the Hyjal proximity fix from 0.6.6.
- T1, T2 and T3 stopped with reviewed offline evidence. T4 wired the transport graph, in-flight and arrival handling, taxi boarding confirmation, quest-log catch-up, hidden-tracker navigation, and the LG settings menu.
- Validated 42 addon tests and two package tests, 1,088 route links across 10 starts and 819 zone entries, and two identical simulation runs. An Alliance boat fixture tests boarding and resuming the original goal after arrival. Four unverified links are kept out of automatic transport selection.
- T4 remains in progress. Live taxi discovery and offering, docking, map/arrow handoffs, and relog behavior still need verification in the Forever client. The WoW client was closed at release verification.
- Next coordinator action is to capture a Forever session with one known flight and one scheduled crossing, then record observed behavior and any fixes.
