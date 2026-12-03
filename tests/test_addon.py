"""Exercise the WoW entry point and guide controls with a small Lua API mock."""

from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "LevelingGuide"
sys.path.insert(0, str(ROOT / ".tools"))

from lupa.lua51 import LuaRuntime


TOC = (ADDON / "LevelingGuide.toc").read_text(encoding="utf-8")
LUA_FILES = [line.strip().replace("\\", "/") for line in TOC.splitlines()
             if line.strip().endswith(".lua") and not line.lstrip().startswith("#")]


def new_addon(level=1, completed=None, with_optional_apis=True, saved_step=None, saved_state=None,
              use_actual_route=False, empty_route=False, extra_dungeon=False, with_level_api=True,
              race=2, faction="Horde", legacy_step=None, preference_route=False):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute('''
        events, frames, SlashCmdList = {}, {}, {}
        function makeRegion()
            local o = {}
            function o:SetAllPoints() end
            function o:SetColorTexture() end
            function o:SetTexture() end
            function o:SetSize() end
            function o:Hide() self.shown = false end
            function o:Show() self.shown = true end
            function o:SetRotation(angle) self.rotation = angle end
            function o:SetPoint() end
            function o:SetWidth() end
            function o:SetJustifyH() end
            function o:SetSpacing() end
            function o:GetStringHeight() return #(self.text or "") / 45 * 14 + 14 end
            function o:SetText(value) self.text = value end
            return o
        end
        function CreateFrame(_, name)
            local f = {name=name, shown=true}
            function f:RegisterEvent(event) events[event] = self end
            function f:UnregisterEvent(event) events[event] = nil end
            function f:SetScript(key, callback) self[key] = callback end
            function f:SetSize(width, height) self.width, self.height = width, height end
            function f:GetWidth() return self.width end
            function f:GetHeight() return self.height end
            function f:SetHeight() end
            function f:SetPoint() end
            function f:ClearAllPoints() end
            function f:SetFrameStrata() end
            function f:SetMovable() end
            function f:EnableMouse() end
            function f:RegisterForDrag() end
            function f:CreateTexture() return makeRegion() end
            function f:CreateFontString() return makeRegion() end
            function f:SetAllPoints() end
            function f:SetScrollChild() end
            function f:SetEnabled(value) self.enabled = value end
            function f:SetShown(value) self.shown = value end
            function f:SetText(value) self.text = value end
            function f:Hide() self.shown=false; if self.OnHide then self:OnHide() end end
            function f:Show() self.shown=true; if self.OnShow then self:OnShow() end end
            function f:IsShown() return self.shown end
            function f:StartMoving() end
            function f:StopMovingOrSizing() end
            frames[name or ("frame" .. tostring(#frames+1))] = f
            return f
        end
        UIParent, Minimap = {}, {}
        function Fire(event, ...) local f=events[event]; if f then f:OnEvent(event, ...) end end
        function print(message) lastMessage=message end
        function UnitLevel() return TEST_LEVEL end
        TEST_LEVEL = %d
    ''' % level)
    if with_optional_apis:
        lua.execute('''function IsQuestFlaggedCompleted(id) return completedQuests[id] == true end
            completedQuests = {}''')
        if completed:
            for quest_id in completed:
                lua.globals().completedQuests[quest_id] = True
    if not with_level_api:
        lua.execute("UnitLevel = nil")
    lua.globals().testRace, lua.globals().testFaction = race, faction
    lua.globals().TEST_PREFERENCE_ROUTE = preference_route
    lua.execute('function UnitRace() return "", "", testRace end; function UnitFactionGroup() return testFaction end')
    if legacy_step is not None:
        lua.execute('SkyborneGuideDB = {currentStep=..., deferred={rfc=true}}', legacy_step)

    namespace = lua.table()
    for entry in LUA_FILES:
        if not use_actual_route and entry in {"ForeverZones.lua", "ForeverQuests.lua", "Preference.lua"}:
            continue
        if not use_actual_route and entry in {"QuestActions.lua", "QuestActionsData.lua", "Starts.lua", "Alliance.lua", "Routes.lua"}:
            continue
        if entry == "Route.lua":
            if use_actual_route:
                source = (ADDON / entry).read_text(encoding="utf-8")
                lua.execute(source, "LevelingGuide", namespace)
                continue
            if empty_route:
                lua.execute('local _, ns = ...; ns.steps = {}', "LevelingGuide", namespace)
                continue
            # Use a compact controlled route so tests stay focused on runtime behavior.
            lua.execute('''
                local _, ns = ...
                ns.steps = {
                    {id="out1", level=1, title="Starting coast", text="Gather supplies.", quests={{id=101,title="First Errand"}}},
                    {id="rfc", level=13, title="Ragefire Chasm", text="Prepare, recruit, then enter.", dungeon=true},
                    {id="out2", level=15, title="Barrens", text="Continue the outdoor route."},
                }
                local base = ns.steps
                local augmented = {
                    base[1], base[2],
                    {id="forever_row", level=14, title="Forever outdoor area", text="New zone."},
                    base[3],
                }
                ns.routeFor = function(race, faction, preferForever)
                    if not TEST_PREFERENCE_ROUTE or preferForever == false then return base end
                    return augmented
                end
                ns.zoneExtras = function(step)
                    return TEST_PREFERENCE_ROUTE and step.id == "out1" and {{id=202,title="Extra Forever quest"}} or {}
                end
            ''', "LevelingGuide", namespace)
            if extra_dungeon:
                lua.execute('''
                    local _, ns = ...
                    ns.steps[3] = {id="rol", level=20, title="Ruins of Lordaeron", text="Optional second dungeon.", dungeon=true}
                    ns.steps[4] = {id="out2", level=25, title="Barrens", text="Continue the outdoor route."}
                ''', "LevelingGuide", namespace)
            continue
        source = (ADDON / entry).read_text(encoding="utf-8")
        lua.execute(source, "LevelingGuide", namespace)
    if saved_step is not None:
        lua.globals().LevelingGuideDB = lua.table_from({"currentStep": saved_step})
    if saved_state is not None:
        saved = lua.table()
        for key, value in saved_state.items():
            saved[key] = lua.table_from(value) if isinstance(value, dict) else value
        lua.globals().LevelingGuideDB = saved
    lua.execute('Fire("ADDON_LOADED", "UnrelatedAddon")')
    assert lua.globals().SLASH_LEVELINGGUIDE1 is None
    lua.execute('Fire("ADDON_LOADED", "LevelingGuide")')
    return lua, namespace


