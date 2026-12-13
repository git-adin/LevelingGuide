-- SPDX-License-Identifier: GPL-3.0-or-later
local addonName, ns = ...
ns = ns or {}
local refreshGuide, initializeGuide, savePace, readOffers
local checkTaxiOffer
local waitingForIdentity
local characterRace, characterFaction

local function findStep(steps, id)
    if not id then return nil end
    for index, step in ipairs(steps or {}) do
        if step.id == id then return index end
    end
end

local function translateCursor(fromSteps, toSteps, index)
    index = tonumber(index)
    if not index then return nil end
    if index == #fromSteps + 1 then return #toSteps + 1 end
    local step = fromSteps[index]
    if not step then return nil end
    local exact = findStep(toSteps, step.id)
    if exact then return exact end
    local closest, distance
    for i, candidate in ipairs(toSteps) do
        if not candidate.dungeon then
            local delta = math.abs(candidate.level - step.level)
            if not distance or delta < distance then closest, distance = i, delta end
        end
    end
    return closest
end

function ns.keepRegionalActions(actions, map)
    if not map then return end
    for i = #actions, 1, -1 do
        local action = actions[i]
        local points = {}
        for _, point in ipairs(action.points or {}) do
            if point[1] == map then points[#points + 1] = point end
        end
        if action.points then action.points = points end
        if not action.point or action.point[1] ~= map then action.point = points[1] end
        if not action.point then table.remove(actions, i) end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, loadedAddon, rewardXP)
    if event == "GOSSIP_SHOW" or event == "GOSSIP_CLOSED" then
        if readOffers then readOffers(event == "GOSSIP_SHOW") end
        return
    end
    if event == "PLAYER_LOGOUT" then
        if savePace then savePace() end
        if ns.playTrace then ns.playTrace:record("SESSION_END", "logout/reload") end
        return
    end
    if event == "QUEST_TURNED_IN" then
        if ns.playTrace then ns.playTrace:turnIn(loadedAddon, rewardXP) end
        return
    end
    if event == "TAXIMAP_OPENED" then
        if checkTaxiOffer then checkTaxiOffer() end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" and not waitingForIdentity and refreshGuide then
        if initializeGuide then initializeGuide(event) end
        refreshGuide(true)
        return
    end
    if event == "QUEST_LOG_UPDATE" or event == "PLAYER_LEVEL_UP" or event == "PLAYER_XP_UPDATE"
        or event == "UPDATE_FACTION" or event == "SKILL_LINES_CHANGED" or event == "BAG_UPDATE_DELAYED" or event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        if event == "QUEST_LOG_UPDATE" and initializeGuide then initializeGuide(event) end
        if refreshGuide then
            refreshGuide(event == "QUEST_LOG_UPDATE", event == "PLAYER_LEVEL_UP" or event == "PLAYER_XP_UPDATE")
        end
        return
    end
    if (event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD") and not waitingForIdentity then
        if initializeGuide then initializeGuide(event) end
        return
    end
    if event == "ADDON_LOADED" then
        if loadedAddon ~= addonName then return end
    elseif not waitingForIdentity then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    local preferForever = not (type(LevelingGuideDB) == "table" and LevelingGuideDB.preferForever == false)
    local mode = type(LevelingGuideDB) == "table" and LevelingGuideDB.routeTestMode
    if mode ~= "a" and mode ~= "b" then mode = "current" end

    if ns.routeFor then
        local _, _, race = UnitRace("player")
        local faction = UnitFactionGroup("player")
        characterRace, characterFaction = race, faction
        local selected = ns.routeFor(race, faction, preferForever, mode)
        if not selected then
            waitingForIdentity = true
            self:RegisterEvent("PLAYER_LOGIN")
            self:RegisterEvent("PLAYER_ENTERING_WORLD")
            return
        end
        waitingForIdentity = nil
        ns.steps = selected
        if type(LevelingGuideDB) ~= "table" and type(SkyborneGuideDB) == "table" and faction == "Horde" then
            LevelingGuideDB = ns.importProgress(SkyborneGuideDB, ns.routeFor(race, faction, false))
        end
        SkyborneGuideDB = nil
    end
    if type(LevelingGuideDB) ~= "table" then LevelingGuideDB = {} end
    if LevelingGuideDB.preferForever == nil then LevelingGuideDB.preferForever = true end
    local db = LevelingGuideDB
    db.routeTestMode = mode
    ns.playTrace = ns.attachPlayTrace(db, addonName, characterRace, characterFaction)
    local experiment = {}
    db.deferred = type(db.deferred) == "table" and db.deferred or {}
    local steps = type(ns.steps) == "table" and ns.steps or {}
    local cursor = tonumber(db.currentStep)
    if db.routeVersion == nil then
        local legacyRoute = ns.routeFor and ns.routeFor(characterRace, characterFaction, false) or steps
        if type(legacyRoute) == "table" and legacyRoute ~= steps then
            cursor = translateCursor(legacyRoute, steps, cursor) or cursor
            if db.revisitStep then
                db.returnStep = translateCursor(legacyRoute, steps, db.returnStep) or db.returnStep
            end
        end
        db.routeVersion = 1
    end
    local needsInitialStep = cursor == nil
    local needsCatchUp

    local function playerLevel()
        if type(UnitLevel) == "function" then
            local level = tonumber(UnitLevel("player"))
            if level and level > 0 then return level end
        end
        return 1
    end
    local function hasPlayerLevel()
        if type(UnitLevel) ~= "function" then return false end
        local level = tonumber(UnitLevel("player"))
        return level ~= nil and level > 0
    end
    local function firstRelevantStep()
        local firstOutdoor, best = 1, nil
        for index, step in ipairs(steps) do
            if not step.dungeon then
                if not best then firstOutdoor = index end
                if tonumber(step.level) and step.level <= playerLevel() then best = index end
            end
        end
        return best or firstOutdoor
    end
    if not cursor or cursor % 1 ~= 0 or cursor < 1 or cursor > #steps + 1 then
        needsCatchUp = ns.nextActions and (not db.initialized or db.currentStep ~= nil)
        cursor = #steps > 0 and firstRelevantStep() or 1
        needsInitialStep = not hasPlayerLevel()
    else
        needsInitialStep = false
    end
    if not needsInitialStep and not needsCatchUp then db.currentStep = cursor end
    local current = cursor
    if type(db.returnStep) == "number" and db.revisitStep then
        local revisitIndex
        for index, step in ipairs(steps) do
            if step.id == db.revisitStep and step.dungeon then revisitIndex = index; break end
        end
        if revisitIndex and db.returnStep >= 1 and db.returnStep <= #steps + 1 then
            current = revisitIndex
        else
            db.returnStep, db.revisitStep = nil, nil
        end
    else
        db.returnStep, db.revisitStep = nil, nil
    end

    local frame = CreateFrame("Frame", "LevelingGuideFrame", UIParent)
    frame:SetSize(440, ns.nextActions and 220 or 350)
    frame:SetPoint("CENTER")
    db.trackerUI = type(db.trackerUI) == "table" and db.trackerUI or {}
    local settings = db.trackerUI
    if settings.layout ~= "route" then settings.layout = "slim" end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.GetPoint then
            local point, _, relative, x, y = self:GetPoint()
            settings.point, settings.relative, settings.x, settings.y = point, relative, x, y
        end
    end)
    if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
    if settings.point and settings.relative and frame.ClearAllPoints then
        frame:ClearAllPoints()
        frame:SetPoint(settings.point, UIParent, settings.relative, settings.x, settings.y)
    end
    local backdrop = frame:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints(frame)
    backdrop:SetColorTexture(0.035, 0.055, 0.075, settings.opacity or 0.54)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -15)
    title:SetText("Leveling Guide")
    local progress = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    progress:SetPoint("TOPRIGHT", -18, -19)
    local pace = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pace:SetPoint("TOPRIGHT", -18, -35)
    local lastTime, lastXP
    local function updatePace()
        if not (GetTime and UnitXP and UnitXPMax and hasPlayerLevel()) then return end
        local now = GetTime()
        local xp, maximum, level = UnitXP("player"), UnitXPMax("player"), playerLevel()
        if level >= 60 then db.xpPace = nil; pace:SetText(""); return end
        if not xp or not maximum or maximum <= 0 then return end
        local sample = db.xpPace
        if type(sample) ~= "table" or sample.level ~= level
            or type(sample.gained) ~= "number" or type(sample.elapsed) ~= "number" then
            sample = {level = level, gained = 0, elapsed = 0}
            db.xpPace = sample
            lastTime, lastXP = nil, nil
        elseif lastXP and xp < lastXP then
            -- The client can publish the XP rollover before the new level.
            return
        end
        if lastTime then
            sample.elapsed = sample.elapsed + math.max(0, now - lastTime)
            sample.gained = sample.gained + xp - lastXP
        end
        lastTime, lastXP = now, xp
        if sample.elapsed < 30 or sample.gained <= 0 then pace:SetText("Measuring XP pace"); return end
        local rate = sample.gained / sample.elapsed
        local minutes = math.ceil(math.max(0, maximum - xp) / rate / 60)
        local eta = minutes >= 60 and ("%dh %02dm"):format(math.floor(minutes / 60), minutes % 60)
            or ("%dm"):format(minutes)
        pace:SetText(("%d XP/hr  |  Next level ~%s"):format(math.floor(rate * 3600 + 0.5), eta))
    end
    savePace = updatePace
    self:RegisterEvent("PLAYER_LOGOUT")
    local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 18, -52)
    heading:SetWidth(404)
    heading:SetJustifyH("LEFT")

    local scroll = CreateFrame("ScrollFrame", "LevelingGuideScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -9)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 55)
    local content = CreateFrame("Frame", "LevelingGuideScrollContent", scroll)
    content:SetSize(390, 1)
    scroll:SetScrollChild(content)
    local detail = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    detail:SetPoint("TOPLEFT", 0, 0)
    detail:SetWidth(390)
    detail:SetJustifyH("LEFT")
    detail:SetSpacing(3)
    local questStatus = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    questStatus:SetPoint("TOPLEFT", detail, "BOTTOMLEFT", 0, -12)
    questStatus:SetWidth(390)
    questStatus:SetJustifyH("LEFT")

    local backButton, nextButton, closeButton, deferButton, revisitButton, pinButton, detailsButton
    local applyLayout, resizeText, applyTextSize, fitSlim
    local displayedStep
    local expanded, activePin = false, nil
    local activeObjectives, compactText, trackingQuest = {}, "", nil
    local localWork, enRouteQuest, nearbyHandins = {}, nil, {}
    local loggedObjectives, trackedObjectives = {}, {}
    local loggedIDs, readyTurnins, acceptedRows = {}, {}, nil
    local lastRoutePosition
    local loop, useLoop
    local loopTag = "LevelingGuideQuestLoop"
    local updateNavigation, navigationArrow, navigationDistance, toggleArrow, guideUI, travelPin
    local resumeFromQuests
    local function button(name, label, x, width, callback)
        local b = CreateFrame("Button", name, frame, "UIPanelButtonTemplate")
        b:SetSize(width, 25)
        b:SetPoint("BOTTOMLEFT", x, 16)
        b:SetText(label)
        b:SetScript("OnClick", callback)
        return b
    end
    local completed = {}
    local position
    local gossipNPC, gossipOffers, gossipPoint
    readOffers = function(open)
        gossipNPC, gossipOffers, gossipPoint = nil, nil, nil
        if open and UnitName and C_GossipInfo and C_GossipInfo.GetAvailableQuests then
            local name = UnitName("npc")
            local quests = C_GossipInfo.GetAvailableQuests()
            if name and type(quests) == "table" then
                gossipNPC, gossipOffers, gossipPoint = name, {}, position()
                for _, quest in ipairs(quests) do
                    if quest.questID then gossipOffers[quest.questID] = quest end
                end
            end
        end
        if refreshGuide then refreshGuide() end
    end
    local function questState(id)
        local api = type(C_QuestLog) == "table" and C_QuestLog or nil
        if completed[id] then return "|cff55dd55[Turned in]|r " end
        if api and type(api.IsQuestFlaggedCompleted) == "function" and api.IsQuestFlaggedCompleted(id) then return "|cff55dd55[Turned in]|r " end
        if type(IsQuestFlaggedCompleted) == "function" and IsQuestFlaggedCompleted(id) then return "|cff55dd55[Turned in]|r " end
        if api and type(api.IsComplete) == "function" and api.IsComplete(id) then return "|cff55dd55[Ready to turn in]|r " end
        if api and type(api.ReadyForTurnIn) == "function" and api.ReadyForTurnIn(id) then return "|cff55dd55[Ready to turn in]|r " end
        if api and type(api.IsOnQuest) == "function" and api.IsOnQuest(id) then return "|cffffcc55[In progress]|r " end
        if api and type(api.GetLogIndexForQuestID) == "function" then
            local logIndex = api.GetLogIndexForQuestID(id)
            if type(logIndex) == "number" and logIndex > 0 then return "|cffffcc55[In progress]|r " end
        end
        if type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function" then
            for index = 1, GetNumQuestLogEntries() do
                -- Forever's legacy signature places isHeader fourth, isComplete sixth, and questID eighth.
                local _, _, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(index)
                if not isHeader and questID == id then
                    local ready = isComplete == true or isComplete == 1
                    return ready and "|cff55dd55[Ready to turn in]|r " or "|cffffcc55[In progress]|r "
                end
            end
        end
        return "|cffaaaaaa[Not started]|r "
    end
    local function statusFor(id)
        local status = questState(id)
        if status:find("Turned in", 1, true) then return "done" end
        if status:find("Ready to turn in", 1, true) then return "turnin" end
        if status:find("In progress", 1, true) then return "objective" end
        local data = gossipOffers and ns.questActions and ns.questActions[id]
        if data and data.source == gossipNPC and not gossipOffers[id] then return "unavailable" end
        return "pickup"
    end

    local barkskinGoals = {[94504] = "Neutral", [96666] = "Friendly"}

    position = function()
        if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
        local map = C_Map.GetBestMapForUnit("player")
        local point = map and C_Map.GetPlayerMapPosition(map, "player")
        if point and point.GetXY then
            local x, y = point:GetXY()
            if issecretvalue and (issecretvalue(map) or issecretvalue(x) or issecretvalue(y)) then return end
            if type(map) == "number" and type(x) == "number" and type(y) == "number"
                and map > 0 and x >= 0 and x <= 1 and y >= 0 and y <= 1 and (x > 0 or y > 0) then
                return {map, x, y}
            end
        end
    end

    local function readObjectivesInLog()
        local quests, accepted = {}, {}
        loggedIDs = {}
        readyTurnins = {}
        local api = C_QuestLog or {}
        local count = api.GetNumQuestLogEntries or GetNumQuestLogEntries
        local header
        for index = 1, count and count() or 0 do
            local id, title, complete, frequency
            if api.GetInfo then
                local info = api.GetInfo(index)
                if info and info.isHeader then
                    header = info.title
                elseif info then
                    id, title, complete, frequency = info.questID, info.title, info.isComplete, info.frequency
                end
            elseif GetQuestLogTitle then
                local name, _, _, isHeader, _, ready, cadence, questID = GetQuestLogTitle(index)
                if isHeader then header = name else id, title, complete, frequency = questID, name, ready, cadence end
            end
            if not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 then
                title = title or ("Quest " .. id)
                local data = ns.questActions and ns.questActions[id]
                local status = statusFor(id)
                loggedIDs[id] = true
                local repeatable = type(frequency) == "number" and frequency > 0
                if not repeatable and type(api.IsRepeatableQuest) == "function" then
                    local ok, result = pcall(api.IsRepeatableQuest, id)
                    repeatable = ok and result == true
                end
                if status ~= "done" or repeatable then
                    -- Presence in the log establishes acceptance even when the status API is absent.
                    status = (status == "turnin" or complete == true or complete == 1) and "turnin" or "objective"
                    local row = {id = id, title = title, status = status, header = header}
                    if status == "objective" and api.GetQuestObjectives then
                        local ok, objectives = pcall(api.GetQuestObjectives, id)
                        if ok and type(objectives) == "table" then row.objectives = objectives end
                    end
                    accepted[#accepted + 1] = row
                end
                local routeAllowed = not ns.professionRouteAllowed or ns.professionRouteAllowed(title, status)
                if routeAllowed and data and status == "turnin" and data.finish then
                    readyTurnins[#readyTurnins + 1] = {id = id, title = title}
                elseif routeAllowed and data and status == "objective" and data.objective and not data.passiveObjectives and not barkskinGoals[id] then
                    quests[#quests + 1] = {quest = {id = id, title = title}, point = data.objective}
                end
            end
        end
        return quests, accepted
    end

    resumeFromQuests = function(explicit)
        if not ns.catchUp or not ns.nextActions or db.revisitStep or not hasPlayerLevel() then return false end
        local objectives, accepted = readObjectivesInLog()
        loggedObjectives, acceptedRows = objectives, accepted
        local context = {level = playerLevel(), cursor = explicit and cursor or nil,
            position = position(), explicit = explicit, active = {}, ready = {}, rewarded = {}}
        for _, row in ipairs(accepted) do
            local bucket = row.status == "turnin" and context.ready or context.active
            bucket[row.id] = true
        end
        if ns.questEvidence and context.position then
            context.locations = {}
            local currentMap = context.position[1]
            local live = ns.questEvidence(accepted, {currentMap})
            local nearest = {}
            local function consider(id, points)
                for _, point in ipairs(points or {}) do
                    if point[1] == currentMap then
                        local delta = (point[2] - context.position[2])^2 + (point[3] - context.position[3])^2
                        if not nearest[id] or delta < nearest[id] then
                            context.locations[id], nearest[id] = point, delta
                        end
                    end
                end
            end
            for id, row in pairs(live) do
                consider(id, row.points)
                for _, points in pairs(row.indexed) do consider(id, points) end
                for _, points in pairs(row.byID) do consider(id, points) end
            end
        end
        local checked = {}
        for _, step in ipairs(steps) do
            for _, quest in ipairs(step.quests or {}) do
                if not checked[quest.id] then
                    checked[quest.id] = true
                    if not context.active[quest.id] and not context.ready[quest.id]
                        and statusFor(quest.id) == "done" then context.rewarded[quest.id] = true end
                end
            end
        end
        local result = ns.catchUp(steps, context)
        if not result or not result.index then return false end
        ns.playTrace:record("RESUME", ("step=%s source=%s"):format(steps[result.index] and steps[result.index].id or "end", result.reason or "?"))
        cursor, current, db.currentStep = result.index, result.index, result.index
        needsCatchUp, initializeGuide = false, nil
        db.initialized = true
        refreshGuide()
        if explicit and print then print("Leveling Guide resumed at " .. (steps[current].title or steps[current].id)) end
        return true
    end

    local function invalidateLoop()
        if not loop then return end
        loop.generation = loop.generation + 1
        if ns.routes and ns.routes.cancel then ns.routes.cancel(loopTag) end
    end

    local function needsUndercityElevator(here, goal)
        -- The city map overlays the surface ruins and the underground city.
        return here and goal and here[1] == 1458 and goal[1] == 1458
            and here[2] >= 0.60 and here[2] <= 0.72 and here[3] <= 0.26 and goal[3] >= 0.30
    end

    local dungeonNamesByInstance = {[389] = "Ragefire Chasm", [43] = "Wailing Caverns"}
    local showingDungeon = false
    local function insideDungeon()
        local name, instanceType, _, _, _, _, _, instanceID
        if GetInstanceInfo then name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo() end
        if issecretvalue then
            if issecretvalue(name) then name = nil end
            if issecretvalue(instanceType) then instanceType = nil end
            if issecretvalue(instanceID) then instanceID = nil end
        end
        local inside, kind
        if IsInInstance then inside, kind = IsInInstance() end
        local knownName = dungeonNamesByInstance[instanceID]
        if instanceType == "party" or knownName or inside and kind == "party" then
            return true, knownName or name or GetRealZoneText and GetRealZoneText()
        end
        return false
    end

    local function dungeonKey(name)
        if not name or issecretvalue and issecretvalue(name) then return end
        local key = name:lower():gsub("%s*%b()", ""):gsub("^the ", "")
            :gsub("%s*[:%-].*$", ""):gsub("[^%w]", "")
        if key == "stockades" or key == "stormwindstockades" then return "stockade" end
        if key == "scarletlibrary" or key == "scarletarmory" or key == "scarletcathedral"
            or key == "scarletgraveyard" then return "scarletmonastery" end
        return key ~= "" and key or nil
    end
    local dungeonQuests, dungeonForQuest
    local function dungeonMembers(key)
        if not dungeonQuests then
            dungeonQuests = {}
            dungeonForQuest = {}
            local function indexRoute(route)
                for _, step in ipairs(route or {}) do
                    if step.dungeon then
                        local name = dungeonKey(step.title)
                        if name then
                            local ids = dungeonQuests[name] or {}
                            for _, quest in ipairs(step.quests or {}) do
                                if not quest.dungeonPrep then
                                    ids[quest.id] = true
                                    dungeonForQuest[quest.id] = step.title:gsub("%s*%b()", "")
                                end
                            end
                            dungeonQuests[name] = ids
                        end
                    end
                end
            end
            indexRoute(steps)
            if ns.routeFor then
                indexRoute(ns.routeFor(1, "Alliance", true))
                indexRoute(ns.routeFor(3, "Alliance", true))
                indexRoute(ns.routeFor(96, "Horde", true))
            end
        end
        return dungeonQuests[key]
    end
    local outdoorDungeonObjectives = {
        [959] = true, [6981] = true, [1052] = true, [93601] = true,
        [6563] = true, [6626] = true, [92346] = true,
    }
    local runCurrentDungeon
    local function dungeonPlan(step, here)
        local prepared, turnins, pending = {}, {}, {}
        local logStatus, logRows, members = {}, {}, {}
        for _, quest in ipairs(step.quests or {}) do members[quest.id] = true end
        for _, row in ipairs(acceptedRows or {}) do
            if members[row.id] then
                logStatus[row.id] = row.status
                logRows[#logRows + 1] = row
            end
        end
        local function dungeonStatus(id) return logStatus[id] or statusFor(id) end
        for _, quest in ipairs(step.quests or {}) do
            local status = dungeonStatus(quest.id)
            if not quest.dungeonPrep and not outdoorDungeonObjectives[quest.id] then
                if status == "objective" and not quest.deliver then prepared[#prepared + 1] = quest end
                if status == "turnin" or status == "objective" and quest.deliver then
                    turnins[#turnins + 1] = quest
                end
            end
        end
        for _, action in ipairs(ns.collectQuestActions(step.quests, dungeonStatus, playerLevel(), logRows, {
            faction = characterFaction, race = characterRace,
            classID = UnitClass and select(3, UnitClass("player")), currentMap = here and here[1],
        })) do
            local quest = action.quest
            if not quest.quick and (action.status == "pickup" or quest.dungeonPrep
                or action.status == "objective" and outdoorDungeonObjectives[quest.id]) then
                pending[quest.id] = true
            end
        end
        return prepared, turnins, pending
    end

    local function objectiveDungeon(id)
        if not dungeonForQuest then dungeonMembers("") end
        if not outdoorDungeonObjectives[id] then return dungeonForQuest[id] end
    end

    local function samePoint(a, b)
        return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
    end

    local function dungeonPrepAction(step, actions, here)
        if not step.dungeon then return end
        for _, action in ipairs(actions) do
            local point = action.point
            if action.quest.entrancePickup and action.status == "pickup" and point and here
                and point[1] == here[1] and (point[2] - here[2])^2 + (point[3] - here[3])^2 <= 0.018^2 then
                return action
            end
        end
        for _, quest in ipairs(step.quests or {}) do
            if quest.dungeonPrep and not quest.quick then
                for _, action in ipairs(actions) do
                    if action.quest.id == quest.id and action.point then return action end
                end
            end
        end
    end

    local function itinerary(step, candidates, accepted, here, legacy, advance)
        local routes = ns.routes
        local stableStop = db.routeTestMode == "a" and not step.dungeon
        local supported = ns.questEvidence and ns.collectQuestActions and ns.questLoop
            and routes and routes.toWorld and routes.find and IsInInstance and not IsInInstance()
        local continent = supported and here and routes.toWorld(here[1], here[2] * 100, here[3] * 100)
        if supported and not here and loop and loop.step == step then
            useLoop = true
            loop.positionMissing = true
            local retained = {}
            local statuses = {}
            for _, row in ipairs(accepted) do statuses[row.id] = row.status end
            for _, action in ipairs(loop.committed) do
                local id = action.quest.id
                local status = statuses[id] or statusFor(id)
                if status == action.status or status == "objective" and action.quest.deliver then
                    retained[#retained + 1] = action
                end
            end
            if advance or #retained ~= #loop.committed then
                invalidateLoop()
                loop.committed, loop.key = retained, nil
            end
            return #retained > 0 and retained or legacy
        end
        if not continent then
            invalidateLoop()
            loop = nil
            return legacy
        end
        useLoop = true
        if not loop or loop.step ~= step or loop.continent ~= continent then
            local pinned = stableStop and loop and loop.step == step and loop.pinned
            invalidateLoop()
            loop = {step = step, continent = continent, generation = 0, committed = {}, pinned = pinned}
        end
        local session = loop
        session.positionMissing = nil
        local level = playerLevel()
        local profile = routes.params and routes.params({swim = false}) or {}
        local profileKey = table.concat({level, characterFaction or "", profile.mode or "",
            profile.margin or "", profile.safety or ""}, ":")
        local mapIDs, seen = {here[1]}, {[here[1]] = true}
        local function addMap(point)
            if point and not seen[point[1]] then
                seen[point[1]] = true
                mapIDs[#mapIDs + 1] = point[1]
            end
        end
        local function addQuestMaps(id)
            local data = ns.questActions[id]
            if data then addMap(data.start); addMap(data.objective); addMap(data.finish) end
        end
        for _, quest in ipairs(candidates) do addQuestMaps(quest.id) end
        for _, row in ipairs(accepted) do addQuestMaps(row.id) end
        local mapKey = table.concat(mapIDs, ",")
        if not session.evidence or session.mapKey ~= mapKey or advance then
            session.mapKey = mapKey
            local previous = session.evidence or {}
            local fresh = ns.questEvidence(accepted, mapIDs) or {}
            for _, row in ipairs(accepted) do
                local old, new = previous[row.id], fresh[row.id]
                if old and new and old.status == row.status and new.status == row.status then
                    for _, field in ipairs({"indexed", "byID"}) do
                        new[field] = new[field] or {}
                        for index, points in pairs(old[field] or {}) do
                            if not new[field][index] then new[field][index] = points end
                        end
                    end
                end
            end
            session.evidence = fresh
        end
        local evidence = session.evidence
        evidence.race, evidence.faction = characterRace, characterFaction
        evidence.currentMap = here[1]
        evidence.classID = type(UnitClass) == "function" and select(3, UnitClass("player")) or nil
        evidence.offers = nil
        if gossipPoint and gossipPoint[1] == here[1] then
            evidence.offers = {}
            for id, offer in pairs(gossipOffers) do
                local data = ns.questActions[id]
                local known = data and data.source == gossipNPC and data.start
                local point = known and known[1] == here[1]
                    and (known[2] - gossipPoint[2])^2 + (known[3] - gossipPoint[3])^2 <= 0.01^2
                    and known or gossipPoint
                evidence.offers[id] = {title = offer.title, repeatable = offer.isRepeatable,
                    point = point, npc = gossipNPC}
            end
        end
        local actions = ns.collectQuestActions(candidates, statusFor, level, accepted, evidence) or {}
        ns.keepRegionalActions(actions, step.regionalMap)
        local branchQuests = {}
        if step.dungeon then
            for _, quest in ipairs(step.quests or {}) do branchQuests[quest.id] = true end
        end
        for i = #actions, 1, -1 do
            local action = actions[i]
            if action.status == "objective" and (objectiveDungeon(action.quest.id)
                or step.dungeon and (not branchQuests[action.quest.id] or action.quest.skipPrepObjective)) then
                table.remove(actions, i)
            end
        end
        session.deferredTravel = nil
        if not step.dungeon then
            local canWorkHere
            for _, action in ipairs(actions) do
                if action.point and action.point[1] == here[1] and not action.quest.quick then
                    canWorkHere = true
                    break
                end
            end
            if canWorkHere then
                for i = #actions, 1, -1 do
                    local action = actions[i]
                    local point = action.point
                    if action.status == "turnin" and point and point[1] ~= here[1]
                        and not (session.pinned and action.key == session.pinned.key) then
                        local destination = routes.toWorld(point[1], point[2] * 100, point[3] * 100)
                        if destination and destination ~= continent then
                            session.deferredTravel = action
                            table.remove(actions, i)
                        end
                    end
                end
            end
        end
        local prep = dungeonPrepAction(step, actions, here)
        for _, action in ipairs(actions) do
            local followup = action.quest.unlockNearby
            local followupData = followup and ns.questActions[followup]
            local point = action.point
            if not prep and followupData and action.status == "turnin" and level >= (followupData.minimum or 1)
                and statusFor(followup) == "pickup" and point and point[1] == here[1]
                and (point[2] - here[2])^2 + (point[3] - here[3])^2 <= 0.085^2 then
                prep = action
            end
        end
        for _, action in ipairs(actions) do
            if (action.quest.enRouteQuest or action.quest.hubHandoff) and action.point
                and (action.status == "pickup" or action.status == "turnin")
                and (action.point[2] - here[2])^2 + (action.point[3] - here[3])^2 <= 0.085^2
                and action.point[1] == here[1] then
                for i = #actions, 1, -1 do
                    if actions[i].quest.id == action.quest.enRouteQuest and actions[i].status == "objective"
                        and not (session.pinned and actions[i].key == session.pinned.key) then
                        table.remove(actions, i)
                    end
                end
                prep, enRouteQuest = action, action.quest.enRouteQuest
                break
            end
        end
        local circuit = step.fieldCircuit
        local fieldAnchor
        if not prep and circuit and here[1] == circuit.map then
            local function within(bounds)
                return bounds and here[2] >= bounds[1] and here[2] <= bounds[2]
                    and here[3] >= bounds[3] and here[3] <= bounds[4]
            end
            local onReturn = within(circuit.returnBounds)
            if within(circuit.bounds) or onReturn then
                local _, x, y = routes.toWorld(here[1], here[2] * 100, here[3] * 100)
                local fieldQuests = {}
                for _, id in ipairs(circuit.objectives) do fieldQuests[id] = true end
                local function nearestObjective(eligible)
                    local best, bestDistance
                    for _, action in ipairs(actions) do
                        local id, point = action.quest.id, action.point
                        if eligible[id] and action.status == "objective" and loggedIDs[id]
                            and point and point[1] == here[1] then
                            local _, px, py = routes.toWorld(point[1], point[2] * 100, point[3] * 100)
                            if px and x then
                                local distance = (x - px)^2 + (y - py)^2
                                if not bestDistance or distance < bestDistance then
                                    best, bestDistance = action, distance
                                end
                            end
                        end
                    end
                    return best
                end
                fieldAnchor = nearestObjective(fieldQuests)
                if fieldAnchor then
                    enRouteQuest = circuit.alongTheWay
                elseif circuit.alongTheWay then
                    fieldQuests[circuit.alongTheWay] = true
                    fieldAnchor = nearestObjective(fieldQuests)
                end
                if not fieldAnchor and onReturn and circuit.returnObjective then
                    fieldQuests[circuit.returnObjective] = true
                    fieldAnchor = nearestObjective(fieldQuests)
                end
                if not fieldAnchor and onReturn then
                    for _, action in ipairs(actions) do
                        if action.quest.id == circuit.returnObjective and action.status == "turnin"
                            and action.point and action.point[1] == here[1] then
                            prep = action
                            break
                        end
                    end
                end
                if fieldAnchor then
                    prep = fieldAnchor
                    for i = #actions, 1, -1 do
                        local action = actions[i]
                        local point = action.point
                        local nearby
                        if action.status ~= "objective" and point and point[1] == here[1] then
                            local _, px, py = routes.toWorld(point[1], point[2] * 100, point[3] * 100)
                            nearby = px and (x - px)^2 + (y - py)^2 <= 120^2
                        end
                        if not nearby and not (action.status == "objective" and fieldQuests[action.quest.id])
                            and not (session.pinned and action.key == session.pinned.key) then
                            table.remove(actions, i)
                        end
                    end
                end
            end
        end
        if not step.dungeon and not prep and #session.committed == 0 then
            local _, x, y = routes.toWorld(here[1], here[2] * 100, here[3] * 100)
            local function nearby(point, radius)
                if not point or point[1] ~= here[1] then return false end
                local _, px, py = routes.toWorld(point[1], point[2] * 100, point[3] * 100)
                if not x or not px then return false end
                local distance = (px - x)^2 + (py - y)^2
                return distance <= radius^2 and distance
            end
            local hasWork
            for _, action in ipairs(actions) do
                if action.status == "objective" and action.multiCount and action.trackable then
                    for _, point in ipairs(action.points or {}) do
                        if nearby(point, 110) then hasWork = true; break end
                    end
                end
                if hasWork then break end
            end
            if hasWork then
                local best
                for _, action in ipairs(actions) do
                    if action.status == "pickup" and not action.quest.quick then
                        local distance = nearby(action.point, 300)
                        if distance and (not best or distance < best) then prep, best = action, distance end
                    end
                end
            end
        end
        if prep and prep.quest.entrancePickup then
            local pickups = {}
            for _, action in ipairs(actions) do
                if action.quest.entrancePickup and action.status == "pickup"
                    and samePoint(action.point, prep.point) then pickups[#pickups + 1] = action end
            end
            return pickups, actions
        end
        local byKey, signature = {}, {}
        for _, action in ipairs(actions) do
            if action.status == "objective" and barkskinGoals[action.quest.id] then
                action.point, action.points = nil, {}
            end
            byKey[action.key] = action
            local points = {}
            for _, point in ipairs(action.points or {}) do points[#points + 1] = table.concat(point, ":") end
            if #points == 0 and action.point then points[1] = table.concat(action.point, ":") end
            table.sort(points)
            signature[#signature + 1] = action.key .. "=" .. table.concat(points, ";")
        end
        table.sort(signature)
        local key = table.concat(signature, "|")
        local changed = session.key ~= key or session.profileKey ~= profileKey or session.map ~= here[1]
        if changed then
            invalidateLoop()
            session.key, session.profileKey, session.map = key, profileKey, here[1]
        end
        local function atPoint(action, point)
            if not action or not point then return false end
            if samePoint(action.point, point) then return true end
            for _, location in ipairs(action.points or {}) do
                if samePoint(location, point) then return true end
            end
            return false
        end
        local remaining = {}
        for _, stop in ipairs(session.committed) do
            local action = byKey[stop.key]
            if atPoint(action, stop.point) then
                local currentAction = {}
                for name, value in pairs(action) do currentAction[name] = value end
                currentAction.point, currentAction.stop = stop.point, stop.stop
                remaining[#remaining + 1] = currentAction
            end
        end
        remaining.alongside = session.committed.alongside
        session.committed = remaining
        local localPrep = prep
        if step.id == "rol" then
            for _, action in ipairs(actions) do
                if action.quest.id == 447 and action.status == "objective"
                    and action.point and action.point[1] == here[1] then
                    localPrep = action
                    break
                end
            end
        end
        local pinned = session.pinned
        if pinned and atPoint(byKey[pinned.key], pinned.point) then
            localPrep = nil
            if not remaining[1] or not samePoint(remaining[1].point, pinned.point) then
                local held = {}
                for name, value in pairs(byKey[pinned.key]) do held[name] = value end
                held.point, held.stop = pinned.point, 0
                table.insert(remaining, 1, held)
            end
        elseif pinned then
            local status = statusFor(pinned.quest.id)
            if status == pinned.status or status == "unavailable" then
                session.pinMessage = "Previous stop unavailable · " .. pinned.quest.title
            end
            session.pinned = nil
        end
        local final = remaining[#remaining]
        if localPrep and (not final or final.key ~= localPrep.key) then
            remaining, final = {}, nil
            session.committed = remaining
        end
        local anchor = localPrep or final or byKey[session.anchor or false]
        local legacyPrimary = legacy[1]
        if not final and legacyPrimary and legacyPrimary.status == "objective"
            and barkskinGoals[legacyPrimary.quest.id] then
            if session.anchor then invalidateLoop() end
            session.anchor = nil
            return legacy, actions
        end
        if not (anchor and anchor.point) then
            -- Prefer a located curated action. The full log is still available for detours.
            local primary = ns.nextActions(candidates, statusFor, level, here)[1]
            local fallback
            anchor = nil
            for _, action in ipairs(actions) do
                if action.point and not action.quest.quick and (not fallback or action.key < fallback.key) then
                    fallback = action
                end
                if action.point and not action.quest.quick and primary and action.quest.id == primary.quest.id
                    and action.status == primary.status then
                    anchor = action
                    break
                end
            end
            if not anchor then
                for _, quest in ipairs(candidates) do
                    for _, action in ipairs(actions) do
                        if action.point and not action.quest.quick and action.quest.id == quest.id then
                            anchor = action
                            break
                        end
                    end
                    if anchor then break end
                end
            end
            anchor = anchor or fallback
        end
        local anchorChanged = session.anchor ~= (anchor and anchor.key)
        session.anchor = anchor and anchor.key
        local replan = session.replan
        session.replan = nil
        if replan and not changed then invalidateLoop() end
        if anchor and (changed or replan or anchorChanged) then
            local generation, synchronous = session.generation, true
            local function valid()
                return loop == session and generation == session.generation
            end
            ns.questLoop(here, anchor, actions, function(from, to, callback)
                if not valid() then return end
                local job = routes.find(from[1], from[2] * 100, from[3] * 100,
                    to[1], to[2] * 100, to[3] * 100, {player = true, swim = false, preferRoads = true,
                        tag = loopTag, budgetMs = 2, callback = function(path)
                            if valid() then callback(path) end
                        end})
                if not job and valid() then callback(nil) end
            end, function(result)
                if not valid() or not result then return end
                if session.pinned and (not result[1] or not samePoint(result[1].point, session.pinned.point)) then return end
                local index = 1
                for _, stop in ipairs(result) do
                    if remaining[index] and stop.key == remaining[index].key
                        and samePoint(stop.point, remaining[index].point) then index = index + 1 end
                end
                if index <= #remaining then return end
                session.committed = result
                if not synchronous then refreshGuide() end
            end, not step.dungeon)
            synchronous = false
        end
        local ordered = #session.committed > 0 and session.committed or anchor and {anchor} or legacy
        local head = ordered[1]
        -- Keep the committed itinerary intact while temporarily servicing a nearby hand-in.
        local _, x, y = routes.toWorld(here[1], here[2] * 100, here[3] * 100)
        local function yards(originX, originY, point)
            if not point then return math.huge end
            local c, a, b = routes.toWorld(point[1], point[2] * 100, point[3] * 100)
            if c ~= continent or not a or not b then return math.huge end
            return math.sqrt((originX - a)^2 + (originY - b)^2)
        end
        if stableStop then
            session.pinned = head and head.point and head.key and head or nil
            local included, closest = {}, 120
            for _, action in ipairs(ordered) do
                if action.stop ~= head.stop then break end
                if action.key then included[action.key] = true end
            end
            session.nearby = nil
            local detour = byKey[session.detour or false]
            if detour and detour.point then return {detour}, actions end
            if session.detour then ns.playTrace:record("DETOUR_END", "action=" .. session.detour) end
            session.detour = nil
            if x and y then
                for _, action in ipairs(actions) do
                    if action.point and action.point[1] == here[1] and not included[action.key] then
                        local distance = yards(x, y, action.point)
                        if distance < closest then session.nearby, closest = action, distance end
                    end
                end
            end
            return ordered, actions
        end
        if not head or not x or not y then return ordered, actions end
        local headDistance = yards(x, y, head.point)
        local canFinishLocal = not step.dungeon and (head.status == "objective"
            or head.status == "turnin" and head.quest.enRouteQuest)
        local nearby, nearest
        for _, action in ipairs(actions) do
            if (action.status == "turnin" or action.status == "pickup") and action.point
                and action.point[1] == here[1] then
                local distance = yards(x, y, action.point)
                local immediate = canFinishLocal and distance <= 120
                local localStop = immediate or action.status == "turnin" and distance <= 220
                    and distance + 120 < headDistance
                local regionalStop = not fieldAnchor and action.status == "turnin" and not step.dungeon and not action.quest.quick and head.point and head.point[1] == here[1]
                    and distance <= 1800 and distance <= headDistance * 1.35
                if action.key ~= head.key and (localStop or regionalStop)
                    and (not nearest or distance < nearest or distance == nearest and action.key < nearby.key) then
                    nearby, nearest = action, distance
                end
            end
        end
        if not nearby then
            session.localTurnin = nil
            return ordered, actions
        end
        local detour = session.localTurnin
        local regional = nearest > 220
        if not detour or not samePoint(detour.point, nearby.point)
            or (detour.previous or head.point) and not samePoint(detour.previous, head.point)
            or yards(x, y, detour.origin) > 60 and (not detour.yards or nearest > detour.distance + 15) then
            detour = {point = nearby.point, previous = head.point, origin = here, distance = nearest}
            session.localTurnin = detour
            local synchronous = true
            local function requestCost(point, field, tag)
                local job = routes.find(here[1], here[2] * 100, here[3] * 100,
                point[1], point[2] * 100, point[3] * 100, {
                    player = true, swim = false, preferRoads = true, tag = loopTag .. tag, budgetMs = 2,
                    callback = function(path)
                        if loop ~= session or session.localTurnin ~= detour then return end
                        local cost = path and not path.link and not path.straightEnd and path.yards or false
                        for _, waypoint in ipairs(path and path.pts or {}) do
                            if waypoint.link then cost = false; break end
                        end
                        detour[field] = cost
                        if cost and not synchronous then refreshGuide() end
                    end,
                })
                if not job and detour[field] == nil then detour[field] = false end
            end
            requestCost(nearby.point, "yards", "Local")
            if regional then requestCost(head.point, "previousYards", "Compare") end
            synchronous = false
        end
        local beatsHead = detour.yards and (
            canFinishLocal and nearest <= 120 and detour.yards <= 180
            or detour.yards <= 350 and detour.yards + 90 < headDistance
            or detour.previousYards and detour.yards + 450 < detour.previousYards
                and detour.yards < detour.previousYards * 0.7)
        if not beatsHead then
            return ordered, actions
        end
        local promoted, included = {}, {}
        local function addLocal(action)
            local copy = {}
            for key, value in pairs(action) do copy[key] = value end
            copy.stop = 0
            promoted[#promoted + 1], included[action.key] = copy, true
        end
        addLocal(nearby)
        for _, action in ipairs(actions) do
            if not included[action.key] and (action.status == "turnin" or action.status == "pickup")
                and samePoint(nearby.point, action.point) then
                addLocal(action)
            end
        end
        for _, action in ipairs(ordered) do
            if not included[action.key] then promoted[#promoted + 1] = action end
        end
        return promoted, actions
    end

    refreshGuide = function(advance, checkRegionalLevel)
        completed = {}
        if type(GetQuestsCompleted) == "function" then GetQuestsCompleted(completed) end
        if C_QuestLog and type(C_QuestLog.GetAllCompletedQuestIDs) == "function" then
            for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do completed[id] = true end
        end
        updatePace()
        local step = steps[current]
        activePin = nil
        activeObjectives = {}
        localWork, enRouteQuest, nearbyHandins = {}, nil, {}
        useLoop = false
        local inDungeon, name = insideDungeon()
        if ns.nextActions and (not acceptedRows or advance == true or inDungeon ~= showingDungeon) then
            loggedObjectives, acceptedRows = readObjectivesInLog()
        end
        if guideUI then guideUI:hideDungeonReminder() end
        showingDungeon = inDungeon
        if inDungeon then
            if ns.playTrace:enabled() then
                ns.playTrace:observe(step, position(), playerLevel(), name or "Dungeon")
                ns.playTrace:questLog(acceptedRows)
                ns.playTrace:target(nil, "instance")
            end
            runCurrentDungeon = nil
            local key = dungeonKey(name)
            local members = key and dungeonMembers(key) or {}
            invalidateLoop()
            loop = nil
            heading:SetText(name or "Dungeon")
            progress:SetText("Lv. " .. playerLevel())
            local lines = {}
            for _, row in ipairs(acceptedRows or {}) do
                if members[row.id] or key and dungeonKey(row.header) == key then
                    lines[#lines + 1] = row.title
                    if row.status == "turnin" then lines[#lines + 1] = "  Ready to turn in" end
                    for _, objective in ipairs(row.objectives or {}) do
                        if objective.text and not objective.finished then lines[#lines + 1] = "  " .. objective.text end
                    end
                end
            end
            compactText = #lines > 0 and table.concat(lines, "\n") or "Check the quest log for dungeon objectives."
            detail:Show()
            detail:SetText(compactText)
            questStatus:SetText("")
            content:SetHeight(detail:GetStringHeight() + 16)
            if updateNavigation then updateNavigation() end
            if fitSlim then fitSlim() end
            return
        end
        if (advance or checkRegionalLevel) and step and step.regionalUntil
            and playerLevel() >= step.regionalUntil and not db.revisitStep then
            local rejoin = findStep(steps, step.regionalRejoin)
            if rejoin and rejoin > current then
                ns.playTrace:record("REGIONAL_REJOIN", "from=" .. step.id .. " to=" .. step.regionalRejoin)
                for index = current + 1, rejoin - 1 do
                    if steps[index].dungeon then db.deferred[steps[index].id] = true end
                end
                current, cursor, db.currentStep = rejoin, rejoin, rejoin
                step = steps[current]
            end
        end
        if advance == true and ns.nextActions and not db.revisitStep then
            while step and not step.dungeon and step.quests and #step.quests > 0 do
                if step.regionalUntil then break end
                local done = true
                for _, quest in ipairs(step.quests) do
                    if not quest.optional and statusFor(quest.id) ~= "done" then done = false; break end
                end
                if not done then break end
                current = current + 1
                cursor, db.currentStep = current, current
                step = steps[current]
            end
        end
        if not step then
            invalidateLoop()
            loop = nil
        end
        if ns.playTrace:enabled() then
            ns.playTrace:observe(step, position(), playerLevel())
            ns.playTrace:questLog(acceptedRows)
            if not step or not ns.nextActions then ns.playTrace:target(nil, "guide") end
        end
        if step then
            if displayedStep ~= step.id and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
            displayedStep = step.id
            local level = tonumber(step.level)
            progress:SetText("Step " .. current .. " / " .. #steps .. "  |  Suggested " .. (level and ("level " .. level) or "level —") .. "  |  You: " .. playerLevel())
            heading:SetText((step.dungeon and "Optional dungeon: " or "Outdoor route: ") .. tostring(step.title or step.id or "Untitled step"))
            detail:SetText(tostring(step.text or ""))
            local questLines, candidates, alongside = {}, {}, {}
            for _, quest in ipairs(step.quests or {}) do
                if not quest.classID or UnitClass and select(3, UnitClass("player")) == quest.classID then
                    candidates[#candidates + 1] = quest
                    questLines[#questLines + 1] = questState(quest.id) .. tostring(quest.title or ("Quest " .. tostring(quest.id)))
                end
            end
            local upcoming = steps[current + 1]
            if not step.dungeon and not step.regionalUntil and upcoming and upcoming.dungeon
                and upcoming.level <= playerLevel() + 2 then
                local included = {}
                for _, quest in ipairs(candidates) do included[quest.id] = true end
                for _, quest in ipairs(upcoming.quests or {}) do
                    if quest.dungeonPrep and not included[quest.id] and statusFor(quest.id) ~= "done" then
                        candidates[#candidates + 1] = quest
                        questLines[#questLines + 1] = "Dungeon prep · " .. quest.title
                    end
                end
            end
            if db.preferForever ~= false and ns.zoneExtras then
                local extras = ns.zoneExtras(step, characterRace, characterFaction,
                    type(UnitClass) == "function" and select(3, UnitClass("player")) or nil,
                    playerLevel(), function(id) return questState(id):find("Turned in", 1, true) ~= nil end)
                if type(extras) == "table" and #extras > 0 then
                    questLines[#questLines + 1] = "|cffffd36aForever optional quests|r"
                    for _, quest in ipairs(extras) do
                        if statusFor(quest.id) ~= "pickup" or not ns.professionPickupAllowed or ns.professionPickupAllowed(quest.title) then
                            candidates[#candidates + 1] = quest
                            questLines[#questLines + 1] = questState(quest.id) .. tostring(quest.title or ("Quest " .. tostring(quest.id)))
                        end
                    end
                end
            end
            if ns.nextActions then
                local here = position()
                if here then lastRoutePosition = here end
                if not step.dungeon then
                    for _, quest in ipairs(ns.questHandoffs or {}) do
                        local status = statusFor(quest.id)
                        if (status == "turnin" or status == "objective"
                            or status == "pickup" and (not quest.faction or characterFaction == quest.faction)
                                and (not quest.race or quest.race == characterRace)
                                and statusFor(quest.prev) == "done" and ns.canOfferHandoff(quest, here)) then
                            candidates[#candidates + 1] = quest
                            questLines[#questLines + 1] = questState(quest.id) .. quest.title
                        end
                    end
                end
                if not step.dungeon then
                    local included = {}
                    for _, quest in ipairs(candidates) do included[quest.id] = true end
                    if loggedIDs[96666] and not included[96666] then
                        candidates[#candidates + 1] = {id = 96666, title = "Burrow Bonding"}
                    end
                    for _, quest in ipairs(ns.recordedHandoffs or {}) do
                        if loggedIDs[quest.id] and not included[quest.id] then
                            local status = statusFor(quest.id)
                            if status == "objective" or status == "turnin" then
                                candidates[#candidates + 1] = quest
                                included[quest.id] = true
                            end
                        end
                    end
                end
                for _, quest in ipairs(candidates) do
                    local blocked = statusFor(quest.id) == "pickup" and ns.repBlock(quest.id)
                    if blocked then questLines[#questLines + 1] = quest.title .. " · " .. blocked end
                end
                local function outdoorStatus(id)
                    local status = statusFor(id)
                    if status == "objective" and objectiveDungeon(id) then return "unavailable" end
                    return status
                end
                local legacy = ns.nextActions(candidates, outdoorStatus, playerLevel(), here,
                    not step.dungeon and not step.regionalMap and readyTurnins or nil,
                    not step.dungeon and not step.regionalMap and loggedObjectives or nil)
                ns.keepRegionalActions(legacy, step.regionalMap)
                for i = #legacy, 1, -1 do
                    if legacy[i].status == "objective" and objectiveDungeon(legacy[i].quest.id) then
                        table.remove(legacy, i)
                    end
                end
                if here and ns.quickQuestsByMap then
                    local level = playerLevel()
                    local listed = {}
                    for _, quest in ipairs(candidates) do listed[quest.id] = true end
                    for _, quest in ipairs(ns.quickQuestsByMap[here[1]] or {}) do
                        if not listed[quest.id] and level >= quest.level - 2 and level <= quest.level + 5 then
                            candidates[#candidates + 1] = quest
                        end
                    end
                end
                local actions, snapshot = itinerary(step, candidates, acceptedRows, here, legacy, advance == true)
                if step.dungeon and not useLoop then
                    local prep = dungeonPrepAction(step, ns.collectQuestActions(step.quests, outdoorStatus,
                        playerLevel(), acceptedRows, {currentMap = here and here[1],
                            race = characterRace, faction = characterFaction}), here)
                    if prep then actions = {prep} end
                end
                if step.dungeon then
                    local prepared, turnins, pending = dungeonPlan(step, here)
                    local key = dungeonKey(step.title)
                    local members = dungeonMembers(key) or {}
                    for _, row in ipairs(acceptedRows or {}) do
                        local data = ns.questActions[row.id]
                        if not members[row.id] and dungeonKey(row.header) == key
                            and row.status == "turnin" and data and data.finish then
                            turnins[#turnins + 1] = {id = row.id, title = row.title}
                        end
                    end
                    local phase = "Dungeon prep"
                    if #prepared > 0 and (not next(pending) or runCurrentDungeon == step.id) then
                        phase = "Ready to run"
                        invalidateLoop()
                        loop, useLoop = nil, false
                        actions = {{quest = {id = prepared[1].id, title = step.title}, status = "entry",
                            point = step.entrance}}
                    elseif #prepared == 0 and #turnins > 0 then
                        phase = "Dungeon turn-ins"
                        invalidateLoop()
                        loop, useLoop = nil, false
                        actions = ns.nextActions(turnins, function() return "turnin" end, playerLevel(), here)
                    elseif not next(pending) then
                        phase = "Dungeon"
                    end
                    heading:SetText(phase .. " · " .. step.title)
                elseif guideUI and settings.dungeonReminders and not db.returnStep and not step.regionalUntil
                    and not (InCombatLockdown and InCombatLockdown())
                    and not (UnitOnTaxi and UnitOnTaxi("player")) then
                    db.dungeonRemindersSeen = db.dungeonRemindersSeen or {}
                    for index = current + 1, #steps do
                        local dungeon = steps[index]
                        if dungeon.dungeon and dungeon.level <= playerLevel() + 2
                            and not db.deferred[dungeon.id] and not db.dungeonRemindersSeen[dungeon.id] then
                            local prepared, _, pending = dungeonPlan(dungeon, here)
                            if next(pending) or #prepared > 0 and dungeon.level <= playerLevel() then
                                guideUI:showDungeonReminder(dungeon.title, next(pending) ~= nil, function(open)
                                    db.dungeonRemindersSeen[dungeon.id] = true
                                    if open then
                                        db.returnStep, db.revisitStep = cursor, dungeon.id
                                        current = index
                                        frame:Show()
                                        refreshGuide()
                                    end
                                end)
                                break
                            end
                        end
                    end
                end
                if useLoop and not step.dungeon then
                    local marked = loop and loop.committed.alongside or {}
                    local _, x, y
                    if here then _, x, y = ns.routes.toWorld(here[1], here[2] * 100, here[3] * 100) end
                    local function within(point, radius)
                        if not point or not x or point[1] ~= here[1] then return false end
                        local _, px, py = ns.routes.toWorld(point[1], point[2] * 100, point[3] * 100)
                        return px and (x - px)^2 + (y - py)^2 <= radius^2
                    end
                    for _, action in ipairs(snapshot or {}) do
                        if db.routeTestMode ~= "a" and action.status == "turnin" and within(action.point, 45) then
                            nearbyHandins[#nearbyHandins + 1] = action
                        end
                    end
                    local head = actions[1]
                    local protectNPC = head and (head.quest.enRouteQuest or head.quest.unlockNearby
                        or head.quest.hubHandoff or head.quest.deliver
                        or head.stop == 0 and within(head.point, 120))
                    for _, action in ipairs(snapshot or {}) do
                        if marked[action.key] then
                            local id = action.quest.id
                            alongside[id] = alongside[id] or {}
                            alongside[id][action.objectiveIndex or 1] = true
                        elseif (not protectNPC or #nearbyHandins > 0) and action.status == "objective" and loggedIDs[action.quest.id]
                            and not barkskinGoals[action.quest.id]
                            and (action.point or (ns.questActions[action.quest.id] or {}).trackingArea) then
                            localWork[#localWork + 1] = action
                        end
                    end
                end
                local primary = actions[1]
                if ns.playTrace:enabled() then
                    ns.playTrace:guideTarget(primary, step.dungeon, useLoop and loop or nil)
                end
                activePin = primary and primary.point
                local repGoal = primary and primary.status == "objective" and barkskinGoals[primary.quest.id]
                if repGoal then activePin = nil end
                local currentStop = {}
                for _, action in ipairs(actions) do
                    if useLoop and action.stop ~= primary.stop then break end
                    currentStop[#currentStop + 1] = action
                    if useLoop and action.status == "objective" and action.trackable and action.point
                        and (db.routeTestMode ~= "a" or primary.status == "objective") then
                        activeObjectives[#activeObjectives + 1] = action
                    end
                end
                if not useLoop and primary and primary.status == "objective" then activeObjectives = actions end
                local xp = UnitXP and UnitXPMax and UnitXPMax("player") or 0
                local modeLabel = db.routeTestMode ~= "current" and db.routeTestMode:upper() .. " · " or ""
                progress:SetText(modeLabel .. "Lv. " .. playerLevel() .. (xp > 0 and (" · " ..
                    math.floor(100 * UnitXP("player") / xp) .. "%") or ""))
                do
                    local labels = {pickup = "Pick up", objective = "Do", turnin = "Turn in", entry = "Enter"}
                    local function actionText(action)
                        local data = ns.questActions[action.quest.id]
                        if action.status == "objective" and data and data.passiveObjectives and action.objectiveText then
                            return action.quest.title .. " · " .. action.objectiveText
                        end
                        return labels[action.status] .. "  " .. action.quest.title ..
                            (action.npc and ("  ·  " .. action.npc) or "")
                    end
                    local lines = {}
                    for i = 1, math.min(#currentStop, 3) do
                        lines[i] = actionText(currentStop[i])
                    end
                    if primary and needsUndercityElevator(here, primary.point) then
                        lines[#lines + 1] = "Take the elevators down to Undercity"
                    end
                    if primary and primary.status == "entry" then
                        local prepared = dungeonPlan(step, here)
                        lines[#lines + 1] = #prepared .. " dungeon quests in your log"
                        if not primary.point then lines[#lines + 1] = "Open Route for entrance directions" end
                    end
                    if #currentStop > 3 then lines[#lines + 1] = "+" .. (#currentStop - 3) .. " nearby" end
                    if primary and primary.status == "objective" and primary.quest.hint then
                        lines[#lines + 1] = primary.quest.hint
                    end
                    if primary and primary.quest.id == 447 and primary.objectiveIndex == 2 then
                        lines[#lines + 1] = "Head to the spiders. Kill grizzled bears along the way."
                    end
                    compactText = primary and table.concat(lines, "\n") or
                        (step.dungeon and "Check dungeon prep in Details, or defer and continue solo." or
                         "Open Details for directions and quest prerequisites.")
                    if repGoal then compactText = primary.quest.title .. "\nReach " .. repGoal .. " with Barkskin Burrow" end
                    detail:SetText(expanded and ("Next action\n" .. compactText) or compactText)
                    if expanded then
                        if not step.dungeon then
                            local included = {}
                            for _, quest in ipairs(candidates) do included[quest.id] = true end
                            for _, row in ipairs(acceptedRows) do
                                if not included[row.id] then
                                    local status = row.status == "turnin" and "|cff55dd55[Ready to turn in]|r "
                                        or "|cffffcc55[In progress]|r "
                                    questLines[#questLines + 1] = status .. row.title
                                end
                            end
                            for _, action in ipairs(snapshot or {}) do
                                if not action.point and not barkskinGoals[action.quest.id] then
                                    questLines[#questLines + 1] = actionText(action) .. " · Location unavailable"
                                end
                            end
                            if #actions > #currentStop then
                                local upcoming = {"Upcoming quest stops"}
                                for i = #currentStop + 1, #actions do
                                    upcoming[#upcoming + 1] = actionText(actions[i])
                                end
                                upcoming[#upcoming + 1] = ""
                                table.insert(questLines, 1, table.concat(upcoming, "\n"))
                            end
                        end
                        table.insert(questLines, 1, "Do here")
                        local following = steps[current + 1]
                        if following then questLines[#questLines + 1] = "\nUp next · " .. following.title end
                        questLines[#questLines + 1] = "\n" .. tostring(step.text or "")
                    else
                        questLines = {}
                        if settings.previewOpen ~= false then
                            local seenStops, stops = {}, 0
                            for i = #currentStop + 1, #actions do
                                local action = actions[i]
                                local key = action.stop or action.quest.id
                                if not seenStops[key] then
                                    local info = action.point and C_Map and C_Map.GetMapInfo
                                        and C_Map.GetMapInfo(action.point[1])
                                    questLines[#questLines + 1] = actionText(action)
                                        .. (info and info.name and (" · " .. info.name) or "")
                                    seenStops[key], stops = true, stops + 1
                                    if stops == 2 then break end
                                end
                            end
                            local deferred = loop and loop.deferredTravel
                            if deferred then
                                local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(deferred.point[1])
                                questLines[#questLines + 1] = "Later · " .. actionText(deferred)
                                    .. (info and info.name and (" · " .. info.name) or "")
                            end
                            local following = steps[current + 1]
                            if #questLines < 2 and following then
                                questLines[#questLines + 1] = "Up next · " .. following.title
                            end
                            if #questLines > 0 then table.insert(questLines, 1, "|cffffcd75Route preview|r") end
                        end
                    end
                end
            end
            local here = not step.dungeon and position()
            local alongTheWay = {}
            if here then
                for _, row in ipairs(acceptedRows or {}) do
                    local data = ns.questActions[row.id]
                    local passive = data and data.passiveObjectives
                    if row.status == "objective" and (row.id == enRouteQuest or alongside[row.id] or passive) then
                        local titleShown
                        for index, objective in ipairs(row.objectives or {}) do
                            local slot = objective.index or index
                            local label = objective.text
                            local onRoute = row.id == enRouteQuest or alongside[row.id] and alongside[row.id][slot]
                            if not objective.finished and not (issecretvalue and issecretvalue(label))
                                and type(label) == "string" then
                                if onRoute then
                                    if not titleShown then
                                        alongTheWay[#alongTheWay + 1] = "|cffffd36a" .. row.title .. "|r"
                                        titleShown = true
                                    end
                                    alongTheWay[#alongTheWay + 1] = "  " .. label
                                elseif passive and passive[slot] then
                                    for _, point in ipairs(data.objectivePoints and data.objectivePoints[slot] or {}) do
                                        if point[1] == here[1] then
                                            alongTheWay[#alongTheWay + 1] = label
                                            break
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if #alongTheWay > 0 then
                table.insert(alongTheWay, 1, "|cffffcd75Along the way|r")
                table.insert(questLines, 1, table.concat(alongTheWay, "\n"))
            end
            if loop and loop.step == step and db.routeTestMode == "a" then
                if loop.pinMessage then
                    questLines[#questLines + 1] = loop.pinMessage
                    loop.pinMessage = nil
                end
                if loop.detour then
                    questLines[#questLines + 1] = "Optional detour · Use LG to return to the pinned stop"
                elseif loop.nearby then
                    questLines[#questLines + 1] = "Nearby (optional) · " .. loop.nearby.quest.title .. " · Open LG"
                end
            end
            if step.regionalUntil then
                questLines[#questLines + 1] = (playerLevel() < step.regionalUntil
                    and "Stay here until level " .. step.regionalUntil
                    or "Ready to rejoin · Use Next in the Route layout")
                    .. ". Switch to Current in LG for the original route."
            end
            questStatus:SetText(#questLines > 0 and table.concat(questLines, "\n") or ns.nextActions and not expanded and "" or
                (step.dungeon and "Optional branch. Defer it to continue the outdoor route, then revisit it later." or "Outdoor continuation"))
            content:SetHeight(math.max(1, detail:GetStringHeight() + questStatus:GetStringHeight() + 16))
            backButton:SetEnabled(current > 1 and not db.revisitStep)
            deferButton:SetShown(step.dungeon == true)
            deferButton:SetEnabled(step.dungeon == true)
        elseif #steps == 0 then
            progress:SetText("No route loaded")
            heading:SetText("No guide route is available")
            compactText = "The route data could not be loaded."
            detail:SetText(compactText)
            questStatus:SetText("")
            content:SetHeight(detail:GetStringHeight() + 12)
            backButton:SetEnabled(false)
            deferButton:SetShown(false)
            deferButton:SetEnabled(false)
        else
            progress:SetText("Route complete  |  Level " .. playerLevel())
            heading:SetText("You have reached the end of the guide")
            compactText = "Use Back to revisit an earlier step. Deferred dungeons remain available from Revisit."
            detail:SetText(compactText)
            questStatus:SetText("")
            content:SetHeight(detail:GetStringHeight() + 12)
            backButton:SetEnabled(current > 1 and not db.revisitStep)
            deferButton:SetShown(false)
            deferButton:SetEnabled(false)
        end
        nextButton:SetEnabled(not step or not step.regionalUntil or playerLevel() >= step.regionalUntil)
        if pinButton then pinButton:SetEnabled(activePin ~= nil) end
        if updateNavigation then updateNavigation() end
        if fitSlim then fitSlim() end
        local hasDeferred = false
        for id in pairs(db.deferred) do
            if findStep(steps, id) then hasDeferred = true; break end
        end
        revisitButton:SetShown(hasDeferred)
        revisitButton:SetEnabled(hasDeferred)
        if ns.nextActions and not expanded then
            backButton:SetShown(false)
            nextButton:SetShown(false)
            closeButton:SetShown(false)
            revisitButton:SetShown(false)
            deferButton:SetShown(false)
        elseif ns.nextActions then
            backButton:SetShown(true)
            nextButton:SetShown(true)
            closeButton:SetShown(true)
        end
    end
    backButton = button("LevelingGuideBackButton", "Back", 18, 76, function()
        if current > 1 then
            ns.playTrace:record("MANUAL_BACK", "to=" .. steps[current - 1].id)
            current = current - 1
            if not db.returnStep then cursor = current; db.currentStep = cursor end
            refreshGuide()
        end
    end)
    nextButton = button("LevelingGuideNextButton", "Next", 100, 76, function()
        local step = steps[current]
        if step and step.regionalUntil and not db.returnStep then
            if playerLevel() >= step.regionalUntil then refreshGuide(false, true) end
            return
        end
        if step then ns.playTrace:record("MANUAL_NEXT", "from=" .. step.id) end
        if db.returnStep then
            current = db.returnStep
            cursor = current
            if db.revisitStep then db.deferred[db.revisitStep] = nil end
            db.revisitStep = nil
            db.currentStep, db.returnStep = cursor, nil
        elseif current <= #steps then
            current = current + 1
            cursor, db.currentStep = current, current
        end
        refreshGuide()
    end)
    local function deferDungeon()
        local step = steps[current]
        if step and step.dungeon then
            ns.playTrace:record("DUNGEON_DEFER", "step=" .. step.id)
            runCurrentDungeon = nil
            db.deferred[step.id] = true
            if db.returnStep then
                current = db.returnStep
                cursor = current
                db.revisitStep, db.returnStep = nil, nil
            else
                current = math.min(current + 1, #steps + 1)
                cursor, db.currentStep = current, current
            end
            refreshGuide()
        end
    end
    deferButton = button("LevelingGuideDeferButton", "Defer", 182, 76, deferDungeon)
    revisitButton = button("LevelingGuideRevisitButton", "Revisit", 264, 76, function()
        local previous = tonumber(db.lastRevisitIndex) or 0
        for offset = 1, #steps do
            local index = ((previous + offset - 1) % #steps) + 1
            local step = steps[index]
            if step.dungeon and db.deferred[step.id] then
                ns.playTrace:record("DUNGEON_REVISIT", "step=" .. step.id)
                db.returnStep = cursor
                db.revisitStep = step.id
                db.lastRevisitIndex = index
                current = index
                refreshGuide()
                return
            end
        end
    end)
    closeButton = button("LevelingGuideCloseButton", "Close", 346, 76, function() frame:Hide() end)
    if ns.nextActions then
        -- Keep navigation within the footer and put the route tools above it.
        detailsButton = button("LevelingGuideDetailsButton", "Preview", 18, 76, function()
            if settings.layout == "route" then settings.layout = "slim"; expanded = false
            else settings.previewOpen = settings.previewOpen == false end
            applyLayout()
        end)
        detailsButton:SetPoint("BOTTOMLEFT", 18, 46)
        pinButton = button("LevelingGuidePinButton", "Map", 100, 76, function()
            local pin = travelPin or not trackingQuest and activePin
            if not pin then return end
            local map, x, y = unpack(pin)
            local canOpenMap = not (InCombatLockdown and InCombatLockdown())
                and not (EditModeManagerFrame and EditModeManagerFrame:IsShown())
            if canOpenMap and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
                and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(map)) then
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                end
            end
            if canOpenMap and OpenWorldMap then OpenWorldMap(map) end
            local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            local destination = info and info.name or ("Map %d"):format(map)
            if print then print(("Leveling Guide location: %s (%.1f, %.1f)"):format(destination, x * 100, y * 100)) end
        end)
        pinButton:SetPoint("BOTTOMLEFT", 100, 46)
        local layoutButton = button("LevelingGuideLayoutButton", "Layout", 182, 65, function()
            settings.layout = settings.layout == "route" and "slim" or "route"
            expanded = settings.layout == "route"
            applyLayout()
        end)
        local pointer = CreateFrame("Frame", "LevelingGuidePointer", UIParent)
        pointer:SetSize(116, 84)
        pointer:SetFrameStrata("FULLSCREEN_DIALOG")
        pointer:SetPoint(settings.arrowPoint or "CENTER", UIParent, settings.arrowRelative or "CENTER",
            settings.arrowX or 0, settings.arrowY or 180)
        pointer:SetMovable(true)
        if pointer.SetClampedToScreen then pointer:SetClampedToScreen(true) end
        pointer:EnableMouse(true)
        pointer:RegisterForDrag("LeftButton")
        pointer:SetScript("OnDragStart", function(self) self:StartMoving() end)
        pointer:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local point, _, relative, x, y = self:GetPoint()
            settings.arrowPoint, settings.arrowRelative, settings.arrowX, settings.arrowY = point, relative, x, y
        end)
        pointer:Hide()
        toggleArrow = function()
            settings.hideArrow = not settings.hideArrow
            if updateNavigation then updateNavigation() end
        end
        local arrow = pointer:CreateTexture(nil, "OVERLAY")
        arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
        arrow:SetSize(70, 70)
        if arrow.SetVertexColor then arrow:SetVertexColor(1, 0.83, 0.36) end
        arrow:SetPoint("TOP", 0, 0)
        local pointerDistance = pointer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        pointerDistance:SetPoint("BOTTOM", 0, 2)
        local distance = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        distance:SetPoint("BOTTOMLEFT", 40, 82)
        distance:SetWidth(205)
        distance:SetJustifyH("LEFT")
        navigationArrow, navigationDistance = arrow, distance
        local collectionSamples = {}
        local function collectionETA(questID, row, objective)
            if objective.type ~= "item" or objective.finished or not GetTime then return end
            local count, total = objective.numFulfilled, objective.numRequired
            if type(count) ~= "number" or type(total) ~= "number" then
                local current, required = (objective.text or ""):match("(%d+)%s*/%s*(%d+)")
                count, total = tonumber(current), tonumber(required)
            end
            if not count or not total or count >= total then return end
            local now = GetTime()
            local key = questID .. ":" .. row
            local sample = collectionSamples[key]
            if not sample or count < sample.last or total ~= sample.total then
                sample = {started = now, initial = count, total = total}
                collectionSamples[key] = sample
            end
            sample.last = count
            local elapsed, collected = now - sample.started, count - sample.initial
            if elapsed < 30 or collected < 2 then return "measuring collection pace" end
            local minutes = math.ceil((total - count) * elapsed / collected / 60)
            if minutes >= 60 then
                return ("~%dh %02dm remaining"):format(math.floor(minutes / 60), minutes % 60)
            end
            return ("~%dm remaining"):format(minutes)
        end
        local stackRows, stackHeight = {}, nil
        local function clearStack()
            stackHeight = nil
            for _, row in ipairs(stackRows) do row.label:Hide(); row.count:Hide() end
            detail:Show()
        end
        local function showObjectives()
            local lines = {}
            local rows = {}
            for _, action in ipairs(nearbyHandins) do
                local title = "Turn in  " .. action.quest.title
                lines[#lines + 1] = title
                rows[#rows + 1] = {"|cffffd36a" .. title .. "|r", "", true}
                if action.npc then
                    lines[#lines + 1] = "  " .. action.npc
                    rows[#rows + 1] = {action.npc, ""}
                end
            end
            for _, action in ipairs(trackedObjectives) do
                local quest = action.quest
                lines[#lines + 1] = quest.title
                rows[#rows + 1] = {"|cffffd36a" .. quest.title .. "|r", "", true}
                local objectives = C_QuestLog and C_QuestLog.GetQuestObjectives
                    and C_QuestLog.GetQuestObjectives(quest.id)
                if not objectives and C_QuestLog and C_QuestLog.GetLogIndexForQuestID
                    and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
                    local index = C_QuestLog.GetLogIndexForQuestID(quest.id)
                    if index and index > 0 then
                        objectives = {}
                        for row = 1, GetNumQuestLeaderBoards(index) do
                            local text, kind, finished = GetQuestLogLeaderBoard(row, index)
                            objectives[#objectives + 1] = {text = text, type = kind, finished = finished}
                        end
                    end
                end
                if not objectives or #objectives == 0 then
                    lines[#lines + 1] = "  See quest log for objectives"
                    rows[#rows + 1] = {"See quest log for objectives", ""}
                end
                for row, objective in ipairs(objectives or {}) do
                    local text = objective.text
                    local relevant = not useLoop or (not objective.finished
                        and (quest.id == 447 or not action.objectiveIndex or action.objectiveIndex == (objective.index or row)))
                    if text and text ~= "" and relevant then
                        local eta = collectionETA(quest.id, row, objective)
                        lines[#lines + 1] = "  " .. (objective.finished and "|cff65d991" or "") ..
                            text .. (objective.finished and "|r" or "") ..
                            (eta and ("  |cffb8c4cf· " .. eta .. "|r") or "")
                        local count, name = text:match("^(%d+%s*/%s*%d+)%s+(.+)$")
                        local estimate = eta and eta ~= "measuring collection pace" and (" · " .. eta) or ""
                        rows[#rows + 1] = {(name or text) .. estimate, count or ""}
                    end
                end
            end
            local area = GetSubZoneText and GetSubZoneText()
            local label = expanded and "Objectives here" or "Do here"
            if not expanded and area and area ~= "" then label = label .. " · " .. area end
            detail:SetText("|cffffcd75" .. label .. "|r\n" .. table.concat(lines, "\n"))
            clearStack()
            if not expanded then
                table.insert(rows, 1, {"|cffffcd75" .. label .. "|r", "", true})
                detail:Hide()
                local width = frame:GetWidth() - 50
                local y = 0
                for i, item in ipairs(rows) do
                    local row = stackRows[i]
                    if not row then
                        row = {label = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
                            count = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")}
                        row.label:SetJustifyH("LEFT")
                        row.count:SetJustifyH("RIGHT")
                        row.count:SetWidth(55)
                        stackRows[i] = row
                    end
                    if detail.GetFont and row.label.SetFont then
                        local font, size, flags = detail:GetFont()
                        if font then
                            row.label:SetFont(font, size, flags)
                            row.count:SetFont(font, size, flags)
                        end
                    end
                    local inset = item[3] and 0 or 8
                    row.label:SetWidth(width - inset - (item[2] ~= "" and 59 or 0))
                    if row.label.ClearAllPoints then row.label:ClearAllPoints(); row.count:ClearAllPoints() end
                    row.label:SetPoint("TOPLEFT", content, "TOPLEFT", inset, -y)
                    row.count:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
                    row.label:SetText(item[3] and item[1] or "|cffd0d4da" .. item[1] .. "|r")
                    row.count:SetText(item[2])
                    row.label:Show()
                    row.count:Show()
                    y = y + math.max(row.label:GetStringHeight(), row.count:GetStringHeight()) + 2
                end
                stackHeight = y
            end
            if questStatus.ClearAllPoints then questStatus:ClearAllPoints() end
            local bodyHeight = stackHeight or detail:GetStringHeight()
            questStatus:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -bodyHeight - 12)
            content:SetHeight(math.max(1, bodyHeight + questStatus:GetStringHeight() + 16))
            if fitSlim then fitSlim() end
        end
        local function setTracking(questID)
            if trackingQuest == questID then return end
            trackingQuest = questID
            if questID then
                showObjectives()
            else
                collectionSamples = {}
                clearStack()
                if questStatus.ClearAllPoints then questStatus:ClearAllPoints() end
                questStatus:SetPoint("TOPLEFT", detail, "BOTTOMLEFT", 0, -12)
                detail:SetText(expanded and ("Next action\n" .. compactText) or compactText)
                content:SetHeight(math.max(1, detail:GetStringHeight() + questStatus:GetStringHeight() + 16))
                if fitSlim then fitSlim() end
            end
        end
        local walk, previousBearing, lastBearingTime
        local function corridorSample(player)
            if not loop or not activePin or not player or trackingQuest then return end
            local key = table.concat(activePin, ":")
            if loop.corridorKey ~= key then
                loop.corridorKey, loop.corridor, loop.away = key, nil, 0
            end
            if not loop.corridor and walk and walk.key == key and walk.path and not walk.path.link then
                loop.corridor = walk.path.pts
            end
            local points = loop.corridor
            if not points or #points < 2 then return end
            local continent, x, y = ns.routes.toWorld(player[1], player[2] * 100, player[3] * 100)
            if continent ~= loop.continent then return end
            local close = false
            for i = 2, #points do
                local a, b = points[i - 1], points[i]
                local dx, dy = b.X - a.X, b.Y - a.Y
                local length = dx * dx + dy * dy
                local fraction = length > 0 and ((x - a.X) * dx + (y - a.Y) * dy) / length or 0
                fraction = math.max(0, math.min(1, fraction))
                if (x - a.X - dx * fraction)^2 + (y - a.Y - dy * fraction)^2 <= 75^2 then
                    close = true
                    break
                end
            end
            loop.away = close and 0 or loop.away + 1
            if loop.away >= 3 then
                loop.corridor, loop.away, loop.replan = nil, 0, true
                walk = nil
                return true
            end
        end
        local function movementSpeed()
            local speed = GetUnitSpeed and GetUnitSpeed("player")
            if issecretvalue and issecretvalue(speed) then return 7 end
            return type(speed) == "number" and speed or 7
        end
        local function walkDirection(player, goal, plannedWalk)
            local routes = ns.routes
            local continent, x, y = routes.toWorld(player[1], player[2] * 100, player[3] * 100)
            local key = table.concat(goal, ":")
            local function separation(a, b)
                return math.sqrt((a - x)^2 + (b - y)^2)
            end
            if not continent then return nil, "Walking route unavailable" end
            local offset, missedTurn
            if walk and walk.key == key and walk.continent == continent and walk.path and #walk.path.pts > 0 then
                local travelled = separation(walk.lastX or walk.x, walk.lastY or walk.y)
                walk.index, offset = ns.walkProgress(walk.path.pts, walk.index, x, y, travelled,
                    walk.lastX or walk.x, walk.lastY or walk.y)
                local point, before = walk.path.pts[walk.index], walk.path.pts[walk.index - 1]
                if before and not point.link and walk.index < #walk.path.pts and offset > 18 then
                    local dx, dy = x - point.X, y - point.Y
                    local ahead = dx * (point.X - before.X) + dy * (point.Y - before.Y) > 0
                    local movingAway = dx * (x - (walk.lastX or walk.x))
                        + dy * (y - (walk.lastY or walk.y)) > 0
                    missedTurn = ahead and movingAway and separation(walk.x, walk.y) > 22
                end
                if travelled >= 1 then
                    walk.drift = (missedTurn or offset > 32) and (walk.drift or 0) + travelled or 0
                end
                walk.lastX, walk.lastY = x, y
            end
            if not walk or walk.key ~= key or walk.continent ~= continent
                or (not walk.pending and ((walk.drift or 0) >= 12
                    or not walk.path and separation(walk.x, walk.y) > 60)) then
                local request = {key = key, continent = continent, x = x, y = y, index = 1, pending = true}
                local initial = not walk or walk.key ~= key or walk.continent ~= continent
                walk = request
                if initial and plannedWalk and samePoint(plannedWalk.to, goal) then
                    local startMap, startX, startY = routes.toWorld(plannedWalk.from[1],
                        plannedWalk.from[2] * 100, plannedWalk.from[3] * 100)
                    if startMap == continent and separation(startX, startY) <= 35 then
                        request.x, request.y = startX, startY
                        request.path, request.pending = plannedWalk.path, false
                    end
                end
                local job = request.pending and routes.find(player[1], player[2] * 100, player[3] * 100,
                    goal[1], goal[2] * 100, goal[3] * 100, {
                    player = true, swim = false, detailed = true, preferRoads = true,
                    tag = "LevelingGuideWalk", budgetMs = 2,
                    callback = function(path)
                        request.path, request.pending = path, false
                    end,
                })
                if not job then request.pending = false end
            end
            if walk.pending then return nil, "Finding walking route…" end
            if not walk.path then return nil, "Walking route unavailable · see Map" end
            local goalContinent, goalX, goalY = routes.toWorld(goal[1], goal[2] * 100, goal[3] * 100)
            if walk.path.straightEnd and player[1] == goal[1] and goalContinent == continent then
                local direct = separation(goalX, goalY)
                if direct <= 180 and walk.path.yards > direct * 2 + 100 then
                    return nil, "Destination nearby · see Map"
                end
            end
            local points = walk.path.pts
            if #points == 0 then return nil, "Walking route unavailable" end
            -- A queued search can finish after the player has already crossed
            -- its first waypoints. Seed progress with the motion since request.
            if not walk.lastX then
                walk.index = ns.walkProgress(points, walk.index, x, y, separation(walk.x, walk.y), walk.x, walk.y)
                walk.lastX, walk.lastY = x, y
            end
            local point = points[walk.index]
            if not point then return nil, "Walking route unavailable" end
            local remaining = separation(point.X, point.Y)
            if point.link and remaining <= 10 then return nil, point.link.name or "Take transport" end
            if remaining <= 10 and walk.index == #points then
                return nil, walk.path.link and (walk.path.link.name or "Take transport")
                    or walk.path.straightEnd and "Entrance nearby · see Map" or "At destination"
            end
            local speed = movementSpeed()
            local aimX, aimY = ns.walkAim(points, walk.index, remaining, x, y, speed)
            local yards = remaining + (walk.path.rest[walk.index] or 0)
            if walk.index <= 2 and point.m == player[1] and player[1] == goal[1] and goalContinent == continent
                and ns.walkApproachUnreliable(walk.path, x, y, aimX, aimY, goalX, goalY, yards) then
                if separation(walk.x, walk.y) > 25 then walk = nil end
                return nil, "Destination nearby · see Map"
            end
            return {y - aimY, x - aimX, yards}
        end
        local transfer, taxiRejectedGoal, flightInProgress
        checkTaxiOffer = function()
            if not transfer or not ns.transport or not ns.transport.taxiOffer then return end
            local player = position()
            if not player then return end
            if transfer.leg and transfer.leg.mode == "taxi" then
                local available = ns.transport.taxiOffer(transfer.leg, {player[1]})
                if available ~= false then return end
                taxiRejectedGoal = transfer.goal
                if print then print("Leveling Guide: that flight is unavailable here. Replanning.") end
            elseif transfer.leg then
                return
            end
            if transfer.handle then transfer.handle.cancel() end
            if ns.routes.cancel then ns.routes.cancel("LevelingGuideTransport") end
            transfer = nil
            if updateNavigation then updateNavigation() end
        end
        local function transportTarget(player, goal)
            local provider, routes = ns.transport, ns.routes
            if settings.disableTransport or not provider or not routes or not routes.toWorld then return goal end
            local function worldDistance(a, b)
                local c, x, y = routes.toWorld(a[1], a[2] * 100, a[3] * 100)
                local d, u, v = routes.toWorld(b[1], b[2] * 100, b[3] * 100)
                if not c or c ~= d then return math.huge end
                return math.sqrt((x - u)^2 + (y - v)^2)
            end
            if taxiRejectedGoal and not samePoint(taxiRejectedGoal, goal) then taxiRejectedGoal = nil end
            local selected = transfer and transfer.leg
            local landed = selected and worldDistance(player, selected.to) <= 75
                and (selected.from[1] ~= selected.to[1]
                    or worldDistance(player, selected.to) + 8 < worldDistance(player, selected.from))
            if transfer and (not samePoint(transfer.goal, goal) or landed
                or not transfer.leg and worldDistance(player, transfer.origin) > 500) then
                if transfer.handle then transfer.handle.cancel() end
                if routes.cancel then routes.cancel("LevelingGuideTransport") end
                transfer = nil
            end
            if not transfer and worldDistance(player, goal) > 1000 then
                local request = {goal = goal, origin = player}
                transfer = request
                request.handle = provider.plan({
                    origin = player, goal = goal, faction = characterFaction, level = playerLevel(),
                    settings = {taxi = taxiRejectedGoal == nil},
                    walkSpeed = math.max(7, movementSpeed()),
                    walkQuery = function(from, to, callback)
                        local job = routes.find(from[1], from[2] * 100, from[3] * 100,
                            to[1], to[2] * 100, to[3] * 100, {swim = false, player = true, preferRoads = true, detailed = true,
                                tag = "LevelingGuideTransport", budgetMs = 2, callback = callback})
                        if not job then callback(nil) end
                    end,
                }, function(result)
                    if transfer ~= request or not result or result.status ~= "ready" then return end
                    for _, leg in ipairs(result.legs or {}) do
                        if leg.mode ~= "walk" then
                            request.leg, request.seconds = leg, result.seconds
                            request.approach, request.approachIndex = {}, 1
                            for _, approach in ipairs(result.legs) do
                                if approach == leg then break end
                                if approach.mode == "walk" and approach.path then
                                    request.approach[#request.approach + 1] = approach
                                end
                            end
                            break
                        end
                    end
                end)
            end
            local leg = transfer and transfer.leg
            if not leg then
                if transfer and transfer.handle and not transfer.handle.result then
                    return goal, "Finding transport route"
                end
                return goal
            end
            local approach = transfer.approach[transfer.approachIndex]
            while approach and worldDistance(player, approach.to) <= 15 do
                transfer.approachIndex = transfer.approachIndex + 1
                approach = transfer.approach[transfer.approachIndex]
            end
            local remaining = worldDistance(player, leg.from)
            if remaining > 55 and approach and not samePoint(approach.to, leg.from) then
                return approach.to, nil, transfer.seconds, approach
            end
            if remaining <= 55 then
                transfer.atBoarding = GetTime and GetTime() or 0
                local action = leg.mode == "taxi" and "" or "Take "
                return leg.from, action .. leg.name
            end
            if transfer.atBoarding and remaining > 250 then
                local now = GetTime and GetTime()
                if now and now - transfer.atBoarding < (leg.seconds or 0) + 90 then
                    return leg.to, "Traveling · " .. leg.name
                end
                if transfer.handle then transfer.handle.cancel() end
                transfer = nil
                return goal
            end
            return leg.from, nil, transfer.seconds, approach
        end
        local previousObjectiveGoal, bearingGoal
        local function computeNavigation()
            arrow:Hide()
            distance:SetText("")
            travelPin = nil
            if insideDungeon() then
                ns.playTrace:navigation("instance")
                setTracking(nil)
                return
            end
            local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
            if not (issecretvalue and issecretvalue(onTaxi)) and onTaxi then
                ns.playTrace:navigation("in flight", transfer and transfer.leg)
                flightInProgress = true
                distance:SetText("In flight")
                return
            end
            local player = position()
            if flightInProgress and player and not (issecretvalue and issecretvalue(onTaxi)) then
                flightInProgress = nil
                if transfer and transfer.handle then transfer.handle.cancel() end
                transfer, walk = nil, nil
                if ns.routes and ns.routes.cancel then ns.routes.cancel("LevelingGuideTransport") end
            end
            local nearby, seen = {}, {}
            local objectiveGoal, objectiveDistance, retainedDistance
            if player then
                local width, height
                if C_Map.GetMapWorldSize then width, height = C_Map.GetMapWorldSize(player[1]) end
                local measured = width and height and width > 0 and height > 0
                local function add(action)
                    local id, point = action.quest.id, action.point
                    if objectiveDungeon(id) then return end
                    local actionKey = useLoop and action.key or id
                    if seen[actionKey] then return end
                    local data = ns.questActions[id]
                    local radius = (data and data.radius or 220) + (trackingQuest and 30 or 0)
                    local function closeTo(candidate, candidateRadius)
                        if not candidate or candidate[1] ~= player[1] then return false end
                        local dx, dy = candidate[2] - player[2], candidate[3] - player[3]
                        local reach = candidateRadius or radius
                        return measured and (dx * width)^2 + (dy * height)^2 <= reach^2
                            or not measured and dx^2 + dy^2 <= (0.045 * reach / radius)^2
                    end
                    local area = data and data.trackingArea
                    local inArea = closeTo(point) or area and closeTo(area, area[4])
                    if not inArea and useLoop then
                        for _, candidate in ipairs(action.points or {}) do
                            if closeTo(candidate) then inArea = true; break end
                        end
                    end
                    if not inArea and data and not useLoop then
                        for _, candidate in ipairs(data.coverage or {}) do
                            if closeTo(candidate) then inArea = true; break end
                        end
                    end
                    if inArea then
                        if action.trackable or action.singleRemaining then
                            local function consider(candidate)
                                if not closeTo(candidate) then return end
                                local dx, dy = candidate[2] - player[2], candidate[3] - player[3]
                                local distance = (dx * (measured and width or 1000))^2
                                    + (dy * (measured and height or 1000))^2
                                if samePoint(candidate, previousObjectiveGoal) then retainedDistance = distance end
                                if not objectiveDistance or distance < objectiveDistance then
                                    objectiveGoal, objectiveDistance = candidate, distance
                                end
                            end
                            consider(point)
                            for _, candidate in ipairs(action.points or {}) do consider(candidate) end
                        end
                        seen[actionKey] = true
                        nearby[#nearby + 1] = action
                    end
                end
                for _, action in ipairs(activeObjectives) do add(action) end
                if useLoop then
                    -- Work already within reach interrupts navigation without
                    -- changing the committed walking itinerary.
                    if db.routeTestMode ~= "a" then
                        for _, action in ipairs(localWork) do add(action) end
                    end
                elseif db.routeTestMode ~= "a" and not (steps[current]
                    and (steps[current].dungeon or steps[current].regionalMap)) then
                    for _, action in ipairs(loggedObjectives) do add(action) end
                end
            end
            local ids = {}
            for i, action in ipairs(nearby) do ids[i] = useLoop and action.key or action.quest.id end
            trackedObjectives = nearby
            local tracking = #ids > 0
            setTracking(tracking and table.concat(ids, ",") or nil)
            if objectiveDistance and retainedDistance
                and math.sqrt(retainedDistance) <= math.sqrt(objectiveDistance) + 20 then
                objectiveGoal, objectiveDistance = previousObjectiveGoal, retainedDistance
            end
            previousObjectiveGoal = objectiveGoal
            local destination = tracking and objectiveGoal or not tracking and activePin
            if needsUndercityElevator(player, destination) then
                ns.playTrace:navigation("elevator")
                walk = nil
                distance:SetText("Take the Undercity elevators")
                return
            end
            if tracking then
                travelPin = objectiveGoal
                if not objectiveGoal or objectiveDistance <= 8^2 then
                    ns.playTrace:navigation("at objective")
                    distance:SetText(expanded and "Tracking objectives" or "")
                    return
                end
            end
            if not destination then ns.playTrace:navigation("idle"); return end
            local map = destination[1]
            if player and ns.routes and IsInInstance then
                local goal, travelMessage, seconds, approach = destination
                if not tracking and not IsInInstance() then
                    goal, travelMessage, seconds, approach = transportTarget(player, destination)
                end
                travelPin = goal
                if travelMessage then
                    ns.playTrace:navigation(travelMessage, transfer and transfer.leg)
                    distance:SetText(travelMessage)
                    return
                end
                if ns.transport then
                    local fromContinent = ns.routes.toWorld(player[1], player[2] * 100, player[3] * 100)
                    local toContinent = ns.routes.toWorld(goal[1], goal[2] * 100, goal[3] * 100)
                    if fromContinent and toContinent and fromContinent ~= toContinent then
                        ns.playTrace:navigation("manual travel")
                        distance:SetText("Travel manually · see Route")
                        return
                    end
                end
                local nextLeg, message = walkDirection(player, goal, approach)
                if not nextLeg and (not tracking or message ~= "Walking route unavailable · see Map") then
                    ns.playTrace:navigation(message or "no walking route", seconds and transfer and transfer.leg)
                    distance:SetText(message)
                    return
                end
                if nextLeg then
                    ns.playTrace:navigation(tracking and "objective" or seconds and "transport approach" or "walk",
                        seconds and transfer and transfer.leg)
                    local facing = GetPlayerFacing and GetPlayerFacing()
                    local taxiNode = seconds and transfer and transfer.leg and transfer.leg.fromTaxi
                    local taxiData = taxiNode and ns.transportData and ns.transportData.nodes[taxiNode]
                    distance:SetText(taxiData and ("Flight master · %s"):format(taxiData[9])
                        or seconds and ("Transport · ~%d min"):format(math.ceil(seconds / 60))
                        or ("%d yd walk"):format(math.floor(nextLeg[3] + 0.5)))
                    if facing and not settings.hideArrow then
                        local bearing = math.atan2(-nextLeg[1], -nextLeg[2])
                        local now = GetTime and GetTime()
                        if previousBearing and samePoint(bearingGoal, goal)
                            and now and lastBearingTime and now - lastBearingTime < 0.4 then
                            local delta = (bearing - previousBearing + math.pi) % (2 * math.pi) - math.pi
                            bearing = previousBearing + delta * 0.58
                        end
                        previousBearing, lastBearingTime = bearing, now
                        bearingGoal = goal
                        arrow:SetRotation(bearing - facing)
                        arrow:Show()
                        pointerDistance:SetText(("%d yd"):format(math.floor(nextLeg[3] + 0.5)))
                        return true
                    end
                    return
                end
            end
            if not player or player[1] ~= map then
                setTracking(nil)
                if not player and transfer and transfer.leg and transfer.atBoarding
                    and samePoint(transfer.goal, activePin) then
                    travelPin = transfer.leg.to
                    ns.playTrace:navigation("in transit", transfer.leg)
                    distance:SetText("Traveling · " .. transfer.leg.name)
                    return
                end
                local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
                ns.playTrace:navigation("different map or position unavailable")
                distance:SetText(info and info.name or "See Details for travel")
                return
            end
            local width, height
            if C_Map.GetMapWorldSize then width, height = C_Map.GetMapWorldSize(map) end
            local measured = width and height and width > 0 and height > 0
            local dx = (destination[2] - player[2]) * (measured and width or 1)
            local dy = (destination[3] - player[3]) * (measured and height or 1)
            local yards = measured and math.sqrt(dx * dx + dy * dy)
            if (yards and yards < 5) or (not yards and dx == 0 and dy == 0) then
                ns.playTrace:navigation("at destination")
                distance:SetText("At destination")
                return
            end
            local facing = GetPlayerFacing and GetPlayerFacing()
            ns.playTrace:navigation(tracking and "objective direct" or "destination direct")
            if yards then distance:SetText((tracking and "%d yd direct" or "%d yd away"):format(math.floor(yards + 0.5))) end
            if facing and not settings.hideArrow then
                arrow:SetRotation(math.atan2(-dx, -dy) - facing)
                arrow:Show()
                pointerDistance:SetText(yards and (tracking and "%d yd direct" or "%d yd"):format(math.floor(yards + 0.5)) or "")
                return true
            end
        end
        local function navigate()
            local steering = computeNavigation()
            pinButton:SetEnabled(not not (travelPin or not trackingQuest and activePin))
            if steering and not pointer:IsShown() then
                pointer:Show()
            elseif not steering and pointer:IsShown() then
                pointer:Hide()
            end
        end
        updateNavigation = function()
            navigate()
            if trackingQuest then showObjectives() end
        end
        local elapsedSinceUpdate = 0
        local elapsedSincePace = 0
        local function onUpdate(_, elapsed)
            elapsedSincePace = elapsedSincePace + elapsed
            if elapsedSincePace >= 1 then
                elapsedSincePace = 0
                updatePace()
                if trackingQuest then showObjectives() end
                if insideDungeon() ~= showingDungeon then
                    refreshGuide(true)
                elseif loop or activePin and not trackingQuest then
                    local here = position()
                    local last = lastRoutePosition
                    if here and (not last or here[1] ~= last[1]
                        or loop and (loop.positionMissing or IsInInstance and IsInInstance())
                        or corridorSample(here)
                        or (here[2] - last[2])^2 + (here[3] - last[3])^2 >= 0.01^2) then
                        refreshGuide()
                    end
                end
            end
            elapsedSinceUpdate = elapsedSinceUpdate + elapsed
            if elapsedSinceUpdate < 0.1 then return end
            elapsedSinceUpdate = 0
            navigate()
        end
        frame:SetScript("OnUpdate", onUpdate)
        if ns.guideUI then
            guideUI = ns.guideUI.attach({
                guide = frame, pointer = pointer, settings = settings, toggleArrow = toggleArrow,
                toggleLayout = function()
                    settings.layout = settings.layout == "route" and "slim" or "route"
                    expanded = settings.layout == "route"
                    applyLayout()
                    frame:Show()
                end,
                dungeonOptions = function()
                    local dungeon = steps[current]
                    if not (dungeon and dungeon.dungeon) or insideDungeon() then return end
                    local prepared, _, pending = dungeonPlan(dungeon, position())
                    return true, #prepared > 0 and next(pending) ~= nil and runCurrentDungeon ~= dungeon.id
                end,
                runDungeon = function()
                    runCurrentDungeon = steps[current].id
                    refreshGuide()
                end,
                deferDungeon = deferDungeon,
                routeMode = function() return db.routeTestMode end,
                setRouteMode = function(mode) experiment.setMode(mode) end,
                nearbyOption = function() return experiment.nearbyOption() end,
                chooseNearby = function() experiment.chooseNearby() end,
                traceEnabled = function() return ns.playTrace:enabled() end,
                toggleTrace = function() experiment.toggleTrace() end,
                addTraceNote = function() experiment.quickNote() end,
                showTrace = function() ns.playTrace:show() end,
                toggleDungeonReminders = function()
                    settings.dungeonReminders = not settings.dungeonReminders
                    refreshGuide()
                end,
                resume = function() resumeFromQuests(true) end,
                toggleTransport = function()
                    settings.disableTransport = not settings.disableTransport
                    if transfer and transfer.handle then transfer.handle.cancel() end
                    transfer = nil
                    if ns.routes and ns.routes.cancel then ns.routes.cancel("LevelingGuideTransport") end
                    updateNavigation()
                end,
                update = function(driver, elapsed)
                    if not frame:IsShown() then onUpdate(driver, elapsed) end
                end,
            })
        end
        local function place(region, x, y)
            if region.ClearAllPoints then region:ClearAllPoints() end
            region:SetPoint("BOTTOMLEFT", x, y)
        end
        resizeText = function(width)
            heading:SetWidth(width - 36)
            content:SetSize(width - 50, math.max(1, detail:GetStringHeight() + questStatus:GetStringHeight() + 16))
            detail:SetWidth(width - 50)
            questStatus:SetWidth(width - 50)
            distance:SetWidth(width - 82)
            content:SetHeight(math.max(1, detail:GetStringHeight() + questStatus:GetStringHeight() + 16))
        end
        applyTextSize = function()
            for _, region in ipairs({detail, questStatus}) do
                if region.GetFont and region.SetFont then
                    local font, _, flags = region:GetFont()
                    if font then region:SetFont(font, settings.textSize or 12, flags) end
                end
            end
        end
        local resizingTracker
        fitSlim = function()
            if expanded or not frame.GetWidth or not frame.GetHeight then return end
            local chrome = 143
            local maxHeight = math.max(160, settings.slimHeight or 280)
            local wanted = math.min(maxHeight, math.max(132, math.ceil(chrome + heading:GetStringHeight()
                + (stackHeight or detail:GetStringHeight()) + questStatus:GetStringHeight())))
            if not resizingTracker and not settings.slimManualSize and math.abs(frame:GetHeight() - wanted) >= 1 then
                frame:SetSize(frame:GetWidth(), wanted)
            end
            if scroll.ClearAllPoints then scroll:ClearAllPoints() end
            scroll:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -5)
            scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 74)

        end
        applyLayout = function()
            local wide = expanded
            local width = wide and (settings.routeWidth or 440) or (settings.slimWidth or 320)
            local height = wide and (settings.routeHeight or 350) or (settings.slimHeight or 205)
            if frame.SetResizeBounds then frame:SetResizeBounds(wide and 440 or 290, wide and 245 or 132, 760, 640) end
            frame:SetSize(width, height)
            resizeText(width)
            if heading.ClearAllPoints then heading:ClearAllPoints() end
            heading:SetPoint("TOPLEFT", 18, -52)
            detailsButton:SetText(wide and "Collapse" or settings.previewOpen == false and "Preview" or "Hide preview")
            layoutButton:SetText(settings.layout == "route" and "Slim" or "Route")
            for _, entry in ipairs({{detailsButton,18}, {pinButton,100}, {layoutButton,182}}) do
                place(entry[1], entry[2], wide and 46 or 16)
            end
            place(distance, 18, wide and 92 or 48)
            if scroll.ClearAllPoints then scroll:ClearAllPoints() end
            scroll:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -9)
            scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, wide and 126 or 96)
            if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
            refreshGuide()
        end
        if frame.SetResizable and frame.StartSizing then
            frame:SetResizable(true)
            local grip = CreateFrame("Button", "LevelingGuideResizeGrip", frame)
            grip:SetSize(22, 22)
            grip:SetPoint("BOTTOMRIGHT", -2, 2)
            grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
            grip:SetScript("OnMouseDown", function()
                resizingTracker = true
                frame:StartSizing("BOTTOMRIGHT")
            end)
            grip:SetScript("OnMouseUp", function()
                if not resizingTracker then return end
                frame:StopMovingOrSizing()
                resizingTracker = false
                if not expanded then settings.slimManualSize = true end
                local mode = expanded and "route" or "slim"
                settings[mode .. "Width"], settings[mode .. "Height"] = frame:GetSize()
                fitSlim()
            end)
            frame:SetScript("OnSizeChanged", function(_, width) resizeText(width) end)
        end
        expanded = settings.layout == "route"
        applyTextSize()
    end
    frame:SetScript("OnShow", refreshGuide)
    if applyLayout then applyLayout() else refreshGuide() end
    self:RegisterEvent("QUEST_LOG_UPDATE")
    self:RegisterEvent("QUEST_TURNED_IN")
    self:RegisterEvent("GOSSIP_SHOW")
    self:RegisterEvent("GOSSIP_CLOSED")
    self:RegisterEvent("UPDATE_FACTION")
    self:RegisterEvent("SKILL_LINES_CHANGED")
    self:RegisterEvent("PLAYER_LEVEL_UP")
    self:RegisterEvent("PLAYER_XP_UPDATE")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self:RegisterEvent("ZONE_CHANGED")
    self:RegisterEvent("ZONE_CHANGED_INDOORS")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    if checkTaxiOffer then self:RegisterEvent("TAXIMAP_OPENED") end
    if needsInitialStep or needsCatchUp then
        local provisional = cursor
        initializeGuide = function(event)
            if not hasPlayerLevel() then return end
            if needsInitialStep then
                current = #steps > 0 and firstRelevantStep() or 1
                cursor, provisional = current, current
                needsInitialStep = false
                refreshGuide()
            end
            if event ~= "QUEST_LOG_UPDATE" and needsCatchUp then return end
            if needsCatchUp and cursor == provisional and current == cursor then resumeFromQuests(false) end
            needsCatchUp, initializeGuide = false, nil
            db.currentStep, db.initialized = cursor, true
        end
        self:RegisterEvent("PLAYER_LOGIN")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
    end

    SLASH_LEVELINGGUIDE1 = "/levelingguide"
    SLASH_LEVELINGGUIDE2 = "/skyguide"
    SLASH_LEVELINGGUIDE3 = "/skyborneguide"
    local function switchRoute(preferForever, mode)
        local oldSteps, oldCurrent = steps, current
        local oldReturn = tonumber(db.returnStep)
        local newSteps = ns.routeFor and ns.routeFor(characterRace, characterFaction, preferForever, mode) or oldSteps
        if type(newSteps) ~= "table" then return end
        if newSteps ~= oldSteps then
            cursor = translateCursor(oldSteps, newSteps, cursor) or 1
            current = translateCursor(oldSteps, newSteps, oldCurrent) or cursor
            if db.revisitStep then
                local revisit = findStep(newSteps, db.revisitStep)
                local mappedReturn = translateCursor(oldSteps, newSteps, oldReturn)
                if revisit and mappedReturn then current, db.returnStep = revisit, mappedReturn
                else current, db.revisitStep, db.returnStep = cursor, nil, nil end
            end
            steps, ns.steps = newSteps, newSteps
            db.currentStep = cursor
        end
        if db.routeTestMode ~= mode or newSteps ~= oldSteps then
            invalidateLoop()
            loop = nil
            displayedStep = nil
        end
        if db.routeTestMode ~= mode then ns.playTrace:record("MODE", db.routeTestMode .. " -> " .. mode) end
        if db.preferForever ~= preferForever then
            ns.playTrace:record("FOREVER_CONTENT", preferForever and "on" or "off")
        end
        db.preferForever, db.routeTestMode, db.routeVersion = preferForever, mode, 1
        refreshGuide(false, true)
    end
    function experiment.setMode(mode)
        if db.routeTestMode ~= mode then switchRoute(db.preferForever, mode) end
        if mode == "b" and characterFaction == "Alliance" and characterRace ~= 1 and print then
            print("Leveling Guide B replaces the Wetlands stop only for Alliance Humans. This character uses the original itinerary.")
        end
    end
    function experiment.nearbyOption()
        if db.routeTestMode ~= "a" or not loop or loop.step ~= steps[current] or loop.positionMissing then return end
        if loop.detour then return "Return to pinned stop" end
        if loop.nearby then return "Do nearby work" end
    end
    function experiment.chooseNearby()
        if not experiment.nearbyOption() then return end
        if loop.detour then
            ns.playTrace:record("DETOUR_RETURN", "action=" .. loop.detour)
            loop.detour = nil
        else
            ns.playTrace:record("DETOUR_START", "quest=" .. loop.nearby.quest.id)
            loop.detour = loop.nearby.key
        end
        refreshGuide()
    end
    function experiment.toggleTrace(enabled)
        if enabled == nil then enabled = not ns.playTrace:enabled() end
        ns.playTrace:setEnabled(enabled)
        if enabled then refreshGuide() end
        if print then print("Leveling Guide trace " .. (enabled and "recording" or "stopped") .. ".") end
    end
    function experiment.logNote(note)
        local id = ns.playTrace:addNote(note, steps[current], position(), playerLevel())
        if id then
            if guideUI then guideUI:confirmNote() end
            if print then print("Leveling Guide · Note logged (#" .. id .. ").") end
        end
        return id
    end
    function experiment.quickNote(message)
        if type(message) == "string" and message:find("%S") then
            if not experiment.logNote(message) and print then print("Leveling Guide · Enter a note first.") end
        else
            ns.playTrace:showNote(experiment.logNote)
        end
    end
    SLASH_LEVELINGGUIDENOTE1 = "/lgn"
    SlashCmdList.LEVELINGGUIDENOTE = function(message) experiment.quickNote(message) end
    SlashCmdList.LEVELINGGUIDE = function(message)
        local verb = type(message) == "string" and message:lower():match("^%s*(%a+)%s*$")
        if verb == "settings" and guideUI then guideUI:toggleOptions(); return end
        if verb == "resume" then resumeFromQuests(true); return end
        if verb == "nearby" then experiment.chooseNearby(); return end
        if verb == "trace" then ns.playTrace:show(); return end
        local traceVerb, note
        if type(message) == "string" then
            traceVerb = message:lower():match("^%s*trace%s+(%a+)")
            note = message:match("^%s*%a+%s+%a+%s+(.-)%s*$")
        end
        if traceVerb == "show" then ns.playTrace:show(); return end
        if traceVerb == "start" or traceVerb == "stop" then
            experiment.toggleTrace(traceVerb == "start")
            return
        elseif traceVerb == "note" then
            experiment.quickNote(note)
            return
        end
        local routeMode = type(message) == "string" and message:lower():match("^%s*mode%s+(%a+)%s*$")
        if routeMode == "a" or routeMode == "b" or routeMode == "current" then
            experiment.setMode(routeMode)
            return
        end
        if toggleArrow and type(message) == "string" and message:lower():match("^%s*arrow%s*$") then
            toggleArrow()
            return
        end
        local layout = type(message) == "string" and message:lower():match("^%s*layout%s+(%a+)%s*$")
        if applyLayout and (layout == "slim" or layout == "route") then
            settings.layout, expanded = layout, layout == "route"
            applyLayout()
            frame:Show()
            return
        end
        local option, value
        if type(message) == "string" then option, value = message:lower():match("^%s*(%a+)%s+(%d+)%s*$") end
        value = tonumber(value)
        if applyLayout and option == "opacity" and value and value <= 100 then
            settings.opacity = value / 100
            backdrop:SetColorTexture(0.035, 0.055, 0.075, settings.opacity)
            return
        end
        if applyTextSize and option == "text" and value and value >= 10 and value <= 22 then
            settings.textSize = value
            applyTextSize()
            refreshGuide()
            return
        end
        local command = type(message) == "string" and message:lower():match("^%s*forever%s+(%a+)%s*$")
        if command == "on" or command == "off" then
            switchRoute(command == "on", db.routeTestMode)
            if print then print("Leveling Guide Forever content " .. command .. ".") end
            return
        end
        if frame:IsShown() then frame:Hide() else frame:Show(); refreshGuide() end
    end
    ns.frame, ns.db = frame, db
    ns.ui = { heading = heading, detail = detail, questStatus = questStatus, progress = progress, content = content }
    ns.ui.pace = pace
    ns.ui.navigationDriver = guideUI and guideUI.driver
    ns.ui.navigationArrow, ns.ui.navigationDistance = navigationArrow, navigationDistance
    ns.getCurrentStep = function() return current end
end)
