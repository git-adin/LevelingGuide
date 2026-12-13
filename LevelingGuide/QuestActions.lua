local _, ns = ...

function ns.walkApproachUnreliable(path, x, y, aimX, aimY, goalX, goalY, remaining)
    if path.link then return false end
    local dx, dy = goalX - x, goalY - y
    local direct = math.sqrt(dx^2 + dy^2)
    if direct < 10 or direct > 350 or remaining <= direct * 1.75 + 35 then return false end
    local ax, ay = aimX - x, aimY - y
    return ax * dx + ay * dy < 0.25 * direct * math.sqrt(ax^2 + ay^2)
end

function ns.walkAim(points, index, remaining, x, y, speed)
    local target = points[index]
    local before, after = points[index - 1], points[index + 1]
    if not before or target.link then return target.X, target.Y end
    if x and y then
        local dx, dy = target.X - before.X, target.Y - before.Y
        local length = math.sqrt(dx^2 + dy^2)
        if length > 0 then
            local along = ((x - before.X) * dx + (y - before.Y) * dy) / length
            local cross = math.abs((x - before.X) * dy - (y - before.Y) * dx) / length
            local lead = math.max(14, math.min(36, (speed or 7) * 1.8))
            -- Aim forward along the current road instead of steering directly
            -- at a graph node. Stop that lookahead at the next bend.
            if along >= 0 and cross <= 18 and along + lead < length then
                return before.X + dx / length * (along + lead), before.Y + dy / length * (along + lead)
            end
        end
    end
    if not after or remaining >= 24 then return target.X, target.Y end
    local inX, inY = target.X - before.X, target.Y - before.Y
    local outX, outY = after.X - target.X, after.Y - target.Y
    local inLength = math.sqrt(inX^2 + inY^2)
    local outLength = math.sqrt(outX^2 + outY^2)
    -- Ease toward the outgoing leg only at gentle bends.
    if inLength == 0 or outLength == 0 or inX * outX + inY * outY < 0.7 * inLength * outLength then
        return target.X, target.Y
    end
    local lookAhead = math.min(outLength, (24 - remaining) * 0.6)
    return target.X + outX / outLength * lookAhead, target.Y + outY / outLength * lookAhead
end

