-- Safe walking routes: the brain. Finds the fastest walkable way between two map spots on a walk graph built from the
-- Forever client's own terrain (tools/build_walkgraph.py: never into or over a mountain, around deep water), costed by
-- the danger along the way for your level and faction (Classic mob data, tools/build_danger.py). It is used for explicit
-- trips and gathering loops; lines are drawn on maps (RouteDraw.lua). The waypoint arrow itself stays direct.
--
-- Data: Data\RouteMaps.lua (ns.routeMaps: a linear transform per uiMap; ns.routeLinks: boats, zeppelins, lifts) and
-- Data\Routes_<continent>.lua (ns.routeData[c]: one table of long strings, format in CONTRACT section 1.3). A continent
-- is decoded into flat number arrays only when a route needs it, a few thousand records per frame, and only one
-- continent stays decoded. The search is A* with a binary heap, run a few milliseconds per frame (no hitch).
-- When the data isn't installed every call says so ("nodata") and nothing else happens.
-- Nothing here touches protected frames.
local _, ns = ...
local L = ns.L or function(s) return s end      -- the player's language (Locales\Locale.lua)
ns.routeData = ns.routeData or {}
ns.routeMaps = ns.routeMaps or {}
ns.routeLinks = ns.routeLinks or {}

local R = {}
ns.routes = R
local floor, sqrt, min, max, huge = math.floor, math.sqrt, math.min, math.max, math.huge
local byte = string.byte

