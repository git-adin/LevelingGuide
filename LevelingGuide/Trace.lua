-- SPDX-License-Identifier: GPL-3.0-or-later
local _, ns = ...

local LIMIT = 1200
local SCHEMA = 1
local EVENT_FORMAT = "%05d | %s | %s | %s | %s"

local function accessible(value, kind)
    return not (issecretvalue and issecretvalue(value)) and type(value) == kind
end

local function text(value, limit)
    return accessible(value, "string") and value:gsub("[%c|]", " "):sub(1, limit or 160) or ""
end

local function numeric(value)
    return accessible(value, "number") and value == value and math.abs(value) < math.huge and value or nil
end

local function clock()
    return GetTime and numeric(GetTime()) or 0
end

local function elapsed(seconds)
    seconds = math.max(0, math.floor(seconds))
    return ("%02d:%02d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

local function pointLabel(point)
    if point then return ("%d@%.1f,%.1f"):format(point[1], point[2] * 100, point[3] * 100) end
    return "-"
end

local function objectivesLabel(objectives)
    local parts = {}
    for i, objective in ipairs(objectives or {}) do
        local done, total = text(objective.text):match("(%d+)%s*/%s*(%d+)")
        local finished = accessible(objective.finished, "boolean") and objective.finished
        parts[i] = finished and "done" or done and (done .. "/" .. total) or "pending"
    end
    return table.concat(parts, ",")
end

local function copyWindow(read)
    local frame = CreateFrame("Frame", "LevelingGuideTrace", UIParent)
    frame:SetSize(700, 450)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    local shade = frame:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(frame)
    shade:SetColorTexture(0.035, 0.055, 0.075, 0.98)
    local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 16, -16)
    heading:SetText("Leveling Guide playtest trace")
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -7)
    hint:SetText("Ctrl+A then Ctrl+C to copy. Open this window again to refresh the trace.")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() frame:Hide() end)
    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -66)
    scroll:SetPoint("BOTTOMRIGHT", -33, 16)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetWidth(630)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
    edit:SetMaxLetters(0)
    edit:SetScript("OnEscapePressed", function() frame:Hide() end)
    frame:SetScript("OnHide", function() edit:ClearFocus() end)
    scroll:SetScrollChild(edit)
    return function()
        edit:SetText(read())
        edit:SetCursorPosition(0)
        scroll:SetVerticalScroll(0)
        frame:Show()
        edit:SetFocus()
        edit:HighlightText()
    end
end

local function noteWindow(save)
    local frame = CreateFrame("Frame", "LevelingGuideNote", UIParent)
    frame:SetSize(400, 112)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    local shade = frame:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(frame)
    shade:SetColorTexture(0.035, 0.055, 0.075, 0.98)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 16, -13)
    title:SetText("Add playtest note")
    local edit = CreateFrame("EditBox", "LevelingGuideNoteInput", frame, "InputBoxTemplate")
    edit:SetPoint("TOPLEFT", 17, -39)
    edit:SetPoint("TOPRIGHT", -17, -39)
    edit:SetHeight(24)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(240)
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 16)
    local button = CreateFrame("Button", "LevelingGuideLogNote", frame, "UIPanelButtonTemplate")
    button:SetPoint("BOTTOMRIGHT", -14, 10)
    button:SetSize(88, 24)
    button:SetText("Log note")
    local function submit()
        if save(edit:GetText()) then frame:Hide()
        else hint:SetText("Enter a note first."); edit:SetFocus() end
    end
    button:SetScript("OnClick", submit)
    edit:SetScript("OnEnterPressed", submit)
    edit:SetScript("OnEscapePressed", function() frame:Hide() end)
    frame:SetScript("OnHide", function() edit:ClearFocus() end)
    frame:Hide()
    return function()
        if not frame:IsShown() then
            edit:SetText("")
            hint:SetText("Enter to log · Esc to cancel")
            frame:Show()
        end
        edit:SetFocus()
    end
end