function ns.walkProgress(points, index, x, y, travelled, lastX, lastY)
    local function project(a, b)
        local dx, dy = b.X - a.X, b.Y - a.Y
        local length = dx * dx + dy * dy
        local t = length > 0 and ((x - a.X) * dx + (y - a.Y) * dy) / length or 0
        local u = math.max(0, math.min(1, t))
        return t * math.sqrt(length), (x - a.X - u * dx)^2 + (y - a.Y - u * dy)^2
    end
    while index < #points do
        local p, following = points[index], points[index + 1]
        if p.link then break end
        local reached = (x - p.X)^2 + (y - p.Y)^2 <= 10^2
        if not reached and lastX and lastY and travelled and travelled >= 8 and travelled <= 75 then
            local dx, dy = x - lastX, y - lastY
            local length = dx^2 + dy^2
            local t = length > 0 and ((p.X - lastX) * dx + (p.Y - lastY) * dy) / length or 0
            if t > 0 and t < 1 then
                reached = (p.X - lastX - t * dx)^2 + (p.Y - lastY - t * dy)^2 <= 12^2
            end
        end
        local ahead, outgoing = project(p, following)
        local _, incoming = project(points[index - 1] or p, p)
        -- Once on the outgoing segment, aim down it immediately. Requiring
        -- several yards of forward progress first can point back across a bend.
        if not reached and not (ahead > 0 and outgoing <= 18^2 and outgoing + 1 < incoming) then break end
        index = index + 1
    end
    -- Rejoin a nearby forward segment when a position update crosses several
    -- short waypoints. Limit the search by distance walked to preserve bends.
    local initial = points[index]
    local _, best = project(points[index - 1] or initial, initial)
    local forward = 0
    local destination = index
    local budget = math.min(150, (travelled or 0) + 35)
    for i = index, math.min(index + 12, #points - 1) do
        local a, b = points[i], points[i + 1]
        if a.link then break end
        local along, offset = project(a, b)
        if along > 5 and forward + along <= budget and offset <= 18^2 and offset + 25 < best then
            destination, best = i + 1, offset
        end
        forward = forward + math.sqrt((a.X - b.X)^2 + (a.Y - b.Y)^2)
        if forward > budget then break end
    end
    -- Small movement ticks can leave the cursor behind after a wide turn.
    -- Recover onto a later segment only when motion agrees with that segment.
    if destination == index and best > 12^2 and lastX and lastY and travelled and travelled >= 0.75 then
        local mx, my = x - lastX, y - lastY
        local bestScore
        forward = 0
        for i = index, math.min(index + 12, #points - 1) do
            local a, b = points[i], points[i + 1]
            if a.link or a.w then break end
            local dx, dy = b.X - a.X, b.Y - a.Y
            local length = math.sqrt(dx^2 + dy^2)
            local along, offset = project(a, b)
            if along >= 2 and along <= length and forward + along <= 180
                and offset <= 16^2 and math.sqrt(offset) + 6 < math.sqrt(best)
                and mx * dx + my * dy >= 0.75 * travelled * length then
                local score = math.sqrt(offset) + (forward + along) * 0.08
                if not bestScore or score < bestScore then
                    destination, bestScore = i + 1, score
                end
            end
            forward = forward + length
            if forward > 180 then break end
        end
    end
    index = destination
    local point = points[index]
    local _, offset = project(points[index - 1] or point, point)
    return index, math.sqrt(offset)
end

ns.questHandoffs = {
    {id = 97006, title = "Notarized Claim", prev = 97001, minLevel = 54,
        faction = "Horde", deliver = true, preferred = true},
    {id = 3369, title = "In Nightmares", prev = 6981, faction = "Horde",
        deliver = true, nearbyPickup = true, preferred = true},
    {id = 3370, title = "In Nightmares", prev = 6981, faction = "Alliance",
        deliver = true, nearbyPickup = true, preferred = true},
    {id = 95350, title = "Welcome to Azeroth", prev = 95349, faction = "Horde", race = 96,
        deliver = true, nearbyPickup = true, preferred = true},
    {id = 96931, title = "Heading Up the Mountain", prev = 96930, minLevel = 54,
        nearbyPickup = true, preferred = true, hint = "Touch the Crow Effigy on the bridge"},
}

local function near(a, b, radius)
    return a and b and a[1] == b[1]
        and (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2 <= radius ^ 2
end

function ns.canOfferHandoff(quest, position)
    local data = ns.questActions[quest.id]
    return not quest.nearbyPickup or near(position, data and data.start, 0.045)
end

local function distance(a, b)
    return math.sqrt((a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

function ns.reputation(faction)
    local data = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(faction)
    if data and type(data.currentStanding) == "number" then return data.currentStanding, data.name end
    if GetFactionInfoByID then
        local name, _, _, _, _, standing = GetFactionInfoByID(faction)
        return standing, name
    end
end

function ns.repBlock(questID)
    local data = ns.questActions[questID]
    -- Avoid routing through hostile Barkskin guards to a conversational pickup.
    local requirement = questID == 94504 and {2747, -3000} or data and data.rep
    if not requirement then return end
    local standing, name = ns.reputation(requirement[1])
    if type(standing) ~= "number" or standing < requirement[2]
        or requirement[3] and standing >= requirement[3] then
        if questID == 94504 then return "Reach Unfriendly with Barkskin Burrow to approach Elder Mistpaw" end
        return "Reputation required with " .. (name or ("faction " .. requirement[1]))
    end
end

local function prerequisitesMet(quest, data, state)
    local itemCount = C_Item and C_Item.GetItemCount or GetItemCount
    for _, item in ipairs(data.requiresItems or {}) do
        if not itemCount or (itemCount(item) or 0) < 1 then return false end
    end
    local prev = data.prev or quest.prev
    if prev and state(prev) ~= "done" then return false end
    for _, id in ipairs(data.requiresAll or {}) do
        if state(id) ~= "done" then return false end
    end
    if data.requiresAny then
        for _, id in ipairs(data.requiresAny) do
            if state(id) == "done" then return true end
        end
        return false
    end
    return true
end

local function validPoint(point)
    if (issecretvalue and issecretvalue(point)) or type(point) ~= "table" then return end
    local map, x, y = point[1], point[2], point[3]
    if issecretvalue and (issecretvalue(map) or issecretvalue(x) or issecretvalue(y)) then return end
    if type(map) == "number" and map > 0 and map < math.huge and map % 1 == 0
        and type(x) == "number" and x >= 0 and x <= 1
        and type(y) == "number" and y >= 0 and y <= 1 and (x > 0 or y > 0) then
        return point
    end
end

local function addPoints(points, source)
    for _, point in ipairs(source or {}) do
        if validPoint(point) then
            local included = false
            for _, existing in ipairs(points) do
                if near(point, existing, 0.00001) then included = true; break end
            end
            if not included then points[#points + 1] = point end
        end
    end
end

local function unfinishedObjectives(row)
    local entries = {}
    for index, objective in ipairs(row.unfinished or row.objectives or {}) do
        if type(objective) == "number" then
            entries[#entries + 1] = {index = objective}
        elseif type(objective) == "table" and not (objective.finished == true or objective.finished == 1
            or objective.done == true or objective.done == 1) then
            entries[#entries + 1] = {index = objective.index or index, id = objective.id or objective.objectiveID,
                text = objective.text}
        end
    end
    return entries
end

local function characterAllows(quest, context)
    local race, class, faction = context.race, context.classID, context.faction
    local function allowed(mask, bit)
        return not mask or mask == 0 or (bit and math.floor(mask / bit) % 2 == 1)
    end
    local raceBit = race == 95 and 256 or race == 96 and 512 or race and 2 ^ (race - 1)
    local side = faction == "Alliance" and "a" or faction == "Horde" and "h"
    return (not quest.race or race == quest.race) and (not quest.classID or class == quest.classID)
        and (not quest.faction or faction == quest.faction)
        and (not quest.side or quest.side == "" or side == quest.side)
        and allowed(quest.races, raceBit) and allowed(quest.classes, class and 2 ^ (class - 1))
end

local professionSkills = {
    Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333,
    Engineering = 202, ["First Aid"] = 129, Fishing = 356, Herbalism = 182,
    Leatherworking = 165, Mining = 186, Skinning = 393, Tailoring = 197,
}

local function campingProfession(title)
    if issecretvalue and issecretvalue(title) then return end
    return type(title) == "string" and title:match("^Camping 101: (.+)$")
end

local function hasProfessionRank(profession, minimum)
    local skill = profession and professionSkills[profession]
    if not skill then return true end

    local function matches(name, rank, id)
        if issecretvalue and (issecretvalue(name) or issecretvalue(rank) or issecretvalue(id)) then
            return false
        end
        return type(rank) == "number" and rank >= minimum and (id == skill or name == profession)
    end
    if GetProfessions and GetProfessionInfo then
        for _, index in pairs({GetProfessions()}) do
            local name, _, rank, _, _, _, id = GetProfessionInfo(index)
            if matches(name, rank, id) then return true end
        end
    end
    if C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
        for index = 1, C_SkillInfo.GetNumSkillLines() or 0 do
            local info = C_SkillInfo.GetSkillLineInfo(index)
            if info and not info.isHeader and matches(info.name, info.rank, info.skillLineID) then return true end
        end
    elseif GetNumSkillLines and GetSkillLineInfo then
        for index = 1, GetNumSkillLines() do
            local name, header, _, rank = GetSkillLineInfo(index)
            if not header and matches(name, rank) then return true end
        end
    end
    return false
end

function ns.professionPickupAllowed(title)
    return hasProfessionRank(campingProfession(title), 1)
end

function ns.professionRouteAllowed(title, status)
    local profession = campingProfession(title)
    if not professionSkills[profession] then return true end
    return status ~= "objective" and hasProfessionRank(profession, profession == "Cooking" and 1 or 20)
end

function ns.collectQuestActions(quests, state, level, acceptedRows, evidence)
    local actions, accepted, included = {}, {}, {}
    local actionData = ns.questActions or {}
    local context = evidence or {}
    for _, row in ipairs(acceptedRows or {}) do accepted[row.id] = row end

    local function emit(quest, status, points, npc, objective, approximate, trackable, singleRemaining)
        local key = quest.id .. ":" .. status
        if objective then
            key = key .. (objective.id and ":id:" .. objective.id or ":" .. objective.index)
        end
        if included[key] then return end
        included[key] = true
        local label = objective and objective.text
        local required = not (issecretvalue and issecretvalue(label)) and type(label) == "string"
            and tonumber(label:match("^%d+%s*/%s*(%d+)"))
        actions[#actions + 1] = {
            multiCount = required and required > 1,
            key = key, quest = quest, status = status, points = points, point = points[1], npc = npc,
            objectiveIndex = objective and objective.index, objectiveID = objective and objective.id,
            objectiveText = objective and objective.text,
            approximate = approximate, trackable = trackable, singleRemaining = singleRemaining,
        }
    end

    local function addAccepted(quest, row)
        local status = row.status
        if not ns.professionRouteAllowed(quest.title, status)
            or status == "objective" and quest.skipPrepObjective then return end
        local data = actionData[quest.id] or {}
        local live = context[quest.id]
        if live and live.status ~= status then live = nil end
        if status == "turnin" or status == "objective" and quest.deliver then
            local points = {}
            addPoints(points, {data.finish})
            if #points == 0 and status == "turnin" and live then addPoints(points, live.points) end
            emit(quest, "turnin", points, data.target)
        elseif status == "objective" then
            local unfinished = unfinishedObjectives(row)
            local spidersRemaining
            if quest.id == 447 then
                for _, objective in ipairs(unfinished) do
                    if objective.index == 2 then spidersRemaining = true; break end
                end
            end
            local single = row.objectives and #row.objectives == 1 and #unfinished == 1
            local reputation = quest.id == 94504 or quest.id == 96666
            local function addObjective(objective)
                if spidersRemaining and objective and objective.index == 1 then return end
                if data.passiveObjectives and (not objective or data.passiveObjectives[objective.index]) then return end
                local localMap = data.localObjectiveMaps and objective and data.localObjectiveMaps[objective.index]
                if data.localObjectiveMaps and (not localMap or context.currentMap ~= localMap) then return end
                local points = {}
                if objective and live then
                    addPoints(points, objective.id and (live.byID or {})[objective.id])
                    addPoints(points, (live.indexed or {})[objective.index])
                end
                if objective and data.objectivePoints then
                    addPoints(points, data.objectivePoints[objective.index])
                end
                if data.objectiveOverride then addPoints(points, {data.objectiveOverride}) end
                if single and not data.passiveObjectives then
                    addPoints(points, {data.objective})
                    addPoints(points, data.coverage)
                end
                local trackable = #points > 0
                if not trackable and live and (not data.passiveObjectives or single) then
                    addPoints(points, live.points)
                end
                -- An unindexed bundled point is a fallback only while no log objective is known complete.
                if #points == 0 and not data.passiveObjectives and (not row.objectives or #row.objectives == #unfinished) then
                    addPoints(points, {data.objective})
                end
                if localMap then
                    for i = #points, 1, -1 do
                        if points[i][1] ~= localMap then table.remove(points, i) end
                    end
                end
                emit(quest, status, points, nil, objective, #points > 0 and not trackable,
                    trackable and not reputation, #unfinished == 1 and not reputation)
            end
            if #unfinished == 0 then
                addObjective()
            else
                for _, objective in ipairs(unfinished) do addObjective(objective) end
            end
        end
    end

    local function addPickup(quest, offer, candidate)
        local id = quest.id
        local data = actionData[id] or {}
        if quest.acceptedOnly or state(id) ~= "pickup" or not ns.professionPickupAllowed(quest.title) or level < math.max(data.minimum or 1, quest.minLevel or 1)
            or ns.repBlock(id) or not prerequisitesMet(quest, data, state) then return end
        if (not candidate or context.faction or context.race or context.classID) and not characterAllows(quest, context) then return end
        if data.requiresLiveOffer and not offer then return end
        local livePoint = offer and validPoint(offer.point)
        if not candidate and not livePoint then return end
        local points = {}
        addPoints(points, {livePoint or data.start})
        emit(quest, "pickup", points, offer and offer.npc or data.source)
    end

    local seen = {}
    for _, quest in ipairs(quests or {}) do
        local id = quest.id
        if not seen[id] then
            seen[id] = true
            local row = accepted[id]
            local status = row and row.status or state(id)
            if status == "objective" or status == "turnin" then
                addAccepted(quest, row or {status = status})
            elseif status == "pickup" then
                addPickup(quest, (context.offers or {})[id], true)
            end
        end
    end
    for _, row in ipairs(acceptedRows or {}) do
        if not seen[row.id] then
            seen[row.id] = true
            local title = row.title or ("Quest " .. row.id)
            addAccepted({id = row.id, title = title}, row)
        end
    end
    local offerIDs = {}
    for id in pairs(context.offers or {}) do
        if not seen[id] then offerIDs[#offerIDs + 1] = id end
    end
    table.sort(offerIDs)
    for _, id in ipairs(offerIDs) do
        local offer = context.offers[id]
        if not offer.repeatable and validPoint(offer.point)
            and (not offer.quest or characterAllows(offer.quest, context)) then
            local known
            for _, quest in ipairs(ns.questHandoffs or {}) do
                if quest.id == id then
                    known = true
                    if ns.canOfferHandoff(quest, offer.point) then addPickup(quest, offer, false) end
                end
            end
            for _, zone in pairs(ns.foreverQuests or {}) do
                for _, quest in ipairs(zone) do
                    if quest.id == id then
                        known = true
                        addPickup(quest, offer, false)
                    end
                end
            end
            if not known then
                addPickup(offer.quest or {id = id, title = offer.title or ("Quest " .. id)}, offer, false)
            end
        end
    end
    return actions
end

function ns.nextActions(quests, state, level, position, readyTurnins, loggedObjectives)
    local actions = {}
    local included = {}
    local complete = #quests > 0
    for _, quest in ipairs(quests) do
        local status = state(quest.id)
        local data = ns.questActions[quest.id] or {}
        local ready = ns.professionRouteAllowed(quest.title, status)
            and (status == "turnin" or status == "objective" and not quest.skipPrepObjective)
        if status ~= "done" then complete = false end
        if ready and (status ~= "objective" or not (data.passiveObjectives or data.localObjectiveMaps) or quest.deliver)
            or (status == "pickup" and not quest.acceptedOnly and not data.requiresLiveOffer and ns.professionPickupAllowed(quest.title) and not ns.repBlock(quest.id) and level >= math.max(data.minimum or 1, quest.minLevel or 1)
            and prerequisitesMet(quest, data, state)) then
            local point, npc, priority
            if status == "turnin" or status == "objective" and quest.deliver then
                status = "turnin"
                point, npc, priority = data.finish, data.target, 1
            elseif status == "objective" then
                point, priority = data.objective, 3
            else
                point, npc, priority = data.start, data.source, 2
            end
            -- Prefer a pickup in the current hub over a turn-in across the zone.
            local distance = point and position and point[1] == position[1]
                and ((point[2] - position[2]) ^ 2 + (point[3] - position[3]) ^ 2) ^ 0.5 or 1
            actions[#actions + 1] = {quest = quest, status = status, point = point, npc = npc,
                objective = data.objective, score = priority + distance
                    - (distance <= 0.05 and 15 or quest.preferred and 10 or 0)}
            included[quest.id] = true
        end
    end
    for _, action in ipairs(loggedObjectives or {}) do
        local data = ns.questActions[action.quest.id]
        if not included[action.quest.id] and not (data and (data.passiveObjectives or data.localObjectiveMaps))
            and near(action.point, position, 0.05) then
            actions[#actions + 1] = {quest = action.quest, status = "objective",
                point = action.point, score = 3 + distance(action.point, position) - 15}
            included[action.quest.id] = true
        end
    end
    table.sort(actions, function(a, b)
        if a.score == b.score then return a.quest.id < b.quest.id end
        return a.score < b.score
    end)
    local primary
    for _, action in ipairs(actions) do
        if not action.quest.quick then primary = action; break end
    end
    local stop, best
    for _, quest in ipairs(readyTurnins or {}) do
        local data = ns.questActions[quest.id]
        local point = data and data.finish
        if position and point and position[1] == point[1] then
            local direct = distance(position, point)
            local destination = primary and primary.point
            local onRoute = destination and destination[1] == point[1]
                and direct <= distance(position, destination)
                and direct + distance(point, destination) - distance(position, destination) <= 0.015
            if (direct <= 0.025 or onRoute) and (not best or direct < best) then
                stop, best = {quest = quest, status = "turnin", point = point, npc = data.target}, direct
            end
        end
    end
    if stop then primary = stop end
    if not primary then return {}, complete end
    local result = {primary}
    for _, action in ipairs(actions) do
        if action.quest.id ~= primary.quest.id and action.status == primary.status
            and near(action.point, primary.point, 0.045) then
            result[#result + 1] = action
        end
    end
    return result, complete
end
