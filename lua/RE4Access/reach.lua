-- 0.37.0 (player comment + owner, 12/28): lists showed things the story does not let you reach yet.
-- Works in the background, a little per frame, and gives each listed thing a verdict:
--   "yes"  a way there exists now      nil  not known: it stays in the lists
--   "no"   no way there AND a known reason (locked door, story bars, map part not open, a route
--          that failed). Only "no", found twice in a row, hides a thing.
-- N, chapter guidance and pickups do not use this: they read the full list.
local V = { verdict = {}, no_count = {}, failed = {}, why = {}, show_all = RE4Access.game and RE4Access.game.show_all_saved or false }

local BUDGET = 0.0025      -- seconds per frame
local RANGE_NOGROUND = 25  -- 12/28 live: at 45 m the floor was only not loaded yet
local LEARNED_FOR = 180    -- a failed route counts this long
local NAMES = { Document = true, Typewriter = true, ["Typewriter, save game"] = true, Merchant = true, Locker = true }   -- not crates: what is in them is checked

local function G() return RE4Access.game end
local function R() return RE4Access.route end
local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function xyz(p) return { x = p.x, y = p.y, z = p.z } end

function V.checked(t) return (t.item or NAMES[t.name]) and not t.shoot and not t.crow end

-- Every thing is known by its place: list objects are made new each time.
local function key_of(t) return string.format("%.1f,%.1f,%.1f", t.pos.x, t.pos.y, t.pos.z) end
V.key_of = key_of

local slice = 0
local function pause() if os.clock() - slice > BUDGET then coroutine.yield() end end
local gates = {}
local function nav(a, b)
    pause()
    V.navs = (V.navs or 0) + 1
    R().nav_gates = gates      -- looking them up again takes 17 ms for every path
    local ok, pts = pcall(R().nav_points, a, b)
    R().nav_gates = nil
    if ok and pts and #pts > 0 then return pts end
