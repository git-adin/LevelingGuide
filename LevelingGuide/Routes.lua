local _, ns = ...
local original = ns.steps

local function append(result, rows, first, last)
    for i = first or 1, last or #rows do
        result[#result + 1] = rows[i]
    end
end

local function baseRoute(race, faction)
    if faction ~= "Horde" and faction ~= "Alliance" then return end
    if not race then return end
    local steps = {}
    if ns.skyborneRaces[race] then
        if faction == "Horde" then return original end
        steps[1] = original[1]
        steps[2] = {
            id = "high_order_shendar", level = 5, title = "Shen'dar Village and the highlands",
            text = "Report to Constable Aonda in Shen'dar Village. Speak with Rathiril Sunlance and Coriella Calmbreeze, then work the Prideclaw and hippogryph quests in the surrounding highlands.",
            quests = {{id = 92472, title = "The Next Step"}, {id = 93461, title = "Welcome to Shen'dar Village"},
                      {id = 92515, title = "The Problem With Prideclaws"}, {id = 92516, title = "Hippogryph Harassment"}},
        }
        steps[#steps + 1] = {
            id = "high_order_orchard", level = 9, title = "Windfield Orchard and Valanaar",
            text = "Meet Aamelia at Windfield Orchard for the construct and orchard quests. Return to Valanaar between loops and follow the High Order story offered to your character.",
            quests = {{id = 92679, title = "Blood Tithe"}, {id = 92698, title = "What Is My Purpose?"}},
        }
        steps[#steps + 1] = ns.allianceFinale
    else
        append(steps, ns.starts[race] or {})
    end
    if faction == "Horde" then
        append(steps, original, 5)
    else
        append(steps, ns.allianceJoins[race] or {})
        append(steps, ns.allianceSteps)
    end
    return steps
end

local regionalSteps = {
    Horde = {
        id = "hillsbrad_22_24", level = 22, title = "Northern Barrens: stay at the Crossroads",
        zone = "The Barrens", regionalMap = 1413, regionalUntil = 24, regionalRejoin = "stonetalon_24_26",
        text = "Stay in the Barrens through level 24. Check Mankrik for Lost in Battle and Consumed by Hatred, and Korran for Egg Hunt. Use other available local quests to fill the XP gap. At 24, take the west road into Stonetalon. Shadowfang Keep remains available from Revisit.",
        quests = {{id = 4921, title = "Lost in Battle", optional = true},
                  {id = 899, title = "Consumed by Hatred", optional = true},
                  {id = 868, title = "Egg Hunt", optional = true}},
    },
    Alliance = {
        id = "wetlands_18_22", level = 18, title = "Redridge Mountains: stay at Lakeshire",
        zone = "Redridge Mountains", regionalMap = 1433, regionalUntil = 20, regionalRejoin = "duskwood_20_26",
        text = "Stay in Redridge through level 20. Check Lakeshire for The Lost Tools and Selling Fish. Follow Guard Parker's Encroaching Gnolls to Deputy Feldon for Assessing the Threat. Use other available local quests to fill the XP gap, then head to Darkshire at 20.",
        quests = {{id = 125, title = "The Lost Tools", optional = true},
                  {id = 127, title = "Selling Fish", optional = true},
                  {id = 244, title = "Encroaching Gnolls", deliver = true, optional = true},
                  {id = 246, title = "Assessing the Threat", prev = 244, optional = true}},
    },
}

local function withRegionalStep(route, race, faction, mode)
    if mode ~= "b" or (faction == "Alliance" and race ~= 1) then return route end
    local alternative = regionalSteps[faction]
    for index, step in ipairs(route) do
        if step.id == alternative.id then
            local result = {}
            append(result, route)
            result[index] = alternative
            return result
        end
    end
    return route
end

function ns.routeFor(race, faction, preferForever, mode)
    local base = baseRoute(race, faction)
    if not base then return end
    if preferForever == false then return withRegionalStep(base, race, faction, mode) end
    local zones = ns.foreverZones[faction]
    local route, additions = {}, {}
    append(additions, zones.river)
    append(additions, zones.hyjal)
    local nextNew = 1
    for _, step in ipairs(base) do
        while additions[nextNew] and additions[nextNew].level <= step.level do
            route[#route + 1] = additions[nextNew]
            nextNew = nextNew + 1
        end
        local inRiver = step.level >= zones.river[1].level and step.level < 45
        local inHyjal = step.level >= zones.hyjal[1].level
        if step.dungeon or not (inRiver or inHyjal) then
            route[#route + 1] = step
        end
    end
    append(route, additions, nextNew)
    return withRegionalStep(route, race, faction, mode)
end

function ns.importProgress(old, steps)
    local indexByID = {}
    for i, step in ipairs(steps) do indexByID[step.id] = i end
    local function translate(i)
        if i == #original + 1 then return #steps + 1 end
        return original[i] and indexByID[original[i].id]
    end
    local db = {currentStep = translate(old.currentStep), deferred = {}}
    for id, deferred in pairs(type(old.deferred) == "table" and old.deferred or {}) do
        if deferred and indexByID[id] then db.deferred[id] = true end
    end
    if old.revisitStep and db.deferred[old.revisitStep] then
        db.revisitStep = old.revisitStep
        db.returnStep = translate(old.returnStep)
    end
    return db
end