function ns.attachPlayTrace(db, addonName, race, faction)
    local saved = db.playTrace
    if type(saved) ~= "table" or saved.schema ~= SCHEMA or type(saved.entries) ~= "table"
        or type(saved.seq) ~= "number" or saved.seq < 0 or saved.seq % 1 ~= 0 then
        saved = {schema = SCHEMA, entries = {}, seq = 0}
        db.playTrace = saved
    end
    local recorder = {}
    local last, player, level, routeID, started, openCopy, openNote

    function recorder:enabled() return saved.enabled == true end

    local function append(kind, detail, timestamp, eventLevel, eventRoute, eventPosition)
        saved.seq = saved.seq + 1
        local context = ("%s L%s %s %s"):format(db.routeTestMode or "current", eventLevel or "?",
            eventRoute or "-", pointLabel(eventPosition))
        saved.entries[(saved.seq - 1) % LIMIT + 1] = EVENT_FORMAT:format(saved.seq, timestamp,
            text(kind, 28), context, text(detail, 240))
        return saved.seq
    end

    function recorder:record(kind, detail)
        if not self:enabled() then return end
        return append(kind, detail, "+" .. elapsed(clock() - started), level, routeID, player)
    end

    function recorder:addNote(note, step, position, playerLevel)
        local body = text(note, 240):match("^%s*(.-)%s*$")
        if body == "" then return end
        local timestamp = self:enabled() and ("+" .. elapsed(clock() - started))
            or ("@" .. (GetServerTime and numeric(GetServerTime()) or "?"))
        return append("NOTE", body, timestamp, playerLevel, step and step.id, position)
    end

    local function start(reason)
        saved.enabled = true
        last, player, level, routeID, started = {}, nil, nil, nil, clock()
        local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
        local version = metadata and metadata(addonName, "Version")
        local stamp = GetServerTime and numeric(GetServerTime()) or 0
        recorder:record("SESSION", ("%s version=%s faction=%s race=%s epoch=%d"):format(reason, text(version),
            text(faction), race or "?", stamp))
    end

    function recorder:setEnabled(enabled)
        if enabled == self:enabled() then return end
        if enabled then start("start")
        else
            self:record("SESSION_END", "stopped")
            saved.enabled = false
        end
    end

    function recorder:observe(step, position, playerLevel, instance)
        if not self:enabled() then return end
        player, level, routeID = position, playerLevel, step and step.id
        local stepKey = (routeID or "-") .. ":" .. (step and step.regionalMap or "-")
        if last.step ~= stepKey then
            last.step = stepKey
            self:record("STEP", step and step.title or "end of route")
        end
        if position and position[1] ~= last.map then
            last.map = position[1]
            self:record("MAP", "map=" .. last.map)
        end
        if last.instance ~= instance then
            self:record("INSTANCE", instance and "enter " .. instance or "exit " .. last.instance)
            last.instance = instance
        end
        if last.level ~= level then
            last.level, last.xp = level, nil
            self:record("LEVEL", "level=" .. level)
        end
        local xp = UnitXP and numeric(UnitXP("player"))
        local max = UnitXPMax and numeric(UnitXPMax("player"))
        if xp and max and max > 0 then
            local bucket = math.floor(xp / max * 4)
            if last.xp ~= bucket then
                last.xp = bucket
                self:record("XP", ("xp=%d/%d"):format(xp, max))
            end
        end
    end

    function recorder:questLog(rows)
        if not self:enabled() or not rows or last.rows == rows then return end
        local seen = {}
        for _, row in ipairs(rows) do
            local state = row.status .. " " .. objectivesLabel(row.objectives)
            if not last.quests or last.quests[row.id] ~= state then
                local event = not last.quests and "QUEST_IN_LOG"
                    or last.quests[row.id] and "QUEST_LOG_CHANGE" or "QUEST_LOG_ADD"
                self:record(event,
                    ("quest=%d %s %s"):format(row.id, state, text(row.title, 100)))
            end
            seen[row.id] = state
        end
        for id in pairs(last.quests or {}) do
            if not seen[id] then self:record("QUEST_LOG_REMOVE", "quest=" .. id) end
        end
        last.rows, last.quests = rows, seen
    end

    function recorder:turnIn(quest, xp)
        if self:enabled() and numeric(quest) then
            self:record("QUEST_TURNED_IN", ("quest=%d rewardXP=%s"):format(quest, numeric(xp) or "?"))
        end
    end

    function recorder:target(action, reason)
        if not self:enabled() then return end
        local key = action and ("quest=%d %s objective=%s destination=%s"):format(action.quest.id, action.status,
            action.objectiveIndex or "-", pointLabel(action.point)) or "no destination"
        if last.target == key and last.targetReason == reason then return end
        last.target, last.targetReason = key, reason
        self:record("TARGET", key .. " source=" .. reason .. (action and (" " .. text(action.quest.title, 100)) or ""))
    end

    function recorder:guideTarget(action, dungeon, loop)
        local source = dungeon and "dungeon" or loop and "loop" or "legacy"
        if loop then
            if loop.detour then source = "opt-in detour"
            elseif loop.pinned then source = "pinned"
            elseif action and action.stop == 0 and loop.localTurnin
                and pointLabel(action.point) == pointLabel(loop.localTurnin.point) then source = "auto detour" end
            if loop.pinMessage then self:record("STOP_UNAVAILABLE", loop.pinMessage) end
        end
        self:target(action, source)
    end

    function recorder:navigation(mode, leg)
        if not self:enabled() then return end
        if mode == "Finding transport route" or mode == "Finding walking route…" then return end
        local key = mode .. (leg and (" " .. leg.mode .. " " .. text(leg.name)) or "")
        if last.navigation == key then return end
        last.navigation = key
        self:record("NAV", key .. (leg and (" destination=" .. pointLabel(leg.to)) or ""))
    end

    function recorder:export()
        local first = math.max(1, saved.seq - LIMIT + 1)
        local lines = {("Leveling Guide trace v%d | %s | events %d-%d"):format(SCHEMA,
            self:enabled() and "recording" or "stopped", saved.seq == 0 and 0 or first, saved.seq)}
        for id = first, saved.seq do
            local line = saved.entries[(id - 1) % LIMIT + 1]
            if type(line) == "string" then lines[#lines + 1] = line end
        end
        return table.concat(lines, "\n")
    end

    function recorder:show()
        if not openCopy then openCopy = copyWindow(function() return self:export() end) end
        openCopy()
    end

    function recorder:showNote(save)
        if not openNote then openNote = noteWindow(save) end
        openNote()
    end

    if saved.enabled == true then start("reload/login") end
    return recorder
end