R.CONFIG = { snapStart = 100, snapGoal = 150, entranceSnap = 200, indoorGoal = 40, budgetMs = 4, maxExpand = 250000,
             decodePerFrame = 4000, offRoute = 35, advance = 12,
             lookAhead = 35,     -- the arrow aims this far along the route, not at the next point (8 Oct 2026: "all over the place")
             cell = 128,         -- yards per spatial-grid cell (64 in the contract: 128 keeps Kalimdor's grid at 0.3 MB, not 1.25)
             linkSnap = 150,     -- lift landings: the real graph has some 60-122 yd from a node (B1 hand-off)
             balancedMinYards = 60,    -- Balanced route safety: shorter routes than this are never second-guessed
             startDetour = 1.4 }       -- R.skipStart: how much longer by the route than in a line a nearby point may be
local CFG = R.CONFIG

-- flags (CONTRACT 1.2)
local N_WATER, N_ENTRANCE = 1, 4
local E_WATER, E_ONEWAY, E_ROAD, E_STEEP, E_DEEP = 1, 2, 4, 8, 32
local function hasBit(v, b) return floor(v / b) % 2 == 1 end   -- b = 1, 2, 4 ... (Lua 5.1 has no bit operators)
R.hasBit = hasBit
local SLOT = 262144          -- adjacency entry = neighbour + code * SLOT (code = danger * 64 + edge flags)

-- ---------------------------------------------------------------- settings (defaults when Settings.lua has no entry)
-- (0.60.3) the quick route is the default (owner, 13 Nov 2026: "change the safest route to just a quick route"): the shortest
-- walk, with the danger warning; Settings > Route safety still offers Safest and Balanced
local DEFAULTS = { routeOn = true, routeAvoid = "off", routeLevelMargin = 3, routeSwim = true, routeWorldLine = true,
                   routeMinimapLine = true, routeWarn = true, routeSafety = "shortest" }
-- Route safety (Safest / Balanced / Shortest). Balanced: go round danger unless the safe way is more than
-- SAFETY_RATIO times the shortest walk, then
-- take the shortest walk and say it's dangerous.
-- The fallback search ("short" mode) ignores only tiers 1-2: elites, mobs 6+ above you, areas far above you and enemy
-- guards (tier 3) keep their cost, so Balanced never sends you through them to save walking; a short way that still
-- crosses tier 3 is taken only when the safe way does too. SAFETY_STICK: once Balanced has picked the short way to a
-- goal it keeps it until the way round drops below SAFETY_RATIO - SAFETY_STICK (no flipping as you walk and it recomputes).
-- With "Dangerous areas" (routeAvoid) set to "off" Balanced and Safest act as Shortest: that choice already means the
-- shortest walk. "strong" / "normal" there set how wide Safest and Balanced go round.
R.SAFETY_READY = true
R.SAFETY_RATIO = 1.5
R.SAFETY_STICK = 0.1
local SAFETY = { safest = true, balanced = true, shortest = true }
R.DEFAULTS = DEFAULTS
function R.setting(key)
  local v
  if ns.settingGet then v = ns.settingGet(key) end
  if v == nil and type(ForeverDB_DB) == "table" then v = ForeverDB_DB[key] end
  if v == nil then v = DEFAULTS[key] end
  return v
end
local function debugSay(msg) if type(ForeverDB_DB) == "table" and ForeverDB_DB.debugRoutes and ns.say then ns.say("routes: " .. msg) end end

-- ---------------------------------------------------------------- the wire format (CONTRACT 1.3)
local A64 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local D = {}
for i = 1, 64 do D[A64:byte(i)] = i - 1 end
local function n1(s, p) return D[byte(s, p)] end
local function n2(s, p) local a, b = byte(s, p, p + 1); return D[a] * 64 + D[b] end
local function n3(s, p) local a, b, c = byte(s, p, p + 2); return (D[a] * 64 + D[b]) * 64 + D[c] end
R.n1, R.n2, R.n3 = n1, n2, n3

-- ---------------------------------------------------------------- map <-> world (CONTRACT 1.1)
local checked = {}
local function vec(x, y) if CreateVector2D then return CreateVector2D(x, y) end return { x = x, y = y } end
-- Once per map: does our transform agree with the game's? (only a debug line; never fails)
local function selfCheck(m, t)
  if checked[m] ~= nil then return end
  checked[m] = false
  if not (C_Map and C_Map.GetWorldPosFromMapPos) then return end
  local ok, _, p = pcall(C_Map.GetWorldPosFromMapPos, m, vec(0.5, 0.5))
  if not ok or type(p) ~= "table" then return end
  local px, py = p.x, p.y
  if p.GetXY then px, py = p:GetXY() end
  if not (tonumber(px) and tonumber(py)) then return end
  local d = sqrt((px - (t.t - 0.5 * t.h)) ^ 2 + (py - (t.l - 0.5 * t.w)) ^ 2)
  checked[m] = d
  if d > 2 then debugSay(("map %d is %.1f yd off the game's own position"):format(m, d)) end
end
R.mapCheck = checked

function R.contOf(m) local t = m and ns.routeMaps[m]; return t and t.c or nil end
function R.toWorld(m, px, py)
  local t = m and ns.routeMaps[m]
  if not (t and tonumber(px) and tonumber(py)) then return nil end
  selfCheck(m, t)
  return t.c, t.t - py / 100 * t.h, t.l - px / 100 * t.w
end
function R.toMap(m, X, Y)
  local t = m and ns.routeMaps[m]
  if not t then return nil end
  return (t.l - Y) / t.w * 100, (t.t - X) / t.h * 100
end
local function onMap(m, X, Y)
  local px, py = R.toMap(m, X, Y)
  if px and px >= 0 and px <= 100 and py >= 0 and py <= 100 then return px, py end
end

-- ---------------------------------------------------------------- decoded graphs (at most one continent)
local graphs, loading = {}, {}
local driver, startDriver          -- the OnUpdate frame that runs decodes and searches, a few ms per frame

local CELL = CFG.cell
local function cellKey(X, Y) return floor((X + 32768) / CELL) * 4096 + floor((Y + 32768) / CELL) end
R.cellKey = cellKey

-- Decode ns.routeData[cont] (string or table form) into flat arrays. y: a yield function (frame-sliced) or nil (at once).
local function decode(cont, d, y)
  -- NI[i] packs three small numbers to save memory: next node in the same grid cell * 4096 + zone index * 64 + node flags
  local G = { cont = cont, zones = d.zones or {}, build = d.build, src = d.src, X = {}, Y = {}, NI = {},
              off = {}, adj = {}, ghead = {}, links = {}, dm = {}, dt = {}, dw = {}, gen = 0 }
  local per, cnt = CFG.decodePerFrame, 0
  -- a slice ends after decodePerFrame records, or sooner when the frame's budget is spent (game clock only)
  local clock = debugprofilestop
  local function step()
    cnt = cnt + 1
    if y and (cnt >= per or (clock and cnt % 64 == 0 and clock() - R.frameStart >= CFG.budgetMs)) then cnt = 0; y() end
  end
  local X, Y, NI, ghead = G.X, G.Y, G.NI, G.ghead
  -- nodes
  local nodes, n = d.nodes, 0
  if type(nodes) == "string" then
    n = floor(#nodes / 8)
    for i = 1, n do
      local p = (i - 1) * 8 + 1
      X[i] = n3(nodes, p) / 2 - 32768
      Y[i] = n3(nodes, p + 3) / 2 - 32768
      NI[i] = n1(nodes, p + 6) * 64 + n1(nodes, p + 7)
      step()
    end
  elseif type(nodes) == "table" then
    n = #nodes
    for i = 1, n do
      local r = nodes[i]
      X[i], Y[i], NI[i] = r[1], r[2], ((r[3] or 0) % 64) * 64 + (r[4] or 0) % 64
      step()
    end
  end
  if n >= SLOT then return nil, "toolong" end
  G.n = n
  for i = n, 1, -1 do               -- spatial grid: a linked list of nodes per 64-yd cell
    local k = cellKey(X[i], Y[i])
    NI[i] = NI[i] + (ghead[k] or 0) * 4096
    ghead[k] = i
    step()
  end
  -- edges: count, then fill (CSR)
  local edges = d.edges
  local m, isStr = 0, type(edges) == "string"
  if isStr then m = floor(#edges / 9) elseif type(edges) == "table" then m = #edges end
  local function edgeAt(k)
    if isStr then
      local p = (k - 1) * 9 + 1
      return n3(edges, p) + 1, n3(edges, p + 3) + 1, n1(edges, p + 6), n2(edges, p + 7)
    end
    local r = edges[k]
    return r[1], r[2], r[3] or 0, r[4] or 0
  end
  local off, adj = G.off, G.adj
  for i = 1, n + 1 do off[i] = 0; step() end
  for k = 1, m do
    local i, j, fl = edgeAt(k)
    if i >= 1 and i <= n and j >= 1 and j <= n then
      off[i] = off[i] + 1
      if not hasBit(fl, E_ONEWAY) then off[j] = off[j] + 1 end
    end
    step()
  end
  local acc = 1
  for i = 1, n do acc = acc + off[i]; off[i] = acc; step() end
  off[n + 1] = acc
  -- filled in order first, so the slots live in the table's array part (filled out of order they'd go to its hash
  -- part at about 2.5x the memory)
  for k = 1, acc - 1 do adj[k] = 0; step() end
  for k = 1, m do
    local i, j, fl, dg = edgeAt(k)
    if i >= 1 and i <= n and j >= 1 and j <= n then
      local code = dg * 64 + fl
      off[i] = off[i] - 1; adj[off[i]] = j + code * SLOT
      if not hasBit(fl, E_ONEWAY) then off[j] = off[j] - 1; adj[off[j]] = i + code * SLOT end
    end
    step()
  end
  G.m = m
  -- danger profiles: one packed number each (packProfile), the optional second group in a sparse table
  local prof = { v = {}, v2 = {} }
  local np = 0
  local vals = {}
  if type(d.danger) == "string" then
    for part in d.danger:gmatch("[^;]+") do
      np = np + 1
      local f = 0
      for v in part:gmatch("[^,]+") do f = f + 1; vals[f] = tonumber(v) or 0 end
      for g = f + 1, 12 do vals[g] = 0 end
      prof.v[np], prof.v2[np] = R.packProfile(vals)
      step()
    end
  elseif type(d.danger) == "table" then
    for k, p in ipairs(d.danger) do
      np = k
      for f, name in ipairs(R.PROFILE_FIELDS) do vals[f] = tonumber(p[name]) or 0 end
      prof.v[k], prof.v2[k] = R.packProfile(vals)
      step()
    end
  end
  prof.n = np
  G.prof = prof
  G.bytes = (type(nodes) == "string" and #nodes or 0) + (isStr and #edges or 0) + (type(d.danger) == "string" and #d.danger or 0)
  -- lifts and other same-continent links become extra edges between the nodes nearest their ends
  for _, L in ipairs(ns.routeLinks) do
    step()
    if type(L) == "table" and L.a and L.b and L.a.c == cont and L.b.c == cont then
      local a = R.nearestNode(G, L.a.x, L.a.y, CFG.linkSnap)
      local b = R.nearestNode(G, L.b.x, L.b.y, CFG.linkSnap)
      if a and b and a ~= b then
        local len = sqrt((X[a] - X[b]) ^ 2 + (Y[a] - Y[b]) ^ 2)
        local cost = max(((tonumber(L.wait) or 0) + (tonumber(L.ride) or 0)) * 7, 0.9 * len)
        G.links[a] = G.links[a] or {}
        table.insert(G.links[a], { to = b, cost = cost, link = L })
        if L.both then
          G.links[b] = G.links[b] or {}
          table.insert(G.links[b], { to = a, cost = cost, link = L })
        end
      end
    end
  end
  return G
end
R.decode = decode

-- One continent at a time: the one dropped is collected a little each frame for a while (R.gcSteps on the driver), not in
-- one big step on the frame the decode ends
R.gcSteps = 0
local function install(cont, G)
  local dropped = false
  for c in pairs(graphs) do if c ~= cont then graphs[c] = nil; dropped = true end end
  graphs[cont] = G
  if dropped then R.gcSteps = 20 end
end

-- A node's zone index and flags
function R.zoneOf(G, i) return floor(G.NI[i] / 64) % 64 end
function R.flagsOf(G, i) return G.NI[i] % 64 end

-- The edge u -> v of a decoded graph: its code (danger * 64 + flags), or nil (k = adjacency slot)
function R.edge(G, k) local a = G.adj[k]; local v = a % SLOT; return v, (a - v) / SLOT end

function R.hasData(cont) return type(ns.routeData[cont]) == "table" end
function R.graph(cont) return graphs[cont] end
function R.drop(cont) graphs[cont] = nil; loading[cont] = nil end

-- Decode `cont` when it isn't yet: true when it's ready now; else onReady(ok, reason) is called when it is
function R.load(cont, onReady)
  if graphs[cont] then return true end
  local d = ns.routeData[cont]
  if type(d) ~= "table" then if onReady then pcall(onReady, false, "nodata") end return false end
  local L = loading[cont]
  if not L then
    L = { waiters = {} }
    L.co = coroutine.create(function() return decode(cont, d, coroutine.yield) end)
    loading[cont] = L
    startDriver()
  end
  if onReady then L.waiters[#L.waiters + 1] = onReady end
  return false
end

-- The graph now (decoded at once if nobody is decoding it in slices)
local function ensure(cont)
  if graphs[cont] then return graphs[cont] end
  if loading[cont] then return nil, "loading" end
  local d = ns.routeData[cont]
  if type(d) ~= "table" then return nil, "nodata" end
  local G, why = decode(cont, d, nil)
  if not G then return nil, why end
  install(cont, G)
  return G
end
R.ensure = ensure

-- ---------------------------------------------------------------- nearest nodes
-- Nearest node to X, Y within r yards (accept(i) filters); prefers dry ground at (nearly) equal distance
function R.nearestNode(G, X, Y, r, accept)
  local cx, cy = floor((X + 32768) / CELL), floor((Y + 32768) / CELL)
  local k = math.ceil(r / CELL)
  local best, bestD, bestWet = nil, huge, false
  local GX, GY, NI, ghead = G.X, G.Y, G.NI, G.ghead
  for a = cx - k, cx + k do
    for b = cy - k, cy + k do
      local i = ghead[a * 4096 + b]
      while i and i > 0 do
        local dx, dy = GX[i] - X, GY[i] - Y
        local dd = sqrt(dx * dx + dy * dy)
        if dd <= r and (not accept or accept(i)) then
          local wet = NI[i] % 2 == 1      -- N_WATER
          if dd < bestD - 1 or (dd <= bestD + 1 and ((bestWet and not wet) or (wet == bestWet and (dd < bestD or (dd == bestD and i < best))))) then
            best, bestD, bestWet = i, dd, wet
          end
        end
        i = floor(NI[i] / 4096)
      end
    end
  end
  return best, best and bestD or nil
end

-- The map to show a world spot on: preferMap when the spot is on it, else the nearest node's zone, else the smallest
-- map holding it
function R.bestMap(cont, X, Y, preferMap)
  if preferMap and R.contOf(preferMap) == cont then
    local px, py = onMap(preferMap, X, Y)
    if px then return preferMap, px, py end
  end
  local G = graphs[cont]
  if G then
    local i = R.nearestNode(G, X, Y, 200)
    local m = i and G.zones[R.zoneOf(G, i)]
    if m and ns.routeMaps[m] then local px, py = R.toMap(m, X, Y); return m, px, py end
  end
  local best, area
  for m, t in pairs(ns.routeMaps) do
    if t.c == cont then
      local px, py = onMap(m, X, Y)
      if px and (not area or t.w * t.h < area or (t.w * t.h == area and m < best)) then best, area = m, t.w * t.h end
    end
  end
  if best then local px, py = R.toMap(best, X, Y); return best, px, py end
  if preferMap then local px, py = R.toMap(preferMap, X, Y); return preferMap, px, py end
  return nil
end

-- ---------------------------------------------------------------- danger profiles (CONTRACT 1.4, + lv2, e2, ag2)
R.PROFILE_FIELDS = { "lv", "lvN", "e", "ag", "gd", "pk", "lo", "hi", "area", "lv2", "e2", "ag2" }
-- lv, lvN, lo, hi 6 bits each, e 1, ag 2, gd 2, pk 1, area 21 bits: 51 bits, exact in a double. Second group: lv2 * 8 + e2 * 4 + ag2.
local function clampi(v, top) v = floor(tonumber(v) or 0); if v < 0 then return 0 elseif v > top then return top end return v end
function R.packProfile(v)
  local x = clampi(v[9], 2097151)
  x = x * 64 + clampi(v[8], 63); x = x * 64 + clampi(v[7], 63); x = x * 2 + clampi(v[6], 1); x = x * 4 + clampi(v[5], 3)
  x = x * 4 + clampi(v[4], 3); x = x * 2 + clampi(v[3], 1); x = x * 64 + clampi(v[2], 63); x = x * 64 + clampi(v[1], 63)
  local y = clampi(v[10], 63) * 8 + clampi(v[11], 1) * 4 + clampi(v[12], 3)
  return x, (y > 0) and y or nil
end
local function unpackProfile(x, y)
  local p = {}
  local function take(n) local r = x % n; x = (x - r) / n; return r end
  p.lv = take(64); p.lvN = take(64); p.e = take(2); p.ag = take(4); p.gd = take(4); p.pk = take(2)
  p.lo = take(64); p.hi = take(64); p.area = x
  y = y or 0
  p.ag2 = y % 4; p.e2 = floor(y / 4) % 2; p.lv2 = floor(y / 8)
  return p
end

-- ---------------------------------------------------------------- danger and cost (CONTRACT 1.6)
-- 0.27.0 review changes (tools/routes_ref.py has the same): a second aggressive group (lv2, e2, ag2: the other side's
-- mobs when the two sides' differ), and no area rule where your own side's guards stand (a town's level range comes from
-- the wildlife around it).
-- A pack makes a stretch dangerous only from this many levels above you (routes_ref.PACK_ABOVE): below STARTER_TOP (the
-- starting zones and the ones after them: Elwynn, Westfall, Durotar, the Barrens ...) a group of normal mobs 1-2 levels
-- above you is ordinary questing (the Vile Familiars round the Burning Blade Coven said "danger" at level 4). From
-- STARTER_TOP on a pack keeps its meaning: 2 levels above you is dangerous (a single mob there is only "careful").
local PACK_ABOVE, PACK_ABOVE_LATER, STARTER_TOP = 3, 2, 20
R.PACK_ABOVE, R.PACK_ABOVE_LATER, R.STARTER_TOP = PACK_ABOVE, PACK_ABOVE_LATER, STARTER_TOP
local function aggTier(lv, e, ag, pk, sidebit, P, M)
  if not hasBit(ag or 0, sidebit) then return 0 end
  local d = (lv or 0) - P
  if d >= M + 3 or (e == 1 and d >= -1) then return 3, (e == 1 and "elite" or "level") end
  -- (a pack is named first when both make it tier 2: CONTRACT 4.1 T14 expects "pack" for lv 14, P 10, M 3)
  if pk == 1 and d >= max(M - 2, P < STARTER_TOP and PACK_ABOVE or PACK_ABOVE_LATER) then return 2, "pack" end
  if d >= M then return 2, "level" end
  if d >= M - 2 then return 1, "level" end
  return 0
end
local function tier(p, P, side, M)
  if (p.gd == 1 and side == "H") or (p.gd == 2 and side == "A") then return 3, "guards" end
  local sidebit = side == "H" and 2 or 1
  local t, why = aggTier(p.lv, p.e, p.ag, p.pk, sidebit, P, M)
  if t == 3 then return t, why end
  if (p.ag2 or 0) > 0 then
    local t2, why2 = aggTier(p.lv2, p.e2, p.ag2, 0, sidebit, P, M)
    if t2 == 3 then return t2, why2 end
    if t2 > t then t, why = t2, why2 end
  end
  if (p.lvN or 0) > 0 and p.lvN - P >= M + 3 and t < 1 then t, why = 1, "neutral" end
  if (p.lo or 0) > 0 and p.gd ~= sidebit then
    local a = p.lo - P
    if a >= M + 5 then return 3, "area"
    elseif a >= M + 2 and t < 2 then t, why = 2, "area"
    elseif a >= M and t < 1 then t, why = 1, "area" end
  end
  return t, why
end
R.tier = tier
local DMULT = { strong = { 1, 2.5, 15, 200 }, normal = { 1, 1.6, 6, 40 }, off = { 1, 1, 1, 40 },
                short = { 1, 1, 1, 40 } }   -- short: Balanced's fallback search only (tier 3 keeps its cost, see SAFETY_STICK)
R.DMULT = DMULT
local function profileOf(G, k)
  local P = G.prof
  if not P.v[k] then return nil end
  return unpackProfile(P.v[k], P.v2[k])
end
R.profileOf = profileOf

-- tier, why for a profile: a table, or an index into the decoded graph's profiles (cont, else the decoded one)
function R.tierOf(k, level, side, mode, margin, cont)
  local p = k
  if type(k) ~= "table" then
    k = tonumber(k) or 0
    if k <= 0 then return 0, nil end
    local G = cont and graphs[cont] or select(2, next(graphs))
    if not (G and k <= G.prof.n) then return 0, nil end
    p = profileOf(G, k)
  end
  return tier(p, tonumber(level) or 1, side == "H" and "H" or "A", tonumber(margin) or 3)
end

-- The player's own parameters, filled in where opts leaves them out
local function params(opts)
  local o = {}
  o.level = tonumber(opts.level) or (UnitLevel and tonumber(UnitLevel("player"))) or 1
  local side = opts.side
  if side ~= "A" and side ~= "H" then
    local f = UnitFactionGroup and UnitFactionGroup("player")
    side = f == "Horde" and "H" or "A"
  end
  o.side = side
  o.mode = opts.mode or R.setting("routeAvoid")
  if not DMULT[o.mode] then o.mode = "normal" end
  o.margin = tonumber(opts.margin) or tonumber(R.setting("routeLevelMargin")) or 3
  local sf = opts.safety
  if sf == nil and R.SAFETY_READY then sf = R.setting("routeSafety") end
  o.safety = SAFETY[sf] and sf or "safest"
  if o.mode == "short" then o.mode = "normal" end        -- not a player's choice
  if o.safety == "shortest" then o.mode = "off" end
  if o.mode == "off" and o.safety == "balanced" then o.safety = "shortest" end
  if opts.swim ~= nil then o.swim = opts.swim and true or false else o.swim = R.setting("routeSwim") and true or false end
  o.detailed = opts.detailed == true
  o.preferRoads = opts.preferRoads == true
  return o
end
R.params = params

-- Per-profile multipliers and tiers for these parameters (rebuilt only when they change), and per-flag multipliers
local function prepare(G, o)
  local key = o.level .. o.side .. o.mode .. o.margin .. (o.swim and "s" or "-") .. (o.preferRoads and "r" or "-")
  if G.dkey == key then return end
  G.dkey = key
  local dm, dt, dw, mult = G.dm, G.dt, G.dw, DMULT[o.mode]
  dm[0], dt[0], dw[0] = 1, 0, false
  for k = 1, G.prof.n do
    local t, why = tier(profileOf(G, k), o.level, o.side, o.margin)
    local x = mult[t + 1]
    if o.mode == "off" and t == 3 and why ~= "guards" then x = 1 end
    dm[k], dt[k], dw[k] = x, t, why or false
  end
  local fm = {}
  for f = 0, 63 do
    local x = 1
    if hasBit(f, E_ROAD) then x = x * 0.9
    elseif o.preferRoads then x = x * 1.75 end
    if hasBit(f, E_WATER) then x = x * (o.swim and 1.5 or 6) end
    if hasBit(f, E_DEEP) then x = x * 1.5 end
    if hasBit(f, E_STEEP) then x = x * 1.3 end
    fm[f] = x
  end
  G.fm = fm
end
R.prepare = prepare

-- ---------------------------------------------------------------- A* (binary heap; lazy deletion)
-- Returns the node list start..goal, the cost and the expansions; or nil, reason
local function astar(G, s, g, o, y, ctx)
  prepare(G, o)
  local X, Y, off, adj, links, fm, dm = G.X, G.Y, G.off, G.adj, G.links, G.fm, G.dm
  -- scratch: generation-stamped, reused between searches (a search running in slices keeps its own when another runs)
  local gs, par, hf, hn, hg
  if G.busy then gs, par, hf, hn, hg = {}, {}, {}, {}, {}
  else
    gs, par = G.gs or {}, G.par or {}; G.gs, G.par = gs, par
    hf, hn, hg = G.hf or {}, G.hn or {}, G.hg or {}; G.hf, G.hn, G.hg = hf, hn, hg   -- the heap's arrays too (no garbage per search)
    G.busy = true
  end
  G.gen = G.gen + 1
  local gen = G.gen * SLOT
  local hs = 0
  local gx, gy = X[g], Y[g]
  local function h(i) local dx, dy = X[i] - gx, Y[i] - gy; return 0.9 * sqrt(dx * dx + dy * dy) end
  local function push(f, nd, gv)
    hs = hs + 1
    local i = hs
    while i > 1 do
      local p = floor(i / 2)
      if hf[p] <= f then break end
      hf[i], hn[i], hg[i] = hf[p], hn[p], hg[p]
      i = p
    end
    hf[i], hn[i], hg[i] = f, nd, gv
  end
  local function pop()
    local f, nd, gv = hf[1], hn[1], hg[1]
    local lf, ln, lg = hf[hs], hn[hs], hg[hs]
    hf[hs], hn[hs], hg[hs] = nil, nil, nil
    hs = hs - 1
    if hs > 0 then
      local i = 1
      while true do
        local c = i * 2
        if c > hs then break end
        if c < hs and hf[c + 1] < hf[c] then c = c + 1 end
        if hf[c] >= lf then break end
        hf[i], hn[i], hg[i] = hf[c], hn[c], hg[c]
        i = c
      end
      hf[i], hn[i], hg[i] = lf, ln, lg
    end
    return f, nd, gv
  end
  -- (no pcall in here: a search running in slices yields from inside this loop)
  local function run()
    gs[s] = 0; par[s] = gen
    push(h(s), s, 0)
    local expanded, budgetCheck = 0, 0
    local maxExpand = CFG.maxExpand
    while hs > 0 do
      local _, u, gu = pop()
      if gu <= gs[u] and par[u] >= gen then
        if u == g then return gu, expanded end
        expanded = expanded + 1
        if expanded > maxExpand then return nil, "toolong" end
        local ux, uy = X[u], Y[u]
        for k = off[u], off[u + 1] - 1 do
          local e = adj[k]
          local v = e % SLOT
          local code = (e - v) / SLOT
          local fl = code % 64
          local dx, dy = X[v] - ux, Y[v] - uy
          local ng = gu + sqrt(dx * dx + dy * dy) * fm[fl] * dm[(code - fl) / 64]
          if par[v] == nil or par[v] < gen or ng < gs[v] then
            gs[v] = ng; par[v] = gen + u
            push(ng + h(v), v, ng)
          end
        end
        local L = links[u]
        if L then
          for _, l in ipairs(L) do
            local side = l.link.side
            if side == nil or side == "" or side == o.side then
              local v, ng = l.to, gu + l.cost
              if par[v] == nil or par[v] < gen or ng < gs[v] then
                gs[v] = ng; par[v] = gen + u
                push(ng + h(v), v, ng)
              end
            end
          end
        end
        if y then
          budgetCheck = budgetCheck + 1
          if ctx and ctx.clock then
            if budgetCheck >= 32 then budgetCheck = 0; if ctx.clock() - ctx.t0 >= ctx.budget then y() end end
          elseif budgetCheck >= 2000 then budgetCheck = 0; y() end
        end
      end
    end
    return nil, "nopath"
  end
  if ctx then ctx.owner = (gs == G.gs) and G or nil end
  local a, b = run()
  if gs == G.gs then G.busy = false end
  if ctx then ctx.owner = nil end
  if not a then return nil, b end
  local list, u = {}, g
  while u and u ~= 0 do
    list[#list + 1] = u
    if u == s then break end
    u = par[u] - gen
  end
  local nodes = {}
  for i = #list, 1, -1 do nodes[#nodes + 1] = list[i] end
  return nodes, a, b
end

-- The cheapest stored edge u -> v: flags, danger profile, link (or nil when there is none)
local function edgeBetween(G, u, v)
  local bestF, bestD, bestC
  for k = G.off[u], G.off[u + 1] - 1 do
    local e = G.adj[k]
    local w = e % SLOT
    if w == v then
      local code = (e - w) / SLOT
      local fl = code % 64
      local dg = (code - fl) / 64
      local c = G.fm[fl] * G.dm[dg]
      if not bestC or c < bestC then bestF, bestD, bestC = fl, dg, c end
    end
  end
  if bestF then return bestF, bestD end
  for _, l in ipairs(G.links[u] or {}) do if l.to == v then return 0, 0, l.link end end
  return 0, 0
end
R.edgeBetween = edgeBetween

-- ---------------------------------------------------------------- the path object
local function areaName(area, m)
  if area and area > 0 and C_Map and C_Map.GetAreaInfo then
    local ok, n = pcall(C_Map.GetAreaInfo, area)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  if type(info) == "table" and info.name and info.name ~= "" then return info.name end
  return L("a dangerous area")
end
R.areaName = areaName

function R.sourceText(cont, build)
  local meta = ns.routeMeta and ns.routeMeta.conts and ns.routeMeta.conts[cont]
  local dangerSrc = meta and meta.danger
  local s = L("Walkable ground: Forever client terrain (build %s)."):format(build or (ns.routeMeta and ns.routeMeta.build) or "?")
  if dangerSrc == "none" or (cont == 2991 and not dangerSrc) then return s .. L(" No mob data for Zephras Isle yet.") end
  return s .. L(" Danger: Classic mob data (CMaNGOS), may differ in Forever.")
end

local function warnTextOf(path)
  local worst
  for _, d in ipairs(path.danger) do
    if not worst or d.tier > worst.tier or (d.tier == worst.tier and (d.lv or 0) > (worst.lv or 0)) then worst = d end
  end
  if not worst then return nil end
  local name = areaName(worst.area, path.pts[worst.i] and path.pts[worst.i].m)
  local bits = {}
  if worst.why == "guards" then
    if worst.tier >= 3 then return L("No safe way: the route passes enemy guards in %s. Go carefully."):format(name) end
  end
  if (worst.lv or 0) > 0 then bits[#bits + 1] = L("mobs up to level %d"):format(worst.lv) end
  if worst.elite then bits[#bits + 1] = L("elites") end
  if worst.pack then bits[#bits + 1] = L("packs") end
  if worst.why == "area" and (worst.lo or 0) > 0 then bits[#bits + 1] = L("an area of level %d-%d"):format(worst.lo, max(worst.lo, worst.hi or 0)) end
  local detail = #bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or ""
  if path.detour then
    return L("Shorter way: the route crosses %s%s; going round it would be %.1f times as far. Go carefully."):format(name, detail, path.detour)
  end
  if path.safety == "shortest" then return L("Shortest way: the route crosses %s%s. Go carefully."):format(name, detail) end
  if worst.tier >= 3 then return L("No safe way: the route crosses %s%s. Go carefully."):format(name, detail) end
  return L("Careful: the route passes %s%s. It's the safest way ForeverDB found."):format(name, detail)
end

-- Turn a node list into the path object (CONTRACT 2.1)
-- The nearest node can be behind you, and a route to it starts by walking you the wrong way (6 Nov 2026, Northshire: "Turn around"
-- into the hillside, with the way on the other side of you). A point further along that's near, and barely further by the route
-- than in a line, is where to head: a line CFG.snapStart gives the first node anyway. Never past water or a boat.
function R.skipStart(pts, detailed)
  local a, walked, last = pts[1], 0, 2
  for j = 2, #pts - 1 do
    local p, b = pts[j - 1], pts[j]
    if p.link or p.w then break end
    walked = walked + sqrt((b.X - p.X) ^ 2 + (b.Y - p.Y) ^ 2)
    local straight = sqrt((b.X - a.X) ^ 2 + (b.Y - a.Y) ^ 2)
    if straight > CFG.snapStart then break end
    if detailed and j > 2 then
      local dx, dy = b.X - a.X, b.Y - a.Y
      local bend = false
      for i = 2, j - 1 do
        local q = pts[i]
        local along = (q.X - a.X) * dx + (q.Y - a.Y) * dy
        if along < 0 or along > straight^2
            or math.abs((q.X - a.X) * dy - (q.Y - a.Y) * dx) > 3 * straight then
          bend = true
          break
        end
      end
      if bend then break end
    end
    if walked <= straight * CFG.startDetour then last = j end
  end
  for _ = 3, last do table.remove(pts, 2) end
end

local function buildPath(G, req, nodes, cost, o, straightEnd)
  local X, Y = G.X, G.Y
  local raw = {}
  local function add(px, py, m, n) raw[#raw + 1] = { X = px, Y = py, m = m, n = n } end
  add(req.X1, req.Y1, req.from[1], nil)
  for _, n in ipairs(nodes) do add(X[n], Y[n], nil, n) end
  local goalM = req.link and nil or req.to[1]
  add(req.gX, req.gY, goalM, nil)
  -- segment facts: the edge between consecutive nodes
  for i = 1, #raw - 1 do
    local a, b = raw[i], raw[i + 1]
    if a.n and b.n then
      local fl, dg, link = edgeBetween(G, a.n, b.n)
      a.t = G.dt[dg] or 0
      a.dg = dg
      a.w = hasBit(fl, E_WATER) or nil
      a.road = hasBit(fl, E_ROAD) or nil
      a.link = link
    else
      a.t = 0
    end
  end
  raw[#raw].t = 0
  -- drop middle nodes on a straight line (same swim and tier)
  local pts = { raw[1] }
  for i = 2, #raw - 1 do
    local p, q, r = pts[#pts], raw[i], raw[i + 1]
    local keep = true
    if not o.detailed and p.n and r.n and q.n and not q.link and not p.link
        and p.w == q.w and p.road == q.road and p.t == q.t and p.dg == q.dg then
      local dx, dy = r.X - p.X, r.Y - p.Y
      local L = sqrt(dx * dx + dy * dy)
      if L > 0 then
        local dist = math.abs((q.X - p.X) * dy - (q.Y - p.Y) * dx) / L
        local t = ((q.X - p.X) * dx + (q.Y - p.Y) * dy) / (L * L)
        if dist <= 3 and t > 0 and t < 1 then keep = false end
      end
    end
    if keep then pts[#pts + 1] = q end
  end
  pts[#pts + 1] = raw[#raw]
  if #pts >= 2 and pts[#pts].X == pts[#pts - 1].X and pts[#pts].Y == pts[#pts - 1].Y and pts[#pts - 1].n then
    -- the goal is the node itself: keep the node, drop the duplicate goal point
    pts[#pts - 1].m = pts[#pts].m or pts[#pts - 1].m
    pts[#pts] = nil
  end
  if #pts >= 2 and pts[1].X == pts[2].X and pts[1].Y == pts[2].Y and pts[2].n then
    pts[2].m = pts[1].m or pts[2].m
    table.remove(pts, 1)
  end
  R.skipStart(pts, o.detailed)
  -- maps, lengths, time
  local prev = req.from[1]
  local yards, seconds, worst = 0, 0, 0
  local danger = {}
  local rest = {}
  for i, p in ipairs(pts) do
    local pref = p.m
    if not pref and p.n then pref = G.zones[R.zoneOf(G, p.n)] end
    local m, px, py = R.bestMap(G.cont, p.X, p.Y, pref or prev)
    if p.m and not px then px, py = R.toMap(p.m, p.X, p.Y) end
    p.m, p.px, p.py = m or p.m, px, py
    prev = p.m or prev
    local q = pts[i + 1]
    if q then
      local len = sqrt((q.X - p.X) ^ 2 + (q.Y - p.Y) ^ 2)
      if p.link then
        seconds = seconds + (tonumber(p.link.wait) or 0) + (tonumber(p.link.ride) or 0)
      else
        yards = yards + len
        seconds = seconds + len / (p.w and 4.7 or 7)
      end
      if (p.t or 0) > worst then worst = p.t end
      if (p.t or 0) >= 2 and p.dg and p.dg > 0 then
        local pr = profileOf(G, p.dg)
        -- the mobs that attack your side: the first group, or the second (the other side's) when only it does
        local sb = o.side == "H" and 2 or 1
        local lv, el, pk = pr.lv, pr.e, pr.pk
        if not hasBit(pr.ag, sb) and hasBit(pr.ag2 or 0, sb) then lv, el, pk = pr.lv2, pr.e2, 0 end
        if not hasBit(pr.ag, sb) and not hasBit(pr.ag2 or 0, sb) then lv, el, pk = 0, 0, 0 end
        danger[#danger + 1] = { i = i, tier = p.t, why = G.dw[p.dg] or nil, area = pr.area, lv = lv, lo = pr.lo, hi = pr.hi,
                                elite = el == 1 or nil, pack = pk == 1 or nil }
      end
    end
    p.dg = nil
  end
  for i = #pts, 1, -1 do
    local q = pts[i + 1]
    rest[i] = q and (rest[i + 1] + sqrt((q.X - pts[i].X) ^ 2 + (q.Y - pts[i].Y) ^ 2)) or 0
  end
  local snapLegs = sqrt((X[nodes[1]] - req.X1) ^ 2 + (Y[nodes[1]] - req.Y1) ^ 2) + sqrt((X[nodes[#nodes]] - req.gX) ^ 2 + (Y[nodes[#nodes]] - req.gY) ^ 2)
  local path = {
    cont = G.cont, from = { req.from[1], req.from[2], req.from[3] }, to = { req.to[1], req.to[2], req.to[3] },
    pts = pts, rest = rest, nodes = nodes, yards = yards, seconds = seconds, cost = cost + snapLegs, tier = worst,
    warn = worst >= 3 and "nosafe" or worst == 2 and "danger" or nil, danger = danger,
    straightEnd = straightEnd or nil, link = req.link, linkEnd = req.linkEnd,
    src = R.sourceText(G.cont, G.build), build = G.build,
    level = o.level, side = o.side, mode = o.mode, margin = o.margin, swim = o.swim, safety = o.safety,
  }
  path.warnText = path.warn and warnTextOf(path) or nil
  return path
end

-- ---------------------------------------------------------------- find
local function inInstance()
  if not IsInInstance then return false end
  local ok, a = pcall(IsInInstance)
  return ok and a and true or false
end

-- A transport from the start continent towards the goal's: the one with the shortest walk to its dock plus from its
-- landing to the goal (0.27.0 review: the nearest dock sent Stormwind -> Theramore over Auberdine and 15 km of Kalimdor)
local function pickLink(c1, c2, X, Y, side, gX, gY)
  local best, bestD, endX, endY, which
  for _, L in ipairs(ns.routeLinks) do
    if type(L) == "table" and L.a and L.b and (L.side == nil or L.side == "" or L.side == side) and L.kind ~= "lift" then
      local function try(from, to, tag)
        if from.c == c1 and to.c ~= c1 then
          local d = sqrt((from.x - X) ^ 2 + (from.y - Y) ^ 2) + (to.c == c2 and 0 or 1e6)
          if to.c == c2 and gX then d = d + sqrt((to.x - gX) ^ 2 + (to.y - gY) ^ 2) end
          if not bestD or d < bestD then best, bestD, endX, endY, which = L, d, from.x, from.y, tag end
        end
      end
      try(L.a, L.b, "a")
      if L.both then try(L.b, L.a, "b") end
    end
  end
  return best, endX, endY, which
end

-- Goals Balanced last sent the short way ("cont:goal node" -> true), for SAFETY_STICK
R.balancedShort = {}

-- Snap both ends and search. y/ctx: slicing (nil = at once)
local function search(G, req, o, y, ctx)
  local s = R.nearestNode(G, req.X1, req.Y1, CFG.snapStart)
  if not s then return nil, "offgraph" end
  local g, gd = R.nearestNode(G, req.gX, req.gY, CFG.snapGoal)
  local straightEnd
  if not req.link and (not gd or gd > CFG.indoorGoal) then
    local e = R.nearestNode(G, req.gX, req.gY, CFG.entranceSnap, function(i) return hasBit(R.flagsOf(G, i), N_ENTRANCE) end)
    if e then g, straightEnd = e, true end
  end
  if not g then return nil, "offgraph" end
  local nodes, cost = astar(G, s, g, o, y, ctx)
  if not nodes then return nil, cost end
  local path = buildPath(G, req, nodes, cost, o, straightEnd)
  local dx, dy = req.gX - req.X1, req.gY - req.Y1
  local direct = sqrt(dx * dx + dy * dy)
  if o.detailed and path and not req.link and not straightEnd and path.yards > direct * 1.35 then
    local first = path.pts[2]
    local approach = first and sqrt((first.X - req.X1)^2 + (first.Y - req.Y1)^2)
    if first and (first.X - req.X1) * dx + (first.Y - req.Y1) * dy < 0.25 * direct * approach then
      local alternative = R.nearestNode(G, req.X1, req.Y1, CFG.snapStart, function(i)
        return i ~= s and not hasBit(R.flagsOf(G, i), N_WATER)
          and (G.X[i] - req.X1) * dx + (G.Y[i] - req.Y1) * dy
            > 0.35 * direct * sqrt((G.X[i] - req.X1)^2 + (G.Y[i] - req.Y1)^2)
      end)
      if alternative then
        local nextNodes, nextCost = astar(G, alternative, g, o, y, ctx)
        local nextPath = nextNodes and buildPath(G, req, nextNodes, nextCost, o, false)
        if nextPath and nextPath.tier <= path.tier and nextPath.yards + 40 < path.yards then
          s, path = alternative, nextPath
        end
      end
    end
  end
  if o.safety ~= "balanced" or o.mode == "off" or not path then return path end
  -- Balanced: the safe way is kept unless it's more than SAFETY_RATIO times the shortest walk. The straight line is
  -- never longer than the shortest walk, so a safe way within the ratio of it needs no second search.
  local memo = G.cont .. ":" .. g
  local ratio = R.balancedShort[memo] and (R.SAFETY_RATIO - R.SAFETY_STICK) or R.SAFETY_RATIO
  local straight = sqrt((G.X[s] - G.X[g]) ^ 2 + (G.Y[s] - G.Y[g]) ^ 2)
  if path.yards <= CFG.balancedMinYards or path.yards <= ratio * straight then R.balancedShort[memo] = nil; return path end
  local o2 = {}
  for k, v in pairs(o) do o2[k] = v end
  o2.mode = "short"
  local n2, c2 = astar(G, s, g, o2, y, ctx)
  if not n2 then return path end
  local short = buildPath(G, req, n2, c2, o2, straightEnd)
  if not short or path.yards <= ratio * short.yards or short.tier > max(2, path.tier) then
    R.balancedShort[memo] = nil
    return path
  end
  R.balancedShort[memo] = true
  short.mode = o.mode
  short.safety = "balanced"
  short.detour = floor(path.yards / math.max(short.yards, 1) * 10 + 0.5) / 10
  short.safeYards = path.yards
  short.warnText = short.warn and warnTextOf(short) or nil
  return short
end

-- Jobs: searches run in slices on the driver frame, one at a time, oldest first
local jobs, jobId = {}, 0
local function finish(job, path, reason)
  for i, j in ipairs(jobs) do if j == job then table.remove(jobs, i); break end end
  if job.ctx and job.ctx.owner then job.ctx.owner.busy = false; job.ctx.owner = nil end   -- a cancelled search gives its scratch back
  if job.done then return end
  job.done = true
  if job.cb then
    local ok, err = pcall(job.cb, path, reason)
    if not ok then debugSay("route callback failed: " .. tostring(err)) end
  end
end

function R.find(fromMap, fx, fy, toMap, tx, ty, opts)
  opts = opts or {}
  local cb = opts.callback
  local c1, X1, Y1 = R.toWorld(fromMap, fx, fy)
  local c2, X2, Y2 = R.toWorld(toMap, tx, ty)
  if not (c1 and c2) then return nil, "nomap" end
  if opts.player and inInstance() then return nil, "instance" end
  if type(ns.routeData[c1]) ~= "table" then return nil, "nodata" end
  local o = params(opts)
  local req = { cont = c1, X1 = X1, Y1 = Y1, gX = X2, gY = Y2, from = { fromMap, fx, fy }, to = { toMap, tx, ty } }
  if c1 ~= c2 then
    local L, ex, ey, which = pickLink(c1, c2, X1, Y1, o.side, X2, Y2)
    if not L then return nil, "nopath" end
    req.link, req.linkEnd, req.gX, req.gY = L, which, ex, ey
  end
  if not cb then
    local G, why = ensure(c1)
    if not G then return nil, why end
    return search(G, req, o, nil, nil)
  end
  -- in slices
  local tag = opts.tag
  if tag then
    for _, j in ipairs(jobs) do if j.tag == tag and not j.done then j.cancel() end end
  end
  jobId = jobId + 1
  local job = { id = jobId, tag = tag, req = req, o = o, cb = cb, budget = tonumber(opts.budgetMs) or CFG.budgetMs }
  job.cancel = function() finish(job, nil, "cancelled") end
  jobs[#jobs + 1] = job
  if not graphs[c1] then R.load(c1) end
  startDriver()
  return job
end

function R.cancel(tag) for _, j in ipairs(jobs) do if j.tag == tag and not j.done then j.cancel() end end end
function R.busy() return #jobs > 0 or next(loading) ~= nil end   -- (R.gcSteps: collecting only, not busy)

-- ---------------------------------------------------------------- the driver: decodes and searches, a slice per frame
local clock = debugprofilestop
R.frameStart = 0
local function runFrame()
  R.frameStart = clock and clock() or 0
  if R.gcSteps > 0 then
    R.gcSteps = R.gcSteps - 1
    if collectgarbage then pcall(collectgarbage, "step", 100) end
  end
  -- a decode slice takes the frame
  local cont, L = next(loading)
  if cont then
    local ok, G, why = coroutine.resume(L.co)
    if not ok or coroutine.status(L.co) == "dead" then
      loading[cont] = nil
      if ok and G then install(cont, G) else debugSay("decoding continent " .. tostring(cont) .. " failed: " .. tostring(ok and why or G)) end
      for _, fn in ipairs(L.waiters) do pcall(fn, ok and G ~= nil, (ok and G) and nil or (ok and why or "nodata")) end
      if not (ok and G) then
        for i = #jobs, 1, -1 do local j = jobs[i]; if j.req.cont == cont then finish(j, nil, "nodata") end end
      end
    end
    return
  end
  local job = jobs[1]
  if not job then return end
  local G = graphs[job.req.cont]
  if not G then
    if type(ns.routeData[job.req.cont]) ~= "table" then finish(job, nil, "nodata") else R.load(job.req.cont) end
    return
  end
  if not job.co then
    job.ctx = { budget = job.budget, clock = clock, t0 = 0 }
    job.co = coroutine.create(function() return search(G, job.req, job.o, coroutine.yield, job.ctx) end)
  end
  job.ctx.t0 = clock and clock() or 0
  local ok, path, reason = coroutine.resume(job.co)
  if not ok then
    debugSay("route search failed: " .. tostring(path))
    finish(job, nil, "nopath")
  elseif coroutine.status(job.co) == "dead" then
    finish(job, path, path and nil or reason)
  end
end
R.runFrame = runFrame

function startDriver()
  if not CreateFrame then return end
  if not driver then driver = CreateFrame("Frame") end
  driver:SetScript("OnUpdate", function()
    if #jobs == 0 and not next(loading) and R.gcSteps <= 0 then driver:SetScript("OnUpdate", nil); return end
    local ok, err = pcall(runFrame)
    if not ok then debugSay(tostring(err)); wipe(loading); for i = #jobs, 1, -1 do finish(jobs[i], nil, "nopath") end end
  end)
end

-- ---------------------------------------------------------------- danger near a spot (tooltips)
local function segDist(px, py, ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  local L2 = dx * dx + dy * dy
  local t = L2 > 0 and ((px - ax) * dx + (py - ay) * dy) / L2 or 0
  if t < 0 then t = 0 elseif t > 1 then t = 1 end
  local qx, qy = ax + t * dx - px, ay + t * dy - py
  return sqrt(qx * qx + qy * qy), t
end
R.segDist = segDist

function R.dangerAt(cont, X, Y, opts)
  local G = graphs[cont]
  if not G then return nil end
  local cx, cy = floor((X + 32768) / CELL), floor((Y + 32768) / CELL)
  local bestD, bestDg = 40, nil
  -- edges are at most 150 yd long: a node within 40 + 150 yd can own the nearest one
  local kk = math.ceil(190 / CELL)
  for a = cx - kk, cx + kk do
    for b = cy - kk, cy + kk do
      local u = G.ghead[a * 4096 + b]
      while u and u > 0 do
        for k = G.off[u], G.off[u + 1] - 1 do
          local v, code = R.edge(G, k)
          local d = segDist(X, Y, G.X[u], G.Y[u], G.X[v], G.Y[v])
          if d <= bestD then bestD, bestDg = d, floor(code / 64) end
        end
        u = floor(G.NI[u] / 4096)
      end
    end
  end
  if not bestDg then return nil end
  if bestDg == 0 then return 0, nil, nil end
  local o = params(opts or {})
  local p = profileOf(G, bestDg)
  local t, why = tier(p, o.level, o.side, o.margin)
  return t, why, p
end

-- ---------------------------------------------------------------- the followed route, reports, stats
local current
function R.setCurrent(path) current = path end
function R.current() return current end

local REPORT_WHY = { mountain = true, danger = true, water = true, blocked = true, other = true }
-- Save a bad route for the Uploader: where you are, the route's ends and first nodes, what's wrong. No names, no text.
function R.report(why, note)
  local db = ForeverDB_DB
  if type(db) ~= "table" then return false end
  if not REPORT_WHY[why] then why = "other" end
  if type(db.routeReports) ~= "table" then db.routeReports = {} end
  local p = current
  local m, px, py
  if ns.qh and ns.qh.playerPos then m, px, py = ns.qh.playerPos() end
  local c, X, Y = R.toWorld(m, px, py)
  local function r1(v) return floor(v * 10 + 0.5) / 10 end
  local build = p and p.build
  if GetBuildInfo then
    local ok, v, b = pcall(GetBuildInfo)
    if ok and v then build = tostring(v) .. (b and ("." .. tostring(b)) or "") end
  end
  local e = { t = time and time() or 0, v = ns.VERSION, b = build, c = c or (p and p.cont), why = why, tier = p and p.tier or nil }
  if X then e.at = { r1(X), r1(Y) } end
  if p and p.pts and #p.pts > 0 then
    e.from = { r1(p.pts[1].X), r1(p.pts[1].Y) }
    e.to = { r1(p.pts[#p.pts].X), r1(p.pts[#p.pts].Y) }
    local nodes = {}
    for i = 1, math.min(40, #(p.nodes or {})) do nodes[i] = p.nodes[i] end
    e.nodes = nodes
  end
  -- `note` is not stored: free text could hold a name
  local list = db.routeReports
  list[#list + 1] = e
  while #list > 50 do table.remove(list, 1) end
  return true
end

function R.stats()
  local out = {}
  for c, d in pairs(ns.routeData) do
    if type(d) == "table" then
      local G = graphs[c]
      local nodes = type(d.nodes) == "string" and floor(#d.nodes / 8) or type(d.nodes) == "table" and #d.nodes or 0
      local edges = type(d.edges) == "string" and floor(#d.edges / 9) or type(d.edges) == "table" and #d.edges or 0
      local bytes = (type(d.nodes) == "string" and #d.nodes or 0) + (type(d.edges) == "string" and #d.edges or 0) + (type(d.danger) == "string" and #d.danger or 0)
      out[c] = { nodes = nodes, edges = edges, bytes = bytes, decoded = G ~= nil, loading = loading[c] ~= nil }
    end
  end
  return out
end