end
-- does a walk from a end at the floor by p (tables and shelves: the floor is up to 2 m lower)?
local function walk_to(a, p, tol)
    for _, h in ipairs({ 0, 0.8, -0.7, 1.6 }) do
        local pts = nav(a, { x = p.x, y = p.y - h, z = p.z })
        local e = pts and (pts.snap or pts[#pts - 1] or pts[#pts])
        if e and d2(e, p) < (tol or 2.2) then return pts end
    end
end

-- 12/28 live: a look through the scene costs 5 ms, whatever the range, and asking for every thing gave
-- 25 ms frames. So: one look per round (S.things), and slow answers are kept for a while.
local S = { things = {}, doors = {}, ways = {}, bars = {}, sealed = {} }
local kept = {}
local function keep_for(secs, k, f)
    local c = kept[k]
    if c and os.clock() - c.at < secs then return c.v end
    pause()
    local ok, v = pcall(f)
    kept[k] = { at = os.clock(), v = ok and v or nil }
    pause()
    return kept[k].v
end
local function connectors(p)
    return keep_for(60, string.format("c%.0f,%.0f,%.0f", p.x / 12, p.y / 4, p.z / 12), function() return R().connectors(p) end) or {}
end

-- Doors that stay shut for now: locked, with nothing the player can do about it here.
local function find_shut_doors()
    local out, locks = {}, {}
    S.ways = {}
    for _, q in ipairs(S.things) do if q.name == "Padlock" then locks[#locks + 1] = q.pos end end
    for _, d in ipairs(S.things) do
        if d.name == "Door" or d.name == "Gate" or d.name == "Auto Door" then
            local shut = false
            pcall(function()
                if d.name == "Auto Door" then shut = R().auto_door_locked(d.go) == true
                else shut = (G().door_locked(d.go) or G().gate_asleep(d.go)) and not G().door_is_open(d.go) end
            end)
            for _, q in ipairs(locks) do if shut and d2(q, d.pos) < 3 then shut = false end end
            -- a bolt opens from one side; a key you have or that lies near, a puzzle, a latch: it can be opened
            if shut and keep_for(20, "d" .. tostring(d.key), function()
                if G().gimmick_near(d.pos, "スライド錠", 2.5) then return true end
                local txt = R().door_opener_text(d)
                return txt and not txt:find("Not found nearby", 1, true) and true or false
            end) then shut = false end
            local okc, c = pcall(G().door_center_of, d)
            c = d.name ~= "Auto Door" and okc and c or d.pos
            c = { x = c.x, y = c.y, z = c.z, key = d.key }
            if shut then out[#out + 1] = c
            else
                -- "opened by Ashley" doors have no lock of their own, but Leon can't open them
                local okn, n = pcall(function() return d.go:call("get_Name") end)
                if not (okn and n and n:find("アシュリー", 1, true)) or G().door_is_open(d.go) then S.ways[#S.ways + 1] = c end
            end
            pause()
        end
    end
    return out
end
local function find_bars(pos)
    local out = {}
    for _, b in ipairs(gates) do out[#out + 1] = b end
    for _, t in ipairs(S.things) do
        local ok, shut = pcall(function()
            if not G().t_sgs or not t.go:call("getComponent(System.Type)", G().t_sgs) then return false end
            return not t.go:call("getComponent(System.Type)", sdk.typeof("chainsaw.GimmickCore")):call("get_Context"):call("hasDoneForMap")
        end)
        if ok and shut then out[#out + 1] = t.pos end
        pause()
    end
    return out
end
local function shut_doors(p, range)
    local out = {}
    for _, d in ipairs(S.doors) do if d2(d, p) <= range then out[#out + 1] = d end end
    return out
end
local function crosses(pts, doors)
    for i = 2, #pts do
        local a, b = pts[i - 1], pts[i]
        local ex, ez = b.x - a.x, b.z - a.z
        local l2 = ex * ex + ez * ez
        for _, D in ipairs(doors) do
            local t = l2 > 0 and math.max(0, math.min(1, ((D.x - a.x) * ex + (D.z - a.z) * ez) / l2)) or 0
            local y = a.y + (b.y - a.y) * t
            if (a.x + ex * t - D.x) ^ 2 + (a.z + ez * t - D.z) ^ 2 < 0.8 and math.abs(y - D.y) < 2 then return D end
        end
    end
end

-- The two sides of a door, seen from a: the points round it a walk from a gets to, and the others.
local function sides(a, D)
    local near, far = nil, {}
    for k = 0, 3 do
        local s = { x = D.x + math.sin(k * math.pi / 2) * 1.1, y = D.y, z = D.z + math.cos(k * math.pi / 2) * 1.1 }
        local pts = nav(a, s)
        local e = pts and (pts.snap or pts[#pts - 1])
        if e and d2(e, s) < 0.7 and not crosses(pts, S.doors) then near = s else far[#far + 1] = s end
    end
    return near, far
end
-- All places to start from: `starts`, then on through ordinary doors, windows and ladders.
local MAX = 28
local function spread(starts)
    local out, seen, done = {}, {}, {}
    local function add(q, hops)
        local k = string.format("%.1f,%.1f,%.1f", q.x, q.y, q.z)
        if seen[k] or #out >= MAX then return end
        seen[k] = true
        -- a place an earlier start already walks to adds nothing
        for _, o in ipairs(out) do
            local pts = nav(o, q)
            local e = pts and pts.snap
            if e and d2(e, q) < 0.5 and not crosses(pts, S.doors) then return end
        end
        out[#out + 1] = { x = q.x, y = q.y, z = q.z, hops = hops }
    end
    for _, q in ipairs(starts) do add(q, 0) end
    local i = 1
    while i <= #out and #out < MAX do
        local a = out[i]
        if a.hops < 5 then
            for _, D in ipairs(S.ways) do
                if not done[D] and d2(D, a) < 60 and math.abs(D.y - a.y) < 6 then
                    local near, far = sides(a, D)
                    if near then done[D] = true for _, q in ipairs(far) do add(q, a.hops + 1) end end
                end
            end
            for _, c in ipairs(connectors(a)) do
                for _, w in ipairs({ { c.a, c.b }, { c.b, c.a } }) do
                    local pts = not done[c.a] and nav(a, w[1])
                    local e = pts and (pts.snap or pts[#pts - 1])
                    if e and d2(e, w[1]) < 1.2 and not crosses(pts, S.doors) then done[c.a] = true add(w[2], a.hops + 1) end
                end
            end
        end
        i = i + 1
    end
    return out
end
-- No wall from a (a place to stand) to p?
local function in_view(a, p)
    if d2(a, p) >= 20 or math.abs(a.y - p.y) >= 1.8 then return false end
    pause()
    local full = math.sqrt((a.x - p.x) ^ 2 + (a.y + 1.2 - p.y - 0.6) ^ 2 + (a.z - p.z) ^ 2)
    local hit, d = R().cast(a.x, a.y + 1.2, a.z, p.x, p.y + 0.6, p.z)
    return not hit or d and d > full - 0.6
end
-- 12/28 live (Town Hall): the walking map has holes inside. So the floor behind a locked door is felt out
-- with rays: 1 m steps, floor under each step, no wall between, on through ordinary doors. Safety: when it
-- comes out where Leon can already walk (or never ends), the place is not shut, and nothing of it counts.
local FLOOD_MAX = 1200
local function flood(seed, anchors)
    local floor_y = R().cast(seed.x, seed.y + 1, seed.z, seed.x, seed.y - 1.5, seed.z)
    if not floor_y then return nil, "no floor" end
    local function at(x, z) return string.format("%d,%d", math.floor(x + 0.5), math.floor(z + 0.5)) end
    local cells, seen = { { x = seed.x, y = seed.y, z = seed.z } }, { [at(seed.x, seed.z)] = { seed.y } }
    local i = 1
    while i <= #cells do
        local c = cells[i]
        if i % 6 == 1 then
            for _, a in ipairs(anchors) do
                if d2(a, c) < 45 then
                    local pts = nav(a, c)
                    local e = pts and (pts.snap or pts[#pts - 1])
                    if e and d2(e, c) < 0.6 and math.abs((e.y or c.y) - c.y) < 1.2 and not crosses(pts, S.doors) then return nil, "open", c end
                end
            end
        end
        for k = 0, 3 do
            pause()
            local dx, dz = math.floor(math.sin(k * math.pi / 2) + 0.5), math.floor(math.cos(k * math.pi / 2) + 0.5)
            local x, z = c.x + dx, c.z + dz
            local free = not R().cast(c.x, c.y + 1.2, c.z, x, c.y + 1.2, z)
            if not free then
                -- an ordinary shut door in the way: step to its other side
                for _, D in ipairs(S.ways) do
                    if d2(D, { x = x, z = z }) < 0.9 and math.abs(D.y - c.y) < 1.5 then free = true x, z = c.x + dx * 2, c.z + dz * 2 break end
                end
            end
            if free then
                local hit = R().cast(x, c.y + 1.2, z, x, c.y - 0.6, z)
                local y = hit and hit.y
                if y and math.abs(y - c.y) < 0.75 then
                    local kk, dup = at(x, z), false
                    seen[kk] = seen[kk] or {}
                    for _, o in ipairs(seen[kk]) do if math.abs(o - y) < 1.2 then dup = true end end
                    if not dup then
                        seen[kk][#seen[kk] + 1] = y
                        cells[#cells + 1] = { x = x, y = y, z = z }
                        if #cells > FLOOD_MAX then return nil, "no end" end
                    end
                end
            end
        end
        i = i + 1
    end
    return cells
end
-- What lies behind the shut doors Leon can walk up to.
local function find_sealed(anchors)
    local starts = {}
    for _, D in ipairs(S.doors) do
        for _, a in ipairs(anchors) do
            local near, far = sides(a, D)
            if near then for _, q in ipairs(far) do starts[#starts + 1] = q end break end
        end
    end
    S.felt = {}
    if #starts == 0 then return {} end
    local names = {}
    for _, D in ipairs(S.doors) do names[#names + 1] = string.format("%.0f,%.0f", D.x, D.z) end
    names = table.concat(names, " ")
    local inside = {}
    for _, q in ipairs(starts) do
        local id = string.format("f%.1f,%.1f,%.1f ", q.x, q.y, q.z) .. names
        local f = keep_for(240, id, function()
            local cells, why, w = flood(q, anchors)
            log.info(string.format("[RE4Access] reach: behind the door at %.1f,%.1f,%.1f: %s", q.x, q.y, q.z, cells and (#cells .. " m2 felt out") or why .. (w and string.format(" at %.1f,%.1f,%.1f", w.x, w.y, w.z) or "")))
            return cells or why
        end)
        if type(f) == "table" then S.felt[#S.felt + 1] = f end
        if f ~= "open" then inside[#inside + 1] = q end     -- "open": really a spot on Leon's side
    end
    if #inside == 0 then return {} end
    local out = spread(inside)
    -- Inner doors in plain view of a shut place, where the walking map has a hole (Town Hall): on to
    -- the room behind, but only when no side of that door can be walked to from Leon's places.
    local i, used = 1, {}
    while i <= #out and #out < MAX + 12 do
        for _, D in ipairs(S.ways) do
            if not used[D] and in_view(out[i], D) then
                used[D] = true
                local open_side = false
                for _, a in ipairs(anchors) do if sides(a, D) then open_side = true break end end
                if not open_side then
                    for k = 0, 3 do
                        local q = { x = D.x + math.sin(k * math.pi / 2) * 1.1, y = D.y, z = D.z + math.cos(k * math.pi / 2) * 1.1, hops = 0 }
                        if R().cast(q.x, q.y + 1, q.z, q.x, q.y - 1.5, q.z) then out[#out + 1] = q end
                    end
                end
            end
        end
        i = i + 1
    end
    return out
end

-- The straight way goes through a shut door: is there another way round it?
local function way_round(anchors, p, doors)
    for _, r in ipairs({ 5, 11, 20 }) do
        for k = 0, 7 do
            local w = { x = p.x + math.sin(k * math.pi / 4) * r, y = p.y, z = p.z + math.cos(k * math.pi / 4) * r }
            local last = walk_to(w, p)
            if last and not crosses(last, doors) then
                for _, a in ipairs(anchors) do
                    local first = walk_to(a, w, 1.5)
                    if first and not crosses(first, doors) then return true end
                end
            end
        end
    end
    return false
end

local function judge(t, anchors, pos)
    local p = xyz(t.pos)
    if d2(p, pos) < 3 and math.abs(p.y - pos.y) < 2 then return "yes" end
    local doors = shut_doors(p, 35)
    local through
    -- the nearest starting places first: most things are found there at once
    local order = {}
    for i, a in ipairs(anchors) do order[i] = a end
    table.sort(order, function(a, b) return d2(a, p) < d2(b, p) end)
    anchors = order
    for _, a in ipairs(anchors) do
        local pts = walk_to(a, p)
        if pts then
            if not crosses(pts, doors) then return "yes" end
            through = true
        end
    end
    if through then
        if way_round(anchors, p, doors) then return "yes" end
        return "no", "locked door on the way"
    end
    -- a ladder or window beside the thing, too far from Leon to be in the first search
    for _, c in ipairs(connectors(p)) do
        for _, w in ipairs({ { c.a, c.b }, { c.b, c.a } }) do
            if walk_to(w[2], p) then
                for _, a in ipairs(anchors) do
                    local pts = walk_to(a, w[1], 1.2)
                    if pts and not crosses(pts, doors) then return "yes" end
                end
            end
        end
    end
    -- No way found. That alone proves nothing (caves have no walking map): a reason is needed.
    pause()
    for _, b in ipairs(S.bars) do if d2(b, p) < 8 then return "no", "story bars" end end
    for _, a in ipairs(S.sealed) do
        if walk_to(a, p) then return "no", "behind a locked door" end
    end
    -- 12/28 live (Town Hall): the walking map there has holes. In plain view of a place behind the
    -- locked door, on the same floor, no wall between: in the same shut place.
    for _, a in ipairs(S.sealed) do
        if in_view(a, p) then return "no", "in a shut place" end
    end
    for _, f in ipairs(S.felt or {}) do
        for _, c in ipairs(f) do
            local l = d2(c, p)
            if l < 2 and p.y - c.y > -0.5 and p.y - c.y < 2.2 then
                pause()
                -- the table or locker it belongs to may stop the ray, up to 0.9 m before it
                local hit, d = R().cast(c.x, c.y + 1.4, c.z, p.x, p.y + 0.25, p.z)
                if not hit or d and d > math.sqrt(l * l + (c.y + 1.15 - p.y) ^ 2) - 0.9 then return "no", "in a shut place (felt)" end
            end
        end
    end
    if d2(p, pos) < RANGE_NOGROUND then
        -- rays give nothing at all while the game is paused: Leon's own floor must answer
        local own = R().cast(pos.x, pos.y + 0.8, pos.z, pos.x, pos.y - 2, pos.z)
        if own and not R().cast(p.x, p.y + 0.5, p.z, p.x, p.y - 3, p.z) then return "no", "map part not open" end
    end
    local f = V.failed[key_of(t)]
    if f and os.clock() - f < LEARNED_FOR then return "no", "route failed" end
    return nil
end

local function note(t, v, why)
    local k = key_of(t)
    if v == "no" then
        V.no_count[k] = (V.no_count[k] or 0) + 1
        if V.no_count[k] >= 2 then
            if V.verdict[k] ~= "no" then log.info("[RE4Access] reach: hidden, " .. tostring(t.name) .. " at " .. k .. ", " .. tostring(why)) end
            V.verdict[k], V.why[k] = "no", why
        end
    else
        if V.verdict[k] == "no" then log.info("[RE4Access] reach: back in the lists, " .. tostring(t.name) .. " at " .. k) end
        V.verdict[k], V.no_count[k], V.why[k] = v, 0, nil
    end
end

-- One round over everything the lists can show.
local function round()
    local g = G()
    local pp = g.player_pos()
    if not pp then return end
    local pos = xyz(pp)
    gates = keep_for(45, "gates", function() return g.asleep_gate_positions(pos, 300) end) or {}
    -- The walking map must work where Leon stands, else nothing can be said.
    local works = false
    for k = 0, 7 do
        local s = { x = pos.x + math.sin(k * math.pi / 4) * 1.2, y = pos.y, z = pos.z + math.cos(k * math.pi / 4) * 1.2 }
        local pts = nav(pos, s)
        local e = pts and pts.snap
        if e and d2(e, s) < 0.5 then works = true break end
    end
    if not works then V.reset() return end
    local range = g.list_range or 100
    local list = {}
    for _, t in ipairs(g.items(pos, range)) do if V.checked(t) then list[#list + 1] = t end end
    pause()
    S.things = g.scan_things(pos, range)
    pause()
    for _, t in ipairs(S.things) do if V.checked(t) then list[#list + 1] = t end end
    if #list == 0 then return end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    -- the map of rooms is used again for 30 s while Leon stays in the same part of it
    local same = S.anchors and os.clock() - S.at < 30 and nav(S.anchors[1], pos)
    if not same then
        S.doors = find_shut_doors()
        S.bars = find_bars(pos)
        S.anchors = spread({ pos })
        S.sealed = find_sealed(S.anchors)
        S.at = os.clock()
    end
    local anchors = S.anchors
    V.last = { n = #list, doors = #S.doors, bars = #S.bars, anchors = #anchors, sealed = #S.sealed }
    for _, t in ipairs(list) do
        local ok, v, why = pcall(judge, t, anchors, pos)
        if ok then note(t, v, why) elseif not V.err then V.err = true log.info("[RE4Access] reach error: " .. tostring(v)) end
        -- Leon moved on (a drop, a ladder, a scene): what was found no longer fits
        local now = g.player_pos()
        if not now or d2(now, pos) > 25 or math.abs(now.y - pos.y) > 4 then return end
        pause()
    end
end
V._round, V._judge = round, judge

function V._state() return S end
function V.reset() V.verdict, V.no_count, V.why, kept, S.anchors = {}, {}, {}, {}, nil end

-- Splits a list: what can be shown, and how many were left out. `keep` stays in (the picked thing).
function V.filter(list, keep)
    if V.show_all then return list, 0 end
    local out, left = {}, 0
    for _, t in ipairs(list) do
        if V.checked(t) and V.verdict[key_of(t)] == "no" and t.key ~= keep then left = left + 1
        else out[#out + 1] = t end
    end
    return out, left
end

-- route.lua: the full search to this thing found no way
function V.route_failed(goal)
    if goal then V.failed[key_of({ pos = goal })] = os.clock() end
end

local co, next_at, chapter = nil, 0, nil
function V.on_frame(now)
    if V.show_all or not (G() and R()) then return end
    local g = G()
    if g.state_text ~= "In control" or g.is_paused() or g.in_boat then return end
    if not co then
        if now < next_at then return end
        local ch = g.chapter()
        if ch ~= chapter then chapter = ch V.reset() V.failed = {} end
        co = coroutine.create(round)
        V.started, V.worked = now, 0
    end
    slice = os.clock()
    local ok, err = coroutine.resume(co)
    V.worked = V.worked + (os.clock() - slice)
    V.longest = math.max(V.longest or 0, os.clock() - slice)
    if not ok and not V.err then V.err = true log.info("[RE4Access] reach error: " .. tostring(err)) end
    if coroutine.status(co) == "dead" then
        co = nil
        next_at = now + 4
        if not V.logged or now - V.logged > 20 then
            V.logged = now
            log.info(string.format("[RE4Access] reach round: %.1f s, %.0f ms of work, longest frame %.1f ms, %d things, %d shut doors, %d bars, %d starts, %d sealed, %d paths", now - V.started, V.worked * 1000, V.longest * 1000,
                V.last and V.last.n or 0, V.last and V.last.doors or 0, V.last and V.last.bars or 0, V.last and V.last.anchors or 0, V.last and V.last.sealed or 0, V.navs or 0))
            V.navs = 0
            V.longest = 0
        end
    end
end

if not RE4Access.reach_hooked then
    RE4Access.reach_hooked = true
    re.on_frame(function()
        local v = RE4Access.reach
        if v then pcall(v.on_frame, os.clock()) end
    end)
end
RE4Access.reach = V
return V