class AddonTests(unittest.TestCase):
    def test_trangul_pickups_wait_for_kromrosh_patrol_turnin(self):
        lua, ns = new_addon(use_actual_route=True, level=41)
        lua.globals().guide = ns
        before_farm, after_farm, patrol_ready, patrol_done = lua.execute("""
            local quests = {
                {id=94483,title="Show Them How It's Done"},
                {id=94672,title="Encroaching Twilight"},
                {id=94680,title="Twilight Missives"},
            }
            local function pickups(food, patrol)
                local actions = guide.collectQuestActions(quests,function(id)
                    if id == 93786 or id == 93787 and food then return "done" end
                    if id == 94483 then return patrol end
                    return "pickup"
                end,41,{}, {faction="Horde",race=2})
                local ids = {}
                for _, action in ipairs(actions) do
                    if action.status == "pickup" then ids[#ids+1] = action.quest.id end
                end
                return table.concat(ids,",")
            end
            return pickups(false,"pickup"), pickups(true,"pickup"),
                pickups(true,"turnin"), pickups(true,"done")
        """)
        self.assertEqual((before_farm, after_farm, patrol_ready, patrol_done),
                         ("", "94483", "", "94672,94680"))

    def test_rot_and_regret_does_not_route_the_water_objective_to_woodwyrd(self):
        lua, ns = new_addon(use_actual_route=True, level=49)
        lua.globals().guide = ns
        water, woodwyrd, turnin = lua.execute("""
            local row = {id=93404, title="Rot and Regret", status="objective", objectives={
                {text="Vial of Earth Song Water"},
                {text="Woodwyrd extinguished"},
            }}
            local function actions()
                return guide.collectQuestActions({}, function() return row.status end, 49, {row})
            end
            local byIndex = {}
            for _, action in ipairs(actions()) do byIndex[action.objectiveIndex] = action end
            row.status = "turnin"
            return byIndex[1], byIndex[2], actions()[1]
        """)
        self.assertIsNone(water.point)
        self.assertEqual(woodwyrd.point[1], 2652)
        self.assertEqual(turnin.npc, "Woodwyrd")
        self.assertEqual(turnin.point[1], 2652)

    def test_it_takes_guts_routes_mushrooms_and_turnin_but_not_entrails(self):
        lua, ns = new_addon(use_actual_route=True, level=41)
        lua.globals().guide = ns
        mushroom, passive_only, ready, legacy = lua.execute("""
            local quest = {id=95261,title="It Takes Guts"}
            local function actions(status, mushroomsDone)
                return guide.collectQuestActions({quest}, function() return status end, 41, {
                    {id=quest.id,title=quest.title,status=status,objectives={
                        {text="3/15 Beast Entrails"},
                        {text="2/8 Rotflesh Mushrooms",finished=mushroomsDone},
                    }},
                })
            end
            local legacy = guide.nextActions({quest},function() return "objective" end,41,{2548,.65,.60})
            return actions("objective",false), actions("objective",true), actions("turnin",true), legacy
        """)
        self.assertEqual(len(mushroom), 1)
        self.assertEqual(mushroom[1].objectiveIndex, 2)
        self.assertIn("Rotflesh Mushrooms", mushroom[1].objectiveText)
        self.assertEqual(len(passive_only), 0)
        self.assertEqual(ready[1].status, "turnin")
        self.assertEqual(ready[1].npc, "Argo Brinewhistle")
        self.assertEqual(len(legacy), 0)
        lua.execute("""
            local here = 2548
            C_Map = {
                GetBestMapForUnit=function() return here end,
                GetPlayerMapPosition=function() return {GetXY=function() return .65,.60 end} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 1 end,
                GetInfo=function() return {questID=95261,title="It Takes Guts"} end,
                GetQuestObjectives=function()
                    return {{text="3/15 Beast Entrails",finished=entrailsDone},
                        {text="8/8 Rotflesh Mushrooms",finished=true}}
                end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Along the way", ns.ui.questStatus.text)
        self.assertIn("3/15 Beast Entrails", ns.ui.questStatus.text)
        self.assertNotIn("Do  It Takes Guts", ns.ui.detail.text)
        lua.execute('entrailsDone=true; Fire("QUEST_LOG_UPDATE")')
        self.assertNotIn("3/15 Beast Entrails", ns.ui.questStatus.text)

    def test_arrow_route_preserves_terrain_waypoints_and_entry_bends(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=59)
        normal = ns.routes.find(2482, 58.9, 84.8, 2482, 41.9, 45.6)
        detailed = ns.routes.find(2482, 58.9, 84.8, 2482, 41.9, 45.6,
                                  lua.table_from({"detailed": True}))
        self.assertGreater(len(detailed.pts), len(normal.pts))
        self.assertEqual(len(detailed.nodes), len(normal.nodes))
        points = lua.eval("{{X=0,Y=0},{X=15,Y=6},{X=30,Y=0},{X=55,Y=0}}")
        ns.routes.skipStart(points, True)
        self.assertEqual(len(points), 4)

    def test_dae_gun_tracks_four_active_quests_without_live_pins(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=59)
        lua, ns = new_addon(use_actual_route=True, race=96, level=59,
                            saved_state={"currentStep": probe.getCurrentStep(), "routeVersion": 1})
        lua.execute("""
            local quests = {
                {97009, "Maerion's Misery", "3/12 Felhound Spike"},
                {92960, "Siphoned Ephemeral Essence", "2/6 Ephemeral Essence"},
                {95793, "Stemming the Demon Tide", "9/12 Felguard Sentinel slain"},
                {96971, "To Outfox a Demon", "0/8 Abandoned Supplies"},
            }
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetMapWorldSize=function() return 3472.92,2314.58 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .622,.304 end} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return #quests end,
                GetInfo=function(i) return {questID=quests[i][1],title=quests[i][2]} end,
                GetQuestObjectives=function(id)
                    for _, q in ipairs(quests) do
                        if q[1] == id then return {{text=q[3]}} end
                    end
                end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        for title in ("Maerion's Misery", "Siphoned Ephemeral Essence",
                      "Stemming the Demon Tide", "To Outfox a Demon"):
            self.assertIn(title, ns.ui.detail.text)
        self.assertIn("Do here", ns.ui.detail.text)

    def test_rubble_rummage_tracks_from_western_dae_gun_approach(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=59)
        lua, ns = new_addon(use_actual_route=True, race=96, level=59,
                            saved_state={"currentStep": probe.getCurrentStep(), "routeVersion": 1})
        lua.execute("""
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetMapWorldSize=function() return 3472.92,2314.58 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .45,.36 end} end,
            }
            function IsInInstance() return false end
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 1 end,
                GetInfo=function() return {questID=92011,title="Rubble Rummage"} end,
                IsOnQuest=function(id) return id==92011 end,
                GetQuestObjectives=function()
                    return {{text="4/5 Frayed Wire"},{text="2/5 Calcified Excrement"},{text="5/5 Warped Metal Scrap",finished=true}}
                end,
                GetQuestsOnMap=function() return {{questID=92011,x=.59,y=.40,objectiveIndex=2}} end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Do here", ns.ui.detail.text)
        self.assertIn("2/5 Calcified Excrement", ns.ui.detail.text)
        self.assertNotIn("Warped Metal Scrap", ns.ui.detail.text)

    def test_local_brie_guidance_keeps_objective_tracker_and_map(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=59)
        lua.globals().guide = ns
        lua.execute("""
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetMapWorldSize=function() return 3472.92,2314.58 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .406,.441 end} end,
                GetMapInfo=function() return {name="Mount Hyjal"} end,
            }
            function IsInInstance() return false end
            function GetPlayerFacing() return 0 end
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 1 end,
                GetInfo=function() return {questID=93615,title="Kits and Cats"} end,
                IsOnQuest=function(id) return id == 93615 end,
                GetQuestObjectives=function()
                    return {{text="1/1 Solstice found",finished=true},{text="0/1 Brie found"}}
                end,
                GetQuestsOnMap=function() return {{questID=93615,x=.420,y=.450}} end,
            }
            guide.routes.find=function(_,_,_,_,_,_,options) options.callback(nil); return {} end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Brie found", ns.ui.detail.text)
        self.assertNotIn("Solstice", ns.ui.detail.text)
        self.assertTrue(ns.ui.navigationArrow.shown)
        self.assertIn("yd direct", ns.ui.navigationDistance.text)
        button = lua.globals().frames.LevelingGuidePinButton
        button.OnClick(button)
        self.assertIn("Mount Hyjal (42.0, 45.0)", lua.globals().lastMessage)

    def test_shrine_turnins_interrupt_distant_commitment_and_then_resume(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=59)
        lua, ns = new_addon(use_actual_route=True, race=96, level=59,
                            saved_state={"currentStep": probe.getCurrentStep(), "routeVersion": 1})
        lua.globals().guide = ns
        lua.execute("""
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .522,.608 end} end,
            }
            function IsInInstance() return false end
            local sacred={key="96979:objective",quest={id=96979,title="Sacred Refreshment"},
                status="objective",point={2482,.419,.456},stop=1}
            local function turnin(id,title)
                return {key=id..":turnin",quest={id=id,title=title},status="turnin",
                    point=guide.questActions[id].finish}
            end
            guide.nextActions=function() return {sacred} end
            guide.collectQuestActions=function()
                return handedIn and {sacred} or {sacred,
                    turnin(96296,"Fetid Corruption"),turnin(92147,"Highfeather Helper")}
            end
            guide.questLoop=function(_,anchor,_,_,done) done({anchor}) end
            guide.routes.find=function(_,_,_,_,_,_,options)
                if options.tag == "LevelingGuideQuestLoopLocal" and not blocked then
                    options.callback({yards=105,pts={{X=1,Y=1}}})
                else options.callback(nil) end
                return {}
            end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  Fetid Corruption", ns.ui.detail.text)
        self.assertIn("Turn in  Highfeather Helper", ns.ui.detail.text)
        self.assertIn("Sacred Refreshment", ns.ui.questStatus.text)
        lua.execute('handedIn = true; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("Sacred Refreshment", ns.ui.detail.text)
        lua.execute('handedIn = false; blocked = true; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("Sacred Refreshment", ns.ui.detail.text)

    def test_live_local_work_pauses_distant_hyjal_itinerary(self):
        _, initial = new_addon(use_actual_route=True, race=96, level=58)
        lua, ns = new_addon(use_actual_route=True, race=96, level=58,
                            saved_state={"currentStep": initial.getCurrentStep(), "routeVersion": 1})
        lua.globals().guide = ns
        lua.execute("""
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetMapWorldSize=function() return 3472.92,2314.58 end,
                GetPlayerMapPosition=function()
                    return {GetXY=function() return .359,.777 end}
                end,
            }
            function IsInInstance() return false end
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 2 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=96979,title="Sacred Refreshment"} end
                    return {questID=93952,title="Balance Through Strength"}
                end,
                IsOnQuest=function(id) return id==96979 or id==93952 end,
                GetQuestObjectives=function() return {{text="0/1 Objective complete"}} end,
                GetQuestsOnMap=function()
                    return {{questID=96979,x=.419,y=.456}}
                end,
            }
            guide.nextActions=function()
                return {{quest={id=96979,title="Sacred Refreshment"},status="objective",point={2482,.419,.456}}}
            end
            guide.questLoop=function(_,anchor,_,_,ready) ready({anchor}) end
            guide.routes.find=function() return {} end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Balance Through Strength", ns.ui.detail.text)
        self.assertNotIn("Sacred Refreshment", ns.ui.detail.text)
        lua.execute('completedQuests[93952]=true; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("Sacred Refreshment", ns.ui.detail.text)
        lua.execute("""
            C_Map.GetPlayerMapPosition = function()
                return {GetXY=function() return .430,.595 end}
            end
            C_QuestLog.GetInfo = function(i)
                if i == 1 then return {questID=96979,title="Sacred Refreshment"} end
                return {questID=92147,title="Highfeather Helper"}
            end
            C_QuestLog.IsOnQuest = function(id) return id==96979 or id==92147 end
            C_QuestLog.GetQuestsOnMap = function()
                return {{questID=96979,x=.419,y=.456}, {questID=92147,x=.486,y=.592}}
            end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Highfeather Helper", ns.ui.detail.text)
        self.assertNotIn("Sacred Refreshment", ns.ui.detail.text)

    def test_committed_route_keeps_next_stop_until_quest_progress(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        lua.globals().guide = ns
        lua.execute("""
            local here = .30
            local a = {key="a", quest={id=999901,title="First stop"}, status="objective",
                point={2482,.36,.50}, points={{2482,.36,.50}}, stop=1, trackable=true}
            local b = {key="b", quest={id=999902,title="Second stop"}, status="turnin",
                point={2482,.62,.50}, points={{2482,.62,.50}}, stop=2}
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetPlayerMapPosition=function()
                    return {GetXY=function() return here,.50 end}
                end,
            }
            function IsInInstance() return false end
            guide.routes.find = function() return {} end
            guide.collectQuestActions = function()
                return firstDone and {b} or {a,b}
            end
            guide.nextActions = function() return {b} end
            planRequests = {}
            guide.questLoop = function(_, _, actions, _, ready)
                planRequests[#planRequests+1] = {actions=actions, ready=ready}
            end
            function moveTo(newX) here = newX end
            Fire("QUEST_LOG_UPDATE")
            planRequests[1].ready(planRequests[1].actions)
        """)
        self.assertIn("First stop", ns.ui.detail.text)
        lua.globals().moveTo(0.48)
        ns.frame.OnUpdate(ns.frame, 1)
        self.assertIn("First stop", ns.ui.detail.text)
        self.assertEqual(len(lua.globals().planRequests), 1)
        lua.execute('firstDone = true; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("Second stop", ns.ui.detail.text)
        lua.execute("planRequests[1].ready(planRequests[1].actions)")
        self.assertIn("Second stop", ns.ui.detail.text)

    def test_live_objective_evidence_uses_full_log_and_rejects_stale_turnin_pin(self):
        lua, ns = new_addon(use_actual_route=True, level=58)
        lua.globals().guide = ns
        located, completed_index, ready = lua.execute("""
            local id = 999991
            C_QuestLog = {GetQuestsOnMap = function()
                return {
                    {questID=id, x=.4, y=.4, objectiveIndex=1},
                    {questID=id, x=.5, y=.5, objectiveIndex=2},
                }
            end}
            local rows = {{id=id, title="Outside the guide", status="objective",
                objectives={{index=1,finished=true},{index=2,finished=false}}}}
            local actions = guide.collectQuestActions({}, function() return "objective" end, 58,
                rows, guide.questEvidence(rows, {2482}))
            rows[1].status = "turnin"
            local turnins = guide.collectQuestActions({}, function() return "turnin" end, 58,
                rows, guide.questEvidence(rows, {2482}))
            return actions[1].point[2], actions[1].objectiveIndex, turnins[1].point
        """)
        self.assertEqual((located, completed_index), (0.5, 2))
        self.assertIsNone(ready)

    def test_quest_loop_replays_walkable_hyjal_and_barrens_stops(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        lua.globals().guide = ns
        for map_id, origin, destination in (
            (2482, (73.3, 81.8), (54.3, 63.8)),
            (1413, (52.2, 31.9), (45.0, 22.6)),
        ):
            with self.subTest(map_id=map_id):
                result, requests = lua.execute("""
                    local map, sx, sy, gx, gy = ...
                    local routes = guide.routes
                    local start = {map, sx/100, sy/100}
                    local goal = {map, gx/100, gy/100}
                    local opts = {swim=false}
                    local baseline = assert(routes.find(map, sx, sy, map, gx, gy, opts))
                    local onPath = baseline.pts[math.ceil(#baseline.pts/2)]
                    local x, y = routes.toMap(map, onPath.X, onPath.Y)
                    local function action(id, status, point)
                        return {key=tostring(id)..":"..status, quest={id=id,title=tostring(id)},
                                status=status, point=point, points={point}}
                    end
                    local anchor = action(92171, "turnin", goal)
                    local objective = action(900001, "objective", {map,x/100,y/100})
                    local tooFar = action(900002, "turnin", {map,.99,.01})
                    local result, calls
                    calls = 0
                    guide.questLoop(start, anchor, {anchor,objective,tooFar}, function(a,b,cb)
                        calls = calls + 1
                        cb(routes.find(a[1],a[2]*100,a[3]*100,b[1],b[2]*100,b[3]*100,opts))
                    end, function(plan) result = plan end)
                    return result, calls
                """, map_id, *origin, *destination)
                self.assertIsNotNone(result)
                self.assertEqual([action.quest.id for action in result.values()], [900001, 92171])
                self.assertLessEqual(requests, 24)

    def test_walk_aim_looks_ahead_only_at_gentle_bends(self):
        lua, ns = new_addon(use_actual_route=True)
        points = lua.eval("{{X=0,Y=0},{X=40,Y=0},{X=80,Y=10}}")
        self.assertEqual(ns.walkAim(points, 2, 25), (40, 0))
        x, y = ns.walkAim(points, 2, 12)
        self.assertGreater(x, 40)
        self.assertGreater(y, 0)
        points[3].X, points[3].Y = 40, 50
        self.assertEqual(ns.walkAim(points, 2, 12), (40, 0))

    def test_walk_progress_advances_past_missed_waypoint_but_keeps_turns(self):
        lua, ns = new_addon(use_actual_route=True)
        points = lua.eval("{{X=0,Y=0},{X=40,Y=0},{X=40,Y=60},{X=100,Y=60}}")
        self.assertEqual(ns.walkProgress(points, 2, 52, 20), (3, 12))
        self.assertEqual(ns.walkProgress(points, 2, 52, 4), (3, 12))
        self.assertEqual(ns.walkProgress(points, 2, 60, 0)[0], 2)
        points[2].link = True
        self.assertEqual(ns.walkProgress(points, 2, 52, 20)[0], 2)

    def test_hyjal_regional_turnin_compares_real_walks(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=59)
        lua, ns = new_addon(use_actual_route=True, race=96, level=59,
                            saved_state={"currentStep": probe.getCurrentStep(), "routeVersion": 1})
        lua.globals().guide = ns
        lua.execute("""
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .589,.848 end} end,
            }
            function IsInInstance() return false end
            local sacred={key="96979:objective",quest={id=96979,title="Sacred Refreshment"},
                status="objective",point={2482,.419,.456},stop=1}
            local wards={key="93827:turnin",quest={id=93827,title="Windswept Wards"},
                status="turnin",point=guide.questActions[93827].finish}
            guide.nextActions=function() return {sacred} end
            guide.collectQuestActions=function() return {sacred,wards} end
            guide.questLoop=function(_,anchor,_,_,done) done({anchor}) end
            local walk=guide.routes.find
            guide.routes.find=function(a,b,c,d,e,f,options)
                options.callback(walk(a,b,c,d,e,f,{swim=false}))
                return {}
            end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  Windswept Wards", ns.ui.detail.text)
        self.assertIn("Sacred Refreshment", ns.ui.questStatus.text)

    def test_walk_progress_rejoins_forward_path_after_sparse_position_update(self):
        lua, ns = new_addon(use_actual_route=True)
        points = lua.eval("{{X=0,Y=0},{X=30,Y=0},{X=60,Y=0},{X=90,Y=0},{X=145,Y=0}}")
        self.assertEqual(ns.walkProgress(points, 2, 106, 4, 95), (5, 4))
        self.assertEqual(ns.walkProgress(points, 2, 106, 4, 0)[0], 2)
        points[3].link = True
        self.assertEqual(ns.walkProgress(points, 2, 106, 4, 95)[0], 2)

    def test_mounted_steering_uses_forward_lead_and_detects_crossed_turn(self):
        lua, ns = new_addon(use_actual_route=True)
        points = lua.eval("{{X=0,Y=0},{X=80,Y=0},{X=80,Y=120}}")
        self.assertAlmostEqual(ns.walkAim(points, 2, 60, 20, 8, 14)[0], 45.2)
        self.assertEqual(ns.walkAim(points, 2, 16, 64, 0, 14), (80, 0))
        self.assertEqual(ns.walkProgress(points, 2, 97, 4, 30, 67, 4)[0], 3)
        self.assertEqual(ns.walkProgress(points, 2, 101, 20, 30, 71, 20)[0], 2)
        points[2].link = True
        self.assertEqual(ns.walkProgress(points, 2, 97, 4, 30, 67, 4)[0], 2)

    def test_hyjal_walk_and_summit_pickup(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        route = ns.routes.find(2482, 13.9, 54.8, 2482, 69, 49.9)
        self.assertGreater(len(route.pts), 2)
        self.assertGreater(route.yards, 2000)
        quests = lua.table_from([lua.table_from({"id": 95248})])
        for done in ({92592, 94782}, {92592, 94782, 95026}):
            actions, _ = ns.nextActions(quests, lambda id: "done" if id in done else "pickup", 58, None)
            if len(done) == 2:
                self.assertEqual(len(actions), 0)
            else:
                self.assertEqual(actions[1].npc, "Zet'gan")

    def test_slim_preview_and_saved_route_layout(self):
        lua, ns = new_addon(use_actual_route=True, level=16)
        frames = lua.globals().frames
        preview = frames.LevelingGuideDetailsButton
        self.assertFalse(frames.LevelingGuideBackButton.shown)
        self.assertIn("Route preview", ns.ui.questStatus.text)
        open_height = ns.frame.height
        preview.OnClick(preview)
        self.assertEqual(ns.ui.questStatus.text, "")
        self.assertLess(ns.frame.height, open_height)
        self.assertEqual(ns.db.trackerUI.layout, "slim")
        self.assertFalse(frames.LevelingGuideBackButton.shown)
        _, collapsed = new_addon(use_actual_route=True, level=16,
                                 saved_state={"trackerUI": {"previewOpen": False}})
        self.assertEqual(collapsed.ui.questStatus.text, "")
        preview.OnClick(preview)
        self.assertIn("Route preview", ns.ui.questStatus.text)
        self.assertFalse(frames.LevelingGuideBackButton.shown)
        lua.globals().SlashCmdList.LEVELINGGUIDE("layout route")
        _, resumed = new_addon(use_actual_route=True, level=16,
                              saved_state={"trackerUI": {"layout": ns.db.trackerUI.layout}})
        self.assertIn("Next action", resumed.ui.detail.text)

    def test_hyjal_bone_field_tracks_all_four_active_quests(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        lua.execute("""
            local ids = {95026, 96957, 90865, 92317}
            local titles = {"Blight No More", "Bone Sweet Bone", "Eyes of the Watchers", "Stolen Life"}
            C_QuestLog = {
                GetNumQuestLogEntries = function() return #ids end,
                GetInfo = function(i) return {questID=ids[i], title=titles[i]} end,
                IsOnQuest = function() return true end,
                GetQuestObjectives = function() return {{text="0/1 Collected"}} end,
            }
            C_Map = {
                GetBestMapForUnit = function() return 2482 end,
                GetPlayerMapPosition = function()
                    return {GetXY=function() return .256, .514 end}
                end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        for title in ("Blight No More", "Bone Sweet Bone", "Eyes of the Watchers", "Stolen Life"):
            self.assertIn(title, ns.ui.detail.text)

    def test_trail_assist_requires_sacred_refreshment_and_skips_completed(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        quest = lua.table_from([lua.table_from({"id": 96991})])
        for done, expected in ((set(), 0), ({96979}, 1), ({96979, 96991}, 0)):
            actions, _ = ns.nextActions(quest, lambda id: "done" if id in done else "pickup", 58, None)
            self.assertEqual(len(actions), expected)

    def test_local_log_objective_takes_priority_over_crow_trip(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        lua.globals().guide = ns
        first, _ = lua.execute("""
            local crow = guide.questHandoffs[#guide.questHandoffs]
            local localWork = {{quest={id=900001}, point={2482, .22, .73}}}
            return guide.nextActions({crow}, function() return "objective" end,
                58, {2482, .209, .72}, nil, localWork)
        """)
        self.assertEqual(first[1].quest.id, 900001)

    def test_hostile_barkskin_and_accepted_crow_quest(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        lua.execute("""
            C_Reputation = {GetFactionDataByID = function()
                return {currentStanding=-4000, name="Barkskin Burrow"}
            end}
            C_QuestLog = {IsOnQuest = function(id) return id == 96931 end}
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Reach Unfriendly", ns.repBlock(94504))
        self.assertIn("Touch the Crow Effigy on the bridge", ns.ui.detail.text)

    def test_turnin_detour_and_reputation_gate(self):
        lua, ns = new_addon(use_actual_route=True, level=58)
        lua.globals().guide = ns
        lua.execute("""
            guide.questActions[910001] = {start={2482, .60, .50}, rep={47, 9000}}
            guide.questActions[910002] = {finish={2482, .45, .50}}
            guide.questActions[910003] = {finish={2482, .30, .90}}
            standing = 8999
            C_Reputation = {GetFactionDataByID = function()
                return {currentStanding=standing, name="Ironforge"}
            end}
            function choose(quest)
                return guide.nextActions({{id=910001}}, function() return "pickup" end,
                    58, {2482, .30, .50}, quest and {{id=quest}} or {})
            end
        """)
        choose = lua.globals().choose
        self.assertEqual(len(choose(None)[0]), 0)
        lua.globals().standing = 9000
        self.assertEqual(choose(910002)[0][1].quest.id, 910002)
        self.assertEqual(choose(910003)[0][1].quest.id, 910001)

    def test_ready_followup_outside_current_step_is_recommended(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58)
        lua.execute("""
            C_QuestLog = {
                GetNumQuestLogEntries = function() return 1 end,
                GetInfo = function() return {questID=877, title="The Stagnant Oasis"} end,
                IsComplete = function(id) return id == 877 end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  The Stagnant Oasis", ns.ui.detail.text)
        self.assertIn("Tonga Runetotem", ns.ui.detail.text)

    def test_sawyer_followup_survives_leaving_its_route_step(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58, completed=[97001])
        self.assertIn("Pick up  Notarized Claim", ns.ui.detail.text)
        lua.execute("""
            C_QuestLog = {IsOnQuest = function(id) return id == 97006 end}
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  Notarized Claim", ns.ui.detail.text)
        self.assertIn("Royal Overseer Bauhaus", ns.ui.detail.text)
        lua.execute("completedQuests[97006] = true; Fire('QUEST_LOG_UPDATE')")
        self.assertNotIn("Notarized Claim", ns.ui.detail.text)

    def test_xp_pace_persists_at_current_level_and_excludes_logged_out_time(self):
        lua, ns = new_addon(use_actual_route=True, level=16)
        lua.execute("""
            now, xp = 0, 100
            function GetTime() return now end
            function UnitXP() return xp end
            function UnitXPMax() return 1000 end
            Fire("PLAYER_XP_UPDATE")
            now, xp = 60, 250
            Fire("PLAYER_XP_UPDATE")
            Fire("PLAYER_LOGOUT")
        """)
        self.assertEqual(ns.ui.pace.text, "9000 XP/hr  |  Next level ~5m")
        sample = dict(lua.globals().LevelingGuideDB.xpPace.items())
        resumed, tracker = new_addon(level=16, saved_state={"xpPace": sample})
        resumed.execute("""
            now, xp = 1800, 250
            function GetTime() return now end
            function UnitXP() return xp end
            function UnitXPMax() return 1000 end
            Fire("PLAYER_XP_UPDATE")
        """)
        self.assertEqual(tracker.ui.pace.text, ns.ui.pace.text)
        resumed.execute("""
            now, xp = 1810, 50
            Fire("PLAYER_XP_UPDATE")
            TEST_LEVEL = 17
            Fire("PLAYER_LEVEL_UP")
        """)
        self.assertEqual(tracker.ui.pace.text, "Measuring XP pace")

    def test_yeti_area_shows_live_objectives_then_turnin(self):
        lua, ns = new_addon(use_actual_route=True, level=58)
        for index, step in ns.steps.items():
            if step.id == "winterspring_55_58":
                while ns.getCurrentStep() > index:
                    button = lua.globals().frames.LevelingGuideBackButton
                    button.OnClick(button)
                break
        lua.execute("""
            fur, now = 3, 0
            function GetTime() return now end
            C_Map = {
                GetBestMapForUnit = function() return 1452 end,
                GetPlayerMapPosition = function()
                    return {GetXY = function() return 0.684, 0.428 end}
                end,
                GetMapWorldSize = function() return 1000, 1000 end,
            }
            C_QuestLog = {
                IsOnQuest = function(id) return id == 3783 or id == 93406 end,
                IsComplete = function(id) return id == 3783 and fur == 10 end,
                GetNumQuestLogEntries = function() return 1 end,
                GetInfo = function() return {questID=93406, title="Unfrozen Deliveries"} end,
                GetQuestObjectives = function(id)
                    if id == 93406 then return {{text = "1/4 Pieces of Missing Mail"}} end
                    return {{type = "item", text = fur .. "/10 Thick Yeti Fur", numFulfilled = fur, numRequired = 10}}
                end,
            }
            function GetPlayerFacing() return 0 end
        """)
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertEqual(ns.ui.navigationDistance.text, "")
        self.assertIn("3/10 Thick Yeti Fur", ns.ui.detail.text)
        self.assertIn("1/4 Pieces of Missing Mail", ns.ui.detail.text)
        self.assertIn("measuring collection pace", ns.ui.detail.text)
        lua.globals().now = 120
        lua.globals().fur = 7
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertIn("7/10 Thick Yeti Fur", ns.ui.detail.text)
        self.assertIn("~2m remaining", ns.ui.detail.text)
        lua.globals().now = 240
        ns.frame.OnUpdate(ns.frame, 1)
        self.assertIn("~3m remaining", ns.ui.detail.text)
        lua.globals().fur = 10
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertIn("Unfrozen Deliveries", ns.ui.detail.text)
        lua.execute("C_QuestLog.GetNumQuestLogEntries = function() return 0 end")
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertIn("Turn in", ns.ui.detail.text)
        self.assertTrue(ns.ui.navigationArrow.shown)

    def test_yeti_objective_targets_the_cave(self):
        lua, ns = new_addon(use_actual_route=True, level=58)
        quests = lua.table_from([lua.table_from({"id": 3783, "title": "Are We There, Yeti?"})])
        actions, _ = ns.nextActions(quests, lambda _: "objective", 58, None)
        point = actions[1].point
        self.assertEqual((point[1], point[2], point[3]), (1452, 0.684, 0.428))

    def test_navigation_updates_with_facing_and_map(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=16)
        lua.execute("""
            TEST_MAP = 1413
            TEST_FACING = 0
            C_Map = {
                GetBestMapForUnit = function() return TEST_MAP end,
                GetPlayerMapPosition = function()
                    return {GetXY = function() return 0.52, 0.33 end}
                end,
                GetMapWorldSize = function() return 1000, 1000 end,
                GetMapInfo = function() return {name = "The Barrens"} end,
            }
            function GetPlayerFacing() return TEST_FACING end
        """)
        lua.globals().Fire("QUEST_LOG_UPDATE")
        frame = ns.frame
        frame.OnUpdate(frame, 0.2)
        self.assertIn("yd away", ns.ui.navigationDistance.text)
        pointer = lua.globals().frames.LevelingGuidePointer
        self.assertTrue(pointer.shown)
        command = lua.globals().SlashCmdList.LEVELINGGUIDE
        command("arrow")
        self.assertFalse(pointer.shown)
        self.assertTrue(ns.db.trackerUI.hideArrow)
        command("arrow")
        self.assertTrue(pointer.shown)
        launcher = lua.globals().frames.LevelingGuideMinimapButton
        launcher.OnClick(launcher)
        launcher.OnClick(launcher)
        initial = ns.ui.navigationArrow.rotation
        lua.globals().TEST_FACING = 1
        frame.Hide(frame)
        driver = ns.ui.navigationDriver
        driver.OnUpdate(driver, 0.2)
        self.assertTrue(pointer.shown)
        self.assertAlmostEqual(ns.ui.navigationArrow.rotation, initial - 1)
        frame.Show(frame)
        lua.globals().TEST_MAP = 1411
        frame.OnUpdate(frame, 0.2)
        self.assertFalse(ns.ui.navigationArrow.shown)
        self.assertEqual(ns.ui.navigationDistance.text, "The Barrens")
        button = lua.globals().frames.LevelingGuidePinButton
        button.OnClick(button)
        self.assertRegex(lua.globals().lastMessage, r"The Barrens \(\d+\.\d, \d+\.\d\)")

    def test_catchup_uses_live_log_when_requested_and_keeps_dungeons(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=58,
                            saved_state={"currentStep": 1, "routeVersion": 1,
                                         "deferred": {"rfc": True}})
        lua.execute("""
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 1 end,
                GetInfo=function() return {questID=95248,title="To the Summit of Eternity",isComplete=true} end
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertEqual(ns.getCurrentStep(), 1)
        lua.globals().SlashCmdList.LEVELINGGUIDE("resume")
        selected = ns.steps[ns.getCurrentStep()]
        self.assertTrue(any(q.id == 95248 for q in selected.quests.values()))
        self.assertTrue(ns.db.deferred.rfc)

    def test_transport_routes_verified_boat_and_rejects_wrong_faction(self):
        lua, ns = new_addon(use_actual_route=True, faction="Alliance")
        lua.globals().guide = ns
        outbound, inbound, wrong = lua.execute("""
            local boat
            for _, link in ipairs(guide.routeLinks) do
                if link.id == "boat-menethil-theramore" then boat = link end
            end
            local function point(endpoint)
                for map, rect in pairs(guide.routeMaps) do
                    if rect.c == endpoint.c then
                        local x, y = guide.routes.toMap(map, endpoint.x, endpoint.y)
                        if x and x >= 0 and x <= 100 and y >= 0 and y <= 100 then return {map,x/100,y/100} end
                    end
                end
            end
            local function run(a, b, faction)
                return guide.transport.plan({origin=point(a),goal=point(b),faction=faction,known={},
                    walkQuery=function() error("Co-located dock fixture should need no connector") end}).result
            end
            local result = run(boat.a, boat.b, "Alliance")
            local reverse = run(boat.b, boat.a, "Alliance")
            local invalid = guide.transport.plan({origin=point(boat.a),goal=point(boat.b),faction="Horde",
                known={}, walkQuery=function(_,_,callback) callback(nil) end}).result
            return result, reverse, invalid
        """)
        self.assertEqual(outbound.legs[2].mode, "boat")
        self.assertEqual(inbound.legs[2].mode, "boat")
        self.assertEqual(outbound.seconds, inbound.seconds)
        self.assertEqual(wrong.status, "unavailable")

    def test_transport_navigation_retains_quest_destination_after_landing(self):
        lua, ns = new_addon(use_actual_route=True, faction="Alliance", race=1, level=38,
                            saved_state={"currentStep": 1, "routeVersion": 1})
        lua.globals().guide = ns
        lua.execute("""
            local restrictedSpeed = setmetatable({}, {
                __mul = function() error("restricted speed used in arithmetic") end,
            })
            function GetUnitSpeed() return restrictedSpeed end
            function issecretvalue(value) return value == restrictedSpeed end
            local map, x, y = 1437, .095, .597
            local goal = {1445,.62,.38}
            local action = {key="boat-test", quest={id=111111,title="Across the sea"},
                status="turnin", point=goal, points={goal}}
            C_Map = {
                GetBestMapForUnit=function() return map end,
                GetPlayerMapPosition=function() return {GetXY=function() return x,y end} end,
                GetMapInfo=function(id) return {name=tostring(id)} end,
            }
            function IsInInstance() return false end
            guide.nextActions=function() return {action} end
            guide.collectQuestActions=function() return {action} end
            guide.questLoop=function(_,anchor,_,_,done) done({anchor}) end
            guide.routes.find=function(fromMap,fx,fy,toMap,tx,ty,options)
                walkTarget = {toMap,tx,ty}
                local _, startX, startY = guide.routes.toWorld(fromMap,fx,fy)
                local _, endX, endY = guide.routes.toWorld(toMap,tx,ty)
                options.callback({pts={{X=startX,Y=startY},{X=endX,Y=endY}},rest={}})
                return {}
            end
            guide.transport.plan=function(request, done)
                assert(request.walkSpeed == 7)
                local result = {status="ready", seconds=400, legs={}}
                if request.origin[1] == 1437 then
                    result.legs[1]={mode="boat",from={1437,.095,.597},to={1445,.55,.34},name="Theramore boat"}
                end
                done(result)
                return {result=result,cancel=function() end}
            end
            function land() map,x,y = 1445,.55,.34; Fire("ZONE_CHANGED_NEW_AREA") end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertEqual(ns.ui.navigationDistance.text, "Take Theramore boat")
        self.assertIn("Across the sea", ns.ui.detail.text)
        lua.globals().land()
        self.assertEqual(list(lua.globals().walkTarget.values()), [1445, 62, 38])
        self.assertIn("Across the sea", ns.ui.detail.text)

    def test_crossroads_actions_unlock_follow_up_and_use_verified_map(self):
        lua, ns = new_addon(use_actual_route=True)
        quests = lua.table_from([
            lua.table_from({"id": 870, "title": "The Forgotten Pools"}),
            lua.table_from({"id": 877, "title": "The Stagnant Oasis"}),
        ])
        def pickup(_):
            return "pickup"
        actions, _ = ns.nextActions(quests, pickup, 16, None)
        self.assertEqual(len(actions), 1)
        self.assertEqual(actions[1].quest.id, 870)
        self.assertEqual(actions[1].point[1], 1413)
        self.assertAlmostEqual(actions[1].point[2], 0.522)
        actions, _ = ns.nextActions(quests, lambda quest: "done" if quest == 870 else "pickup", 16, None)
        self.assertEqual(actions[1].quest.id, 877)

    def test_forever_destinations_and_real_zone_suggestions(self):
        for race, faction in ((1, "Alliance"), (2, "Horde")):
            lua, ns = new_addon(use_actual_route=True, race=race, faction=faction, level=42)
            route = list(ns.steps.values())
            river = next(s for s in route if s.id.startswith("river_") and not s.dungeon)
            self.assertTrue(any(s.id.startswith("hyjal_") and s.level == 56 for s in route))
            self.assertTrue(any("kroldok" in s.id and s.dungeon for s in route))
            curated = {q.id for q in river.quests.values()}
            extras = ns.zoneExtras(river, race, faction, 1, river.level, lambda _: False)
            self.assertGreater(len(extras), 0)
            for quest in extras.values():
                self.assertNotIn(quest.id, curated)
                self.assertIn(quest.side, ("", faction[0].lower()))
                self.assertIsNone(quest.prev)
            lua.globals().SlashCmdList.LEVELINGGUIDE("forever off")
            self.assertFalse(any(s.id.startswith("river_") for s in ns.steps.values()))

    def test_every_playable_start_can_finish_solo(self):
        starts = {1:"northshire", 2:"valley", 3:"coldridge", 4:"shadowglen", 5:"deathknell",
                  6:"narache", 7:"coldridge", 8:"valley", 95:"zephras", 96:"zephras"}
        for race, origin in starts.items():
            with self.subTest(race=race):
                faction = "Alliance" if race in (1, 3, 4, 7, 95) else "Horde"
                lua, ns = new_addon(use_actual_route=True, race=race, faction=faction)
                self.assertIn(origin, ns.steps[1].id)
                self.assertEqual(ns.getCurrentStep(), 1)
                seen, dungeons = set(), []
                for i in range(1, len(ns.steps) + 1):
                    step = ns.steps[i]
                    self.assertNotIn(step.id, seen)
                    seen.add(step.id)
                    self.assertEqual(ns.getCurrentStep(), i)
                    if step.dungeon:
                        dungeons.append(step.id)
                    name = "Defer" if step.dungeon else "Next"
                    button = lua.globals().frames[f"LevelingGuide{name}Button"]
                    button.OnClick(button)
                self.assertEqual(ns.getCurrentStep(), len(ns.steps) + 1)
                self.assertGreaterEqual(ns.steps[len(ns.steps)].level, 55)
                if faction == "Horde":
                    self.assertEqual(dungeons[:3], ["rfc", "rol", "wc"])
                else:
                    self.assertNotIn("rfc", dungeons)

    def test_legacy_progress_uses_matching_route_stop(self):
        for race in (2, 96):
            lua, ns = new_addon(use_actual_route=True, race=race, legacy_step=28)
            self.assertEqual(ns.steps[ns.getCurrentStep()].id, "winterspring_55_58")
            self.assertTrue(lua.globals().LevelingGuideDB.deferred.rfc)
        _, ns = new_addon(use_actual_route=True, race=1, faction="Alliance", legacy_step=28)
        self.assertEqual(ns.getCurrentStep(), 1)

    def test_wait_for_identity_before_selecting_route(self):
        lua, ns = new_addon(use_actual_route=True, race=None, faction=None)
        self.assertIsNone(ns.frame)
        lua.globals().testRace, lua.globals().testFaction = 1, "Alliance"
        lua.globals().Fire("PLAYER_LOGIN")
        self.assertIn("northshire", ns.steps[1].id)

    def test_toc_load_order_and_slash_command(self):
        self.assertTrue((ADDON / "Route.lua").exists())
        self.assertLess(LUA_FILES.index("Route.lua"), LUA_FILES.index("Core.lua"))
        lua, _ = new_addon()
        self.assertEqual(lua.globals().SLASH_LEVELINGGUIDE1, "/levelingguide")
        self.assertEqual(lua.globals().SLASH_LEVELINGGUIDE2, "/skyguide")
        lua.globals().SlashCmdList.LEVELINGGUIDE()
        self.assertFalse(lua.globals().frames.LevelingGuideFrame.shown)
        lua.globals().SlashCmdList.LEVELINGGUIDE()
        self.assertTrue(lua.globals().frames.LevelingGuideFrame.shown)

    def test_forever_preference_switches_routes_preserving_step_and_reload(self):
        lua, ns = new_addon(saved_state={"currentStep": 1, "routeVersion": 1}, preference_route=True)
        self.assertEqual(ns.steps[ns.getCurrentStep()].id, "out1")
        self.assertIn("Forever optional quests", ns.ui.questStatus.text)
        command = lua.globals().SlashCmdList.LEVELINGGUIDE
        command("forever off")
        self.assertFalse(lua.globals().LevelingGuideDB.preferForever)
        self.assertEqual(ns.steps[ns.getCurrentStep()].id, "out1")
        self.assertNotIn("Forever optional quests", ns.ui.questStatus.text)
        resumed, resumed_ns = new_addon(saved_state={"currentStep": 1, "preferForever": False,
                                                      "routeVersion": 1})
        self.assertFalse(resumed.globals().LevelingGuideDB.preferForever)
        self.assertEqual(resumed_ns.steps[resumed_ns.getCurrentStep()].id, "out1")
        resumed.globals().SlashCmdList.LEVELINGGUIDE("forever on")
        self.assertTrue(resumed.globals().LevelingGuideDB.preferForever)
        self.assertEqual(resumed_ns.steps[resumed_ns.getCurrentStep()].id, "out1")

    def test_legacy_022_positional_progress_maps_by_step_id(self):
        probe, probe_ns = new_addon(use_actual_route=True, race=2, faction="Horde", level=55)
        old_index = next(i for i in range(1, len(probe_ns.routeFor(2, "Horde", False)) + 1)
                         if probe_ns.routeFor(2, "Horde", False)[i].id == "winterspring_55_58")
        lua, ns = new_addon(use_actual_route=True, race=2, faction="Horde", saved_step=old_index, level=55)
        self.assertEqual(ns.steps[ns.getCurrentStep()].id, "winterspring_55_58")
        self.assertEqual(lua.globals().LevelingGuideDB.currentStep, ns.getCurrentStep())

    def test_installed_route_initializes_and_selects_by_level(self):
        lua, ns = new_addon(level=60, use_actual_route=True)
        self.assertGreater(len(ns.steps), 0)
        step = ns.steps[ns.getCurrentStep()]
        self.assertFalse(step.dungeon)
        self.assertLessEqual(step.level, 60)
        self.assertIsNotNone(lua.globals().SlashCmdList.LEVELINGGUIDE)

    def test_start_at_level_relevant_outdoor_step(self):
        lua, ns = new_addon(level=16)
        self.assertEqual(ns.getCurrentStep(), 3)
        self.assertEqual(lua.globals().LevelingGuideDB.currentStep, 3)

    def test_back_next_defer_and_revisit_dungeon(self):
        lua, ns = new_addon()
        frames = lua.globals().frames
        frames.LevelingGuideNextButton.OnClick(frames.LevelingGuideNextButton)
        self.assertEqual(ns.getCurrentStep(), 2)
        self.assertTrue(frames.LevelingGuideDeferButton.shown)
        frames.LevelingGuideDeferButton.OnClick(frames.LevelingGuideDeferButton)
        self.assertEqual(ns.getCurrentStep(), 3)
        self.assertTrue(lua.globals().LevelingGuideDB.deferred.rfc)
        frames.LevelingGuideRevisitButton.OnClick(frames.LevelingGuideRevisitButton)
        self.assertEqual(ns.getCurrentStep(), 2)
        self.assertTrue(lua.globals().LevelingGuideDB.deferred.rfc)
        frames.LevelingGuideNextButton.OnClick(frames.LevelingGuideNextButton)
        self.assertEqual(ns.getCurrentStep(), 3)
        self.assertIsNone(lua.globals().LevelingGuideDB.deferred.rfc)

    def test_revisit_cycles_through_multiple_deferred_dungeons(self):
        lua, ns = new_addon(extra_dungeon=True)
        frames = lua.globals().frames
        nxt = frames.LevelingGuideNextButton
        nxt.OnClick(nxt)
        defer = frames.LevelingGuideDeferButton
        defer.OnClick(defer)
        defer.OnClick(defer)
        self.assertEqual(ns.getCurrentStep(), 4)
        revisit = frames.LevelingGuideRevisitButton
        revisit.OnClick(revisit)
        self.assertEqual(ns.getCurrentStep(), 2)
        self.assertFalse(frames.LevelingGuideBackButton.enabled)
        frames.LevelingGuideNextButton.OnClick(frames.LevelingGuideNextButton)
        self.assertEqual(ns.getCurrentStep(), 4)
        revisit.OnClick(revisit)
        self.assertEqual(ns.getCurrentStep(), 3)

    def test_starting_level_can_initialize_at_player_login(self):
        lua, ns = new_addon(with_level_api=False)
        self.assertEqual(lua.globals().LevelingGuideDB.currentStep, None)
        lua.execute("UnitLevel = function() return 16 end; Fire('PLAYER_LOGIN')")
        self.assertEqual(ns.getCurrentStep(), 3)
        self.assertEqual(lua.globals().LevelingGuideDB.currentStep, 3)

    def test_reload_during_revisit_returns_to_saved_outdoor_cursor(self):
        resumed, ns = new_addon(saved_state={"currentStep": 3, "returnStep": 3,
                                             "revisitStep": "rfc", "deferred": {"rfc": True}})
        self.assertEqual(ns.getCurrentStep(), 2)
        nxt = resumed.globals().frames.LevelingGuideNextButton
        nxt.OnClick(nxt)
        self.assertEqual(ns.getCurrentStep(), 3)
        self.assertIsNone(resumed.globals().LevelingGuideDB.deferred.rfc)

    def test_saved_progress_resume_and_invalid_saved_index(self):
        lua, _ = new_addon()
        lua.globals().frames.LevelingGuideNextButton.OnClick(lua.globals().frames.LevelingGuideNextButton)
        self.assertEqual(lua.globals().LevelingGuideDB.currentStep, 2)
        resumed, ns = new_addon(saved_step=2)
        self.assertEqual(ns.getCurrentStep(), 2)
        invalid, invalid_ns = new_addon(saved_step=999)
        self.assertEqual(invalid_ns.getCurrentStep(), 1)

    def test_quest_status_and_missing_optional_apis(self):
        lua, ns = new_addon(completed=[101])
        self.assertIn("Turned in", ns.ui.questStatus.text)
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertIn("Turned in", ns.ui.questStatus.text)
        lua, ns = new_addon(level=0, with_optional_apis=False)
        self.assertEqual(ns.getCurrentStep(), 1)
        lua.globals().SlashCmdList.LEVELINGGUIDE()
        self.assertFalse(lua.globals().frames.LevelingGuideFrame.shown)

    def test_forever_legacy_quest_log_signature_and_minus_one(self):
        lua, ns = new_addon()
        lua.execute('''
            IsQuestFlaggedCompleted = nil
            GetNumQuestLogEntries = function() return 1 end
            GetQuestLogTitle = function()
                return "First Errand", 1, nil, false, false, -1, nil, 101
            end
            Fire("QUEST_LOG_UPDATE")
        ''')
        self.assertIn("In progress", ns.ui.questStatus.text)
        lua.execute('''
            GetQuestLogTitle = function()
                return "First Errand", 1, nil, false, false, 1, nil, 101
            end
            Fire("QUEST_LOG_UPDATE")
        ''')
        self.assertIn("Ready to turn in", ns.ui.questStatus.text)
        lua.execute('''
            C_QuestLog = {GetLogIndexForQuestID=function() return -1 end}
            GetNumQuestLogEntries = function() return 0 end
            Fire("QUEST_LOG_UPDATE")
        ''')
        self.assertIn("Not started", ns.ui.questStatus.text)
        lua.execute('C_QuestLog.GetLogIndexForQuestID=function() return 2 end; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("In progress", ns.ui.questStatus.text)

    def test_route_completion_is_saved_and_back_works(self):
        lua, ns = new_addon(saved_step=3)
        button = lua.globals().frames.LevelingGuideNextButton
        button.OnClick(button)
        self.assertEqual(ns.getCurrentStep(), 4)
        self.assertEqual(lua.globals().LevelingGuideDB.currentStep, 4)
        self.assertEqual(ns.ui.heading.text, "You have reached the end of the guide")
        back = lua.globals().frames.LevelingGuideBackButton
        back.OnClick(back)
        self.assertEqual(ns.getCurrentStep(), 3)

    def test_empty_route_has_a_safe_fallback_screen(self):
        lua, ns = new_addon(empty_route=True)
        self.assertEqual(ns.getCurrentStep(), 1)
        self.assertEqual(ns.ui.heading.text, "No guide route is available")
        lua.globals().SlashCmdList.LEVELINGGUIDE()
        self.assertFalse(lua.globals().frames.LevelingGuideFrame.shown)


if __name__ == "__main__":
    unittest.main()
