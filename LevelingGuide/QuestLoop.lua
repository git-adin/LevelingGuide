local _, ns = ...

local MAX_STOPS, MAX_CANDIDATES, MAX_REQUESTS = 4, 6, 24
local INSERT_YARDS, TOTAL_YARDS, GROUP_YARDS = 200, 400, 75
local phaseOrder = { turnin = 1, objective = 2, pickup = 3 }

local function finite(n)
  return type(n) == "number" and n == n and math.abs(n) < math.huge
end

local function distance(a, b)
  return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2)
end

local function walkable(path)
  if not path or path.link or path.straightEnd or not finite(path.yards) or path.yards < 0
      or not finite(path.cost) or path.cost < 0 or not finite(path.tier) or path.tier < 0
      or type(path.pts) ~= "table" or #path.pts == 0 then
    return false
  end
  for _, point in ipairs(path.pts) do
    if point.link or not finite(point.X) or not finite(point.Y) then return false end
  end
  return true
end

local function corridorDistance(point, path)
  local nearest = distance(point, path.pts[1])
  for i = 2, #path.pts do
    local a, b = path.pts[i - 1], path.pts[i]
    local dx, dy = b.X - a.X, b.Y - a.Y
    local lengthSquared = dx * dx + dy * dy
    if lengthSquared > 0 then
      local t = ((point.X - a.X) * dx + (point.Y - a.Y) * dy) / lengthSquared
      t = math.max(0, math.min(1, t))
      local x, y = point.X - a.X - t * dx, point.Y - a.Y - t * dy
      nearest = math.min(nearest, math.sqrt(x * x + y * y))
      if nearest == 0 then break end
    end
  end
  return nearest
end

local function actionOrder(a, b)
  local aPhase, bPhase = phaseOrder[a.status] or 4, phaseOrder[b.status] or 4
  if aPhase ~= bPhase then return aPhase < bPhase end
  return a.key < b.key
end

local function selectedAction(action, point, stop)
  local result = {}
  for key, value in pairs(action) do result[key] = value end
  result.point, result.stop = point, stop
  return result
end

