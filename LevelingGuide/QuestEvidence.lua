local _, ns = ...

local function public(value, kind)
    return not (issecretvalue and issecretvalue(value)) and type(value) == kind
end

local function call(fn, ...)
    if not public(fn, "function") then return end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

local function positiveID(value)
    return public(value, "number") and value > 0 and value < math.huge and value % 1 == 0
end

local function mapPoint(map, x, y, waypoint)
    if not positiveID(map) or not public(x, "number") or not public(y, "number") then return end
    -- Forever's next-waypoint API can return percentages. Map POIs use fractions.
    if waypoint and (x > 1 or y > 1) then x, y = x / 100, y / 100 end
    if x >= 0 and x <= 1 and y >= 0 and y <= 1 and (x > 0 or y > 0) then
        return {map, x, y}
    end
end

local function close(a, b, radius)
    return a[1] == b[1] and math.abs(a[2] - b[2]) <= radius and math.abs(a[3] - b[3]) <= radius
end

local function phase(value)
    if not public(value, "string") then return end
    if value == "turnin" or value == "objective" or value == "pickup" then return value end
end

-- Retain a bounded history of observed objective pins for each current log entry.
-- A map marker can linger after the quest becomes ready.
local objectiveHistory = {}
local MAP_LIMIT, POINT_LIMIT = 24, 12

function ns.questEvidence(acceptedRows, mapIDs)
    local api, mapsAPI = C_QuestLog or {}, C_Map or {}
    local evidence, log, maps, seenMaps = {}, {}, {}, {}
    local function addMap(map)
        if #maps < MAP_LIMIT and positiveID(map) and not seenMaps[map] then
            seenMaps[map] = true
            maps[#maps + 1] = map
        end
    end
    addMap(call(mapsAPI.GetBestMapForUnit, "player"))
    for _, map in ipairs(mapIDs or {}) do addMap(map) end
    for _, row in ipairs(acceptedRows or {}) do
        if positiveID(row.id) and (row.status == "objective" or row.status == "turnin") then
            log[row.id] = row
            evidence[row.id] = {status = row.status, points = {}, indexed = {}, byID = {}}
            local data = (ns.questActions or {})[row.id]
            local point = data and (row.status == "turnin" and data.finish or data.objective)
            if point then addMap(point[1]) end
        end
    end
    for id in pairs(objectiveHistory) do
        if not log[id] then objectiveHistory[id] = nil end
    end
    local zoneCount = #maps
    for i = 1, zoneCount do
        local map = maps[i]
        for _ = 1, 4 do
            local info = call(mapsAPI.GetMapInfo, map)
            local parent = public(info, "table") and info.parentMapID
            if not positiveID(parent) or parent == map then break end
            addMap(parent)
            map = parent
        end
    end

    local function append(points, point)
        for _, previous in ipairs(points) do
            if close(previous, point, 0.00001) then return end
        end
        if #points < POINT_LIMIT then points[#points + 1] = point end
    end
    local function record(id, point, markedPhase, index, objectiveID)
        local row = evidence[id]
        if not row or not point or markedPhase and markedPhase ~= row.status then return end
        local history = objectiveHistory[id]
        if row.status == "turnin" then
            if markedPhase ~= "turnin" or positiveID(index) or positiveID(objectiveID) then return end
            for _, previous in ipairs(history or {}) do
                if close(previous, point, 0.01) then return end
            end
        else
            history = history or {}
            objectiveHistory[id] = history
            append(history, point)
        end
        local function addIndexed(lookup, key)
            lookup[key] = lookup[key] or {}
            append(lookup[key], point)
        end
        local hasID, hasIndex = positiveID(objectiveID), positiveID(index)
        if hasID and hasIndex then
            local objectives = log[id].objectives
            for i, objective in ipairs(objectives or {}) do
                local logID = objective.id or objective.objectiveID
                if (objective.index or i) == index and positiveID(logID) and logID ~= objectiveID then
                    hasIndex = false
                    break
                end
            end
        end
        if hasID then addIndexed(row.byID, objectiveID) end
        if hasIndex then addIndexed(row.indexed, index) end
        if not hasID and not hasIndex then
            append(row.points, point)
        end
    end
    for _, map in ipairs(maps) do
        local pins = call(api.GetQuestsOnMap, map)
        if public(pins, "table") then
            for _, pin in ipairs(pins) do
                if public(pin, "table") and positiveID(pin.questID) and log[pin.questID] then
                    local markedPhase = phase(pin.phase) or phase(pin.status)
                    if public(pin.isTurnIn, "boolean") and pin.isTurnIn then markedPhase = "turnin" end
                    record(pin.questID, mapPoint(map, pin.x, pin.y), markedPhase, pin.objectiveIndex, pin.objectiveID)
                end
            end
        end
    end
    for _, row in ipairs(acceptedRows or {}) do
        local id = row.id
        if positiveID(id) and log[id] then
            local map, x, y, markedPhase = call(api.GetNextWaypoint, id)
            record(id, mapPoint(map, x, y, true), phase(markedPhase))
        end
    end
    return evidence
end
