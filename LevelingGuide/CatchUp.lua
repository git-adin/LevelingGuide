local _, ns = ...

local function nearby(position, point)
    if not position or not point or position[1] ~= point[1] then return false end
    local dx, dy = position[2] - point[2], position[3] - point[3]
    return dx * dx + dy * dy <= 0.12 ^ 2
end

-- The caller supplies the already selected racial, faction and content route.
-- Only positive quest evidence participates. Unknown history never implies completion.
function ns.catchUp(steps, context)
    context = context or {}
    local active, ready, rewarded = context.active or {}, context.ready or {}, context.rewarded or {}
    local result = {activeCount = 0, readyCount = 0, rewardedCount = 0, relevant = {}}
    for id, value in pairs(active) do
        if value then result.relevant[id] = "objective" end
    end
    for id, value in pairs(ready) do
        if value then result.relevant[id] = "turnin" end
    end
    local cursor = tonumber(context.cursor)
    local saved = cursor and steps[cursor]
    local level = tonumber(context.level) or 1
    local rows, owners = {}, {}

    for index, step in ipairs(steps) do
        if not step.dungeon then
            local band = tonumber(step.level) or 1
            local row = {index = index, band = band, activeCount = 0, readyCount = 0, rewardedCount = 0,
                required = 0, finished = 0, localCount = 0, quests = {}}
            rows[index] = row
            for _, quest in ipairs(step.quests or {}) do
                local id = quest.id
                if id and not row.quests[id] then
                    row.quests[id] = true
                    local phase = result.relevant[id]
                    local done = rewarded[id] and not phase
                    if not quest.optional then
                        row.required = row.required + 1
                        if done then row.finished = row.finished + 1 end
                    end
                    if done then row.rewardedCount = row.rewardedCount + 1 end
                    if phase then
                        local data = (ns.questActions or {})[id] or {}
                        local point = (context.locations or {})[id]
                        if not point then
                            point = phase == "turnin" and data.finish or
                                phase == "objective" and (data.objectiveOverride or data.objective) or nil
                        end
                        local isNear = nearby(context.position, point)
                        if band <= level + 1 and (band >= level - 5 or isNear) then
                            local preference = math.abs(level - band) * 2 + (band > level and 1 or 0)
                            local owner = owners[id]
                            if not owner or preference < owner.preference
                                or preference == owner.preference and index == cursor then
                                owners[id] = {row = row, preference = preference, nearby = isNear}
                            end
                        end
                    end
                end
            end
            row.complete = row.required > 0 and row.finished == row.required
        end
    end

    for id, owner in pairs(owners) do
        local row = owner.row
        if result.relevant[id] == "turnin" then
            row.readyCount = row.readyCount + 1
        else
            row.activeCount = row.activeCount + 1
        end
        if owner.nearby then row.localCount = row.localCount + 1 end
    end

    local function choose(row, reason)
        result.index = row and row.index or nil
        result.reason = reason
        if row then
            result.activeCount, result.readyCount, result.rewardedCount =
                row.activeCount, row.readyCount, row.rewardedCount
        end
        return result
    end

    if context.revisitStep or saved and saved.dungeon then
        return choose(rows[cursor], "dungeon")
    end
    if not context.explicit then
        if saved then return choose(rows[cursor], "saved") end
        if cursor == #steps + 1 then
            result.index, result.reason = cursor, "finished"
            return result
        end
    end

    local best, bestScore, fallback, first
    for index, step in ipairs(steps) do
        local row = rows[index]
        if row and not row.complete then
            first = first or row
            if row.band <= level then fallback = row end
            local score = row.localCount * 4 + row.readyCount * 3 + row.activeCount * 2
            if score > 0 and (not best or score > bestScore or score == bestScore
                and (index == cursor or best.index ~= cursor and math.abs(level - row.band) < math.abs(level - best.band))) then
                best, bestScore = row, score
            end
        end
    end
    if best then return choose(best, "quest-log") end
    if saved and not rows[cursor].complete then return choose(rows[cursor], "saved") end
    return choose(fallback or first, (fallback or first) and "level" or "no-action")
end
