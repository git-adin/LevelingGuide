local _, ns = ...

local transport = {}
ns.transport = transport

local continentMaps = {1415, 1414, 2521}
local MAX_WALK_CHECKS = 12

-- These recorded connections have unresolved access or endpoint details.
local manual = {
    ["boat-riverglades-tanaris"] = true,
    ["zeppelin-zephras-silverpine"] = true,
    ["zeppelin-zephras-thunderbluff"] = true,
    ["boat-auberdine-southshore"] = true,
}

local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end

local function public(value)
    return not (issecretvalue and issecretvalue(value))
end

function transport.knownNodes(mapIDs)
    local known, visited = {}, {}
    local api = C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap
    if type(api) ~= "function" then return known end
    local function scan(map)
        if visited[map] then return end
        visited[map] = true
        local ok, nodes = pcall(api, map)
        if not ok or not public(nodes) or type(nodes) ~= "table" then return end
        for _, node in ipairs(nodes) do
            if public(node) and type(node) == "table" and public(node.nodeID)
                and finite(node.nodeID) and public(node.isUndiscovered) and node.isUndiscovered == false then
                known[node.nodeID] = true
            end
        end
    end
    for _, map in ipairs(continentMaps) do scan(map) end
    for _, map in ipairs(mapIDs or {}) do scan(map) end
    return known
end

-- A taxi known from the world map can still be unavailable from this flight
-- master. Read the boarding menu only when TAXIMAP_OPENED has fired.
function transport.taxiOffer(leg, mapIDs)
    local api = C_TaxiMap and C_TaxiMap.GetAllTaxiNodes
    if type(api) ~= "function" or not leg or leg.mode ~= "taxi" then return end
    local states = Enum and Enum.FlightPathState
    local current, reachable = states and states.Current or 0, states and states.Reachable or 1
    local function inspect(map)
        local ok, nodes = pcall(api, map)
        if not ok or not public(nodes) or type(nodes) ~= "table" then return end
        local atOrigin, offered = false, false
        for _, node in ipairs(nodes) do
            if public(node) and type(node) == "table" and public(node.nodeID) and public(node.state) then
                if node.nodeID == leg.fromTaxi and node.state == current then atOrigin = true end
                if node.nodeID == leg.toTaxi and node.state == reachable then offered = true end
            end
        end
        if atOrigin then return offered end
    end
    for _, maps in ipairs({mapIDs or {}, continentMaps}) do
        for _, map in ipairs(maps) do
            local result = inspect(map)
            if result ~= nil then return result end
        end
    end
end

local function allowed(side, faction)
    return side == "" or side == "n" or faction == "Alliance" and (side == "A" or side == "a")
        or faction == "Horde" and (side == "H" or side == "h")
end

local function mapPoint(endpoint)
    local best, area
    for map, rect in pairs(ns.routeMaps or {}) do
        if rect.c == endpoint.c then
            local x = (rect.l - endpoint.y) / rect.w
            local y = (rect.t - endpoint.x) / rect.h
            local size = rect.w * rect.h
            if x >= 0 and x <= 1 and y >= 0 and y <= 1
                and (not area or size < area or size == area and map < best[1]) then
                best, area = {map, x, y}, size
            end
        end
    end
    return best
end

local function yardDistance(a, b)
    return math.sqrt((a.x - b.x)^2 + (a.y - b.y)^2)
end

local function shortest(vertices, edges, origin, goal)
    local distance, previous, settled = {[origin] = 0}, {}, {}
    while true do
        local nextID, best
        for id = 1, #vertices do
            local cost = distance[id]
            if cost and not settled[id] and (not best or cost < best) then
                nextID, best = id, cost
            end
        end
        if not nextID then return end
        if nextID == goal then break end
        settled[nextID] = true
        for _, edge in ipairs(edges[nextID]) do
            local cost = best + edge.seconds
            if not edge.disabled and (not distance[edge.target] or cost < distance[edge.target]) then
                distance[edge.target], previous[edge.target] = cost, edge
            end
        end
    end
    local route, id = {}, goal
    while id ~= origin do
        local edge = previous[id]
        table.insert(route, 1, edge)
        id = edge.source
    end
    return route, distance[goal]
end

local function taxiTimes(data)
    local times = {}
    for a, b, seconds in (data.measured or ""):gmatch("(%d+)>(%d+)>(%d+)>%d+") do
        times[a .. ">" .. b] = tonumber(seconds)
    end
    return times
end

