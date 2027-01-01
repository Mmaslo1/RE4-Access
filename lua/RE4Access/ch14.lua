-- RE4 Access: Chapter 14 step by step (N). Claude PLAYED Chapter 14 live on 12/26 from the
-- cell to the chapter end; every spot comes from there (tools/ch14/notes.txt). Id 25200.
-- Our own checked paths only: no exported walking maps (user's decision 12/21).
local G = RE4Access.game
if not G then return {} end
local C = {}

local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function V(x, y, z) return { x = x, y = y, z = z } end
local function say(t, i) if RE4Access.speak then RE4Access.speak(t, i ~= false) end end
local function here() local ok, c = pcall(G.chapter) return ok and c == 25200 end
C.here = here
-- inside a box: x0..x1, z0..z1, y0..y1
local function inb(p, x0, x1, z0, z1, y0, y1)
    return p.x >= x0 and p.x <= x1 and p.z >= z0 and p.z <= z1 and p.y >= y0 and p.y <= y1
end

-- ---------------- the game's objects, looked up at most every 2 s ----------------
local gmc = { at = -10, list = {} }
local function gimmicks()
    local now = os.clock()
    if now - gmc.at < 2 then return gmc.list end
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
                    if n:find("^gm80_") or n:find("^gm84_") or n:find("^gm82_542") or not n:find("^gm") then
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
            if d < (r or 1.5) and math.abs(g.pos.y - p.y) < 3 and (not bd or d < bd) then best, bd = g, d end
        end
    end
    return best
end
C.gm_at = gm_at
local function done(g) return g and G.gimmick_done(g.go) or false end
local function comp(g, t)
    if not g then return nil end
    local ok, c = pcall(function() return g.go:call("getComponent(System.Type)", sdk.typeof(t)) end)
    return ok and c or nil
end

-- ---------------- Ashley ----------------
local function ashley()
    local r
    pcall(function()
        local c = RE4Access.ashley.partner()
        if not c then return end
        local q = c:call("get_Position")
        r = { pos = V(q.x, q.y, q.z), taken = c:get_field("<IsKidnapped>k__BackingField") == true, ctx = c }
        pcall(function() r.down = c:call("get_HitPoint"):call("get_CurrentHitPoint") <= 0 end)
    end)
    return r
end
C.ashley = ashley
local function crouched()
    local ok, c = pcall(function()
        return sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_IsCrouch")
    end)
    return ok and c == true
end

-- ---------------- step builders (same as Chapter 13) ----------------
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
    local out = { strict = true }
    for x, z in s:gmatch("(%-?[%d%.]+),(%-?[%d%.]+)") do
        local q = V(tonumber(x), y, tonumber(z))
        q.trap = true
        out[#out + 1] = q
    end
    return out
end
-- a living tripwire bomb near this place, or nil
local function bomb(p, pos)
    local r
    pcall(function()
        for _, b in ipairs(G.laser_bombs(pos, 60)) do
            if d2(b.pos, p) < 1.5 and math.abs(b.pos.y - p.y) < 2.5 then r = b end
        end
    end)
    return r
end
-- a bear trap here that is still open, or nil
function C.trap(p, pos)
    local r
    pcall(function()
        for _, t in ipairs(G.scan_things(pos, 12)) do
            if t.name == "Bear trap" and d2(t.pos, p) < 1 and G.trap_live(t.go) then r = t end
        end
    end)
    return r
end
local function once(key, text)
    C.told = C.told or {}
    if C.told[key] then return end
    C.told[key] = true
    say(text, false)
end
local SHOP = "A Merchant and a typewriter are in this room. Shift F2 walks you to the Merchant, Shift F3 to the typewriter."

function C.hp(e) local ok, h = pcall(function() return e.ctx:call("get_HitPoint"):call("get_CurrentHitPoint") end) return ok and h or 0 end
-- ---------------- the crane with the iron ball ----------------
local crc = { at = -10 }
function C.crane()
    local now = os.clock()
    if not crc.c and now - crc.at > 3 then
        crc.at = now
        for _, g in ipairs(gimmicks()) do
            local c = comp(g, "chainsaw.GmIronBallCrane")
            if c then crc.c = c break end
        end
    end
    if not crc.c then return nil end
    local r
    local ok = pcall(function()
        local c = crc.c
        -- WallHit flips true on every hit; the wall is only open from step 6 on (live 12/26)
        r = { rate = c:get_field("<CraneEnduranceRate>k__BackingField"), hit = (tonumber(c:get_field("<CurrentStep>k__BackingField")) or 0) >= 6,
            step = tonumber(c:get_field("<CurrentStep>k__BackingField")) or 0, swings = tonumber(c:get_field("_SwingCount")) or 0 }
        local rp = c:get_field("_RideonPoints"):get_elements()[1]
        r.rider = rp and rp:get_field("<Occupant>k__BackingField") ~= nil
    end)
    if not ok then crc.c = nil return nil end
    return r
end

-- live soldiers within r metres of Ashley (not the Regenerador)
function C.near_kid(pos, a, r)
    local n = 0
    if not a then return 0 end
    pcall(function() for _, e in ipairs(G.enemies(pos, 40)) do
        if tonumber(e.ctx:call("get_KindID")) ~= 200012 and C.hp(e) > 0 and math.abs(e.pos.y - a.pos.y) < 3 and d2(e.pos, a.pos) < r then n = n + 1 end
    end end)
    return n
end
function C.monster_close(pos)
    local close = false
    pcall(function() for _, e in ipairs(G.enemies(pos, 5)) do if tonumber(e.ctx:call("get_KindID")) == 200012 then close = true end end end)
    return close
end

-- the soldier on the crane: { pos, dist, key, ctx, clear } or nil
local rdc = { at = -10 }
function C.crane_rider(pos)
    local now = os.clock()
    if now - rdc.at < 0.25 then return rdc.r end
    rdc.at, rdc.r = now, nil
    if not inb(pos, 20, 62, -140, -100, 14, 24) then return nil end
    local cr = C.crane()
    if not cr or not cr.rider or cr.hit then return nil end
    pcall(function()
        local o = crc.c:get_field("_RideonPoints"):get_elements()[1]:get_field("<Occupant>k__BackingField")
        if not o or not o:call("get_HitPoint"):call("get_IsLive") then return end
        local q = o:call("get_Position")
        local e = { pos = V(q.x, q.y, q.z), dist = math.sqrt(d2(q, pos)), key = o:get_address(), ctx = o }
        local ok, clear = pcall(G.clear_shot, V(pos.x, pos.y + 1.45, pos.z), V(q.x, q.y + 1.2, q.z))
        e.clear = ok and clear and true or false
        rdc.r = e
    end)
    return rdc.r
end

-- ---------------- the steps ----------------
local LEVER1, LEVER2 = V(-14.37, 21.8, -90.22), V(-22.4, 21.8, -109.2)
local SWITCH = V(3.20, 19.30, -105.37)
local PULL = "Press F. Leon takes hold and Ashley takes the other lever. Then press F again when I say now."

function C.cells(pos)
    if pos.z > -80 and not done(gm_at("gm80_768", V(50.5, 12.1, -78.3), 1.5)) then
        local a = ashley()
        if a and (a.pos.y > pos.y + 1.5 or a.pos.z < -78.6) then
            return info("wait", pos, "Ashley is on her way to the door. I tell you when it is open.", "ch14_wait1")
        end
        return spot("the wall where you lift Ashley up", V(46.84, 12.13, -77.65), V(47.8, 13.2, -78.1),
            "When I say F ready, press F: she climbs over and opens the door from the other side, in about 15 seconds. I tell you when it is open.", "ch14_lift1", pos, { spoken = "lift Ashley up" })
    end
    if inb(pos, 56, 72, -99.6, -81, 10, 15) then once("shop1", SHOP) end
    return spot("the big gate", V(65.35, 12.1, -97.38), V(65.1, 13.2, -98.6),
        "Press F, then hold W: Leon and Ashley push through. Then press N.", "ch14_gate1", pos, { spoken = "gate" })
end

local function below_ashley(pos)
    return walk("the spot below Ashley's window", V(5.1, 16.7, -103.6), pos,
        "Run through the door you just opened. A soldier grabs her and jumps out of the window right here. Wait, hold L, and press K when I say ready. One shot frees her.", "ch14_below")
end
function C.switch_room(pos)
    local a = ashley()
    if a and a.taken then return nil end
    local held = done(gm_at("gm84_826", SWITCH, 1.5))
    if held then
        return spot("the window", V(1.6, 19.29, -106.1), V(1.6, 20.5, -103.0),
            "Ashley holds the switch, the shutter below is open. Hold W and press F: Leon jumps down. Then press N.", "ch14_window", pos, { vault = true })
    end
    return spot("the switch Ashley has to hold", V(2.84, 19.29, -105.68), V(3.2, 20.5, -105.4),
        "Do not press F. When I say ORDER or F ready, press Left Control ONCE: Ashley takes the switch. Then take two steps back with S so she can reach it. When I say she holds it, press N.",
        "ch14_switch", pos, { spoken = "switch", tip = "About 5 soldiers are in this building. Clear them first." })
end

-- 12/26 user lost her twice: the walking map took 57 m over the upper level, because it still counts the
-- latch door as shut. This is the way through that door, about 20 m (walked live 12/26).
function C.rescue(pos, a)
    if not inb(pos, -8, 18.3, -105.9, -93.5, 15.8, 18.6) then return nil end
    if not done(gm_at("gm84_529", V(16.1, 16.7, -97.2), 1.5)) then return nil end
    local north = pos.z > -97.6
    if not north and (a.pos.y < pos.y + 1.5 or d2(pos, V(5.1, 0, -103.6)) < 3) then return nil end
    return path("Ashley", P(16.7, north and "7.0,-96.0 12.0,-95.9 16.5,-96.2 16.4,-98.6 16.0,-101.0 15.7,-103.7 10.5,-104.6 5.1,-103.6"
        or "16.3,-99.0 15.7,-103.7 10.5,-104.6 5.1,-103.6"), pos, "", "ch14_rescue", "Wait here. Hold L when I say her carrier.")
end
function C.hall(pos)
    local a = ashley()
    if a and a.taken then
        local r = C.rescue(pos, a)
        if r then return r end
        if done(gm_at("gm84_529", V(16.1, 16.7, -97.2), 1.5)) then return nil end   -- she is down here: the way to her
    end
    if not done(gm_at("gm84_529", V(16.1, 16.7, -97.2), 1.5)) then
        -- 12/26 user: went down to the machine room for loot before Ashley held the switch; N led to the
        -- WRONG side of the latch door ("if you have the key"). There is no key: the switch comes first.
        if pos.z < -97.6 and not done(gm_at("gm84_826", SWITCH, 1.5)) and not done(gm_at("gm80_781", V(0.2, 16.7, -97.5), 1.5)) then
            return walk("up the stairs to the switch for Ashley", V(3.6, 19.3, -106.6), pos,
                "The door down here only opens from the other side, no key needed. Ashley has to hold a switch upstairs first.", "ch14_upswitch")
        end
        return spot("the door latch at the end of the hall", V(16.55, 16.68, -96.15), V(16.1, 17.9, -97.2),
            "Reload first. Press F. Then soldiers come for Ashley up at the switch: press N at once.", "ch14_latch", pos,
            { spoken = "door latch", tip = "Hold Shift to run." })
    end
    if a and a.pos.y > pos.y + 1.5 and d2(a.pos, pos) > 6 then
        return below_ashley(pos)
    end
    return walk("the door up the stairs", V(3.2, 21.8, -88.2), pos, "Stay close to Ashley until no enemy is left.", "ch14_door530")
end

-- the walkway over the sewage and the way through the water
function C.sewage(pos)
    if pos.y > 21.4 then
        return spot("the edge over the water", V(-2.5, 21.8, -85.2), V(-2.5, 21.5, -80.0),
            "Hold Shift and W together: Leon jumps off the edge into the water, walking does not work. Then press N.", "ch14_water", pos, { vault = true, spoken = "edge" })
    end
    if pos.x > -3.0 then
        return path("the low passage", P(20.8, "-3.3,-82.6 -4.4,-82.2"), pos, "", "ch14_low1", "Press E to crouch. Then press N.")
    end
    if pos.x > -10.6 then
        if not crouched() then return info("crouch", pos, "The passage is low. Press E to crouch, then press N.", "ch14_crouch2") end
        return path("the end of the low passage", P(20.8, "-4.4,-82.2 -5.5,-82.0 -8.0,-82.0 -10.5,-82.0 -11.6,-82.2"), pos,
            "", "ch14_low2", "Press E to stand up. Then press N.")
    end
    return spot("the ledge up", V(-11.8, 20.8, -83.4), V(-11.6, 22.0, -87.0),
        "Hold W into it and press F: Leon climbs up. Then press N.", "ch14_ledge", pos, { vault = true, spoken = "ledge", tip = crouched() and "Stand up with E." or "" })
end

function C.needles(pos)
    if not done(gm_at("gm84_808", LEVER1, 2)) and pos.z > -91.5 then
        return spot("the first needle lever", V(-12.75, 21.78, -89.7), V(-13.0, 23.0, -90.2), PULL, "ch14_needle1", pos,
            { spoken = "lever", tip = "Two people pull at the same moment here. I count you in." })
    end
    if done(gm_at("gm84_808", LEVER2, 2)) then return C.crank_room(pos) end
    return spot("the second needle lever", V(-20.9, 21.8, -108.6), V(-21.0, 23.0, -109.2), PULL, "ch14_needle2", pos,
        { spoken = "lever", tip = "Reload first. Half way a Regenerador with spikes drops out of a duct behind you. Shoot it again and again and back away with S. The levers only work while Ashley is on her feet." })
end

local POWER = V(-24.8, 21.8, -131.6)
function C.has_power()
    -- the real lever decides whenever it is loaded (after a failed try "power on" was still remembered)
    local g = gm_at("gm84_706", POWER, 1.5)
    if g then
        C.power_on = done(g)
        if not C.power_on then C.lock_solved = nil end
    end
    return C.power_on == true
end
-- how far the spiked Regenerador is (99 = none)
function C.monster(pos)
    local d = 99
    pcall(function() for _, e in ipairs(G.enemies(pos, 30)) do
        if tonumber(e.ctx:call("get_KindID")) == 200012 and C.hp(e) > 0 then d = math.min(d, e.dist) end end end)
    return d
end
-- while she is carried off and Leon is on the far side of the bridge: where to go
function C.kid_target(pos)
    local a = ashley()
    local r = a and a.taken and C.rescue(pos, a)
    if r then return r end
    if inb(pos, -26, 12, -153, -109.4, 20, 25) and not (pos.x < -3.8 and pos.z > -130.3) then
        return walk("the bridge, back to Ashley", V(1.7, 21.8, -123.2), pos, "Run, hold Shift. Then hold L and press K when I say ready.", "ch14_back")
    end
end
function C.crank_room(pos)
    local a = ashley()
    if a and a.taken then
        local t = C.kid_target(pos)
        if t and t.dist < 6 and C.monster(pos) < 14 and C.bridge_up() then
            return path("the other end of the bridge", P(21.8, "2.2,-124.9 0.7,-125.3 -1.7,-125.5 -5.2,-125.5 -6.8,-126.3"), pos, "Away from the monster. Run, Shift and W.", "ch14_cross")
        end
        if t and t.dist < 3 then
            return info("wait here", pos, "The soldier carries Ashley past on the other side of the bridge. Hold L, and press K when I say ready.", "ch14_wait2")
        end
        return t
    end
    local power = C.has_power()
    local west = pos.x < -3.8 and pos.z > -130.3
    if west then
        if power then
            return spot("the lock computer", V(-14.7, 21.8, -122.0), V(-14.0, 22.9, -121.6),
                "Press F to use it. I tell you every key.", "ch14_lock", pos,
                { spoken = "lock computer", tip = "Stay near Ashley until the soldiers are dead. Then call her off the crank with Left Control: the bridge goes down and the monster can't follow." })
        end
        if a and a.pos.x < -4.2 and d2(a.pos, V(-5.4, 21.8, -127.7)) < 2.2 and C.bridge_up() then
            return walk("the other side of the bridge", V(3.2, 21.8, -125.0), pos, "Ashley stays at the crank and holds the bridge.", "ch14_bridge")
        end
        return spot("the crank for Ashley", V(-6.0, 21.8, -128.0), V(-5.4, 22.9, -127.7),
            "When I say ORDER, press Left Control ONCE. Then step back with S. Ashley turns the crank and the bridge comes up, in about 3 seconds. Then press N.",
            "ch14_crank", pos, { spoken = "crank" })
    end
    if not power then
        return spot("the power lever", V(-24.04, 21.8, -130.94), V(-24.8, 22.9, -131.6),
            "Reload the shotgun first. Press F: the power is on. Then four soldiers go for Ashley: press N at once and run back.", "ch14_power", pos,
            { spoken = "power lever", tip = "A long way round, about 80 meters. In a heap of rubbish sleeps a Regenerador: do not shoot near it." })
    end
    if pos.x < 0.5 or pos.z < -130.3 then
        return walk("the bridge, back to Ashley", V(1.7, 21.8, -123.2), pos,
            "Run, hold Shift. Then hold L and shoot whoever carries her, at the legs.", "ch14_back")
    end
    if C.bridge_up() and C.near_kid(pos, ashley(), C.CROSS) > 0 and pos.x > 0.4 and not C.monster_close(pos) then
        return info("stay here", pos, "Soldiers are near Ashley. If they grab her, the bridge drops with you on it. Hold L and shoot from here.", "ch14_stay")
    end
    if not C.bridge_up() and C.near_kid(pos, a, 15) == 0 and not C.monster_close(pos) then
        return spot("the bridge", V(2.1, 21.8, -124.7), V(-5.4, 22.9, -125.6),
            "It comes up when Ashley turns the crank. Wait. When I say clear, hold Shift and W.", "ch14_ready", pos, { vault = true, spoken = "bridge" })
    end
    if not C.bridge_up() then
        return info("wait for the bridge", pos, "It is down until Ashley is back at the crank. Keep shooting, and step away from the monster.", "ch14_wait3")
    end
    return C.cross(pos)
end
-- 12/26 user: the bridge came up 8 s after the first pair died, the next pair was already within 12 m, so
-- "Clear" never came and the monster got him from behind. They grabbed her 5 s and 15 s after that; the way over takes about 3 s.
C.CROSS = 6
function C.cross(pos)
    return path("Ashley at the crank", P(21.8, "2.2,-124.9 0.7,-125.3 -1.7,-125.5 -5.2,-125.5 -6.8,-126.3"), pos, "Over the bridge. Two more soldiers come from behind her.", "ch14_cross")
end
-- the bridge plate: ground under its middle
function C.bridge_up()
    local ok, h = pcall(RE4Access.route.cast, -1.7, 23.3, -125.5, -1.7, 20.9, -125.5)
    return ok and h ~= nil
end

-- 12/26 user: "run back, but where, how far?" His walking reports (F3) are off, so this run counts
-- down by itself, and a route that ended on the way starts again.
function C.pow_run(now, pos)
    local w = C.w
    if not C.pow_at then return end
    local on_way = inb(pos, -26, 12, -153, -109.4, 20, 25) and not inb(pos, -0.5, 8, -130.3, -120, 20, 24) and not (pos.x < -3.8 and pos.z > -130.3)
    if not C.has_power() or C.lock_solved or not on_way or now - C.pow_at > 120 then C.pow_at, w.run_mark, w.run_off = nil, nil, nil return end
    local R = RE4Access.route
    if not R then return end
    if not R.active() then
        w.run_off = w.run_off or now
        if now - w.run_off > 1.5 and not RE4Access.is_down(0x4C) then
            w.run_off = now
            local t = C.kid_target(pos)
            if t then
                RE4Access.speak_hold = true
                pcall(G.select, t) pcall(R.go, t)
                RE4Access.speak_hold = nil
            end
        end
        return
    end
    w.run_off = nil
    if not (R.name() or ""):find("the bridge, back", 1, true) then return end
    local left = R.left(pos)
    if not left then return end
    for _, m in ipairs({ 20, 40, 60 }) do
        if left <= m then
            if m < (w.run_mark or 80) then w.run_mark = m say("Bridge in " .. m .. " meters.", false) end
            return
        end
    end
end

-- 1/1/2027: what the crane itself reports after a game restart is not known: N could have sent him back to it with the wall
-- already broken. So it is written down, and forgotten where the crane still lies ahead (platform, or the fight runs).
local WALL_FILE = "REAccess_ch14wall.txt"
function C.wall_mark(v)
    if v == nil then
        if C.wall_kept == nil then
            local ok, t = pcall(fs.read, WALL_FILE)
            C.wall_kept = ok and t == "1" or false
        end
        return C.wall_kept
    end
    if C.wall_mark() ~= v then C.wall_kept = v pcall(fs.write, WALL_FILE, v and "1" or "0") end
end
-- is the wall behind the crane open?
function C.wall_state(cr, obj)
    if obj:find("protect ashley", 1, true) then C.wall_mark(false) C.wall_open = nil return false end
    if cr and cr.hit then C.wall_open = true C.wall_mark(true)
    elseif C.wall_mark() then C.wall_open = true
    elseif cr then C.wall_open = nil end
    return C.wall_open == true
end

function C.crane_yard(pos, obj)
    local a = ashley()
    if a and a.taken then return nil end
    if a and a.pos.y > pos.y + 2.5 and a.pos.x < 26 then
        return spot("the place to catch Ashley", V(24.3, 16.4, -119.3), V(23.0, 17.6, -119.8),
            "Press F: she jumps and Leon catches her. Then press N.", "ch14_catch", pos, { spoken = "catch Ashley" })
    end
    local cr = C.crane()
    if obj:find("protect ashley", 1, true) then
        local rd = C.crane_rider(pos)
        if rd and (not rd.clear or rd.dist > 12) then
            return walk("the soldier on the crane", V(rd.pos.x, pos.y, rd.pos.z), pos, "Go closer, then hold L. He damages the crane.", "ch14_rider")
        end
        return info("protect Ashley in the crane", pos,
            "She swings the iron ball at the wall, about 4 minutes. Stay near the crane and shoot who comes. When I say enemy on the crane, shoot that one first: only then does the crane get damaged.", "ch14_siege")
    end
    if C.wall_state(cr, obj) then
        if a and (d2(a.pos, pos) > 7 or a.pos.y > pos.y + 0.5 and a.pos.z > -120) then
            return walk("the crane, to fetch Ashley", V(a.pos.x, pos.y, a.pos.z), pos, "She climbs out when you are close.", "ch14_fetch")
        end
        return C.lift(pos)
    end
    return spot("the crane", V(49.4, 16.4, -114.9), V(50.5, 17.8, -113.7),
        "Reload everything first. Press F: Ashley gets in, and soldiers attack. Then press N.", "ch14_crane", pos,
        { spoken = "crane", tip = "The way to the lift is behind a cracked wall." })
end

function C.lift(pos)
    if inb(pos, 48.0, 52, -140, -133.6, 10, 40) then
        return spot("the lift button on the platform", V(48.5, 16.4, -135.8), V(47.6, 17.2, -135.8),
            "Press F. The lift goes up. You can't come back down here. I tell you when you are at the top.", "ch14_liftdesk", pos, { spoken = "lift button" })
    end
    local ok, h = pcall(RE4Access.route.cast, 49.8, 17.6, -135.6, 49.8, 15.4, -135.6)
    if ok and h then
        return walk("the lift", V(49.6, 16.4, -135.2), pos, "Walk in.", "ch14_liftin")
    end
    return spot("the lift button", V(47.2, 16.4, -132.9), V(47.8, 17.5, -133.6),
        "Press F. The lift takes about 15 seconds. When I say it is here, press N.", "ch14_liftcall", pos, { spoken = "lift button" })
end

function C.top(pos, obj)
    if pos.z > -160.2 and pos.x < 60 then
        -- the hut: its window has a low sill, F jumps through (live 12/26)
        if pos.x > 48.72 and pos.z < -156.8 and pos.x < 52.65 then
            return spot("the window of the hut", V(49.5, pos.y, -157.6), V(48.0, pos.y + 1.1, -157.6),
                "Hold W. When I say Vault Over, press F. Then press N.", "ch14_hutwin", pos, { vault = true, spoken = "window" })
        end
        if pos.x > 48.72 or pos.z > -156.5 then
            -- 12/26 user: turned on the spot between the crates, back to a point he had passed. The gap is
            -- measured with rays: z -156.1..-157.5 at x 53.3, -156.6..-159.6 at x 52.3, -156.8..-158.1 at x 51-50
            local last = pos.x < 54.2 and pos.z < -156.2
            return path("the window of the hut", P(pos.y, last and "52.4,-157.35 51.2,-157.45" or "49.2,-147.5 49.8,-151.0 52.8,-152.8 54.7,-154.0 54.7,-155.6 53.6,-156.8 52.4,-157.35 51.2,-157.45"), pos, "Around the hut.", "ch14_gate2p")
        end
        return spot("the gate to the storeroom", V(45.6, pos.y, -159.5), V(45.5, pos.y + 1.1, -160.7),
            "Press F, or hold W into it. Then press N.", "ch14_gate2", pos, { spoken = "gate" })
    end
    if not obj:find("go after ashley", 1, true) and pos.x < 72 then
        return spot("the big block of amber under a sheet", V(64.3, pos.y, -166.1), V(65.4, pos.y + 1.1, -166.4),
            "Press F. A long scene plays, about two and a half minutes. Then press N.", "ch14_amber", pos, { spoken = "amber" })
    end
    if pos.x < 84 then
        return walk("the way out through the tunnel", V(86.7, 23.0, -142.5), pos, "Ashley is gone, you are alone now. Four soldiers in a camp at the end.", "ch14_tunnel")
    end
    if pos.x > 114 then once("shop3", "The last Merchant before the big fight, and a typewriter. Buy ammo and healing, and save. Shift F2 walks you to the Merchant, Shift F3 to the typewriter. Then press N.") C.shop3 = true end
    if not C.shop3 and pos.x < 118 then
        return walk("the last Merchant", V(123.5, 23.7, -130.6), pos, "Through the soldiers' camp.", "ch14_merch3")
    end
    return spot("the drop into the ruins", V(138.8, pos.y > 21.5 and pos.y or 22.5, -136.9), V(143.0, 20.0, -138.6),
        "Hold W. When I say Drop Down, press F. There is no way back to the Merchant. Then press N.", "ch14_drop1", pos, { vault = true, spoken = "drop" })
end

-- ---------------- Krauser ----------------
local FIGHT = "Shoot from close, 2 to 5 meters. Press E when I say Evade, Space when I say Lunge, and tap F when I say Break free."
local function krauser_visible(pos, r)
    local b
    pcall(function() for _, e in ipairs(G.enemies(pos, r or 40)) do
        if e.ctx:get_type_definition():get_name():find("^Ch1b7") and (not b or e.dist < b.dist) then b = e end end end)
    return b
end
local function k_hp(e) local ok, h = pcall(function() return e.ctx:call("get_HitPoint"):call("get_CurrentHitPoint") end) return ok and h or 0 end
local BOMB1, BOMB2 = V(161.0, 14.5, -189.0), V(156.7, 10.2, -177.5)

function C.ruins(pos, obj)
    -- upper wall, before the talk with Krauser
    if inb(pos, 126, 150, -157.4, -136, 17, 24) and pos.y > 16.5 and pos.z > -157.4 and pos.x > 139.2 or inb(pos, 139, 150, -157.4, -136, 16.5, 21) then
        return spot("the edge", V(145.5, 18.5, -157.0), V(145.5, 18.0, -161.0),
            "Press F: Leon drops down. Then Krauser is there, a scene of a minute and a half. Then the first fight.", "ch14_edge1", pos, { vault = true, spoken = "edge" })
    end
    -- ---------- west part: first round, then the crank ----------
    if pos.x < 151.4 and pos.z < -157 and pos.y > 13 then
        local gate = gm_at("gm80_", V(147.6, 15.2, -188.8), 1.6)
        local k = krauser_visible(pos, 30)
        if k and k_hp(k) > 0 and not done(gate) then
            return info("fight Krauser", pos, FIGHT .. " After some hits he runs off. Then press N.", "ch14_k1")
        end
        if not done(gate) then
            return spot("the crank", V(139.1, 18.5, -172.6), V(140.1, 19.6, -173.4),
                "HOLD F for about 10 seconds, until the wheel stops. Then press N.", "ch14_crank2", pos, { spoken = "crank" })
        end
        return walk("the open gate", V(152.6, 14.4, -188.0), pos, "", "ch14_gate3")
    end
    -- ---------- the hall with the first bomb ----------
    if inb(pos, 151.3, 162.4, -194.5, -181.9, 12.3, 15.6) then
        local b = bomb(BOMB1, pos)
        if b then
            return spot("the spot to shoot the first tripwire bomb", V(155.9, 13.2, -193.1), V(b.pos.x, b.pos.y, b.pos.z),
                "Hold L and keep holding it, and press K when I say fire. Then press N.", "ch14_bomb1", pos, { spoken = "tripwire bomb", shoot_spot = true })
        end
        return spot("the edge down to the cellar", V(159.8, 13.2, -182.4), V(160.0, 12.0, -178.5),
            "Press F: Leon drops down. Then press N.", "ch14_edge2", pos, { vault = true, spoken = "edge" })
    end
    -- ---------- the cellar with beams, bear traps and turrets ----------
    if pos.y < 12.4 and pos.z < -160 then
        if pos.x > 155.5 and pos.z < -171.3 and pos.x < 163 then
            local b = bomb(BOMB2, pos)
            if b then
                return spot("the spot to shoot the second tripwire bomb", V(160.1, 9.3, -175.4), V(b.pos.x, b.pos.y, b.pos.z),
                    "Hold L and keep holding it, and press K when I say fire. Then press N.", "ch14_bomb2", pos, { spoken = "tripwire bomb", shoot_spot = true })
            end
        end
        if pos.x < 162.4 and pos.z < -171.4 and not (pos.x < 153.5 and pos.z > -178.5) then
            return path("the narrow passage", P(9.3, "159.0,-175.9 157.0,-176.0 154.5,-176.5 154.1,-179.9 151.4,-180.0 150.8,-177.6"), pos,
                "A bear trap lies further on, and then laser beams.", "ch14_low3")
        end
        -- 12/26: a pillar leaves only 1.2 m there and the trap lies in the middle of it: shoot it
        local tr = pos.x < 153.5 and pos.z < -172.5 and C.trap(V(150.5, 9.3, -173.3), pos)
        if tr then
            return spot("the spot to shoot the bear trap", V(150.6, 9.3, -176.6), V(tr.pos.x, tr.pos.y + 0.15, tr.pos.z),
                "Hold L and keep holding it, and press K when I say fire. Then press N.", "ch14_trap1", pos, { spoken = "bear trap", shoot_spot = true })
        end
        if pos.x < 162.6 then
            if not crouched() then
                return info("crouch", pos, "Laser beams ahead, at chest height. Press E to crouch, then press N. Stay crouched until I say you are past them.", "ch14_crouch3")
            end
            return path("the way under the laser beams", P(9.3, "150.6,-176.4 150.5,-174.4 150.5,-172.4 150.6,-170.6 150.6,-169.3 150.6,-168.1 153.0,-167.8 157.4,-167.5 160.1,-166.8 162.0,-166.4 163.8,-165.8"), pos,
                "Stay crouched the whole way.", "ch14_beams",
                "Past the beams. Press E to stand up. Then press N.")
        end
        local t2 = C.trap(V(173.4, 9.3, -166.2), pos)
        if t2 then
            return spot("the spot to shoot the second bear trap", V(169.8, 9.3, -166.0), V(t2.pos.x, t2.pos.y + 0.15, t2.pos.z),
                "Hold L and keep holding it, and press K when I say fire. Then press N.", "ch14_trap2", pos,
                { spoken = "bear trap", shoot_spot = true, tip = crouched() and "Stand up with E, you are past the beams." or "" })
        end
        return walk("the top of the ramp", V(164.9, 13.3, -187.4), pos, "", "ch14_ramp")
    end
    -- ---------- ramp, stairs, courtyard ----------
    if pos.z < -158.6 and pos.y < 18.1 and not (pos.x > 169.5 and pos.z > -164.5) then
        if pos.y < 16.2 then return walk("the courtyard", V(160.5, 16.5, -204.0), pos, "Up the stairs.", "ch14_court") end
        return walk("the door across the courtyard", V(160.2, 18.5, -157.9), pos,
            "Krauser shoots arrows at you from above. Run, hold Shift, and do not stop.", "ch14_courtdoor")
    end
    if inb(pos, 158, 162.5, -158.7, -146.6, 17.9, 21.5) then
        return walk("the round yard", V(160.0, 20.5, -144.6), pos, "Reload everything first. The gate closes behind you and Krauser comes, with a lot of health. Stay near the gate: laser beams on the right.", "ch14_arena")
    end
    if pos.y > 19.8 and pos.y < 25 and pos.z > -147 then
        local k = krauser_visible(pos, 40)
        if k and k_hp(k) <= 1 then
            return walk("Krauser, he is on his knees", V(k.pos.x, k.pos.y, k.pos.z), pos, "Go right up to him and press F.", "ch14_kneel")
        end
        return info("fight Krauser", pos, FIGHT .. " Stay near the gate you came through, and don't touch the laser beams.", "ch14_k3")
    end
    -- ---------- the dark cellar after the fall ----------
    if pos.y > 12.4 and pos.y < 14.6 and pos.z > -146.6 then return C.dark(pos) end
    -- ---------- outside, the ladder up the tower ----------
    if pos.y < 24 then
        return spot("the ladder up the tower", V(173.95, 15.5, -161.5), V(174.1, 16.8, -162.3),
            "Press F: Leon climbs up, 10 meters. A scene plays and the last fight against Krauser starts at once: press E when I say Evade.", "ch14_ladder", pos,
            { spoken = "ladder", fname = "Ladder", tip = "Two crates and a Red Herb are here on the left. Reload everything first." })
    end
    -- ---------- the tower ----------
    if not obj:find("go after ashley", 1, true) then
        return info("the last fight against Krauser", pos, "He has a blade for an arm now and a lot of health. " .. FIGHT, "ch14_boss")
    end
    return walk("the door into the tower", V(181.2, 28.5, -187.0), pos, "Over the wooden bridge. That ends Chapter 14.", "ch14_end")
end

function C.dark(pos)
    if pos.z < -143.4 and pos.x > 171.5 or inb(pos, 171, 177, -147, -134, 12, 15) and pos.z < -133.9 then
        return walk("the way out", V(173.8, 13.3, -151.4), pos, "Krauser comes from behind. Press E when I say Evade, and keep going.", "ch14_out")
    end
    -- south-east room: over the broken wall
    if pos.z > -135.2 and pos.x > 165.3 then
        return spot("the broken wall", V(172.4, 13.3, -132.7), V(172.5, 14.3, -139.0),
            "Press F: Leon climbs over it. Krauser jumps down right behind you: press E when I say Evade. Then press N. If F does nothing, press N once and then F again.", "ch14_vault", pos,
            { vault = true, spoken = "climb over the wall", tip = crouched() and "Stand up with E." or "" })
    end
    -- the low gap itself (walked crouched)
    if d2(pos, V(168.2, 13.3, -138.4)) < 1.7 or pos.x > 166 and pos.z > -137.8 then
        if not crouched() then return info("crouch", pos, "The gap is low. Press E to crouch, then press N.", "ch14_crouch4") end
        return path("the other side of the low gap", P(13.3, "168.05,-138.3 168.0,-137.3 168.0,-136.4 167.7,-135.0 167.0,-132.8 167.3,-130.6"), pos,
            "", "ch14_gap2", "Press E to stand up. Then press N.")
    end
    -- all the way round from where Leon fell. 12/26: the pillar at (167,-144) that Krauser may
    -- smash does not block the way (walked past it while it stood).
    -- 12/26 user stuck here: the old point (168.5,-142.5) was inside the wall, the new ones are measured with rays
    if pos.x > 167 and pos.z > -145.2 then
        return path("the low gap in the wall", P(13.3, pos.z > -142.8 and "168.1,-140.5 168.2,-138.7" or "167.7,-142.5 168.1,-140.5 168.2,-138.7"), pos,
            "", "ch14_gap1", crouched() and "Press N." or "Press E to crouch. Then press N.")
    end
    return path("the low gap in the wall", P(13.3, "163.2,-137.8 162.3,-136.1 162.2,-132.2 160.9,-130.6 158.6,-130.9 158.6,-134.0 158.8,-139.6 158.8,-143.0 160.3,-144.7 163.2,-144.2 164.0,-145.0 166.0,-145.0 167.7,-144.6 167.7,-142.5 168.1,-140.5 168.2,-138.7"), pos,
        "It is dark, and Krauser is above you. He strikes down through the ceiling: tap A or D when I say Lunge.", "ch14_gap1", "Press E to crouch. Then press N.")
end

function C.step(pos)
    if not here() then return nil end
    local oko, obj = pcall(G.objective_text)
    obj = (oko and obj and tostring(obj):lower()) or ""
    if pos.x > 126 and not (pos.x < 141 and pos.y > 20.8) then return C.ruins(pos, obj) end
    if pos.x > 30 and pos.z < -147 or pos.x > 72 then return C.top(pos, obj) end
    -- on the slanted lift while it moves (a second F would send it down again)
    if inb(pos, 45.5, 53.5, -147, -135.6, 16.7, 40) then
        if C.lift_moving or pos.y < 25 then
            return info("wait", pos, "The lift is moving. Don't press F. I tell you when you are at the top.", "ch14_liftmove")
        end
        return C.top(pos, obj)
    end
    -- the cargo yard with the crane (y 16.4), not the stairs up from the depot
    if inb(pos, 21.9, 59.2, -140, -101, 14.9, 19.5) and not (pos.x < 32 and pos.z > -109 and not (C.wall_open or C.wall_mark())) then return C.crane_yard(pos, obj) end
    if inb(pos, 13.0, 24, -126, -114.5, 20, 24) then
        C.wall_mark(false) C.wall_open = nil
        once("shop2", SHOP)
        return spot("the open edge", V(21.5, 21.4, -119.7), V(25.0, 21.0, -119.4),
            "Hold W. When I say Drop Down, press F. Then press N.", "ch14_drop2", pos, { vault = true, spoken = "edge" })
    end
    if inb(pos, -12.7, 13.2, -122.0, -116.2, 20.5, 24) then
        return walk("the Merchant room", V(17.3, 21.8, -121.3), pos, "A low passage first: press E to crouch and hold W. Three enemies come from behind. Run.", "ch14_merch2")
    end
    if pos.y > 20 and pos.x < 12 and pos.z < -109.5 then
        if inb(pos, -24, -3.8, -130.3, -109, 20, 24) and C.lock_open() then
            return walk("the Merchant room", V(17.3, 21.8, -121.3), pos, "Through the door the computer opened. A low passage behind it: press E to crouch and hold W. Three enemies come from behind. Run.", "ch14_merch2")
        end
        return C.crank_room(pos)
    end
    if pos.y > 21.4 and pos.x < -10 and pos.z < -83.6 and not (pos.z < -92.5 and pos.x > -10.5) then return C.needles(pos) end
    if inb(pos, -13, 6, -87.7, -78, 19.9, 24) then return C.sewage(pos) end
    if inb(pos, -10.5, 6, -98.5, -87.6, 18, 24) then
        return spot("the door to the sewage", V(3.2, 21.8, -88.2), V(3.2, 22.9, -87.0),
            "Hold W into it. Then press N.", "ch14_door530b", pos, { spoken = "door" })
    end
    if inb(pos, -3.5, 15, -110.5, -103.2, 18.4, 21.5) then return C.switch_room(pos) end
    if inb(pos, -8, 18.3, -105.9, -93.5, 15.8, 18.6) then return C.hall(pos) end
    if pos.z < -98.2 and not (pos.z > -99 and pos.x < 60) then
        if pos.x > 59.4 and pos.y > 12.3 then
            if d2(pos, V(60.5, 16.4, -121.8)) < 9 and pos.y > 15 or pos.z > -119 then
                return spot("the ladder down to the cargo depot", V(60.5, 16.4, -121.8), V(59.6, 15.8, -121.8),
                    "Press F to climb down. Ashley follows. Then press N.", "ch14_ladder1", pos, { spoken = "ladder", fname = "Ladder" })
            end
        end
        return walk("the building across the depot", V(3.6, 19.3, -106.6), pos, "About 5 soldiers in the depot, 5 more at the far end. Clear them as you go.", "ch14_depot")
    end
    return C.cells(pos)
end
function C.lock_open()
    local g = gm_at("gm84_608", V(-14.0, 21.8, -121.6), 2)
    return done(g) or C.lock_solved == true
end

-- Runs before the other chapters' steps.
if not G.hole_step_before_ch14 then G.hole_step_before_ch14 = G.hole_step end
G.hole_step = function(pos)
    if here() then
        local M = RE4Access.ch14 or C
        local ok, st = pcall(M.step, pos)
        M.low = ok and st and st.key == "ch14_gap2" and "gap" or ok and st and (st.key == "ch14_beams" or st.key == "ch14_low2") and "low" or nil
        if ok and st then return st end
        if not ok then log.info("[RE4Access] ch14 step error: " .. tostring(st)) end
        return nil
    end
    return G.hole_step_before_ch14(pos)
end

-- The game's own names for these say nothing useful.
C.RENAME = { ["Coop Move Up"] = "lift Ashley up", ["Princess Catch Force3"] = "catch Ashley", ["Mobile Crane Door"] = "crane", ["Iron Ball Crane"] = "crane",
    ["Lever Keep"] = "switch Ashley has to hold", ["Garbage Dump Scaffold"] = "crank for Ashley", ["Garbage Dump Handle"] = "crank for Ashley", ["Timing Shutter Lever2"] = "needle lever", ["Unlock Puzzle"] = "lock computer", ["Lift Panel"] = "lift button" }
-- the same for names that don't come from the picture on the screen
G.owner_rename = function(n)
    return here() and (RE4Access.ch14 or C).RENAME[n] or nil
end
if G.icon_owner and not G.icon_owner_before_ch14 then
    G.icon_owner_before_ch14 = G.icon_owner
    G.icon_owner = function()
        local n, go = G.icon_owner_before_ch14()
        if n and here() then n = (RE4Access.ch14 or C).RENAME[n] or n end
        return n, go
    end
end

-- ---------------- things to say while playing ----------------
local w = { at = 0 }
C.w = w
-- Needle levers (chainsaw.GmTimingShutterGauge): Leon's needle runs up and down; the second F
-- counts while it is within 0.3 of the middle. Measured 12/26: the game takes the needle's place
-- 0.45 s after the key (lever animation) + 0.3 s reaction = said 0.75 s before the middle; that
-- fits every difficulty (needle 0.42 to 1.44 per second).
function C.needle(now, pos)
    if not (pos.y > 20 and pos.x < -10 and pos.z < -83 and pos.z > -112) then w.nd, C.holding = nil, nil return end
    if not w.ng or now - (w.ngat or -10) > 2 then
        w.ngat = now
        local best, bd
        for _, g in ipairs(gimmicks()) do
            if g.name:find("gm84_808", 1, true) then
                local d = d2(g.pos, pos)
                if d < 3 and (not bd or d < bd) then best, bd = g, d end
            end
        end
        w.ng = best and { g = best, c = comp(best, "chainsaw.GmTimingShutterGauge") } or nil
    end
    local n = w.ng
    if not n or not n.c or done(n.g) then w.nd, C.holding = nil, nil return end
    local mine
    pcall(function()
        for i = 0, 1 do if n.c:call("isPlayerLever", i) then mine = i end end
    end)
    if not mine then w.nd, C.holding = nil, nil return end
    if not C.holding then C.holding = true say("You have the lever. Wait.", true) end
    local x
    pcall(function() x = n.c:get_field("_ArrowInfo"):get_elements()[mine + 1]:get_field("JointPtr"):call("get_LocalPosition").x end)
    if not x then return end
    local s = w.nd
    if not s then w.nd = { x = x, t = now, armed = true, moved = false } return end
    local dt = now - s.t
    if dt < 0.03 then return end
    local v = (x - s.x) / dt
    s.x, s.t = x, now
    if math.abs(v) < 0.05 then return end
    if not s.moved then
        s.moved = true
        say("Get ready.", true)
    end
    local half = 0.3
    pcall(function() half = (tonumber(n.c:get_field("_CorrectAreaSize")) or 0.6) / 2 end)
    local toward = x * v < 0
    if not toward and math.abs(x) > half + 0.15 then s.armed = true end
    if s.armed and toward and math.abs(x) / math.abs(v) <= 0.75 and math.abs(x) / math.abs(v) > 0.3 then
        s.armed = false
        say("Now, F!", true)
    end
end

function C.watch(now)
    if not here() then return end
    local pos = G.player_pos()
    if not pos or (G.is_paused and G.is_paused()) then return end
    C.needle(now, pos)
    if RE4Access.is_down(0x11) then C.ctrl_at = C.ctrl_down and C.ctrl_at or now C.ctrl_down = true else C.ctrl_down = nil end
    if now - w.at < 0.25 then return end
    w.at = now
    -- a path that only works crouched, and W is held while he stands (12/26: one press of E was lost)
    if C.low and RE4Access.is_down(0x57) and RE4Access.route and RE4Access.route.active() then
        if crouched() then w.stand_at = nil
        else
            w.stand_at = w.stand_at or now
            if now - w.stand_at > 0.6 and now - (w.stand_said or -20) > 4 then
                w.stand_said = now
                say(C.low == "gap" and "You are standing. Press E to crouch, then hold W." or "Stop. You are standing. Let go of W and press E to crouch, then hold W.", true)
            end
        end
    else w.stand_at = nil end
    -- Ashley on the ground: nothing works until Leon helps her up
    local a = pos.x < 75 and ashley() or nil
    if a and a.down and not a.taken then
        if now - (w.down_at or -20) > 7 and (w.down_n or 0) < 3 then
            w.down_at, w.down_n = now, (w.down_n or 0) + 1
            say("Ashley is down, " .. G.describe_position(a.pos, pos, G.facing()) .. ". Go to her and press Left Control.", true)
        end
    elseif w.down_at then w.down_at, w.down_n = nil, nil end
    -- the cell door she opens
    if pos.y < 14 and pos.z > -80 and pos.x < 56 then
        local g = done(gm_at("gm80_768", V(50.5, 12.1, -78.3), 1.5))
        if g and w.cell == false then say("Ashley opened the door. Press N.", false) end
        w.cell = g
    else w.cell = nil end
    -- she holds the switch / turns the crank
    if inb(pos, -3.5, 15, -110.5, -103.2, 18.4, 21.5) then
        local h = done(gm_at("gm84_826", SWITCH, 1.5))
        if h and w.held == false then say("Ashley holds the switch. Press N.", false) end
        w.held = h
    else w.held = nil end
    if inb(pos, -12, -3.5, -130.4, -122, 20, 24) then
        local up = C.bridge_up()
        if up and w.bridge == false then say("The bridge is up. Press N.", false) end
        w.bridge = up
    else w.bridge = nil end
    if pos.y > 20 and pos.x < -19 and pos.z < -129.5 and pos.z > -134 then
        local on = C.has_power()
        -- 12/26 user lost her twice: he stayed at the lever and shot. The run starts by itself now, no N.
        if on and w.pow == false then
            C.pow_at = now
            RE4Access.speak_hold = true
            local t = C.kid_target(pos)
            if t then pcall(G.select, t) pcall(RE4Access.route.go, t) end
            RE4Access.speak_hold = nil
            say("Run! Shift and W. 80 meters back to the bridge, I steer you. Don't shoot.", true)
        end
        w.pow = on
    else w.pow = nil end
    C.pow_run(now, pos)
    -- the first two soldiers are down: over the bridge at once, before the monster and the next two come
    if inb(pos, 0.5, 8, -130.3, -120, 20, 24) and C.has_power() and a and not a.taken and not a.down and C.bridge_up() then
        -- the bridge drops the moment she is grabbed, with Leon on it: only cross if nobody can reach her
        local n = C.near_kid(pos, a, C.CROSS)
        w.clear = n == 0 and (w.clear or 0) + 1 or 0
        if w.clear >= 1 and now - (w.clear_said or -20) > 8 then
            -- the next pair comes about 10 s after the first one died: no time for N, the way starts by itself
            w.clear_said = now
            pcall(RE4Access.route.go, C.cross(pos))
            say("Clear! Let go of L. Hold Shift and W now, over the bridge to Ashley.", true)
        elseif n > 0 and now - (w.stay_said or -30) > 15 then
            w.stay_said = now
            say("More soldiers near Ashley. Stay off the bridge. Hold L and shoot from here.", true)
        end
    else
        w.clear = 0
        -- both soldiers of a pair dead, the bridge still down
        if inb(pos, 0.5, 8, -130.3, -120, 20, 24) and C.has_power() and a and not a.taken and not a.down and not C.bridge_up() then
            if C.near_kid(pos, a, 25) > 0 then w.pair = true
            elseif w.pair then
                w.pair = nil
                say("Both are down. Press N and wait at the bridge. When I say clear, run over.", true)
            end
        end
    end
    -- the monster behind him while he shoots over the bridge (it needs about 35 s from the lever)
    if inb(pos, 0.5, 8, -130.3, -120, 20, 24) and C.has_power() then
        if C.monster(pos) < 12 and now - (w.mon or -20) > 8 then
            w.mon = now
            say(C.bridge_up() and C.near_kid(pos, ashley(), C.CROSS) == 0 and "The Regenerador is close behind you. Press N and run over the bridge." or "The Regenerador is close behind you. Shoot it and step back.", true)
        end
    end
    -- the crane
    if inb(pos, 20, 62, -140, -100, 14, 24) then
        local cr = C.crane()
        if cr and cr.step then
            if cr.rider and not cr.hit then
                if now - (w.ride_at or -20) > 5 then
                    w.ride_at = now
                    local rd = C.crane_rider(pos)
                    if rd then
                        say("Enemy on the crane! " .. G.describe_position(rd.pos, pos, G.facing()) .. ". " .. (rd.clear and rd.dist < 20 and "Hold L, shoot that one." or "Press N, then hold W."), true)
                    end
                end
            end
            local pc = math.floor((cr.rate or 1) * 100 + 0.5)
            for _, m in ipairs({ 75, 50, 25, 10 }) do
                if pc <= m and (w.crane or 100) > m then say("Crane health " .. pc .. " percent.", false) break end
            end
            w.crane = pc
            if cr.hit and w.hit == false then C.wall_open = true C.wall_mark(true) say("The wall is broken. When the soldiers are dead, press N.", false) end
            w.hit = cr.hit
        end
    else w.crane, w.hit = nil, nil end
    -- the slanted lift: moving, then stopped at the top
    if inb(pos, 45.5, 53.5, -152, -134, 16.9, 40) then
        -- compared once a second: it climbs about 0.4 m a second, floor bumps are 2 cm
        if not w.lift_t or now - w.lift_t >= 1 then
            local dy = w.lift_y and pos.y - w.lift_y or 0
            if math.abs(dy) > 0.12 then w.lift_up = now
            elseif w.lift_up and pos.y > 25 then w.lift_up = nil say("You are at the top. Press N.", true)
            elseif w.lift_up and now - w.lift_up > 2.5 then w.lift_up = nil end
            w.lift_y, w.lift_t = pos.y, now
        end
    else w.lift_y, w.lift_up, w.lift_t = nil, nil, nil end
    C.lift_moving = w.lift_up ~= nil
    -- the crank in the ruins
    if d2(pos, V(139.1, 18.5, -172.6)) < 2 and pos.y > 17 then
        local g = done(gm_at("gm80_", V(147.6, 15.2, -188.8), 1.6))
        if g and w.gate == false then say("The gate is opening. Keep holding F about 8 more seconds. Then press N.", true) end
        w.gate = g
    else w.gate = nil end
    -- Krauser on his knees at the end of the third round
    if pos.x > 150 and pos.y > 19.8 and pos.y < 25 and pos.z > -147 then
        local k = krauser_visible(pos, 30)
        if k and k_hp(k) == 1 then
            if now - (w.kneel or -20) > 6 then w.kneel = now say("Krauser is on his knees, " .. G.describe_position(k.pos, pos, G.facing()) .. ". Go to him and press F.", true) end
        end
    end
end
-- ---------------- short speech around the switch and the latch (12/26 user: "way too much speech") ----------------
local heard, wds = {}, {}
local function again(key, sec)   -- true = said less than sec seconds ago
    local now = os.clock()
    if wds[key] and now - wds[key] < sec then return true end
    wds[key] = now
    return false
end
local ZONE_DROP = { "^Slow down, let go", "^Entered Building", "^Left Building", "in a bird's nest, .*Shoot the nest", "^Through", "^Down a level", "^Up a level",
    "meters to go$", "^Route %d+", "^Window here", "^Locked door", "^No F yet", "^Dropped: ", "^Gun up$", "^Gun down$", "^No enemy in sight", "^Not ready", "^Arrived at" }
local FIGHT_OFF = { "^Hit$", "^%d+ left$", "^Reloaded", "^%d+ enem", "^Enemy, %d+ meters", "^F ready: .*pick it up", "^F is on the", "^F stays on the", "^Grenade now", "^Flash now", "^Blocked" }
local RESCUE_OFF = { "^Locked$", "^Locked, ", "^Enemy down", "^Picked up", "^Got %d+", "here%. Press F to pick up$", "^F ready: " }
-- the run back from the power lever and the fight at the bridge
local GUN = { "^Locked", "^Not ready", "^Don't shoot, the shotgun", "^Another soldier in your", "^Ready%. K", "^Her carrier" }
function C.power_words(text, pos)
    if text:find("^Stop here.*The power lever") or text:find("^The power lever is in front") then 
        return again("lever", 20) and "Stop. Press F, then run." or "Stop. Reload the shotgun. Press F once. Then hold Shift and W at once: I steer you 80 meters back to the bridge, the way you came. It takes about 25 seconds. Don't shoot on the way."
    end
    if text:find("^Next: the power lever") then return text end
    if not C.power_on or C.lock_solved then return text end
    if text:find("^Run!") then return text end
    if text:find("^Next: the bridge, back") then return "Run back to the bridge. Shift and W, I steer you." end
    local east = inb(pos, -0.5, 8, -130.3, -120, 20, 24)
    local west = pos.x < -3.8 and pos.x > -14 and pos.z > -130.3
    if text:find("^Ashley is grabbed!") then return east and "She is grabbed. Hold L." or west and "She is grabbed. Hold L." or "She is grabbed. Keep running to the bridge, you can hit him from there." end
    if text:find("^Ashley, %d+ meters") then return "" end
    if text:find("^Arrived at the bridge") then return "Stop, let go of W. This is the bridge. Ashley is on the other side. Stay here and hold L. Press K when I say ready." end
    if east and text:find("^No enemy in sight") then return again("nobody", 5) and "" or "Nobody in sight yet. Stay here." end
    if text:find("^Clear! ") then return "Go! Let go of L. Shift and W, over the bridge." end
    if text:find("^More soldiers near Ashley") then return "More soldiers. Stay here. Hold L." end
    if text:find("^Both are down") then return "Both down. Let go of L, stay here. When I say Go, hold Shift and W." end
    if text:find("^Arrived at Ashley at the crank") then return "Stop. You are over the bridge, next to Ashley. Hold L. Two more soldiers come." end
    for _, p in ipairs(FIGHT_OFF) do if text:find(p) then return "" end end
    for _, p in ipairs(ZONE_DROP) do if not p:find("meters to go") and not p:find("Not ready") and text:find(p) then return "" end end
    if text:find("inside a lid") or text:find("^F ready: ") and not west then return "" end
    if not east and not west then
        for _, p in ipairs(GUN) do
            if text:find(p) then
                local near = false
                pcall(function() near = #G.enemies(pos, 4) > 0 end)
                if near and not text:find("arrier") and not text:find("^Don't") then return text:find("^Not ready") and "" or text end
                return again("norun", 4) and "" or "Don't shoot. Run. Shift and W."
            end
        end
        return text
    end
    if text:find("^Not ready") then return "" end
    if text:find("^Locked on her carrier") then return again("lockc", 5) and "" or "Keep L." end
    if text:find("^Don't shoot, the shotgun") then return again("far", 5) and "" or "Too far to shoot. Wait." end
    if text:find("^Her carrier") then
        return again("carrier", 4) and "" or (text:gsub("^Her carrier, %d+ meters", "Her carrier"):gsub("%. Hold L, press K%.", ". Hold L."))
    end
    return text
end
function C.words(text)
    -- she was carried off: "Ashley, 35 meters" and "Ashley is free" on the game over screen mean nothing
    -- only this scene's own sentence: "Leon carries Ashley away" in a Ch15 scene became "Mission failed" (user's log 12/30)
    if text:find("carries Ashley away through a door", 1, true) then C.failed = true return "Ashley was carried off. Mission failed. Press Continue." end
    if C.failed then
        if text:find("^Ashley is free") then C.failed = nil return "" end
        if text:find("^Ashley, %d+ meters") then return "" end
    end
    if G.state_text ~= "In control" or not here() then return text end
    if text:find("^Next: ") then
        local first = text:match("^(Next: .-%.)%s")
        if first and heard[text] then text = first end
        heard[text] = true
    end
    -- 12/26 user: "F ready: needle lever" every second, the lever has two F objects and the prompt flips between them
    if C.holding and text:find("^F ready") then return "" end
    if text:find("eedle lever") then
        if text:find("^F ready") then return again("needle", 15) and "" or "Press F once, then wait." end
        if text:find("^Stop here") then again("needle", 0) return "Stop. Press F once, then wait. Press F again when I say now." end
    end
    local pos = G.player_pos()
    if pos and inb(pos, -26, 12, -153, -109.4, 20, 25) then
        local okz, pz = pcall(G.is_paused)
        if okz and pz or text:find("%. %d+ of %d+$") then return text end
        return C.power_words(text, pos)
    end
    if not pos or not inb(pos, -12.5, 24, -111, -87.5, 15.8, 23) then return text end
    local okp, paused = pcall(G.is_paused)
    if okp and paused then return text end
    -- list lines he asks for himself
    if text:find("%. %d+ of %d+$") then return text end
    local a = ashley()
    local taken = a and a.taken
    if text:find("witch Ashley has to hold") or text:find("^F ready: the marked spot") then
        if text:find("^Next: ") then return "Next: the switch." end
        if text:find("^F ready") or text:find("^Stop here") or text:find("^The switch") then
            if done(gm_at("gm84_826", SWITCH, 1.5)) or d2(pos, SWITCH) > 2 or pos.y < 18.4 then return "" end
            -- she is on her way: a second press would cancel it
            if C.ctrl_at and os.clock() - C.ctrl_at < 8 then return "" end
            if text:find("^Stop here") then return "Stop." end
            return again("ctrl", 6) and "" or "Left Control once, then two steps back."
        end
        return ""
    end
    if text:find("^Ashley holds the switch") then return "She holds it. Press N." end
    if text:find("^Stop here.*The window is") then return "Hold W, press F." end
    if text:find("^Next: the window") then return "Next: the window." end
    if text:find("^Next: the door latch") then return "Next: the door. Hold Shift and W." end
    if text:find("^Stop here.*The door latch") then return "Stop. Press F." end
    if text:find("^Stop, you went past it") then return "Too far. It is behind you." end
    if text:find("^Next: Ashley") then return "Run. Shift and W." end
    local wall = taken and pos.y < 18.6 and pos.z > -97.6 and a.pos.z < -97.6
    if text:find("^Locked on her carrier") then return wall and "" or again("lockc", 5) and "" or "Keep L." end
    if text:find("^Ready%. K") and wall then return again("run", 3) and "" or "Not from here. Run. Shift and W." end
    if text:find("^Don't shoot, the shotgun") then return again("far", 5) and "" or wall and "Run. Shift and W." or "Too far. Go closer." end
    if text:find("^Her carrier") then
        if wall or again("carrier", 4) then return "" end
        return (text:gsub("^Her carrier, %d+ meters", "Her carrier"):gsub("%. Hold L, press K%.", ". Hold L."))
    end
    for _, p in ipairs(ZONE_DROP) do if text:find(p) then return "" end end
    local okf, fighting = pcall(G.in_fight)
    if taken or okf and fighting then for _, p in ipairs(FIGHT_OFF) do if text:find(p) then return "" end end end
    if taken then for _, p in ipairs(RESCUE_OFF) do if text:find(p) then return "" end end end
    return text
end
if G.shorten and not G.shorten_before_ch14 then
    G.shorten_before_ch14 = G.shorten
    G.shorten = function(text)
        local M = RE4Access.ch14
        if M and M.words and type(text) == "string" and text:sub(1, 1) ~= "#" then
            local ok, t = pcall(M.words, text)
            if ok and t then
                if t == "" then return "" end
                text = t
            elseif not ok then log.info("[RE4Access] ch14 words error: " .. tostring(t)) end
        end
        return G.shorten_before_ch14(text)
    end
end
RE4Access.ch14 = C
if not RE4Access.ch14_watch_on then
    RE4Access.ch14_watch_on = true
    re.on_frame(function()
        local M = RE4Access.ch14
        if not M then return end
        local ok, err = pcall(M.watch, os.clock())
        if not ok and os.clock() - (M.err_at or -60) > 30 then
            M.err_at = os.clock()
            log.info("[RE4Access] ch14 watch error: " .. tostring(err))
        end
    end)
end
log.info("[RE4Access] ch14 steps loaded")
return C