-- walkQuery owns the graph profile and its 2 ms search slice. The caller owns cancellation
-- and generation checks. The callback is always called once, with nil if planning is unavailable.
function ns.questLoop(player, anchor, actions, walkQuery, onReady, allowAlongside)
  local routes = ns.routes
  local cache, worldCache, requests = {}, {}, 0
  local function world(point)
    if type(point) ~= "table" then return nil end
    local map, x, y = point[1], point[2], point[3]
    if not finite(map) or map <= 0 or not finite(x) or x < 0 or x > 1
        or not finite(y) or y < 0 or y > 1 then
      return nil
    end
    if worldCache[point] == nil then
      local cont, X, Y = routes.toWorld(map, x * 100, y * 100)
      worldCache[point] = cont and finite(X) and finite(Y)
        and { cont = cont, X = X, Y = Y, point = point,
              id = string.format("%s:%.17g:%.17g", map, x, y) } or false
    end
    return worldCache[point] or nil
  end

  local function leg(from, to)
    local key = from.id .. ">" .. to.id
    if cache[key] == nil then
      if from.id == to.id then
        cache[key] = { pts = { from }, yards = 0, cost = 0, tier = 0 }
      elseif requests < MAX_REQUESTS then
        requests = requests + 1
        cache[key] = coroutine.yield(from.point, to.point) or false
      end
    end
    return cache[key] or nil
  end

  local function plan()
    if not routes or type(routes.toWorld) ~= "function" or not anchor or type(walkQuery) ~= "function" then
      return nil
    end
    local start = world(player)
    local finish = world(anchor.point)
    if not finish then
      for _, point in ipairs(anchor.points or {}) do
        finish = world(point)
        if finish then break end
      end
    end
    if not start or not finish then return nil end

    local baseline = leg(start, finish)
    if baseline and baseline.link then
      return { selectedAction(anchor, finish.point, 1) }
    end
    if not walkable(baseline) or start.cont ~= finish.cont then return nil end

    local candidates, seen, atPosition, alongside = {}, {}, {}, {}
    if anchor.key then seen[anchor.key] = true end
    for _, action in ipairs(actions or {}) do
      if type(action.key) == "string" and not seen[action.key] then
        seen[action.key] = true
        local choices, found = {}, {}
        local function add(point)
          local position = world(point)
          if position and position.cont == start.cont and not found[position.id] then
            found[position.id] = true
            choices[#choices + 1] = position
          end
        end
        add(action.point)
        for _, point in ipairs(action.points or {}) do
          if #choices == 2 then break end
          add(point)
        end
        local canWorkAlongside = allowAlongside and anchor.status == "pickup"
          and action.status == "objective" and action.multiCount and action.trackable
        if canWorkAlongside then
          for _, position in ipairs(choices) do
            if position.point[1] == player[1] and corridorDistance(position, baseline) <= 110 then
              alongside[action.key] = true
              break
            end
          end
        end
        if #choices > 0 and not alongside[action.key] then
          candidates[#candidates + 1] = { action = action, choices = choices }
          for _, position in ipairs(choices) do
            local group = atPosition[position.id] or {}
            group[#group + 1] = action
            atPosition[position.id] = group
          end
        end
      end
    end

    local stops = { { position = start }, { position = finish, action = anchor, incoming = baseline } }
    local used, totalAdded = {}, 0
    local function shareStop(position)
      local group = {}
      for _, action in ipairs(atPosition[position.id] or {}) do
        if not used[action.key] then
          used[action.key] = true
          group[#group + 1] = action
        end
      end
      table.sort(group, actionOrder)
      return group
    end
    local function actionableQuests(position)
      local quests, count = {}, 0
      for _, action in ipairs(atPosition[position.id]) do
        local quest = type(action.quest) == "table" and action.quest.id or action.quest
        local key = quest or action.key
        if not used[action.key] and not quests[key] then
          quests[key], count = true, count + 1
        end
      end
      return count
    end
    stops[2].group = shareStop(finish)
    while #stops <= MAX_STOPS do
      local shortlist = {}
      for _, candidate in ipairs(candidates) do
        if not used[candidate.action.key] then
          local options, closest = {}, math.huge
          for index = 2, #stops do
            local from, to = stops[index - 1], stops[index]
            local allowance = math.min(INSERT_YARDS, TOTAL_YARDS - totalAdded)
            for _, position in ipairs(candidate.choices) do
              local lowerBound = distance(from.position, position) + distance(position, to.position)
              if lowerBound <= to.incoming.yards + allowance then
                local near = corridorDistance(position, to.incoming)
                if near <= INSERT_YARDS then
                  options[#options + 1] = { index = index, position = position }
                  closest = math.min(closest, near)
                end
              end
            end
          end
          if #options > 0 then
            shortlist[#shortlist + 1] = { action = candidate.action, options = options, near = closest }
          end
        end
      end
      table.sort(shortlist, function(a, b)
        if a.near ~= b.near then return a.near < b.near end
        return actionOrder(a.action, b.action)
      end)

      local best
      for i = 1, math.min(#shortlist, MAX_CANDIDATES) do
        local candidate = shortlist[i]
        for _, option in ipairs(candidate.options) do
          local from, to = stops[option.index - 1], stops[option.index]
          local before = leg(from.position, option.position)
          if walkable(before) and before.tier <= to.incoming.tier then
            local after = leg(option.position, to.position)
            if walkable(after) and after.tier <= to.incoming.tier then
              local yards = before.yards + after.yards - to.incoming.yards
              local cost = (before.cost + after.cost - to.incoming.cost) / actionableQuests(option.position)
              if yards <= INSERT_YARDS and totalAdded + math.max(0, yards) <= TOTAL_YARDS
                  and (not best or cost < best.cost or (cost == best.cost and
                    (yards < best.yards or (yards == best.yards and actionOrder(candidate.action, best.action))))) then
                best = { action = candidate.action, position = option.position, index = option.index,
                         incoming = before, after = after, yards = yards, cost = cost }
              end
            end
          end
        end
      end
      if not best then break end
      best.group = shareStop(best.position)
      totalAdded = totalAdded + math.max(0, best.yards)
      stops[best.index].incoming = best.after
      table.insert(stops, best.index, best)
    end

    local selected, stop, clusterYards = {}, 0, 0
    for i = 2, #stops do
      local entry = stops[i]
      clusterYards = clusterYards + entry.incoming.yards
      if i == 2 or clusterYards > GROUP_YARDS then
        stop, clusterYards = stop + 1, 0
      end
      for _, action in ipairs(entry.group) do
        selected[#selected + 1] = selectedAction(action, entry.position.point, stop)
      end
      if entry.action == anchor then
        selected[#selected + 1] = selectedAction(anchor, entry.position.point, stop)
      end
    end
    if next(alongside) then selected.alongside = alongside end
    return selected
  end

  -- Drive the generator outside the callbacks when the adapter can deliver synchronously.
  local job = coroutine.create(plan)
  local pending, complete, result
  local function advance(path)
    while not complete do
      local ok, from, to = coroutine.resume(job, path)
      if not ok or coroutine.status(job) == "dead" then
        complete, result = true, ok and from or nil
        onReady(result)
        return
      end
      local synchronous, replied, response = true, false, nil
      local function ready(value)
        if replied then return end
        replied, response = true, value
        if not synchronous then advance(response) end
      end
      if not pcall(walkQuery, from, to, ready) then ready(nil) end
      synchronous = false
      if not replied then
        pending = true
        return
      end
      path = response
    end
  end

  advance(nil)
  if not complete and pending then return "pending" end
  return result and "committed" or "unavailable", result
end