local function graph(request)
    local routes = ns.routes
    local vertices, edges = {}, {}
    local function node(point)
        if not point then return end
        local c, x, y = routes.toWorld(point[1], point[2] * 100, point[3] * 100)
        if not c then return end
        local id = #vertices + 1
        vertices[id], edges[id] = {point = point, c = c, x = x, y = y}, {}
        return id
    end
    local function connect(a, b, mode, seconds, name, provenance, fare)
        if not (a and b) then return end
        local edge = {source = a, target = b, from = vertices[a].point, to = vertices[b].point,
            mode = mode, seconds = seconds, name = name, provenance = provenance, fare = fare}
        table.insert(edges[a], edge)
        return edge
    end
    local origin, goal = node(request.origin), node(request.goal)
    if not origin or not goal then return end
    local settings = request.settings or {}
    for _, link in ipairs(ns.routeLinks or {}) do
        if not manual[link.id] and settings[link.kind] ~= false and allowed(link.side, request.faction) then
            local a, b = node(mapPoint(link.a)), node(mapPoint(link.b))
            local seconds = (link.wait or 0) + (link.ride or 0)
            connect(a, b, link.kind, seconds, link.name, link.src)
            if link.both then connect(b, a, link.kind, seconds, link.name, link.src) end
        end
    end
    local data = ns.transportData or {}
    local taxi = {}
    if settings.taxi ~= false then
        local known = request.known or transport.knownNodes({request.origin[1], request.goal[1]})
        local ids = {}
        for id in pairs(data.nodes or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local row = data.nodes[id]
            if known[id] == true and allowed(row[7], request.faction) then
                taxi[id] = node({row[4], row[5] / 100, row[6] / 100})
            end
        end
        local times = taxiTimes(data)
        for a, b, yards, fare in (data.flights or ""):gmatch("(%d+)>(%d+)>(%d+)>(%d+)") do
            local from, to = taxi[tonumber(a)], taxi[tonumber(b)]
            if from and to then
                local measured = times[a .. ">" .. b]
                local edge = connect(from, to, "taxi", 10 + (measured or tonumber(yards) / 32),
                    "Fly to " .. data.nodes[tonumber(b)][9],
                    measured and "Seen in Forever" or "client estimate", tonumber(fare))
                edge.fromTaxi, edge.toTaxi = tonumber(a), tonumber(b)
            end
        end
    end
    local speed = finite(request.walkSpeed) and request.walkSpeed > 0 and request.walkSpeed or 7
    for i, a in ipairs(vertices) do
        if i ~= goal then
            for j, b in ipairs(vertices) do
                if i ~= j and j ~= origin and a.c == b.c then
                    local yards = yardDistance(a, b)
                    local edge = connect(i, j, "walk", yards / speed, "Walk", "terrain")
                    edge.validated = yards < 1
                end
            end
        end
    end
    return vertices, edges, origin, goal, speed
end

-- Unverified distances only shortlist edges. Every walking connector in an emitted
-- route is backed by the terrain engine or joins co-located endpoints.
function transport.plan(request, onReady)
    local handle, cancelled = {}, false
    function handle.cancel()
        cancelled = true
    end
    local function complete(result)
        if cancelled then return end
        handle.result = result
        if onReady then onReady(result) end
    end
    if not (ns.routes and ns.routes.toWorld and request.origin and request.goal
        and type(request.walkQuery) == "function") then
        complete({status = "unavailable"})
        return handle
    end
    local vertices, edges, origin, goal, speed = graph(request)
    local checks = 0
    local function advance()
        if cancelled then return end
        local selected, seconds
        if vertices then selected, seconds = shortest(vertices, edges, origin, goal) end
        if not selected then complete({status = "unavailable"}); return end
        for _, edge in ipairs(selected) do
            if edge.mode == "walk" and not edge.validated then
                checks = checks + 1
                if checks > MAX_WALK_CHECKS then complete({status = "unavailable"}); return end
                request.walkQuery(edge.from, edge.to, function(path)
                    if cancelled or edge.validated then return end
                    edge.validated = true
                    if not path or path.link or path.straightEnd or not finite(path.yards) or path.yards < 0
                        or type(path.pts) ~= "table" or #path.pts == 0 then
                        edge.disabled = true
                    else
                        edge.path, edge.seconds = path, path.yards / speed
                        for _, point in ipairs(path.pts) do
                            if point.link then edge.disabled = true; break end
                        end
                    end
                    advance()
                end)
                return
            end
        end
        complete({status = "ready", legs = selected, seconds = seconds})
    end
    advance()
    return handle
end
