-- RE4 Access: Chapter 13 step by step (N). Claude PLAYED Chapter 13 live on 12/21-12/22 and
-- took every spot from the game (tools/ch13/notes.txt). Chapter id 25100.
-- Our own checked paths only: no exported walking maps (user's decision 12/21).
local G = RE4Access.game
if not G then return {} end
local C = {}

local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function V(x, y, z) return { x = x, y = y, z = z } end
local function say(t, i) if RE4Access.speak then RE4Access.speak(t, i ~= false) end end
local function here() local ok, c = pcall(G.chapter) return ok and c == 25100 end
C.here = here

-- item ids (read from the game 12/22)
local L1, L2, L3, WRENCH = 119211200, 119212800, 119214400, 119219200

-- ---------------- the game's objects, looked up at most every 3 s ----------------
local gmc = { at = -10, list = {} }
local function gimmicks()
    local now = os.clock()
    if now - gmc.at < 3 then return gmc.list end
    gmc.at = now
    local out = {}
    pcall(function()
        local gm = sdk.get_managed_singleton("chainsaw.GimmickManager")
        for _, e in ipairs(gm:get_field("_Core"):get_field("_entries"):get_elements()) do
            local core = e:get_field("value")
            if core then
                pcall(function()
                    local go = core:call("get_GameObject")
                    local n = go:call("get_Name")
                    if n:find("gm84_587", 1, true) or n:find("gm84_608", 1, true) or n:find("gm84_706", 1, true)
                        or n:find("gm84_719", 1, true) or n:find("gm84_613", 1, true) or n:find("gm84_626", 1, true) or n:find("gm84_591", 1, true) or n:find("gm80_", 1, true)
                        or n == "Cover" or n:find("レバー", 1, true) or n:find("認証", 1, true) then
                        local p = go:call("get_Transform"):call("get_Position")
                        out[#out + 1] = { go = go, core = core, name = n, pos = V(p.x, p.y, p.z) }
                    end
                end)
            end
        end
    end)
    gmc.list = out
    return out
end
local function gm_at(part, p, r)
    local best, bd
    for _, g in ipairs(gimmicks()) do
        if g.name:find(part, 1, true) then
            local d = d2(g.pos, p)
            if d < (r or 1.5) and (not bd or d < bd) then best, bd = g, d end
        end
    end
    return best
end
C.gm_at = gm_at
C.WRENCH_ID = 119219200
C.gimmicks = gimmicks
local function done(g) return g and G.gimmick_done(g.go) or false end

-- ---------------- laser turrets ----------------
local T_POS = { V(-17.8, 1.8, 39.4), V(-26.9, 4.9, 14.7), V(-24.4, 3.1, -1.5) }
local t_turret = sdk.typeof("chainsaw.GmLaserTurret")
function C.turret(i)
    local g = gm_at("gm84_587", T_POS[i], 2)
    local c = g and g.go:call("getComponent(System.Type)", t_turret)
    return c
end

-- The laser fans as triangles (origin + two beam ends), from the live turrets.
function C.sheets()
    local out = {}
    for _, g in ipairs(gimmicks()) do
        if g.name:find("gm84_587", 1, true) then
            pcall(function()
                local c = g.go:call("getComponent(System.Type)", t_turret)
                local L, len, ends, o = c:get_field("_Lasers"), c:get_field("_LaserLength"), {}, nil
                -- the real reach depends on which way it points (turret 1 turned away: 2 m, not 10)
                pcall(function() len = c:get_field("_LaserEffectLengths"):call("get_Item", c:get_field("_NowIndex")) + 0.3 end)
                for i = 0, L:call("get_Count") - 1 do
                    local lo = L:call("get_Item", i)
                    if lo:call("get_DrawSelf") then
                        local t = lo:call("get_Transform")
                        local a, r = t:call("get_Position"), t:call("get_Rotation")
                        local fx, fy, fz = 2 * (r.x * r.z + r.w * r.y), 2 * (r.y * r.z - r.w * r.x), 1 - 2 * (r.x * r.x + r.y * r.y)
                        o = V(a.x, a.y, a.z)
                        ends[#ends + 1] = V(a.x + fx * len, a.y + fy * len, a.z + fz * len)
                    end
                end
                if o and #ends == 2 then out[#out + 1] = { o = o, a = ends[1], b = ends[2] } end
            end)
        end
    end
    return out
end
local function seg_tri(p0, p1, t)
    local function sub(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
    local function cross(a, b) return V(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) end
    local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
    local d, e1, e2 = sub(p1, p0), sub(t.a, t.o), sub(t.b, t.o)
    local h = cross(d, e2)
    local a = dot(e1, h)
    if math.abs(a) < 1e-6 then return false end
    local f, s = 1 / a, sub(p0, t.o)
    local u = f * dot(s, h)
    if u < 0 or u > 1 then return false end
    local q = cross(s, e1)
    local v = f * dot(d, q)
    if v < 0 or u + v > 1 then return false end
    local tt = f * dot(e2, q)
    return tt >= 0 and tt <= 1, tt
end
-- 12/22: warnings and beam checks moved to lasers.lua (every route, every mode).
function C.laser_ahead() return nil end

-- ---------------- step builders (same as Chapter 12) ----------------
local function spot(name, stand, face, after, key, pos, extra)
    local t = { name = name, pos = stand, dist = d2(stand, pos), face = face, latch = true, fname = name,
        spoken = name:gsub("^the ", ""), after = after, key = key, tip = "" }
    if extra then for k, v in pairs(extra) do t[k] = v end end
    return t
end
local function walk(name, p, pos, tip, key)
    return { name = name, pos = p, dist = d2(p, pos), key = key, walk_point = true, tip = tip or "" }
end
local function path(name, pts, pos, tip, key, after, face)
    return { name = name, pos = pts[#pts], dist = d2(pts[#pts], pos), key = key, fixed_path = pts, tip = tip or "",
        after = after or "Press N.", face = face }
end
local function info(name, pos, tip, key, face)
    return { name = name, pos = pos, dist = 0, no_route = true, key = key, tip = tip, face = face }
end
local function P(y, s)
    local out = { y0 = y, strict = true }
    for x, z in s:gmatch("(%-?[%d%.]+),(%-?[%d%.]+)") do
        local q = V(tonumber(x), y, tonumber(z))
        q.trap = true   -- steer at the next point, no look-ahead
        out[#out + 1] = q
    end
    return out
end
-- Real ground height under every point, walking along the path from its start.
function C.ground(pts)
    if pts.ready then return pts end
    local y = pts.y0
    for _, q in ipairs(pts) do
        local h = RE4Access.route.cast(q.x, y + 1.5, q.z, q.x, y - 2.5, q.z)
        if h then y = h.y end
        q.y = y
    end
    pts.ready = true
    return pts
end

-- The wharf paths. Heights are filled in from the ground when used (C.ground).
C.B_TO_T3 = P(1, "-20.9,17.0 -21.3,17.2 -21.9,18.0 -22.8,17.9 -23.8,17.9 -24.3,16.7 -24.2,16.0 -24.1,14.0 -23.4,11.9 -22.8,10.0 -23.8,7.2 -24.6,5.5 -25.0,3.5 -26.2,2.3 -27.2,0.6 -28.3,-1.1 -29.3,-2.8 -30.4,-4.5 -29.9,-6.6 -30.0,-7.4 -28.8,-8.5 -27.3,-8.5 -25.9,-8.1 -25.1,-7.5 -24.6,-6.6 -24.1,-5.8 -24.1,-4.8 -24.27,-2.57")
C.WEST_LOOP = P(3.05, "-24.27,-2.57 -24.1,-4.8 -24.1,-5.8 -24.6,-6.6 -25.1,-7.5 -25.9,-8.1 -27.3,-8.5 -28.8,-8.5 -30.0,-7.4 -29.9,-6.6 -30.4,-4.6 -29.7,-2.7 -29.0,-0.8 -29.5,1.4 -29.8,3.3 -30.1,5.3 -30.3,6.7")
-- a 1 m ledge between the two halves: F to hop down (live 12/22)
C.WEST_LOOP2 = P(2.0, "-30.2,7.7 -30.8,8.5 -31.9,10.2 -32.6,11.1 -33.5,11.6 -35.2,12.7 -35.9,13.0")
-- a window frame between them: hold W and tap F, a little to the right (live 12/22)
C.WEST_LOOP3 = P(1.0, "-35.4,14.7 -33.3,15.8 -32.1,16.0 -30.9,16.6 -28.9,16.5 -26.9,16.5")
C.TO_STAIRS = P(1, "-24.6,16.4 -24.4,15.4 -24.1,14.5 -23.9,13.5 -23.6,12.5 -23.4,11.6 -23.2,10.6 -22.9,9.6 -22.7,8.6 -22.5,7.7 -22.2,6.7 -22.0,5.7 -21.8,4.8 -21.5,3.8 -21.2,2.6 -20.3,2.7 -19.3,2.8 -18.3,2.9 -17.3,3.0 -16.0,3.2")

-- ---------------- unlock puzzles (electric lock consoles) ----------------
-- Every number is one ring of tiles; F turns the ring a quarter turn. Solutions found live.
C.PUZZLES = {
    { pos = V(115.1, 18.5, -94.2), target = { 2, 4, 6 } },
    { pos = V(91.6, 18.5, -91.0), target = { 0, 0, 6, 6 } },
    { pos = V(-14.0, 21.8, -121.6), target = { 2, 4, 2, 0 }, power = true },   -- Chapter 14, solved live 12/26
}
local t_puz = sdk.typeof("chainsaw.GmUnlockPuzzle")
function C.puzzle_state(i)
    local z = C.PUZZLES[i]
    local g = gm_at("gm84_608", z.pos, 2)
    if not g then return nil end
    local s
    pcall(function()
        local c = g.go:call("getComponent(System.Type)", t_puz)
        local it = c:get_field("_Items")
        local st = { turns = {}, sel = tonumber(c:get_field("_ButtonIndex")) or 0, open = c:get_field("_User") ~= nil,
            solved = c:get_field("IsAnswer") == true or G.gimmick_done(g.go) }
        for k = 0, it:call("get_Count") - 1 do
            local r = it:call("get_Item", k):get_field("_Pieces"):call("get_Item", 0):get_field("_NodeRoundState")
            st.turns[k + 1] = ((z.target[k + 1] - tonumber(r)) % 8) / 2
        end
        s = st
    end)
    return s
end
local function times(n) n = math.floor(n) return n == 1 and "once" or n == 2 and "twice" or (n .. " times") end
function C.puzzle_hint(s)
    local n = #s.turns
    if s.sel >= n then
        for k = 1, n do if s.turns[k] > 0 then return "Ring " .. k .. " is not right yet. Press A until I say ring " .. k .. "." end end
        return "All rings are right. Press F to finish."
    end
    local t = s.turns[s.sel + 1]
    if t > 0 then return "Ring " .. (s.sel + 1) .. ": press F " .. times(t) .. "." end
    for k = 1, s.sel do if s.turns[k] > 0 then return "Ring " .. (s.sel + 1) .. " is right. Ring " .. k .. " is not: press A." end end
    return "Ring " .. (s.sel + 1) .. " is right. Press D."
end
if not RE4Access.ch13_puzzle_watch then
    RE4Access.ch13_puzzle_watch = true
    local w = { at = 0 }
    re.on_frame(function()
        local now = os.clock()
        if now - w.at < 0.15 then return end
        w.at = now
        local M = RE4Access.ch13
        local c14 = RE4Access.ch14 and RE4Access.ch14.here()
        if not (M and (M.here() or c14)) then return end
        local pos = G.player_pos()
        if not pos then return end
        -- remember where the wrench fell
        if not c14 and pos.x > 71 and pos.y < 13 and pos.z < -36 and now - (w.wat or 0) > 1.5 and not G.has_item(M.WRENCH_ID) then
            w.wat = now
            M.wrench_carrier()   -- keeps M.POD where the one with the wrench is, or fell
            pcall(function()
                for _, it in ipairs(G.items(M.POD, 9)) do if it.name:find("^Wrench") then M.wrench_seen = V(it.pos.x, it.pos.y, it.pos.z) end end
            end)
        end
        for i, z in ipairs(M.PUZZLES) do
            if d2(pos, z.pos) < 3 and math.abs(pos.y - z.pos.y) < 3 then
                local s = M.puzzle_state(i)
                if s and s.open and not s.solved and z.power and not RE4Access.ch14.has_power() then
                    if not w.open then
                        w.open, w.sig = true, "dark"
                        say("This computer has no power yet. Click the right mouse button to leave it. Then press N.", true)
                    end
                elseif s and s.open and not s.solved then
                    local sig = s.sel .. ":" .. table.concat(s.turns, ",")
                    if not w.open then
                        w.open, w.sig = true, sig
                        say("Electric lock. " .. #s.turns .. " rings of wires. F turns the chosen ring, D goes to the next ring, A back. I tell you how many turns. " .. M.puzzle_hint(s), true)
                    elseif sig ~= w.sig then
                        w.sig = sig
                        say(M.puzzle_hint(s), true)
                    end
                elseif w.open then
                    w.open = nil
                    if s and s.solved then if z.power then RE4Access.ch14.lock_solved = true end say("The lock is open. Press N.", false) end
                end
                return
            end
        end
        w.open = nil
    end)
end

-- ---------------- the steps ----------------
C.L2_READER = V(104.07, 17.8, -58.96)
C.POD = V(81.15, 11.9, -49.55)
-- 12/22: the wrench is NOT always in the same tank (tank C in Claude's game, tank A in the
-- user's: he killed the one from C and got no wrench). The Regenerador that carries it has a
-- child object "ch1d4z0_DummyItem". Stand = in front of the glass side of each tank.
C.TANKS = {
    { pos = V(75.53, 10.5, -57.67), stand = V(74.43, 10.5, -55.20) },
    { pos = V(81.35, 10.5, -57.67), stand = V(80.32, 10.5, -54.85) },
    { pos = V(81.15, 10.5, -49.55), stand = V(78.1, 10.5, -51.8) },
    { pos = V(75.47, 10.5, -49.55), stand = V(76.50, 10.5, -52.37) },
}
local carrier = { at = -10 }
-- returns the living Regenerador with the wrench: { pos, tank = its tank or nil when it is out }
function C.wrench_carrier()
    local now = os.clock()
    if now - carrier.at < 0.5 then return carrier.found end
    carrier.at, carrier.found = now, nil
    pcall(function()
        local l = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_EnemyContextList")
        for i = 0, l:call("get_Count") - 1 do
            pcall(function()
                local c = l:call("get_Item", i)
                if carrier.found or not c:get_type_definition():get_name():find("^Ch1d4") or not c:call("get_HitPoint"):call("get_IsLive") then return end
                local ch, n = c:call("get_BodyGameObject"):call("get_Transform"):call("get_Child"), 0
                while ch and n < 60 do
                    n = n + 1
                    if ch:call("get_GameObject"):call("get_Name"):find("DummyItem", 1, true) then
                        local p = c:call("get_Position")
                        local f = { pos = V(p.x, p.y, p.z) }
                        for _, t in ipairs(C.TANKS) do if d2(t.pos, f.pos) < 0.6 then f.tank = t end end
                        carrier.found = f
                        C.POD = V(p.x, 11.9, p.z)
                        return
                    end
                    ch = ch:call("get_Next")
                end
            end)
        end
    end)
    return carrier.found
end

-- once the Freezer is unlocked and no card is in the case, the card is in the machine
function C.freezer_open() return done(gm_at("認証", V(87.54, 18.5, -87.49), 2)) end
local function facility(pos, obj)
    local l1, l2, l3 = G.has_item(L1), G.has_item(L2), G.has_item(L3)
    -- ---------- Level 3 card: out of the lab, back to Ashley ----------
    if l3 then
        local door = gm_at("gm84_613", V(71.06, 10.5, -40.4), 2)
        if pos.x > 70.9 and pos.y < 12 and not done(door) then
            return spot("the Level 3 door", V(71.62, 10.5, -40.55), V(71.06, 11.6, -40.4),
                "Press F, choose the Level 3 Keycard with F, then Enter. Then press N.", "ch13_l3door", pos, { spoken = "card reader" })
        end
        if pos.x > 57.4 and not done(gm_at("gm80_529", V(57.5, 12.13, -62.99), 2)) then
            return spot("the barred gate", V(58.06, 12.13, -63.1), V(57.5, 13.2, -62.99),
                "Press F: the latch lifts. When I say F ready again, press F once more and Leon pushes through. Then press N.", "ch13_gate529", pos, { spoken = "gate" })
        end
        return spot("Ashley's cell", V(45.99, 12.13, -69.14), V(45.0, 13.2, -69.4),
            "Press F, choose the Level 3 Keycard with F, then Enter. That ends Chapter 13.", "ch13_cell_end", pos, { spoken = "card reader" })
    end
    -- ---------- the Incubation Lab ----------
    local in_lab = pos.y < 13 and pos.x > 71 and pos.z > -70 and pos.z < -36
    local machine3 = V(76.5, 11.3, -68.58)
    if in_lab and not l2 and not l1 then
        C.l3_from = C.l3_from or os.clock()
        local ready = os.clock() - C.l3_from > 95
        pcall(function()
            for _, it in ipairs(G.items(machine3, 1.5)) do if it.name:find("^Level 3 Keycard") then ready = true end end
        end)
        if ready or d2(pos, machine3) < 2.5 and G.prompt_active() then
            return spot("the Level 3 Keycard", V(77.16, 10.5, -67.45), machine3, "Press F to take it, and F again to close the picture. Then press N.", "ch13_l3card", pos)
        end
        return info("hold out until the card is ready", pos,
            "It takes about a minute and a half. About 8 soldiers come in through the lab, one throws dynamite. Stay in this room with the machine and shoot them. Try not to shoot the glass tanks. Then press N.",
            "ch13_l3wait")
    end
    if l2 and in_lab then
        if not G.has_item(WRENCH) then
            local dropped
            pcall(function()
                for _, it in ipairs(G.items and G.items(C.POD, 9) or {}) do if it.name:find("^Wrench") then dropped = it end end
            end)
            -- the game blinks it out of its list for moments (live 12/22): remember the spot
            if dropped then C.wrench_seen = V(dropped.pos.x, dropped.pos.y, dropped.pos.z)
            elseif C.wrench_seen then dropped = { pos = C.wrench_seen } end
            if dropped then return walk("the Wrench", dropped.pos, pos, "Press F to pick it up. Then press N.", "ch13_wrench") end
            local wc = C.wrench_carrier()
            if wc and not wc.tank then
                return info("shoot the Regenerador with the wrench", pos,
                    "It is out of its tank and the wrench is inside it. Hold L and shoot it until it falls, back away with S. Then press N.", "ch13_carrier")
            end
            if not wc then
                return info("look for the wrench", pos,
                    "The Regenerador with the wrench is dead. The wrench fell where it died, " .. G.describe_position(C.POD, pos, G.facing()) .. ". Walk there and wait for F ready.", "ch13_wrenchlost")
            end
            return spot("the tank with the wrench", wc and wc.tank.stand or V(78.1, 10.5, -51.8), C.POD,
                "Hold L and press K once: the glass breaks and a Regenerador walks out. The wrench is inside it. Back away with S and shoot until it falls. Leave the other three tanks alone. Then press N.",
                "ch13_pod", pos, { spoken = "tank" })
        end
        local cover = gm_at("Cover", machine3, 2)
        if cover and not done(cover) then
            return spot("the card machine", V(76.73, 10.5, -66.76), machine3,
                "Press F, choose the Wrench with F, then Enter: Leon takes the cover off. Then press N.", "ch13_cover", pos, { spoken = "card machine" })
        end
        return spot("the card slot", V(76.73, 10.5, -66.76), machine3,
            "Reload first. Press F, once or twice, until I read the key items. Choose the Level 2 Keycard with F, then Enter. About 8 soldiers attack. Hold out in this room, then press N.",
            "ch13_slot3", pos, { spoken = "card slot" })
    end
    if l2 then
        if pos.x > 104.6 and pos.z > -59.5 or pos.y < 15.5 then
            return walk("the Incubation Lab", V(91.2, 10.5, -40.0), pos,
                "Down the stairs, through a door and down again. 3 soldiers attack from behind on the way.", "ch13_lab")
        end
        if done(gm_at("認証", C.L2_READER, 1.5)) then
            return walk("the open door", V(106.8, 16.5, -57.0), pos, "", "ch13_l2through")
        end
        return spot("the Level 2 door", V(103.63, 16.5, -58.44), C.L2_READER,
            "Press F, choose the Level 2 Keycard with F, then Enter. Then press N.", "ch13_l2door", pos, { spoken = "card reader" })
    end
    -- ---------- the Freezer ----------
    local slot2 = V(89.1, 19.5, -99.3)
    if pos.x < 99 and pos.x > 86 and pos.z < -87.6 or C.freezer_open() then
        local z2 = C.puzzle_state(2)
        if l1 and not (z2 and z2.solved) then
            return spot("the electric lock", V(90.6, 18.5, -91.25), V(91.6, 19.5, -91.0),
                "Press F to use it. I tell you every key.", "ch13_puzzle2", pos,
                { tip = "Inside the Freezer. Something asleep hangs in a bag here: do not shoot it." })
        end
        if l1 then
            return spot("the card machine", V(89.48, 18.5, -98.48), slot2,
                "Reload first. Press F: the machine starts. Press F again, choose the Level 1 Keycard with F, then Enter. While it works, a Regenerador wakes up behind you: turn and shoot, back away with S. Then press N.",
                "ch13_slot2", pos, { spoken = "card machine" })
        end
        return spot("the Level 2 Keycard", V(89.59, 18.5, -98.24), slot2,
            "It is in the card machine and takes about 15 seconds. When I say F ready, press F, and F again to close the picture. Kill the Regenerador first if it is close. Then press N.",
            "ch13_l2card", pos)
    end
    if l1 then return C.freezer_door(pos) end
    -- ---------- Dissection: power, lock puzzle, Level 1 card ----------
    return C.dissection(pos)
end

function C.dissection(pos)
    local z1 = C.puzzle_state(1)
    if z1 and z1.solved then
        return spot("the Level 1 Keycard", V(116.9, 18.5, -102.9), V(115.7, 19.4, -104.0),
            "Press F to take it, and F again to close the picture. After that a Regenerador wakes up: shoot it again and again and back away with S. If it grabs you, tap Space. Then press N.",
            "ch13_l1card", pos)
    end
    if not done(gm_at("レバーB", V(108.7, 18.5, -66.6), 2)) then
        if not done(gm_at("gm84_706", V(118.35, 18.5, -70.67), 2)) then
            return spot("the power lever", V(117.8, 18.5, -70.3), V(117.9, 19.2, -71.5),
                "Press F to pull it. It also opens the sliding door of the medicine room. Take the First Aid Spray, Red Beryl and Gunpowder there before the power goes to the Freezer. Then press N.", "ch13_lever1", pos)
        end
        return spot("the power supply lever", V(109.0, 18.5, -67.9), V(108.7, 19.5, -66.6),
            "Press F. The big shutter opens. Then press N.", "ch13_lever2", pos)
    end
    return spot("the electric lock", V(115.37, 18.5, -93.08), V(115.1, 19.4, -94.2),
        "Press F to use it. I tell you every key.", "ch13_puzzle1", pos)
end

-- the card reader is dead while the power lever feeds the Dissection room (live 12/22)
function C.freezer_power()
    -- lever position: 1 = Dissection, 0 = Freezer (the reader itself only refreshes up close)
    local r
    pcall(function()
        local g = gm_at("gm84_706", V(118.35, 18.5, -70.67), 2)
        r = g.go:call("getComponent(System.Type)", sdk.typeof("chainsaw.GmPowerSwitchingLever")):get_field("_Rno")
    end)
    return r ~= 1
end
-- The Dissection side's sliding doors lock again when the power goes to the Freezer
-- (read from the doors' lock rules 12/22): name what still lies behind them.
local POWER_ROOMS = { { x1 = 107, x2 = 111.5, z1 = -98, z2 = -89.6 }, { x1 = 116.5, x2 = 121, z1 = -89.1, z2 = -82.5 } }
function C.left_behind()
    local names = {}
    pcall(function()
        for _, it in ipairs(G.items(V(112, 18.5, -90), 20)) do
            for _, r in ipairs(POWER_ROOMS) do
                if it.pos.x > r.x1 and it.pos.x < r.x2 and it.pos.z > r.z1 and it.pos.z < r.z2 then names[#names + 1] = (it.name:gsub(",.*", "")) end
            end
        end
    end)
    if #names == 0 then return "" end
    return "Before you pull it: this locks the rooms with " .. table.concat(names, ", ") .. ". Take them first. "
end

-- What opens a sliding door here (12/22: the user was led to a locked one).
function C.door_text(p)
    if not here() or not p then return nil end
    local function at(x, z) return d2(p, { x = x, z = z }) < 1 end
    local medicine, ingot, operating = at(108.45, -89.55), at(117.43, -89.24), at(117.50, -95.08)
    if medicine or ingot or operating then
        local lever = "It has no power. The power lever opens it: "
            .. (done(gm_at("gm84_706", V(118.35, 18.5, -70.67), 2)) and "switch the power lever back to Dissection."
                or "press N, I take you to the lever. Pull it, then come back.")
        if medicine then return C.freezer_power() and lever or nil end
        local z1 = C.puzzle_state(1)
        if z1 and z1.solved then return C.freezer_power() and lever or nil end
        return "It opens when the electric lock is solved. Press N, I take you there step by step."
    end
    if at(88.80, -87.53) then return "It is the Freezer. It needs the Level 1 Keycard, and the power lever set to Freezer." end
    if at(104.32, -57.70) then return "It needs the Level 2 Keycard at the card reader beside it." end
    return nil
end

function C.freezer_door(pos)
    if not C.freezer_power() then
        return spot("the power lever", V(117.8, 18.5, -70.3), V(117.9, 19.2, -71.5),
            "Press F. The power goes to the Freezer. Then press N.", "ch13_lever1b", pos, { tip = C.left_behind() .. "The Freezer's card reader has no power. The same lever as before switches it over." })
    end
    return spot("the Freezer door", V(87.42, 18.5, -86.84), V(87.54, 19.8, -87.49),
        "Press F, choose the Level 1 Keycard with F, then Enter. Then press N.", "ch13_freezerdoor", pos, { spoken = "card reader" })
end

-- ---------------- from the boat to Ashley's cell ----------------
local function idx(i)
    local r
    pcall(function() r = tonumber(C.turret(i):get_field("_NowIndex")) end)
    return r
end
C.turret_index = idx
C.LASER_TIP = "Red laser beams: touching one kills at once." .. (RE4Access.private_laser_note or "") .. " Walk, do not hold Shift, and stop when I say stop."

function C.shore(pos)
    -- the ledge above the beach: only an F drop leads on (walked 12/21)
    if pos.x < -53.6 then
        if pos.y > 2.0 and d2(pos, V(-54.5, 2.6, 52.2)) < 1.2 then
            return spot("the drop to the beach", V(-54.66, 2.6, 52.2), V(-44.0, 1.6, 50.0),
                "HOLD W and tap F while you hold it: Leon jumps down. Then press N.", "ch13_drop1", pos, { spoken = "drop" })
        end
        return walk("the drop to the beach", V(-54.5, 2.6, 52.2), pos, "Two cliffs to climb on the way: hold W into them and press F.", "ch13_shore1")
    end
    -- the cave, then a climb up to the first laser turret
    if pos.y < 1.2 and pos.x < -9 and pos.z > 34.9 or pos.x < -24 and pos.z > 41.5 then
        return spot("the climb out of the cave", V(-12.03, -0.35, 35.95), V(-11.0, 1.6, 33.1),
            "Press F: Leon climbs up. If nothing happens, hold W and tap F. Then press N.", "ch13_climb3", pos, { spoken = "climb" })
    end
    return spot("the laser turret", V(-17.16, 1.85, 38.56), V(-17.7, 3.07, 39.1),
        "Press F. The turret turns its laser away from the path. Then press N.", "ch13_turret1", pos, { spoken = "laser turret", tip = C.LASER_TIP })
end

function C.wharf(pos)
    local up = pos.y > 4 and pos.x > -28.5 and pos.x < -19.5 and pos.z > 11 and pos.z < 21
    if idx(2) == 0 then
        if up then
            return spot("the second laser turret", V(-25.9, 4.95, 15.2), V(-26.66, 6.13, 14.73),
                "Press F. It turns away. Then press N.", "ch13_turret2", pos, { spoken = "laser turret" })
        end
        return spot("the ladder in the middle building", V(-21.6, 0.93, 17.3), V(-22.7, 2.0, 16.6),
            "Press F ONCE to climb. A second F at the top brings you down again. Then press N.", "ch13_ladderB", pos,
            { spoken = "ladder", tip = "Big fight here, soldiers and a brute. Clear them first. " .. C.LASER_TIP })
    end
    if idx(3) == 0 then
        if up then
            return spot("the ladder down", V(-22.85, 4.93, 16.7), V(-20.8, 5.5, 16.77),
                "Pick up what the enemies dropped first, or F takes that instead. Press F: Leon goes down. Then press N.", "ch13_dropB", pos, { spoken = "ladder", fname = "Ladder" })
        end
        return path("the third laser turret", C.ground(C.B_TO_T3), pos, C.LASER_TIP .. " The path goes around behind it.", "ch13_turret3",
            "Press F. It turns its laser away from the stairs. Then press N.", V(-24.42, 4.31, -1.74))
    end
    -- all three turned: round the west side, through the building, to the stairs
    local C1, C2 = C.ground(C.WEST_LOOP), C.ground(C.TO_STAIRS)
    if pos.x > -26.2 and pos.z > 11 or pos.x > -23.7 then
        return path("the stairs up", C2, pos, C.LASER_TIP, "ch13_stairs", "At the top of the stairs. Press N.")
    end
    if pos.z < 7.3 and pos.y > 1.5 then
        return path("the low ledge on the west side", C1, pos, C.LASER_TIP .. " A long way round.", "ch13_westledge",
            "HOLD W and tap F while you hold it: Leon hops down. Then press N.", V(-30.2, 3.6, 9.5))
    end
    if pos.z < 13.7 and pos.x < -29 then
        return path("the window on the west side", C.ground(C.WEST_LOOP2), pos, C.LASER_TIP, "ch13_westwindow",
            "HOLD W and tap F while you hold it: Leon climbs through the window. Then press N.", V(-35.4, 1.5, 16.0))
    end
    return path("the back door of the middle building", C.ground(C.WEST_LOOP3), pos, C.LASER_TIP, "ch13_westloop",
        "Hold W and press F: Leon goes in. Then press N.", V(-24.0, 2.2, 16.6))
end

function C.outside(pos, obj)
    if pos.x < -8 and pos.z > 34 or pos.x < -40 then
        if idx(1) == 0 or pos.x < -40 or pos.y < 1.2 and pos.z > 45 then return C.shore(pos) end
    end
    if pos.x < -16.2 and pos.y < 6.3 then return C.wharf(pos) end
    -- ---------- upper level to the gate ----------
    if pos.z > -5.5 and pos.x < 16.35 then
        if pos.y < 8 and pos.x < -12.0 and pos.z < 8 then
            return spot("the big gate at the top of the stairs", V(-12.6, 6.63, 4.0), V(-11.0, 7.5, 3.7),
                "Hold W and press F: Leon pushes through. Then press N.", "ch13_gateA", pos, { spoken = "gate" })
        end
        if pos.y < 14.5 then
            return walk("the upper level", V(6.4, 18.5, 5.0), pos, "A ladder on the way. Soldiers with shields and a rocket launcher ahead.", "ch13_upper")
        end
        return spot("the gate", V(15.0, 17.9, -4.0), V(16.2, 18.9, -4.1),
            "Hold W into it and press F. Then press N.", "ch13_gateB", pos, { spoken = "gate" })
    end
    -- ---------- the building with the monitor room ----------
    local mdoor = gm_at("gm84_719", V(31.57, 18.9, -40.73), 2)
    if pos.x < 34.6 and pos.z > -60 then
        if not C.monitor_done(mdoor) then
            if pos.y > 17 and pos.z < -38 then
                return spot("the monitor room console", V(31.7, 18.9, -42.1), V(31.57, 19.9, -40.73),
                    "Press F. It unlocks a door on the lower floor. A scene shows Ashley. Then press N.", "ch13_monitor", pos, { spoken = "console" })
            end
            -- 12/22: the bomb across the door first, from straight in front of it (4.2 m, blast 3 m)
            if not (pos.x > 20.3 and pos.z < -48) and C.door_bomb(pos) then
                return spot("the spot to shoot the tripwire bomb", V(15.8, 14.91, -54.3), V(19.95, 15.45, -54.73),
                    "Do not walk forward. Hold L and keep holding it, and press K when I say fire. The bomb blows up over there. Then press N.", "ch13_bombK", pos,
                    { spoken = "tripwire bomb", tip = "It guards the building's door. I stop you 4 meters in front of it.", shoot_spot = true })
            end
            return walk("the ladder to the upper floor", V(23.6, 18.9, -56.4), pos,
                C.door_bomb(pos) and "" or "If I warn of a tripwire bomb, stop and press N.", "ch13_ladderK")
        end
        return walk("the unlocked door", V(35.6, 14.9, -52.8), pos, (pos.y > 17 and "Down the ladder first. " or "") .. "Hold W through the door.", "ch13_door590")
    end
    -- ---------- Ashley's cell (locked) and the ladder into Utilities ----------
    if pos.x < 58 and pos.y < 15.5 then
        if not C.cell_seen and d2(pos, V(45.0, 12.1, -69.4)) > 4 and not obj:find("keycard", 1, true) then
            return spot("Ashley's cell", V(45.99, 12.13, -69.14), V(45.0, 13.2, -69.4),
                "The door needs a Level 3 Keycard, so it stays shut for now. Press N for the way on.", "ch13_cell1", pos,
                { spoken = "cell door", tip = "A brute and a soldier guard it." })
        end
        C.cell_seen = true
        return walk("the ladder in the corner, up to Utilities", V(53.4, 16.6, -75.5), pos, "Hold F at the ladder.", "ch13_utilladder")
    end
    return C.utilities(pos)
end

-- the live tripwire bomb across the monitor building's door, or nil
function C.door_bomb(pos)
    local r
    pcall(function()
        for _, b in ipairs(G.laser_bombs(pos, 90)) do
            if d2(b.pos, V(20.02, 15.5, -54.78)) < 1.5 then r = b end
        end
    end)
    return r
end

function C.monitor_done(mdoor)
    return mdoor and G.gimmick_done(mdoor.go) or false
end

function C.utilities(pos)
    -- 12/22: back in the kitchen after shopping, N led to the Merchant again
    if C.shop_told and pos.x > 70 then return facility(pos, "") end
    return walk("the Merchant room", V(85.5, 16.5, -51.2), pos,
        "Through Utilities: iron doors, a kitchen where a burning enemy falls out of a locker, then the Merchant and a typewriter.", "ch13_merch2")
end

function C.step(pos)
    if not here() then return nil end
    local oko, obj = pcall(G.objective_text)
    obj = (oko and obj and tostring(obj):lower()) or ""
    if G.has_item(L3) or G.has_item(L2) or G.has_item(L1) or C.freezer_open() or pos.x > 91.5 or pos.x > 70 and pos.y < 13 then return facility(pos, obj) end
    if pos.x > 82 and pos.y > 15 and pos.y < 18.2 and pos.z > -58.5 and pos.z < -44 then
        if not C.shop_told then
            C.shop_told = true
            say("A Merchant and a typewriter are in this room. Shift F2 walks you to the Merchant, Shift F3 to the typewriter.", false)
        end
        return facility(pos, obj)
    end
    return C.outside and C.outside(pos, obj) or nil
end

-- Runs before the other chapters' steps.
if not G.hole_step_before_ch13 then G.hole_step_before_ch13 = G.hole_step end
G.hole_step = function(pos)
    if here() then
        local ok, st = pcall((RE4Access.ch13 or C).step, pos)
        if ok and st then return st end
        if not ok then log.info("[RE4Access] ch13 step error: " .. tostring(st)) end
        return nil
    end
    return G.hole_step_before_ch13(pos)
end

-- Card readers: the game's name for all of them reads "Freezer Authentication Device".
if G.icon_owner and not G.icon_owner_before_ch13 then
    G.icon_owner_before_ch13 = G.icon_owner
    G.icon_owner = function()
        local n, go = G.icon_owner_before_ch13()
        if n and here() then
            n = n:gsub("^Freezer Authentication Device", "Card reader"):gsub("^Card Key Rewrite Device Cover", "Card machine cover"):gsub("^Card Key Rewrite Device", "Card machine")
        end
        return n, go
    end
end

RE4Access.ch13_pod_ok = function(q) if here() and q and q.y < 13 and q.x > 71 then C.wrench_carrier() end return here() and d2(q, C.POD) < 1 and not G.has_item(WRENCH) end
RE4Access.ch13 = C
log.info("[RE4Access] ch13 steps loaded")
return C
