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

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, loadedAddon)
    if event == "GOSSIP_SHOW" or event == "GOSSIP_CLOSED" then
        if readOffers then readOffers(event == "GOSSIP_SHOW") end
        return
    end
    if event == "PLAYER_LOGOUT" then
        if savePace then savePace() end
        return
    end
    if event == "TAXIMAP_OPENED" then
        if checkTaxiOffer then checkTaxiOffer() end
        return
    end
    if event == "QUEST_LOG_UPDATE" or event == "PLAYER_LEVEL_UP" or event == "PLAYER_XP_UPDATE"
        or event == "UPDATE_FACTION" or event == "BAG_UPDATE_DELAYED" or event == "ZONE_CHANGED_NEW_AREA" then
        if event == "QUEST_LOG_UPDATE" and initializeGuide then initializeGuide(event) end
        if refreshGuide then refreshGuide(event == "QUEST_LOG_UPDATE") end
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

    if ns.routeFor then
        local _, _, race = UnitRace("player")
        local faction = UnitFactionGroup("player")
        characterRace, characterFaction = race, faction
        local selected = ns.routeFor(race, faction, preferForever)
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
    local localWork = {}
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
        for index = 1, count and count() or 0 do
            local id, title, complete, frequency
            if api.GetInfo then
                local info = api.GetInfo(index)
                if info and not info.isHeader then
                    id, title, complete, frequency = info.questID, info.title, info.isComplete, info.frequency
                end
            elseif GetQuestLogTitle then
                local name, _, _, header, _, ready, cadence, questID = GetQuestLogTitle(index)
                if not header then id, title, complete, frequency = questID, name, ready, cadence end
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
                    local row = {id = id, title = title, status = status}
                    if status == "objective" and api.GetQuestObjectives then
                        local ok, objectives = pcall(api.GetQuestObjectives, id)
                        if ok and type(objectives) == "table" then row.objectives = objectives end
                    end
                    accepted[#accepted + 1] = row
                end
                if data and status == "turnin" and data.finish then
                    readyTurnins[#readyTurnins + 1] = {id = id, title = title}
                elseif data and status == "objective" and data.objective and not barkskinGoals[id] then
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

    local function samePoint(a, b)
        return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
    end

    local function itinerary(step, candidates, accepted, here, legacy, advance)
        local routes = ns.routes
        local supported = not step.dungeon and ns.questEvidence and ns.collectQuestActions and ns.questLoop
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
            invalidateLoop()
            loop = {step = step, continent = continent, generation = 0, committed = {}}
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
        session.committed = remaining
        local final = remaining[#remaining]
        local anchor = final or byKey[session.anchor or false]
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
                if action.point and (not fallback or action.key < fallback.key) then fallback = action end
                if action.point and primary and action.quest.id == primary.quest.id and action.status == primary.status then
                    anchor = action
                    break
                end
            end
            if not anchor then
                for _, quest in ipairs(candidates) do
                    for _, action in ipairs(actions) do
                        if action.point and action.quest.id == quest.id then anchor = action; break end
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
                    to[1], to[2] * 100, to[3] * 100, {player = true, swim = false,
                        tag = loopTag, budgetMs = 2, callback = function(path)
                            if valid() then callback(path) end
                        end})
                if not job and valid() then callback(nil) end
            end, function(result)
                if not valid() or not result then return end
                local index = 1
                for _, stop in ipairs(result) do
                    if remaining[index] and stop.key == remaining[index].key
                        and samePoint(stop.point, remaining[index].point) then index = index + 1 end
                end
                if index <= #remaining then return end
                session.committed = result
                if not synchronous then refreshGuide() end
            end)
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
        if not head or not x or not y then return ordered, actions end
        local headDistance = yards(x, y, head.point)
        local nearby, nearest
        for _, action in ipairs(actions) do
            if action.status == "turnin" and action.point and action.point[1] == here[1] then
                local distance = yards(x, y, action.point)
                local localStop = distance <= 220 and distance + 120 < headDistance
                local regionalStop = head.point and head.point[1] == here[1]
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
                    player = true, swim = false, tag = loopTag .. tag, budgetMs = 2,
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
            detour.yards <= 350 and detour.yards + 90 < headDistance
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
            if not included[action.key] and action.status == "turnin" and samePoint(nearby.point, action.point) then
                addLocal(action)
            end
        end
        for _, action in ipairs(ordered) do
            if not included[action.key] then promoted[#promoted + 1] = action end
        end
        return promoted, actions
    end

    refreshGuide = function(advance)
        completed = {}
        if type(GetQuestsCompleted) == "function" then GetQuestsCompleted(completed) end
        if C_QuestLog and type(C_QuestLog.GetAllCompletedQuestIDs) == "function" then
            for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do completed[id] = true end
        end
        updatePace()
        local step = steps[current]
        activePin = nil
        activeObjectives = {}
        localWork = {}
        useLoop = false
        if ns.nextActions and (not acceptedRows or advance == true) then
            loggedObjectives, acceptedRows = readObjectivesInLog()
        end
        if advance == true and ns.nextActions and not db.revisitStep then
            while step and not step.dungeon and step.quests and #step.quests > 0 do
                local done = true
                for _, quest in ipairs(step.quests) do
                    if statusFor(quest.id) ~= "done" then done = false; break end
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
        if step then
            if displayedStep ~= step.id and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
            displayedStep = step.id
            local level = tonumber(step.level)
            progress:SetText("Step " .. current .. " / " .. #steps .. "  |  Suggested " .. (level and ("level " .. level) or "level —") .. "  |  You: " .. playerLevel())
            heading:SetText((step.dungeon and "Optional dungeon: " or "Outdoor route: ") .. tostring(step.title or step.id or "Untitled step"))
            detail:SetText(tostring(step.text or ""))
            local questLines, candidates = {}, {}
            for _, quest in ipairs(step.quests or {}) do
                candidates[#candidates + 1] = quest
                questLines[#questLines + 1] = questState(quest.id) .. tostring(quest.title or ("Quest " .. tostring(quest.id)))
            end
            if db.preferForever ~= false and ns.zoneExtras then
                local extras = ns.zoneExtras(step, characterRace, characterFaction,
                    type(UnitClass) == "function" and select(3, UnitClass("player")) or nil,
                    playerLevel(), function(id) return questState(id):find("Turned in", 1, true) ~= nil end)
                if type(extras) == "table" and #extras > 0 then
                    questLines[#questLines + 1] = "|cffffd36aForever optional quests|r"
                    for _, quest in ipairs(extras) do
                        candidates[#candidates + 1] = quest
                        questLines[#questLines + 1] = questState(quest.id) .. tostring(quest.title or ("Quest " .. tostring(quest.id)))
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
                local legacy = ns.nextActions(candidates, statusFor, playerLevel(), here,
                    not step.dungeon and readyTurnins or nil, not step.dungeon and loggedObjectives or nil)
                local actions, snapshot = itinerary(step, candidates, acceptedRows, here, legacy, advance == true)
                if useLoop then
                    for _, action in ipairs(snapshot or {}) do
                        if action.status == "objective" and loggedIDs[action.quest.id]
                            and not barkskinGoals[action.quest.id]
                            and (action.point or (ns.questActions[action.quest.id] or {}).trackingArea) then
                            localWork[#localWork + 1] = action
                        end
                    end
                end
                local primary = actions[1]
                activePin = primary and primary.point
                local repGoal = primary and primary.status == "objective" and barkskinGoals[primary.quest.id]
                if repGoal then activePin = nil end
                local currentStop = {}
                for _, action in ipairs(actions) do
                    if useLoop and action.stop ~= primary.stop then break end
                    currentStop[#currentStop + 1] = action
                    if useLoop and action.status == "objective" and action.trackable and action.point then
                        activeObjectives[#activeObjectives + 1] = action
                    end
                end
                if not useLoop and primary and primary.status == "objective" then activeObjectives = actions end
                local xp = UnitXP and UnitXPMax and UnitXPMax("player") or 0
                progress:SetText("Lv. " .. playerLevel() .. (xp > 0 and (" · " ..
                    math.floor(100 * UnitXP("player") / xp) .. "%") or ""))
                do
                    local labels = {pickup = "Pick up", objective = "Do", turnin = "Turn in"}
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
                    if #currentStop > 3 then lines[#lines + 1] = "+" .. (#currentStop - 3) .. " nearby" end
                    if primary and primary.status == "objective" and primary.quest.hint then
                        lines[#lines + 1] = primary.quest.hint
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
                    if row.status == "objective" and data and data.passiveObjectives then
                        for index, objective in ipairs(row.objectives or {}) do
                            local slot = objective.index or index
                            local label = objective.text
                            if data.passiveObjectives[slot] and not objective.finished
                                and not (issecretvalue and issecretvalue(label)) and type(label) == "string" then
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
            if #alongTheWay > 0 then
                table.insert(alongTheWay, 1, "|cffffcd75Along the way|r")
                table.insert(questLines, 1, table.concat(alongTheWay, "\n"))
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
            current = current - 1
            if not db.returnStep then cursor = current; db.currentStep = cursor end
            refreshGuide()
        end
    end)
    nextButton = button("LevelingGuideNextButton", "Next", 100, 76, function()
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
    deferButton = button("LevelingGuideDeferButton", "Defer", 182, 76, function()
        local step = steps[current]
        if step and step.dungeon then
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
    end)
    revisitButton = button("LevelingGuideRevisitButton", "Revisit", 264, 76, function()
        local previous = tonumber(db.lastRevisitIndex) or 0
        for offset = 1, #steps do
            local index = ((previous + offset - 1) % #steps) + 1
            local step = steps[index]
            if step.dungeon and db.deferred[step.id] then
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
            if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
                and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(map)) then
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                end
            end
            if OpenWorldMap then OpenWorldMap(map) end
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
            for _, action in ipairs(trackedObjectives) do
                local quest = action.quest
                lines[#lines + 1] = quest.title
                rows[#rows + 1] = {quest.title, "", true}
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
                        and (not action.objectiveIndex or action.objectiveIndex == (objective.index or row)))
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
                    row.label:SetText(item[1])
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
        local function walkDirection(player, goal)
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
                    missedTurn = ahead and movingAway and separation(walk.x, walk.y) > 24
                end
                walk.lastX, walk.lastY = x, y
            end
            if not walk or walk.key ~= key or walk.continent ~= continent
                or (not walk.pending and (missedTurn or (offset and offset > 45 and separation(walk.x, walk.y) > 45)
                    or not walk.path and separation(walk.x, walk.y) > 60)) then
                local request = {key = key, continent = continent, x = x, y = y, index = 1, pending = true}
                walk = request
                local job = routes.find(player[1], player[2] * 100, player[3] * 100,
                    goal[1], goal[2] * 100, goal[3] * 100, {
                    player = true, swim = false, detailed = true, tag = "LevelingGuideWalk", budgetMs = 2,
                    callback = function(path)
                        request.path, request.pending = path, false
                    end,
                })
                if not job then request.pending = false end
            end
            if walk.pending then return nil, "Finding walking route…" end
            if not walk.path then return nil, "Walking route unavailable · see Map" end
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
            return {y - aimY, x - aimX, remaining + (walk.path.rest[walk.index] or 0)}
        end
        local transfer, taxiRejectedGoal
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
                            to[1], to[2] * 100, to[3] * 100, {swim = false, player = true,
                                tag = "LevelingGuideTransport", budgetMs = 2, callback = callback})
                        if not job then callback(nil) end
                    end,
                }, function(result)
                    if transfer ~= request or not result or result.status ~= "ready" then return end
                    for _, leg in ipairs(result.legs or {}) do
                        if leg.mode ~= "walk" then
                            request.leg, request.seconds = leg, result.seconds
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
            if UnitOnTaxi and UnitOnTaxi("player") then return leg.to, "In flight · " .. leg.name end
            local remaining = worldDistance(player, leg.from)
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
            return leg.from, nil, transfer.seconds
        end
        local function computeNavigation()
            arrow:Hide()
            distance:SetText("")
            travelPin = nil
            local player = position()
            local nearby, seen = {}, {}
            local objectiveGoal, objectiveDistance
            if player then
                local width, height
                if C_Map.GetMapWorldSize then width, height = C_Map.GetMapWorldSize(player[1]) end
                local measured = width and height and width > 0 and height > 0
                local function add(action)
                    local id, point = action.quest.id, action.point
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
                    for _, action in ipairs(localWork) do add(action) end
                else
                    for _, action in ipairs(loggedObjectives) do add(action) end
                end
            end
            local ids = {}
            for i, action in ipairs(nearby) do ids[i] = useLoop and action.key or action.quest.id end
            trackedObjectives = nearby
            local tracking = #ids > 0
            setTracking(tracking and table.concat(ids, ",") or nil)
            local destination = tracking and objectiveGoal or not tracking and activePin
            if tracking then
                travelPin = objectiveGoal
                if not objectiveGoal or objectiveDistance <= 8^2 then
                    distance:SetText(expanded and "Tracking objectives" or "")
                    return
                end
            end
            if not destination then return end
            local map = destination[1]
            if player and ns.routes and IsInInstance then
                local goal, travelMessage, seconds = destination
                if not tracking and not IsInInstance() then goal, travelMessage, seconds = transportTarget(player, destination) end
                travelPin = goal
                if travelMessage then distance:SetText(travelMessage); return end
                if ns.transport then
                    local fromContinent = ns.routes.toWorld(player[1], player[2] * 100, player[3] * 100)
                    local toContinent = ns.routes.toWorld(goal[1], goal[2] * 100, goal[3] * 100)
                    if fromContinent and toContinent and fromContinent ~= toContinent then
                        distance:SetText("Travel manually · see Route")
                        return
                    end
                end
                local nextLeg, message = walkDirection(player, goal)
                if not nextLeg and (not tracking or message ~= "Walking route unavailable · see Map") then
                    distance:SetText(message)
                    return
                end
                if nextLeg then
                    local facing = GetPlayerFacing and GetPlayerFacing()
                    distance:SetText(seconds and ("Transport · ~%d min"):format(math.ceil(seconds / 60))
                        or ("%d yd walk"):format(math.floor(nextLeg[3] + 0.5)))
                    if facing and not settings.hideArrow then
                        local bearing = math.atan2(-nextLeg[1], -nextLeg[2])
                        local now = GetTime and GetTime()
                        if previousBearing and now and lastBearingTime and now - lastBearingTime < 0.4 then
                            local delta = (bearing - previousBearing + math.pi) % (2 * math.pi) - math.pi
                            bearing = previousBearing + delta * 0.58
                        end
                        previousBearing, lastBearingTime = bearing, now
                        arrow:SetRotation(bearing - facing)
                        arrow:Show()
                        pointerDistance:SetText(("%d yd"):format(math.floor(nextLeg[3] + 0.5)))
                        return true, seconds ~= nil
                    end
                    return
                end
            end
            if not player or player[1] ~= map then
                setTracking(nil)
                if not player and transfer and transfer.leg and transfer.atBoarding
                    and samePoint(transfer.goal, activePin) then
                    travelPin = transfer.leg.to
                    distance:SetText("Traveling · " .. transfer.leg.name)
                    return
                end
                local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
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
                distance:SetText("At destination")
                return
            end
            local facing = GetPlayerFacing and GetPlayerFacing()
            if yards then distance:SetText((tracking and "%d yd direct" or "%d yd away"):format(math.floor(yards + 0.5))) end
            if facing and not settings.hideArrow then
                arrow:SetRotation(math.atan2(-dx, -dy) - facing)
                arrow:Show()
                pointerDistance:SetText(yards and (tracking and "%d yd direct" or "%d yd"):format(math.floor(yards + 0.5)) or "")
                return true
            end
        end
        local function navigate()
            local steering, showTravel = computeNavigation()
            pinButton:SetEnabled(not not (travelPin or not trackingQuest and activePin))
            if steering and not showTravel then distance:Hide() else distance:Show() end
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
                if loop or activePin and not trackingQuest then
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
        fitSlim = function()
            if expanded or not frame.GetWidth or not frame.GetHeight then return end
            local chrome = trackingQuest and 112 or 143
            local maxHeight = math.max(160, settings.slimHeight or 280)
            local wanted = math.min(maxHeight, math.max(132, math.ceil(chrome + heading:GetStringHeight()
                + (stackHeight or detail:GetStringHeight()) + questStatus:GetStringHeight())))
            if math.abs(frame:GetHeight() - wanted) >= 1 then frame:SetSize(frame:GetWidth(), wanted) end
            if scroll.ClearAllPoints then scroll:ClearAllPoints() end
            scroll:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -5)
            scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, trackingQuest and 41 or 74)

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
            local grip = CreateFrame("Button", nil, frame)
            grip:SetSize(22, 22)
            grip:SetPoint("BOTTOMRIGHT", -2, 2)
            grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
            grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
            grip:SetScript("OnMouseUp", function()
                frame:StopMovingOrSizing()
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
    self:RegisterEvent("GOSSIP_SHOW")
    self:RegisterEvent("GOSSIP_CLOSED")
    self:RegisterEvent("UPDATE_FACTION")
    self:RegisterEvent("PLAYER_LEVEL_UP")
    self:RegisterEvent("PLAYER_XP_UPDATE")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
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
    local function switchPreference(preferForever)
        local oldSteps, oldCurrent = steps, current
        local oldReturn = tonumber(db.returnStep)
        local newSteps = ns.routeFor and ns.routeFor(characterRace, characterFaction, preferForever) or oldSteps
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
            db.preferForever = preferForever
            db.routeVersion = 1
            refreshGuide()
        else
            db.preferForever = preferForever
        end
    end
    SlashCmdList.LEVELINGGUIDE = function(message)
        local verb = type(message) == "string" and message:lower():match("^%s*(%a+)%s*$")
        if verb == "settings" and guideUI then guideUI:toggleOptions(); return end
        if verb == "resume" then resumeFromQuests(true); return end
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
            switchPreference(command == "on")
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
