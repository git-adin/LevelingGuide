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

function ns.routeFor(race, faction, preferForever)
    local base = baseRoute(race, faction)
    if not base or preferForever == false then return base end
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
    return route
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
