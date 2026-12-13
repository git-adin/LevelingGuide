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
        function CreateFrame(_, name, parent)
            local f = {name=name, shown=true, parent=parent}
            function f:RegisterEvent(event) events[event] = self end
            function f:UnregisterEvent(event) events[event] = nil end
            function f:SetScript(key, callback) self[key] = callback end
            function f:SetSize(width, height) self.width, self.height = width, height end
            function f:GetWidth() return self.width end
            function f:GetSize() return self.width, self.height end
            function f:SetResizable() end
            function f:StartSizing() end
            function f:SetNormalTexture() end
            function f:GetHeight() return self.height end
            function f:SetHeight() end
            function f:SetPoint() end
            function f:ClearAllPoints() end
            function f:SetFrameStrata() end
            function f:SetClampedToScreen() end
            function f:SetMultiLine() end
            function f:SetAutoFocus() end
            function f:SetFontObject() end
            function f:SetMaxLetters() end
            function f:SetCursorPosition() end
            function f:SetVerticalScroll() end
            function f:SetFocus() self.focused = true end
            function f:ClearFocus() self.focused = false end
            function f:HighlightText() end
            function f:SetWidth(width) self.width = width end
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
            function f:GetText() return self.text end
            function f:Hide() self.shown=false; if self.OnHide then self:OnHide() end end
            function f:Show() self.shown=true; if self.OnShow then self:OnShow() end end
            function f:IsShown() return self.shown end
            function f:StartMoving() end
            function f:StopMovingOrSizing() end
            if parent and parent.name == "LevelingGuideOptions" then
                parent.buttons = parent.buttons or {}
                table.insert(parent.buttons, f)
            end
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
    def test_compact_resize_survives_refresh_and_reload(self):
        lua, ns = new_addon(use_actual_route=True, level=20)
        grip = lua.globals().frames.LevelingGuideResizeGrip
        grip.OnMouseDown(grip)
        ns.frame.SetSize(ns.frame, 360, 310)
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertEqual(ns.frame.GetSize(ns.frame), (360, 310))
        grip.OnMouseUp(grip)
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertEqual(ns.frame.GetSize(ns.frame), (360, 310))
        _, reloaded = new_addon(use_actual_route=True, level=20,
                                saved_state={"trackerUI": dict(ns.db.trackerUI)})
        self.assertEqual(reloaded.frame.GetSize(reloaded.frame), (360, 310))

    def test_orc_picks_up_sarkoth_while_tracking_boar_progress(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=1, completed=[4641],
                            saved_state={"currentStep": 1, "initialized": True, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .434,.650 end} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 1 end,
                GetInfo=function() return {questID=788,title="Cutting Teeth"} end,
                GetQuestObjectives=function() return {{text="2/10 Mottled Boar slain"}} end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Pick up  Sarkoth", ns.ui.detail.text)
        self.assertIn("Cutting Teeth", ns.ui.questStatus.text)
        self.assertIn("2/10 Mottled Boar slain", ns.ui.questStatus.text)

    def test_sarkoth_ready_to_turn_in_and_followup_delivery(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=2, completed=[4641, 788],
                            saved_state={"currentStep": 1, "initialized": True, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .407,.663 end} end,
            }
            local id = 790
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 2 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=id,title="Sarkoth",isComplete=id == 790} end
                    return {questID=789,title="Sting of the Scorpid"}
                end,
                GetQuestObjectives=function() return {{text="0/10 Scorpid Worker Tail"}} end,
            }
            function acceptSarkothFollowup()
                completedQuests[790], id = true, 804
                Fire("QUEST_LOG_UPDATE")
            end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  Sarkoth", ns.ui.detail.text)
        self.assertIn("Hana'zua", ns.ui.detail.text)
        lua.globals().acceptSarkothFollowup()
        self.assertIn("Turn in  Sarkoth", ns.ui.detail.text)
        self.assertIn("Gornek", ns.ui.detail.text)

    def test_adventurer_requires_a_live_journal_offer(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=4)
        lua.globals().guide = ns
        guessed, legacy, offered = lua.execute("""
            local quests = {{id=96652,title="The Adventurer"}}
            local function state() return "pickup" end
            local here = {1411,.43,.691}
            return #guide.collectQuestActions(quests,state,4),
                #guide.nextActions(quests,state,4,here),
                #guide.collectQuestActions(quests,state,5,nil,{offers={[96652]={point=here}}})
        """)
        self.assertEqual((guessed, legacy, offered), (0, 0, 1))

    def test_valley_exit_routes_to_senjin_before_brakk_delivery(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=5, completed=[794],
                            saved_state={"currentStep": 2, "initialized": True, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .435,.689 end} end,
                GetMapInfo=function() return {name="Durotar"} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 2 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=805,title="Report to Sen'jin Village"} end
                    return {questID=96652,title="The Adventurer"}
                end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Master Gadrin", ns.ui.detail.text)
        pin = lua.globals().frames.LevelingGuidePinButton
        pin.OnClick(pin)
        self.assertIn("Durotar (55.9, 74.7)", lua.globals().lastMessage)

    def test_camping_pickups_require_learned_professions(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=7)
        lua.globals().guide = ns
        modern, legacy, accepted, learned = lua.execute("""
            function GetProfessions() return 1, 2, nil, nil, 5, 6 end
            function GetProfessionInfo(index)
                if index == 1 then return "Tailoring",nil,75,nil,nil,nil,197 end
                if index == 2 then return "Enchanting",nil,4,nil,nil,nil,333 end
                if index == 5 then return "Cooking",nil,55,nil,nil,nil,185 end
                return "First Aid",nil,1,nil,nil,nil,129
            end
            local quests = {{id=97900,title="Camping 101: Blacksmithing"},
                            {id=97901,title="Camping 101: Enchanting"}}
            local function state(id) return id == 96604 and "done" or "pickup" end
            local current = guide.collectQuestActions(quests,state,7)
            local fallback = guide.nextActions(quests,state,7,{1411,.52,.474})
            local accepted = guide.collectQuestActions(quests,state,7,{{id=97900,status="turnin"}})
            GetProfessions, GetProfessionInfo = nil, nil
            GetNumSkillLines = function() return 1 end
            GetSkillLineInfo = function() return "Blacksmithing",false,nil,1 end
            return current[1].quest.id, fallback[1].quest.id, accepted[1].status,
                guide.collectQuestActions(quests,state,7)[1].quest.id
        """)
        self.assertEqual((modern, legacy, accepted, learned), (97901, 97901, "pickup", 97900))

    def test_razor_hill_unlocks_wreckage_before_the_coast(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=7, completed=[805],
                            saved_state={"currentStep": 2, "initialized": True, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .583,.482 end} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return completedQuests[784] and 1 or 2 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=818,title="A Solvent Spirit"} end
                    return {questID=784,title="Vanquish the Betrayers",isComplete=true}
                end,
                GetQuestObjectives=function() return {{text="0/4 Intact Makrura Eye"}} end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  Vanquish the Betrayers", ns.ui.detail.text)
        lua.execute('completedQuests[784]=true; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("Pick up  From The Wreckage", ns.ui.detail.text)

    def test_heglan_route_flags_the_wrong_way_initial_detour(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=8)
        lua.globals().guide = ns
        self.assertTrue(lua.execute("""
            local r = guide.routes
            local path = assert(r.find(1411,53.9,43.7,1411,58.6,45.6,
                {detailed=true,player=true,swim=false,preferRoads=true}))
            local from, nextPoint, goal = path.pts[1], path.pts[2], path.pts[#path.pts]
            return guide.walkApproachUnreliable(path,from.X,from.Y,nextPoint.X,nextPoint.Y,
                goal.X,goal.Y,path.yards)
        """))

    def test_durotar_coast_shows_nearby_handin_and_keeps_working_after_threat(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=8, completed=[784, 823, 805],
                            saved_state={"currentStep": 2, "initialized": True, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            local x,y,id = .587,.457,99048
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return x,y end} end,
                GetMapWorldSize=function() return 5287.5,3525 end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 3 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=id,title=id == 99048 and "A Missing Hand" or "Threat from Below",
                        isComplete=id == 99049} end
                    if i == 2 then return {questID=825,title="From The Wreckage...."} end
                    return {questID=818,title="A Solvent Spirit"}
                end,
                GetQuestObjectives=function(quest)
                    if quest == 825 then return {{text="0/3 Gnomish Tools"}} end
                    if quest == 818 then return {{text="0/4 Intact Makrura Eye"},{text="0/8 Crawler Mucus"}} end
                    return {{text="Find Heglan"}}
                end,
            }
            function finishThreat()
                completedQuests[99048],x,y,id = true,.612,.450,99049
                Fire("QUEST_LOG_UPDATE")
            end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  A Missing Hand", ns.ui.detail.text)
        self.assertIn("Gnomish Tools", ns.ui.detail.text)
        lua.globals().finishThreat()
        self.assertIn("Gnomish Tools", ns.ui.detail.text)
        self.assertNotIn("Turn in  Threat from Below", ns.ui.detail.text)

    def test_echo_isles_do_here_includes_zalazane_trolls(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=9, completed=[784, 805, 823],
                            saved_state={"currentStep": 2, "initialized": True, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            function GetSubZoneText() return "Echo Isles" end
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .676,.826 end} end,
                GetMapWorldSize=function() return 5287.5,3525 end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 3 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=815,title="Break a Few Eggs"} end
                    if i == 2 then return {questID=826,title="Zalazane"} end
                    return {questID=825,title="From The Wreckage....",isComplete=true}
                end,
                GetQuestObjectives=function(id)
                    if id == 815 then return {{text="2/3 Taillashers' Eggs"}} end
                    return {{text="3/8 Hexed Troll slain"},{text="6/8 Voodoo Troll slain"},
                        {text="0/1 Zalazane's Head"}}
                end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Do here", ns.ui.detail.text)
        self.assertIn("Break a Few Eggs", ns.ui.detail.text)
        self.assertIn("Zalazane", ns.ui.detail.text)
        self.assertIn("3/8 Hexed Troll slain", ns.ui.detail.text)
        self.assertIn("6/8 Voodoo Troll slain", ns.ui.detail.text)

    def test_finished_wreckage_continues_to_isles_with_solvent_spirit_progress(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=8, completed=[784, 805, 823, 99048],
                            saved_state={"currentStep": 2, "initialized": True, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return coastalX or .629,coastalY or .463 end} end,
            }
            local ids = {818,825,99049,815,97901}
            C_QuestLog = {
                GetNumQuestLogEntries=function() return #ids end,
                GetInfo=function(i)
                    return {questID=ids[i],title=({"A Solvent Spirit","From The Wreckage....",
                        "Threat from Below","Break a Few Eggs","Camping 101: Enchanting"})[i],isComplete=i==2 or i==3 or i==4 and eggsReady or i==1 and solventReady}
                end,
                GetQuestObjectives=function(id)
                    if id==818 then
                        if eggsReady then return {{text="4/4 Intact Makrura Eye",finished=true},
                            {text="6/8 Crawler Mucus"}} end
                        return {{text="1/4 Intact Makrura Eye"},{text="1/8 Crawler Mucus"}}
                    end
                    return {{text="0/3 Taillashers' Eggs"}}
                end,
            }
            function continueSouth()
                coastalX, coastalY = .639,.566
                Fire("QUEST_LOG_UPDATE")
            end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Break a Few Eggs", ns.ui.detail.text)
        self.assertIn("1/4 Intact Makrura Eye", ns.ui.questStatus.text)
        self.assertIn("1/8 Crawler Mucus", ns.ui.questStatus.text)
        lua.globals().continueSouth()
        self.assertIn("Break a Few Eggs", ns.ui.detail.text)
        self.assertNotIn("Camping 101", ns.ui.detail.text)
        self.assertEqual(ns.ui.questStatus.text.count("A Solvent Spirit"), 1)
        lua.execute('eggsReady=true; coastalX,coastalY=.676,.826; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("A Solvent Spirit", ns.ui.detail.text)
        self.assertNotIn("Along the way", ns.ui.questStatus.text)
        lua.execute('solventReady=true; Fire("QUEST_LOG_UPDATE")')
        self.assertNotIn("Do  A Solvent Spirit", ns.ui.detail.text)

    def test_kolkar_crag_before_senjin_handins(self):
        lua, ns = new_addon(use_actual_route=True, race=2, level=9, completed=[784,805,823],
                            saved_state={"currentStep":2, "initialized":True, "routeVersion":1})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1411 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .611,.868 end} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 3 end,
                GetInfo=function(i)
                    if i==1 then return {questID=786,title="Thwarting Kolkar Aggression",isComplete=plansDone} end
                    if i==2 then return {questID=818,title="A Solvent Spirit",isComplete=true} end
                    return {questID=96873,title="A Pain in the Neck",isComplete=true}
                end,
                GetQuestObjectives=function()
                    return {{text="0/1 Valley of Trials plans"},{text="0/1 Sen'jin plans"},{text="0/1 Orgrimmar plans"}}
                end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Thwarting Kolkar Aggression", ns.ui.detail.text)
        lua.execute('plansDone=true; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("Turn in", ns.ui.detail.text)

    def test_camping_skill_training_stays_off_route_until_turnin_is_usable(self):
        lua, ns = new_addon(use_actual_route=True, level=10, race=2)
        lua.globals().guide = ns
        self.assertEqual(lua.execute("""
            local rank = 4
            GetProfessions = function() return 1 end
            GetProfessionInfo = function() return "Enchanting",nil,rank,nil,nil,nil,333 end
            local quest = {id=97901,title="Camping 101: Enchanting"}
            local function count(status)
                local function state() return status end
                return #guide.collectQuestActions({quest},state,10), #guide.nextActions({quest},state,10)
            end
            local a,b=count("objective")
            local c,d=count("turnin")
            rank=20
            local e,f=count("turnin")
            return a,b,c,d,e,f
        """), (0,0,0,0,1,1))

    def test_riverglades_local_work_defers_feralas_delivery(self):
        _, probe = new_addon(use_actual_route=True, level=41, race=2)
        step = next(i for i, value in probe.steps.items() if value.id == "river_horde_riverbank")
        lua, ns = new_addon(use_actual_route=True, level=41, race=2,
                            saved_state={"currentStep": step, "initialized": True, "routeVersion": 1,
                                         "trackerUI": {"previewOpen": True}})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 2548 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .556,.544 end} end,
                GetMapInfo=function(id) return {name=id==1444 and "Feralas" or "Riverglades"} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 2 end,
                GetInfo=function(i)
                    if i==1 then return {questID=95033,title="On the Other Side",isComplete=true} end
                    return {questID=95982,title="Not My Circus",isComplete=true}
                end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertNotIn("On the Other Side", ns.ui.detail.text)
        self.assertIn("Later", ns.ui.questStatus.text)
        self.assertIn("On the Other Side", ns.ui.questStatus.text)
        self.assertIn("Feralas", ns.ui.questStatus.text)

    def test_launcher_is_independent_of_minimap_and_hides_in_edit_mode(self):
        lua, ns = new_addon(use_actual_route=True)
        self.assertTrue(lua.execute("""
            local launcher = frames.LevelingGuideMinimapButton
            return launcher.parent == UIParent and launcher:IsShown()
        """))
        lua.execute('EditModeManagerFrame={IsShown=function() return true end}')
        ns.ui.navigationDriver.OnUpdate(ns.ui.navigationDriver, 0.2)
        self.assertFalse(lua.globals().frames.LevelingGuideMinimapButton.shown)
        lua.execute('EditModeManagerFrame=nil')
        ns.ui.navigationDriver.OnUpdate(ns.ui.navigationDriver, 0.2)
        self.assertTrue(lua.globals().frames.LevelingGuideMinimapButton.shown)

    def test_generated_quick_handoffs_keep_faction_gates_and_cannot_anchor(self):
        lua, ns = new_addon(use_actual_route=True)
        lua.globals().guide = ns
        count, maps, horde, alliance, anchors = lua.execute("""
            local count, maps = 0, 0
            for map, quests in pairs(guide.quickQuestsByMap) do
                maps = maps + 1
                for _, quest in ipairs(quests) do
                    local data = guide.questActions[quest.id]
                    assert(quest.quick and quest.deliver and data.start[1] == map and data.finish[1] == map)
                    count = count + 1
                end
            end
            local quests = guide.quickQuestsByMap[1411]
            local function state(id) return id == 794 and "done" or "pickup" end
            local function offered(side, race)
                for _, action in ipairs(guide.collectQuestActions(quests,state,5,{}, {faction=side,race=race})) do
                    if action.quest.id == 805 then return true end
                end
                return false
            end
            local anchors = guide.nextActions(quests,state,5,{1411,.52,.43})
            return count,maps,offered("Horde",2),offered("Alliance",1),#anchors
        """)
        self.assertGreaterEqual(count, 50)
        self.assertGreaterEqual(maps, 20)
        self.assertTrue(horde)
        self.assertFalse(alliance)
        self.assertEqual(anchors, 0)

    def test_silverpine_quick_pickups_share_hub_without_taking_over(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=16)
        lua.globals().guide = ns
        actions, only_quick, locked = lua.execute("""
            local shortlist
            for _, step in ipairs(guide.steps) do
                if step.id == "silverpine_14_16" then shortlist = step.quests end
            end
            local quests, quick = {}, {}
            for _, quest in ipairs(shortlist) do
                if quest.id == 447 or quest.quick then quests[#quests+1] = quest end
                if quest.quick then quick[#quick+1] = quest end
            end
            local function state() return "pickup" end
            local here = {1421,.429,.409}
            local planned = guide.nextActions(quests,state,16,here)
            local alone = guide.nextActions(quick,state,16,here)
            local available = guide.collectQuestActions(quick,state,16,{}, {faction="Horde",race=96})
            return planned, alone, available
        """)
        self.assertEqual(actions[1].quest.id, 447)
        self.assertIn(428, [action.quest.id for action in actions.values()])
        self.assertEqual(len(only_quick), 0)
        self.assertNotIn(429, [action.quest.id for action in locked.values()])
        self.assertNotIn(438, [action.quest.id for action in locked.values()])

    def test_silverpine_recipe_turnin_replays_sepulcher_flight_approach(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=17)
        lua.globals().guide = ns
        plan = lua.execute("""
            return guide.transport.plan({
                origin={1421,.388,.162},goal={1458,.486,.694},faction="Horde",known={[10]=true,[11]=true},
                walkQuery=function(a,b,callback)
                    callback(guide.routes.find(a[1],a[2]*100,a[3]*100,b[1],b[2]*100,b[3]*100,
                        {preferRoads=true,swim=false,detailed=true}))
                end,
            }).result
        """)
        self.assertEqual(plan.status, "ready")
        self.assertEqual([leg.mode for leg in plan.legs.values()], ["walk", "taxi", "walk"])
        self.assertEqual(plan.legs[2].fromTaxi, 10)
        self.assertEqual(plan.legs[2].toTaxi, 11)
        self.assertAlmostEqual(plan.legs[1].path.yards, 1145, delta=40)

    def test_sepulcher_routes_recipe_to_spiders_instead_of_dungeon_objective(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=17)
        rol = next(i for i, s in probe.steps.items() if s.id == "rol")
        lua, ns = new_addon(use_actual_route=True, race=96, level=17,
                            saved_state={"currentStep": rol, "routeVersion": 1})
        lua.globals().guide = ns
        lua.execute("""
            C_Map = {
                GetBestMapForUnit=function() return 1421 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .486,.388 end} end,
                GetMapWorldSize=function() return 4200,2800 end,
                GetMapInfo=function() return {name="Silverpine Forest"} end,
            }
            function IsInInstance() return false end
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 2 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=92401,title="A Frightened Request"} end
                    return {questID=447,title="A Recipe For Death"}
                end,
                GetQuestObjectives=function(id)
                    if id == 447 then return {{text="0/6 Grizzled Bear Heart"},{text="0/6 Skittering Blood"}} end
                    return {{text="Investigate Edward"}}
                end,
            }
            guide.questLoop=function(_,anchor,_,_,done) done({anchor}) end
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Head to the spiders", ns.ui.detail.text)
        self.assertNotIn("A Frightened Request", ns.ui.detail.text)
        pin = lua.globals().frames.LevelingGuidePinButton
        pin.OnClick(pin)
        self.assertIn("Silverpine Forest (35.7, 14.0)", lua.globals().lastMessage)

    def test_rol_last_pickup_routes_to_entrance_before_unrelated_turnin(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=18)
        rol = next(i for i, step in probe.steps.items() if step.id == "rol")
        lua, ns = new_addon(use_actual_route=True, race=96, level=18,
                            completed=[356, 99156, 447, 450, 451],
                            saved_state={"currentStep": rol, "routeVersion": 1})
        lua.execute("""
            local ids = {92401, 92421, 92422, 1061, 95216}
            local count = 4
            C_Map = {
                GetBestMapForUnit=function() return 1420 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .54,.68 end} end,
                GetMapWorldSize=function() return 4200,2800 end,
                GetMapInfo=function() return {name="Tirisfal Glades"} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return count end,
                GetInfo=function(i) return {questID=ids[i],title="Quest " .. ids[i],
                    isComplete=i == 4 and 1 or nil} end,
                GetQuestObjectives=function() return {{text="Do the objective"}} end,
            }
            Fire("QUEST_LOG_UPDATE")
            count = 5
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Enter  Ruins of Lordaeron", ns.ui.detail.text)
        self.assertIn("4 dungeon quests in your log", ns.ui.detail.text)
        pin = lua.globals().frames.LevelingGuidePinButton
        pin.OnClick(pin)
        self.assertIn("Tirisfal Glades (63.3, 67.5)", lua.globals().lastMessage)

    def test_rol_exit_prefers_nearby_delivery_and_calls_out_elevators(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=18)
        rol = next(i for i, step in probe.steps.items() if step.id == "rol")
        lua, ns = new_addon(use_actual_route=True, race=96, level=18,
                            saved_state={"currentStep": rol, "routeVersion": 1})
        lua.execute("""
            local ids = {97288, 92401, 95204, 92421, 95216}
            playerY = .155
            C_Map = {
                GetBestMapForUnit=function() return 1458 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .659,playerY end} end,
                GetMapWorldSize=function() return 959,640 end,
                GetMapInfo=function() return {name="Undercity"} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return #ids end,
                GetInfo=function(i)
                    return {questID=ids[i],title="Quest " .. ids[i],
                        isComplete=(i ~= 1 and i ~= 3) and 1 or nil}
                end,
                GetQuestObjectives=function() return {{text="Deliver the item"}} end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("Turn in  Crest of Lordaeron", ns.ui.detail.text)
        self.assertIn("Take the elevators down", ns.ui.detail.text)
        lua.globals().playerY = .36
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertIn("Turn in  Crest of Lordaeron", ns.ui.detail.text)
        self.assertNotIn("Take the elevators down", ns.ui.detail.text)

    def test_dungeon_reminder_is_opt_in_and_dismissal_keeps_outdoor_route(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=13,
                            saved_state={"currentStep": 1, "routeVersion": 1})
        frames = lua.globals().frames
        self.assertFalse(frames.LevelingGuideDungeonReminder.IsShown(frames.LevelingGuideDungeonReminder))
        ns.db.trackerUI.dungeonReminders = True
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertTrue(frames.LevelingGuideDungeonReminder.IsShown(frames.LevelingGuideDungeonReminder))
        current = ns.db.currentStep
        dismiss = frames.LevelingGuideDungeonReminderDismiss
        dismiss.OnClick(dismiss)
        self.assertTrue(any(ns.db.dungeonRemindersSeen.values()))
        self.assertEqual(current, ns.db.currentStep)
        self.assertIsNone(ns.db.returnStep)
        self.assertFalse(frames.LevelingGuideDungeonReminder.IsShown(frames.LevelingGuideDungeonReminder))

    def test_silverpine_arrow_prefers_the_road_to_the_sepulcher(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=16)
        for x, y in ((57.3, 12.9), (55.8, 14.8)):
            with self.subTest(x=x, y=y):
                path = ns.routes.find(1421, x, y, 1421, 42.9, 40.9, lua.table_from({
                    "detailed": True, "swim": False, "preferRoads": True,
                }))
                self.assertTrue(all(path.pts[index].road for index in range(2, 9)))
                self.assertLess(path.yards, 1300)

    def test_dungeon_tracking_matches_cross_route_and_unlisted_instances(self):
        lua, ns = new_addon(use_actual_route=True, faction="Horde", race=96, level=40)
        lua.execute("""
            function IsInInstance() return true,"party" end
            function GetInstanceInfo() return currentDungeon end
            currentDungeon = "Scarlet Monastery - Library"
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 4 end,
                GetInfo=function(i)
                    if i == 1 then return {isHeader=true,title="Scarlet Monastery"} end
                    if i == 2 then return {questID=990001,title="Library quest"} end
                    if i == 3 then return {isHeader=true,title="An Unlisted Dungeon"} end
                    return {questID=990002,title="Unlisted quest"}
                end,
                GetQuestObjectives=function() return {{text="0/1 Dungeon objective"}} end,
            }
            Fire("PLAYER_ENTERING_WORLD")
        """)
        self.assertIn("Library quest", ns.ui.detail.text)
        self.assertNotIn("Unlisted quest", ns.ui.detail.text)
        lua.execute('currentDungeon="An Unlisted Dungeon"; Fire("PLAYER_ENTERING_WORLD")')
        self.assertIn("Unlisted quest", ns.ui.detail.text)
        self.assertNotIn("Library quest", ns.ui.detail.text)

    def test_rfc_tracks_inside_a_different_route_step_and_flight_hides_arrow(self):
        lua, ns = new_addon(use_actual_route=True, level=16, race=96)
        original = ns.getCurrentStep()
        lua.execute("""
            function IsInInstance() return inside == true, "party" end
            function GetInstanceInfo()
                if inside then return "Ragefire Chasm","party",nil,nil,nil,nil,nil,389 end
                return "Kalimdor","none",nil,nil,nil,nil,nil,1
            end
            function UnitOnTaxi() return flying end
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 2 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=5761,title="Slaying the Beast"} end
                    return {questID=870,title="The Forgotten Pools"}
                end,
                GetQuestObjectives=function() return {{text="0/1 Dungeon objective"}} end,
            }
            inside=true
            Fire("PLAYER_ENTERING_WORLD")
        """)
        self.assertEqual(ns.getCurrentStep(), original)
        self.assertIn("Slaying the Beast", ns.ui.detail.text)
        self.assertNotIn("The Forgotten Pools", ns.ui.detail.text)
        lua.execute('inside=false; flying=true; Fire("PLAYER_ENTERING_WORLD")')
        self.assertFalse(ns.ui.navigationArrow.shown)
        self.assertEqual(ns.ui.navigationDistance.text, "In flight")

    def test_wailing_caverns_instance_id_wins_over_outdoor_map_and_taxi_state(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=20)
        wc = next(i for i, step in probe.steps.items() if step.id == "wc")
        lua, ns = new_addon(use_actual_route=True, race=96, level=20,
                            saved_state={"currentStep": wc, "routeVersion": 1})
        lua.globals().guide = ns
        lua.execute("""
            function IsInInstance() return false,"none" end
            function GetInstanceInfo() return "The Barrens","none",nil,nil,nil,nil,nil,43 end
            function UnitOnTaxi() return true end
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 2 end,
                GetInfo=function(i)
                    if i == 1 then return {questID=1486,title="Deviate Hides"} end
                    return {questID=877,title="The Stagnant Oasis"}
                end,
                GetQuestObjectives=function() return {{text="0/1 Dungeon objective"}} end,
            }
            Fire("ZONE_CHANGED_INDOORS")
        """)
        self.assertIn("Deviate Hides", ns.ui.detail.text)
        self.assertNotIn("The Stagnant Oasis", ns.ui.detail.text)
        self.assertFalse(ns.ui.navigationArrow.shown)
        self.assertNotEqual(ns.ui.navigationDistance.text, "In flight")
        pickups = lua.execute("""
            for _, action in ipairs(guide.collectQuestActions(guide.steps[...].quests,
                    function() return "pickup" end, 20)) do
                if action.quest.id == 6981 then return true end
            end
            return false
        """, wc)
        self.assertFalse(pickups)

    def test_rol_prerequisites_and_exploring_horde_city_filters(self):
        lua, ns = new_addon(use_actual_route=True, level=18, race=96)
        lua.globals().guide = ns
        blocked, unlocked, org, bluff = lua.execute("""
            local quests = {{id=92422,title="Wrath"},{id=95216,title="Plague"}}
            local function pickups(done)
                return guide.collectQuestActions(quests,function(id)
                    return done[id] and "done" or "pickup"
                end,18,{}, {race=96,faction="Horde"})
            end
            local row = {id=93739,title="Exploring the Horde",status="objective",objectives={
                {finished=true},{finished=true},{text="Speak with Cairne"},{text="Speak with Sylvanas"},
            }}
            local function explore(map)
                return guide.collectQuestActions({},function() return "objective" end,18,{row},{currentMap=map})
            end
            return pickups({[356]=true}), pickups({[356]=true,[99156]=true,[451]=true}),
                explore(1454), explore(1456)
        """)
        self.assertEqual(len(blocked), 0)
        self.assertEqual(len(unlocked), 2)
        self.assertEqual(len(org), 0)
        self.assertEqual(bluff[1].objectiveIndex, 3)
        self.assertEqual(bluff[1].point[1], 1456)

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

    def test_ratchet_tusks_are_hidden_during_dungeon_prep(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=20)
        wc = next(i for i, step in probe.steps.items() if step.id == "wc")
        lua, ns = new_addon(use_actual_route=True, race=96, level=20,
                            saved_state={"currentStep": wc, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1413 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .637,.386 end} end,
                GetMapWorldSize=function() return 10133,6756 end,
                GetMapInfo=function() return {name="The Barrens"} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return 1 end,
                GetInfo=function() return {questID=899,title="Consumed by Hatred"} end,
                GetQuestObjectives=function() return {{text="0/60 Bristleback Quilboar Tusk"}} end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertNotIn("Along the way", ns.ui.questStatus.text)
        self.assertNotIn("Bristleback Quilboar Tusk", ns.ui.questStatus.text)
        self.assertNotIn("Consumed by Hatred", ns.ui.detail.text)
        actions = ns.nextActions(lua.table_from([lua.table_from({"id": 899})]),
                                 lua.eval('function() return "turnin" end'), 20)
        self.assertEqual(actions[0][1].npc, "Mankrik")

    def test_ratchet_dungeon_prep_routes_stagnant_oasis_before_outdoor_grinds(self):
        probe_lua, probe = new_addon(use_actual_route=True, race=96, level=20)
        path = probe.routes.find(1413, 63.6, 43, 1413, 55.6, 42.8, probe_lua.table_from({
            "detailed": True, "swim": False, "preferRoads": True, "player": True,
        }))
        self.assertAlmostEqual(path.yards, 1394, delta=30)
        wc = next(i for i, step in probe.steps.items() if step.id == "wc")
        lua, ns = new_addon(use_actual_route=True, race=96, level=20, completed=[870],
                            saved_state={"currentStep": wc, "routeVersion": 1})
        lua.execute("""
            function IsInInstance() return false end
            function GetPlayerFacing() return 0 end
            C_Map = {
                GetBestMapForUnit=function() return 1413 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .636,.430 end} end,
                GetMapWorldSize=function() return 10133,6756 end,
                GetMapInfo=function() return {name="The Barrens"} end,
            }
            local ids = {899, 887, 895, 877}
            C_QuestLog = {
                GetNumQuestLogEntries=function() return #ids end,
                GetInfo=function(i) return {questID=ids[i],title="Quest " .. ids[i]} end,
                GetQuestObjectives=function(id) return {{text=id == 877
                    and "0/1 Test the Dried Seeds" or "Gather items"}} end,
            }
            Fire("QUEST_LOG_UPDATE")
        """)
        self.assertIn("The Stagnant Oasis", ns.ui.detail.text)
        self.assertNotIn("Consumed by Hatred", ns.ui.detail.text)
        pin = lua.globals().frames.LevelingGuidePinButton
        pin.OnClick(pin)
        self.assertIn("The Barrens (55.6, 42.8)", lua.globals().lastMessage)

    def test_wc_cave_pickups_then_altered_beings_instead_of_port(self):
        _, probe = new_addon(use_actual_route=True, race=96, level=21)
        wc = next(i for i, step in probe.steps.items() if step.id == "wc")
        lua, ns = new_addon(use_actual_route=True, race=96, level=21, completed=[870, 877],
                            saved_state={"currentStep": wc, "routeVersion": 1})
        lua.execute("""
            local ids = {880, 959}
            function IsInInstance() return false end
            C_Map = {
                GetBestMapForUnit=function() return 1413 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .451,.352 end} end,
                GetMapWorldSize=function() return 10133,6756 end,
                GetMapInfo=function() return {name="The Barrens"} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return #ids end,
                GetInfo=function(i) return {questID=ids[i],title="Quest " .. ids[i]} end,
                GetQuestObjectives=function() return {{text="0/1 Objective"}} end,
            }
            Fire("QUEST_LOG_UPDATE")
            function acceptCaveQuests()
                ids[3], ids[4] = 1486, 1487
                Fire("QUEST_LOG_UPDATE")
            end
        """)
        self.assertIn("Deviate Hides", ns.ui.detail.text)
        self.assertIn("Deviate Eradication", ns.ui.detail.text)
        lua.globals().acceptCaveQuests()
        self.assertIn("Altered Beings", ns.ui.detail.text)
        self.assertNotIn("Trouble at the Docks", ns.ui.detail.text)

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

    def test_mode_a_holds_the_pin_and_requires_opt_in_for_nearby_work(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=59)
        lua.globals().guide = ns
        lua.execute('''
            C_Map = {
                GetBestMapForUnit=function() return 2482 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .544,.638 end} end,
            }
            function IsInInstance() return false end
            local main = {key="96979:objective",quest={id=96979,title="Sacred Refreshment"},
                status="objective",point={2482,.419,.456},stop=1}
            local nearby = {key="96296:turnin",quest={id=96296,title="Fetid Corruption"},
                status="turnin",point={2482,.544,.638},stop=2}
            guide.nextActions = function() return {main} end
            guide.collectQuestActions = function() return ready and {main,nearby} or {main} end
            guide.questLoop = function(_, _, _, _, done)
                done(ready and {nearby,main} or {main})
            end
            guide.routes.find = function(_,_,_,_,_,_,options)
                if options.callback then options.callback(nil) end
                return {}
            end
            function chooseOption(label)
                SlashCmdList.LEVELINGGUIDE("settings")
                for _, button in ipairs(frames.LevelingGuideOptions.buttons) do
                    if button:IsShown() and button.text:find(label, 1, true) then
                        button:OnClick()
                        return
                    end
                end
                error("Missing menu option " .. label)
            end
            chooseOption("Start playtest trace")
            chooseOption("Committed hub loops")
            ready = true
            Fire("QUEST_LOG_UPDATE")
        ''')
        self.assertEqual(ns.db.routeTestMode, "a")
        self.assertIn("Sacred Refreshment", ns.ui.detail.text)
        self.assertIn("Nearby (optional) · Fetid Corruption", ns.ui.questStatus.text)
        command = lua.globals().SlashCmdList.LEVELINGGUIDE
        lua.globals().chooseOption("Do nearby work")
        self.assertIn("Fetid Corruption", ns.ui.detail.text)
        lua.globals().chooseOption("Return to pinned stop")
        self.assertIn("Sacred Refreshment", ns.ui.detail.text)
        command("nearby")
        lua.execute('ready = false; Fire("QUEST_LOG_UPDATE")')
        self.assertIn("Sacred Refreshment", ns.ui.detail.text)
        trace = ns.playTrace.export(ns.playTrace)
        self.assertIn("DETOUR_START", trace)
        self.assertIn("DETOUR_RETURN", trace)
        self.assertIn("DETOUR_END", trace)
        self.assertIn("source=pinned", trace)

    def test_mode_b_switches_in_place_and_rejoins_at_the_target_level(self):
        cases = (
            (96, "Horde", 22, 24, 1413, "hillsbrad_22_24", "stonetalon_24_26", "Northern Barrens",
             (4921, 899, 868), 527),
            (1, "Alliance", 18, 20, 1433, "wetlands_18_22", "duskwood_20_26", "Redridge Mountains",
             (125, 127, 244, 246), 469),
        )
        for race, faction, level, target, map_id, branch_id, rejoin, title, quests, remote in cases:
            with self.subTest(faction=faction):
                _, initial = new_addon(use_actual_route=True, race=race, faction=faction, level=level)
                index = next(i for i, step in initial.steps.items() if step.id == branch_id)
                lua, ns = new_addon(use_actual_route=True, race=race, faction=faction, level=level,
                                    saved_state={"routeVersion": 1, "currentStep": index}, completed=quests)
                lua.globals().mapID, lua.globals().remoteQuest = map_id, remote
                lua.execute('''
                    C_Map = {
                        GetBestMapForUnit=function() return mapID end,
                        GetPlayerMapPosition=function() return {GetXY=function() return .50,.50 end} end,
                    }
                    function IsInInstance() return false end
                    C_QuestLog = {
                        GetNumQuestLogEntries=function() return 1 end,
                        GetInfo=function() return {questID=remoteQuest,title="Remote hand-in",isComplete=true} end,
                        IsComplete=function(id) return id==remoteQuest end,
                    }
                ''')
                command = lua.globals().SlashCmdList.LEVELINGGUIDE
                command("mode b")
                lua.globals().Fire("QUEST_LOG_UPDATE")
                self.assertEqual(ns.db.currentStep, index)
                self.assertEqual(ns.steps[index].id, branch_id)
                self.assertIn(title, ns.ui.heading.text)
                self.assertIn(f"Stay here until level {target}", ns.ui.questStatus.text)
                self.assertNotIn("Remote hand-in", ns.ui.detail.text)
                self.assertFalse(lua.globals().frames.LevelingGuideNextButton.enabled)
                lua.globals().frames.LevelingGuideNextButton.OnClick()
                self.assertEqual(ns.db.currentStep, index)
                command("mode a")
                self.assertEqual(ns.steps[index].id, branch_id)
                self.assertIsNone(ns.steps[index].regionalUntil)
                command("mode b")
                resumed_lua, resumed = new_addon(use_actual_route=True, race=race, faction=faction, level=level,
                                                  saved_state={"routeVersion": ns.db.routeVersion,
                                                               "currentStep": ns.db.currentStep,
                                                               "routeTestMode": ns.db.routeTestMode}, completed=quests)
                self.assertEqual(resumed.db.routeTestMode, "b")
                self.assertEqual(resumed.getCurrentStep(), index)
                self.assertEqual(resumed.steps[index].regionalUntil, target)
                resumed_lua.globals().SlashCmdList.LEVELINGGUIDE("trace start")
                resumed_lua.globals().TEST_LEVEL = target
                resumed_lua.globals().Fire("PLAYER_LEVEL_UP", target)
                self.assertEqual(resumed.steps[resumed.getCurrentStep()].id, rejoin)
                self.assertIn(f"REGIONAL_REJOIN | b L{level} {branch_id} - | from={branch_id} to={rejoin}",
                              resumed.playTrace.export(resumed.playTrace))
                if faction == "Horde":
                    self.assertTrue(resumed.db.deferred.sfk)
                    frames = resumed_lua.globals().frames
                    frames.LevelingGuideRevisitButton.OnClick()
                    self.assertEqual(resumed.steps[resumed.getCurrentStep()].id, "sfk")
                    resumed_lua.globals().SlashCmdList.LEVELINGGUIDE("mode a")
                    frames.LevelingGuideNextButton.OnClick()
                    self.assertEqual(resumed.steps[resumed.getCurrentStep()].id, rejoin)

    def test_playtest_trace_records_game_events_and_exports_without_duplicates(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=19)
        lua.execute('''
            traceClock, progress, xp = 100, 0, 15
            function GetTime() return traceClock end
            function UnitXP() return xp end
            function UnitXPMax() return 1000 end
            C_Map = {
                GetBestMapForUnit=function() return 1413 end,
                GetPlayerMapPosition=function() return {GetXY=function() return .50,.32 end} end,
            }
            C_QuestLog = {
                GetNumQuestLogEntries=function() return accepted and 1 or 0 end,
                GetInfo=function() return {questID=865,title="Raptor Horns",isComplete=progress==2} end,
                GetQuestObjectives=function() return {{text=progress.."/2 Raptor Horns",finished=progress==2}} end,
            }
            Fire("QUEST_LOG_UPDATE")
        ''')
        self.assertEqual(ns.db.playTrace.seq, 0)
        command = lua.globals().SlashCmdList.LEVELINGGUIDE
        command("trace start")
        lua.execute('accepted=true; Fire("QUEST_LOG_UPDATE"); progress=1; Fire("QUEST_LOG_UPDATE")')
        before = ns.db.playTrace.seq
        lua.globals().Fire("QUEST_LOG_UPDATE")
        self.assertEqual(ns.db.playTrace.seq, before)
        lua.execute('''
            progress=2; Fire("QUEST_LOG_UPDATE")
            traceClock=107; Fire("QUEST_TURNED_IN",865,3100)
            xp=415; Fire("PLAYER_XP_UPDATE", "player")
            accepted=false; Fire("QUEST_LOG_UPDATE")
        ''')
        command("mode a")
        command("trace note Case Sensitive | Test")
        command("trace stop")
        export = ns.playTrace.export(ns.playTrace)
        for expected in ("QUEST_LOG_ADD", "quest=865 objective 1/2", "quest=865 turnin", "+00:00:07 | QUEST_TURNED_IN",
                         "quest=865 rewardXP=3100", "xp=415/1000", "QUEST_LOG_REMOVE", "current -> a",
                         "Case Sensitive   Test", "SESSION_END"):
            self.assertIn(expected, export)
        self.assertIn("1413@50.0,32.0", export)
        before = ns.db.playTrace.seq
        lua.globals().Fire("QUEST_TURNED_IN", 865, 3100)
        self.assertEqual(ns.db.playTrace.seq, before)
        command("trace show")
        self.assertTrue(lua.globals().frames.LevelingGuideTrace.shown)

    def test_playtest_trace_retains_recent_history_when_reloaded(self):
        lua, ns = new_addon()
        ns.playTrace.setEnabled(ns.playTrace, True)
        for index in range(1205):
            ns.playTrace.record(ns.playTrace, "NOTE", f"sample={index}")
        restored = ns.attachPlayTrace(ns.db, "LevelingGuide", 2, "Horde")
        lines = restored.export(restored).splitlines()
        self.assertEqual(len(lines), 1201)
        self.assertIn("events 8-1207", lines[0])
        self.assertNotIn("sample=0", "\n".join(lines))
        self.assertIn("sample=1204", lines[-2])
        self.assertIn("reload/login", lines[-1])

    def test_quick_notes_log_when_trace_is_stopped_and_confirm_success(self):
        lua, ns = new_addon(use_actual_route=True, race=96, level=19)
        lua.execute('''
            function GetServerTime() return 1796500000 end
            confirmationTimers = {}
            C_Timer = {After=function(delay, callback) confirmationTimers[#confirmationTimers+1]=callback end}
        ''')
        frames = lua.globals().frames
        note_button = frames.LevelingGuideNoteButton
        self.assertEqual(note_button.text, "Note")
        note_button.OnClick()
        editor = frames.LevelingGuideNoteInput
        self.assertTrue(editor.focused)
        editor.OnEnterPressed()
        self.assertTrue(frames.LevelingGuideNote.shown)
        self.assertEqual(ns.db.playTrace.seq, 0)
        editor.SetText(editor, "Arrow pointed back to an old camp")
        editor.OnEnterPressed()
        self.assertFalse(frames.LevelingGuideNote.shown)
        self.assertFalse(editor.focused)
        self.assertEqual(note_button.text, "Logged")
        self.assertIn("Note logged (#1)", lua.globals().lastMessage)
        export = ns.playTrace.export(ns.playTrace)
        self.assertIn("@1796500000 | NOTE | current L19", export)
        self.assertIn("Arrow pointed back to an old camp", export)
        self.assertFalse(ns.playTrace.enabled(ns.playTrace))
        lua.globals().SlashCmdList.LEVELINGGUIDENOTE("Another note")
        self.assertIn("Note logged (#2)", lua.globals().lastMessage)
        lua.globals().confirmationTimers[1]()
        self.assertEqual(note_button.text, "Logged")
        lua.globals().confirmationTimers[2]()
        self.assertEqual(note_button.text, "Note")
        lua.globals().SlashCmdList.LEVELINGGUIDENOTE("")
        self.assertTrue(frames.LevelingGuideNote.shown)
        self.assertEqual(editor.text, "")
        editor.OnEscapePressed()
        self.assertFalse(frames.LevelingGuideNote.shown)
        self.assertEqual(ns.db.playTrace.seq, 2)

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

    def test_pickup_route_marks_only_collection_work_near_the_walk(self):
        lua, ns = new_addon(use_actual_route=True)
        lua.globals().guide = ns
        result = lua.execute("""
            local function action(id, status, point, multiCount)
                return {key=tostring(id), quest={id=id}, status=status, point=point,
                    points={point}, multiCount=multiCount, trackable=true}
            end
            guide.routes.toWorld = function(map,x,y) return 0,x*100,y*100 end
            local start = {1413,.50,.50}
            local pickup = action(1,"pickup",{1413,.54,.50})
            local collection = action(2,"objective",{1413,.52,.505},true)
            local distant = action(3,"objective",{1413,.52,.60},true)
            local result
            guide.questLoop(start, pickup, {pickup,collection,distant}, function(a,b,ready)
                local _,ax,ay = guide.routes.toWorld(a[1],a[2]*100,a[3]*100)
                local _,bx,by = guide.routes.toWorld(b[1],b[2]*100,b[3]*100)
                local length = math.sqrt((ax-bx)^2+(ay-by)^2)
                ready({pts={{X=ax,Y=ay},{X=bx,Y=by}},yards=length,cost=length,tier=0})
            end, function(plan) result = plan end, true)
            return result
        """)
        self.assertEqual(result[1].quest.id, 1)
        self.assertTrue(result.alongside["2"])
        self.assertIsNone(result.alongside["3"])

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

    def test_walk_progress_rejoins_after_wide_turn_with_small_position_updates(self):
        lua, ns = new_addon(use_actual_route=True)
        points = lua.eval("{{X=0,Y=0},{X=50,Y=0},{X=50,Y=55},{X=110,Y=55},{X=170,Y=55}}")
        self.assertEqual(ns.walkProgress(points, 2, 83, 56, 1, 82, 56), (4, 1))
        self.assertEqual(ns.walkProgress(points, 2, 83, 56, 1, 84, 56)[0], 2)
        points[3].link = True
        self.assertEqual(ns.walkProgress(points, 2, 83, 56, 1, 82, 56)[0], 2)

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
            local map, x, y = 1437, .12, .617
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
                    local origin, junction, dock = {1437,.12,.617}, {1437,.11,.607}, {1437,.095,.597}
                    local function approach(from,to)
                        local path
                        guide.routes.find(from[1],from[2]*100,from[3]*100,to[1],to[2]*100,to[3]*100,
                            {callback=function(result) path=result end})
                        return {mode="walk",from=from,to=to,path=path}
                    end
                    result.legs = {approach(origin,junction), approach(junction,dock),
                        {mode="boat",from=dock,to={1445,.55,.34},name="Theramore boat"}}
                end
                done(result)
                return {result=result,cancel=function() end}
            end
            function reachJunction() x,y = .11,.607; Fire("ZONE_CHANGED_NEW_AREA") end
            function reachDock() x,y = .095,.597; Fire("ZONE_CHANGED_NEW_AREA") end
            function land() map,x,y = 1445,.55,.34; Fire("ZONE_CHANGED_NEW_AREA") end
            Fire("QUEST_LOG_UPDATE")
        """)
        pin = lua.globals().frames.LevelingGuidePinButton
        pin.OnClick(pin)
        self.assertIn("(11.0, 60.7)", lua.globals().lastMessage)
        lua.globals().reachJunction()
        pin.OnClick(pin)
        self.assertIn("(9.5, 59.7)", lua.globals().lastMessage)
        lua.globals().reachDock()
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
