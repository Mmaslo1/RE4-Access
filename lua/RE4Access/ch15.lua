-- RE4 Access: Chapter 15 step by step (N). Claude PLAYED Chapter 15 live on 12/30 from the start
-- to the chapter end; every spot comes from there (tools/ch15/notes.txt). Id 25300.
local G = RE4Access.game
if not G then return {} end
local C = {}

local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function V(x, y, z) return { x = x, y = y, z = z } end
local function say(t, i) if RE4Access.speak then RE4Access.speak(t, i ~= false) end end
local function here() local ok, c = pcall(G.chapter) return ok and c == 25300 end
C.here = here
-- inside a box: x0..x1, z0..z1, y0..y1
local function inb(p, x0, x1, z0, z1, y0, y1)
    return p.x >= x0 and p.x <= x1 and p.z >= z0 and p.z <= z1 and p.y >= y0 and p.y <= y1
end

-- ---------------- the game's objects, looked up at most every 2 s ----------------
local gmc = { at = -10, list = {} }
local WANT = { "^gm82_51", "^gm84_66", "^gm84_568", "^gm80_5", "^gm80_778", "^gm84_868" }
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
                    for _, w in ipairs(WANT) do
                        if n:find(w) then
                            local p = go:call("get_Transform"):call("get_Position")
                            out[#out + 1] = { go = go, core = core, name = n, pos = V(p.x, p.y, p.z) }
                            break
                        end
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

-- ---------------- the steps ----------------
local function spot(name, stand, face, after, key, pos, extra)
    local t = { name = name, pos = stand, dist = d2(stand, pos), face = face, latch = true, fname = name,
        spoken = name:gsub("^the ", ""), after = after, key = key, tip = "" }
    if extra then for k, v in pairs(extra) do t[k] = v end end
    -- 12/30 live: N pressed again right at the railing: "When I say Vault Over, press F" and then nothing more
    if t.vault and t.dist < 1.2 then
        local M = RE4Access.menu   -- the words the game shows right now: Vault Over, Drop Down
        if M and M.act_prompt then t.after = M.act_prompt .. ". Press F now. Then press N." end
    end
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
-- the part of a path that is still ahead: starts at the point nearest to Leon
local function rest(pts, pos)
    local bi, bd = 1, nil
    for i, q in ipairs(pts) do
        local d = d2(q, pos)
        if not bd or d < bd then bi, bd = i, d end
    end
    local out = { strict = true }
    for i = math.min(bi + 1, #pts), #pts do out[#out + 1] = pts[i] end
    return out
end

-- is the walking map open from Leon to this place? (looked up at most every 2 s)
local reachc = {}
local function reach(p, pos, id)
    local c, now = reachc[id], os.clock()
    if c and now - c.at < 2 then return c.ok end
    local ok, n = pcall(RE4Access.route.nav_points, pos, p)
    local e = ok and n and n[#n]
    local r = e and d2(e, p) < 1 and math.abs(e.y - p.y) < 1.5 or false
    reachc[id] = { at = now, ok = r }
    return r
end

-- the anti-aircraft gun: 9000 health; only the mounted gun on top of the tower hurts it
local AA = V(115.6, 41.2, -286.6)
local TOPGUN = V(98.0, 48.5, -262.3)
function C.aa_alive()
    local a = comp(gm_at("gm84_668", AA, 3), "chainsaw.GmAntiAircraftGun")
    if not a then return nil end
    local ok, hp = pcall(function() return a:get_field("_CurrentHP") end)
    return ok and tonumber(hp) and hp > 0 or false
end
-- Is Leon at the top gun? The gun knows (12/30 live: the camera is in the same place when he aims beside it)
function C.on_gun(pos)
    if not inb(pos, 94, 100, -265, -259, 47.5, 50) then return false end
    local k = comp(gm_at("gm84_666", TOPGUN, 1.2), "chainsaw.GmInstalledMachineGun")
    if not k then return false end
    local ok, u = pcall(function() return k:get_field("_UserKind") end)
    return ok and u == 2 or false
end

-- the two cranks in the building with the hanging bags; both shutters sink again
local W1 = { id = 1, wheel = V(17.5, 39.1, -229.1), stand = V(18.25, 39.1, -229.1), face = V(17.5, 40.2, -229.1) }
local W2 = { id = 2, wheel = V(5.4, 39.1, -227.0), stand = V(6.2, 39.1, -227.0), face = V(5.4, 40.2, -227.0) }
W1.run = P(39.1, "18.4,-230.4 17.6,-231.1 16.2,-231.2 14.0,-231.0 12.6,-231.1")
W2.run = P(39.1, "6.9,-226 7.8,-225.8 9.6,-223.8 10.6,-222.7 11.8,-222.4 12.5,-221.6 12.5,-220.2 11,-219.4 9,-219.3 5.8,-219 4.2,-219.4 3.3,-220.5 2.9,-222.5 3.2,-224.9 3.3,-226.8 2.5,-228.4 1.7,-229.8 1.4,-231.2 -1.1,-231.2")
for _, p in ipairs({ "-2.4,40.3,-231.2", "-4.6,41.1,-231.2", "-6.3,41.1,-231.2" }) do
    local x, y, z = p:match("([^,]+),([^,]+),([^,]+)")
    local q = V(tonumber(x), tonumber(y), tonumber(z))
    q.trap = true
    W2.run[#W2.run + 1] = q
end
W1.through = function(p) return p.x < 14.8 end
W2.through = function(p) return p.x < -5.4 end
local function wheel(w)
    local h = comp(gm_at("gm84_568", w.wheel, 1.5), "chainsaw.GmHoldHandle")
    if not h then return nil end
    local ok, pv = pcall(function() return h:get_field("_ProcessValue") end)
    if not ok or not pv then return nil end
    local ok2, v = pcall(function() return pv:get_field("Value") end)
    local ok3, rt = pcall(function() return h:get_field("_Routine_") end)
    return ok2 and tonumber(v) or 0, pv, ok3 and rt or 0
end
C.LOW = 0.40   -- lower than this Leon does not fit under any more
local function run_step(w, pos)
    return path("the shutter", rest(w.run, pos), pos, "Run, hold Shift and W.", "ch15_run" .. w.id, "Press N.")
end

-- 12/30 live: once the game offers F, HOLDING it pulls Leon to the handle, even from 1.1 m; without the offer nothing happens
local function crank_step(w, pos, after)
    local q = V(w.stand.x, w.stand.y, w.stand.z)
    q.trap = true
    local okf, on = pcall(G.f_is_on, w.face)
    if d2(pos, w.stand) <= 0.25 or okf and on and d2(pos, w.stand) < 1.6 then return info("the crank", pos, "You are right at it. " .. after, "ch15_crank" .. w.id, w.face) end
    return path("the crank", { strict = true, q }, pos, "", "ch15_crank" .. w.id, after, w.face)
end

local TSTAIRS = { V(-52.8, 52.7, -170.8), V(-54.2, 53.2, -170.7), V(-55.4, 53.6, -170.6), V(-56.6, 54.0, -170.6), V(-57.8, 54.3, -170.6), V(-59.9, 54.9, -170.3), V(-61.0, 54.8, -170.6), V(-62.3, 54.9, -171.2) }
for _, q in ipairs(TSTAIRS) do q.trap = true end

function C.step(pos)
    -- ==== the laboratory ====
    if inb(pos, -85.7, -66, -143, -129, 60, 64) then
        return spot("the treatment chair", V(-75.0, 61.5, -136.3), V(-73.3, 62.3, -135.8),
            "Press F: Leon lays Ashley on it. This is the end of the chapter.", "ch15_chair", pos, { spoken = "chair" })
    end
    -- ==== carrying Ashley ====
    if pos.x < -85.6 and pos.z > -165 and pos.x > -145 and pos.y > 60.4 then
        if pos.x < -119.2 then
            return walk("the double door", V(-116.6, 61.5, -137.0), pos, "Leon carries Ashley, he can only walk. Hold W. Now and then he stumbles, just keep holding. He pushes the door open by himself.", "ch15_carry1")
        end
        if d2(pos, V(-86.1, 0, -136.4)) > 6 then
            return walk("Luis's gate", V(-88.2, 61.5, -136.0), pos, "Hold W, slowly.", "ch15_carry2")
        end
        return spot("Luis's gate", V(-86.14, 61.5, -136.39), V(-85.5, 62.6, -136.3),
            "Press F. The key page opens: press Enter on Luis's Key, then Enter on Use.", "ch15_gate", pos, { spoken = "gate" })
    end
    -- ==== the temple ====
    if pos.x < -73.5 and pos.z <= -160 then
        return walk("Ashley on the altar", V(-130.4, 62.3, -171.4), pos, "Straight through the temple and up the steps. A long scene follows.", "ch15_altar")
    end
    -- ==== the road up to the temple ====
    if pos.x < -23 and pos.z > -200 or pos.x < -40 then
        local past = pos.x < -52.4 and pos.z < -169.4 and pos.y > 52   -- on the stairs or above: the first turret is behind him (12/30 live: sent back 89 m)
        if past or reach(V(-72.0, 58.5, -171.5), pos, "temple") then
            -- upstairs: along the upper walkway and down there. The general route wanted a jump over a
            -- railing in the house that never worked (12/30 live)
            if pos.y > 53 then C.updrop = true end
            if pos.y > 53 and pos.x > -54 and not (pos.x < -44 and pos.z < -168.6) then
                return spot("the drop on the upper walkway", V(-42.35, 53.6, -175.05), V(-42.3, 54.4, -173.5),
                    "Hold W. When I say Drop Down, press F. Then press N: the stairs to the temple.", "ch15_updrop", pos,
                    { vault = true, spoken = "drop", tip = "Back through the house and along the walkway outside." })
            end
            -- 12/30 live: a detour round an enemy led into the second turret's beam on the left half of the
            -- stairs, dead at once. The right side has more than 2 m of room, the beam never moves.
            if pos.x > -51.4 then
                return walk("the stairs to the temple", V(-52.8, 52.7, -170.8), pos, "Shoot the soldiers from here first. A second laser turret covers the left side of the stairs, its beam kills at once.", "ch15_tstairs0")
            end
            if pos.x > -61.4 then
                return path("the top of the stairs", rest(TSTAIRS, pos), pos, "Keep to the right, along my path. The beam on the left kills at once.", "ch15_tstairs", "Press N.")
            end
            return spot("the temple gate", V(-72.7, 58.5, -171.6), V(-74.5, 59.6, -171.5),
                "Press F: Leon pushes it open. Then hold W and go in.", "ch15_tgate", pos, { spoken = "gate" })
        end
        return spot("the laser turret", V(-52.7, 54.6, -166.9), V(-52.1, 55.8, -167.8),
            "Press F once: it turns its lasers away and the stairs to the temple are free. Then press N.", "ch15_turret", pos,
            { spoken = "turret", tip = pos.y > 53 and "You need to be behind it." or "It blocks the stairs. The way round behind it goes through the house: soldiers, tripwire bombs and a big man with a hammer upstairs." })
    end
    if pos.x < -4.9 and pos.z > -240 then
        if pos.z > -225.6 then   -- outside the door
            return walk("the upper houses", V(-29.9, 48.1, -177.0), pos, "The last big fight: bear traps, tripwire bombs, crossbows, and a man with a rocket launcher. Fight from behind a wall, a few meters at a time.", "ch15_road")
        end
        if d2(pos, V(-20.5, 0, -231.0)) < 5 then C.m2 = true end
        if not C.m2 then
            return walk("the Merchant", V(-20.5, 41.2, -231.0), pos, "The last merchant. A typewriter stands beside him. Get ammunition and healing, a big fight comes next.", "ch15_merch2")
        end
        return walk("the ruined road", V(-15.8, 41.1, -222.0), pos, "Out through the door. Enemies wait outside.", "ch15_road0")
    end
    -- ==== the building with the hanging bags ====
    if inb(pos, -5.4, 14.8, -237, -216, 38, 42) then
        local v = wheel(W2)
        if v and v > C.LOW + 0.04 and (C.running == W2 or v > 0.9) then return run_step(W2, pos) end
        if d2(pos, W2.stand) > 3.5 then
            return walk("the second crank", V(7.6, 39.1, -226.2), pos, "Two monsters hide in the hanging bags. Kill them first, the crank takes time.", "ch15_way2")
        end
        return crank_step(W2, pos, "Hold F for 5 seconds. When I say open, hold Shift and W. I give you extra time.")
    end
    if inb(pos, 14.8, 34, -242, -217, 38, 42) then
        local v = wheel(W1)
        if v and v > C.LOW + 0.04 and pos.x < 21 and (C.running == W1 or v > 0.9) then return run_step(W1, pos) end
        if d2(pos, W1.stand) > 3.5 then
            return walk("the first crank", V(18.9, 39.1, -230.6), pos, "A monster hides in a hanging bag on the way. Take everything here first: the shutter closes behind you for good.", "ch15_way1")
        end
        return crank_step(W1, pos, "Hold F for 5 seconds. When I say open, hold Shift and W.")
    end
    -- ==== the cliff ====
    if pos.x < 89.5 and pos.x > 33.9 and pos.z < -205 and pos.y > 30 and not (pos.x > 84 and pos.z < -230) then
        return walk("the stone building", V(29.8, 39.1, -236.2), pos, "A long way over the ruins. A scene comes half way, and flying insects after it: shoot them.", "ch15_cliff")
    end
    -- ==== fort C: two levers ====
    if inb(pos, 84, 125.5, -255.2, -213, 30, 41) then
        local gate = gm_at("gm80_560", V(94.1, 32.0, -224.0), 2)
        local open = done(gate)
        local l, r = done(gm_at("gm84_669", V(92.5, 36.0, -227.3), 1.5)), done(gm_at("gm84_669", V(97.5, 36.0, -224.1), 1.5))
        -- the two balconies: over the railing is the only way down that works (12/30 live: the general
        -- route sent him to the railings facing the wrong way and F did nothing, again and again)
        local left = pos.y > 34 and pos.x < 98.9 and pos.z < -225.5
        local right = pos.y > 34 and not left
        local RAIL = "Hold W. When I say Vault Over, press F: down into the yard. Then press N."
        if left and (open or l) then
            return spot("the railing", V(96.5, 35.2, -238.35), V(99.5, 36.2, -238.3), RAIL, "ch15_rail", pos, { vault = true, spoken = "railing" })
        end
        if right and (open or (r and not l)) then
            return spot("the railing", V(104.1, 36.0, -229.3), V(101.9, 37.0, -231.5), RAIL, "ch15_rail2", pos, { vault = true, spoken = "railing" })
        end
        if open then
            return walk("the open gate", V(89.0, 32.1, -217.6), pos, "Through the gate and on.", "ch15_gatec")
        end
        if l and r then return info("wait for the gate", pos, "It takes about 8 seconds to open.", "ch15_gatewait") end
        if not l and not right then
            return spot("the left lever", V(92.5, 36.0, -228.3), V(92.5, 37.2, -227.3), "Press F to pull it. Then press N for the second one.", "ch15_lever1", pos,
                { spoken = "lever", tip = "Two levers open the gate, one up on each side. More soldiers come after each." })
        end
        return spot("the right lever", V(98.2, 36.0, -224.5), V(97.5, 37.2, -224.1), "Press F to pull it. The gate opens. Then press N.", "ch15_lever2", pos,
            { spoken = "lever", tip = pos.y > 34 and "" or "Up the ladder on the other side of the yard." })
    end
    -- ==== fort B: the anti-aircraft gun ====
    if inb(pos, 82, 128, -302, -248, 28, 52) and pos.x < 124.5 then
        local alive = C.aa_alive()
        if pos.y > 33.5 and pos.x > 118.5 and pos.z > -277 and not C.aa_seen and alive ~= false then
            return walk("the end of the platform", V(121.7, 34.4, -274.6), pos, "A scene follows.", "ch15_plat")
        end
        if alive == false then
            if C.on_gun(pos) then return info("leave the gun", pos, "Press Escape.", "ch15_offgun") end
            if done(gm_at("gm82_517", V(106.6, 32.1, -255.4), 2)) then
                return walk("the blown up gate", V(105.8, 32.0, -250.6), pos, "The helicopter blew it open.", "ch15_gateb")
            end
            if pos.y > 47 and pos.x > 86.5 then   -- the jump down is right beside the gun: F took him back onto it (12/30 live)
                return path("the stairs down", rest({ V(96.6, 48.5, -260.6), V(94.5, 48.5, -260.3), V(91.5, 48.5, -260.0), V(88.8, 48.5, -260.6), V(88.4, 48.4, -263.0), V(89.2, 47.2, -266.0), V(90.6, 46.6, -268.2) }, pos), pos,
                    "Away from the gun first.", "ch15_stairs", "Press N.")
            end
            return walk("the gate below", V(105.6, 32.2, -257.4), pos, "Down from the tower. The helicopter blows the gate open when you come near.", "ch15_down")
        end
        if C.on_gun(pos) then return info("the big gun", pos, "Hold K. I aim at the anti-aircraft gun for you.", "ch15_shoot") end
        if inb(pos, 87, 99.5, -265.5, -257, 47.5, 50) then
            return spot("the mounted gun", V(96.8, 48.5, -261.3), V(98.0, 49.8, -262.3), "Press F to man it. Then hold K: I aim for you.", "ch15_topgun", pos, { spoken = "mounted gun" })
        end
        return walk("the top of the tower", V(93.4, 48.5, -260.6), pos, "A mounted gun stands up there. Only that one can destroy the anti-aircraft gun. Soldiers on the stairs.", "ch15_tower")
    end
    -- ==== between the forts: the machine gun tower ====
    if inb(pos, 124.5, 176, -285, -252, 28, 41) then
        if pos.y > 33.5 and pos.x < 138 then
            return walk("the end of the platform", V(121.7, 34.4, -274.6), pos, "A scene follows.", "ch15_plat")
        end
        local tower = gm_at("gm82_516", V(142.9, 31.0, -276.9), 6)
        if tower and not done(tower) and not C.tower_gone then
            if d2(pos, V(167.8, 0, -268.5)) < 2.5 then
                return info("stay behind this wall", pos, "The helicopter destroys the machine gun tower in a few seconds.", "ch15_cover")
            end
            return walk("the wall to hide behind", V(167.8, 30.9, -268.5), pos, "Run, hold Shift: a machine gun tower shoots at you.", "ch15_wall")
        end
        return walk("the platform", V(121.7, 34.4, -274.6), pos, "The tower is gone. Up a ladder, then along the platform to its end.", "ch15_ladder")
    end
    -- ==== fort A ====
    if inb(pos, 128, 166.5, -252, -214, 30, 45) then
        if done(gm_at("gm82_515", V(146.2, 34.2, -250.5), 3)) then
            return walk("the hole the helicopter blew", V(148.6, 34.2, -253.0), pos, "Behind it a machine gun tower shoots at you: run.", "ch15_hole")
        end
        if pos.z > -234 or pos.z > -237 and pos.x > 152 then
            return walk("the middle of the fort", V(147.0, 34.1, -239.0), pos, "The helicopter helps you, but only out in the open. Keep a wall between you and the soldiers.", "ch15_forta")
        end
        return info("fight here", pos, "There is no way out yet. About 15 soldiers come. When most of them are dead, the helicopter blows the way open. Then press N.", "ch15_fight")
    end
    -- ==== the start ====
    if pos.x > 160 and pos.z > -222 then
        if d2(pos, V(189.5, 0, -207.0)) < 5 then C.m1 = true end
        if not C.m1 and pos.z > -206.5 then
            return walk("the Merchant", V(189.6, 33.0, -206.4), pos, "Up the tower and down the ladder on the other side. A typewriter stands beside him.", "ch15_merch1")
        end
        return walk("the first fort", V(154.6, 34.1, -230.8), pos, "Over the bridge. A helicopter comes: it is on your side.", "ch15_bridge")
    end
    return nil
end

if not G.hole_step_before_ch15 then G.hole_step_before_ch15 = G.hole_step end
G.hole_step = function(pos)
    if here() then
        local M = RE4Access.ch15 or C
        local ok, st = pcall(M.step, pos)
        if ok and st then return st end
        if not ok then log.info("[RE4Access] ch15 step error: " .. tostring(st)) end
        return nil
    end
    return G.hole_step_before_ch15(pos)
end

-- The game's own names for these say nothing useful.
C.RENAME = { ["Door In Ashley Hold"] = "Luis's gate", ["Installed Machine Gun Turret"] = "mounted gun", ["Installed Machine Gun"] = "mounted gun", ["Correlated Shutter"] = "Shutter" }
if not G.owner_rename_before_ch15 then G.owner_rename_before_ch15 = G.owner_rename or function() end end
G.owner_rename = function(n)
    if here() then return (RE4Access.ch15 or C).RENAME[n] end
    return G.owner_rename_before_ch15(n)
end
if G.icon_owner and not G.icon_owner_before_ch15 then
    G.icon_owner_before_ch15 = G.icon_owner
    G.icon_owner = function()
        local n, go = G.icon_owner_before_ch15()
        if n and here() then n = (RE4Access.ch15 or C).RENAME[n] or n end
        return n, go
    end
end

-- The anti-aircraft gun is gone: no "F ready: mounted gun" that sends him back onto it (12/30 live)
local w = { at = 0 }
function C.words(text)
    if not here() then return text end
    local pos_now = G.player_pos()
    if text:find("^F ready: mounted gun") and C.aa_alive() == false then
        local p = G.player_pos()
        if p and d2(p, TOPGUN) < 4 and p.y > 46 then return "" end
    end
    -- every F turns the laser turret again: once it points away, no more "F ready" (12/30 live: turned back 4 times)
    if text:find("^F ready: ") and text:lower():find("laser turret", 1, true)
        and (C.tur_open or os.clock() - (C.tur_f or -10) < 3.5) then return "" end
    -- loot lies beside the turret: just take it first, not "one step with A or D, then Backslash" (12/30 live, 40 s stuck)
    local loot = text:match("^F stays on the (.-)%. Take one step") or text:match("^F is on the (.-), not the laser turret")
    if loot and pos_now and d2(pos_now, V(-52.7, 0, -166.9)) < 3 then return "F is on the " .. loot .. " first. Press F to take it, then N." end
    -- Ashley over his shoulder: no shooting, so no birds' nests
    if pos_now and text:find("is in a bird's nest", 1, true) and pos_now.x < -85.6 and pos_now.z > -165 and pos_now.x > -145 and pos_now.y > 60.4 then return "" end
    if pos_now and text:find("^Blocked, ") and pos_now.x < -85.6 and pos_now.z > -165 and pos_now.y > 60.4 and w.carry and os.clock() - w.carry.at < 60 then return "" end
    -- "Vault Over. Press F now." was cut off at once by "Stop here ... when I say Vault Over" (12/30, controller test)
    local M = RE4Access.menu
    if M and M.act_prompt and text:find("^Stop here") and text:find("When I say", 1, true) then return M.act_prompt .. ". Press F now. Then press N." end
    -- the drop from the upper walkway is a ladder top for the game: F works, so say just that
    if (text:find("^F stays on the Ladder") or text:find("^F is on the Ladder, not the drop")) and pos_now
        and d2(pos_now, V(-42.35, 0, -175.05)) < 2.5 and pos_now.y > 53 then return "Press F now." end
    return text
end
if G.shorten and not G.shorten_before_ch15 then
    G.shorten_before_ch15 = G.shorten
    G.shorten = function(text)
        local M = RE4Access.ch15
        if M and M.words and type(text) == "string" and text:sub(1, 1) ~= "#" then
            local ok, t = pcall(M.words, text)
            if ok and t then
                if t == "" then return "" end
                text = t
            end
        end
        return G.shorten_before_ch15(text)
    end
end

-- ---------------- things to say and do while playing ----------------
C.w = w
-- Turns the camera from where the CAMERA points now: on a mounted gun Leon's body points elsewhere.
function C.aim(p)
    pcall(function()
        local pc = G.player_camera()
        local m = sdk.get_primary_camera():call("get_WorldMatrix")
        local fx, fy, fz, c = -m[2].x, -m[2].y, -m[2].z, m[3]
        local dx, dy, dz = p.x - c.x, p.y - c.y, p.z - c.z
        local dyaw = (math.atan(dx, dz) - math.atan(fx, fz) + math.pi) % (2 * math.pi) - math.pi
        local dp = math.atan(dy, math.sqrt(dx * dx + dz * dz)) - math.asin(fy)
        pc:set_field("_Yaw", (pc:get_field("_Yaw") + dyaw + math.pi) % (2 * math.pi) - math.pi)
        pc:set_field("_Pitch", pc:get_field("_Pitch") + dp)
    end)
end
function C.gun(now, pos)
    local on = C.on_gun(pos)
    if not on then w.gun, w.gun_dead = nil, nil return end
    local alive = C.aa_alive()
    if alive then
        if not w.gun then
            w.gun, w.gun_at = true, now
            if RE4Access.route and RE4Access.route.active() then RE4Access.route.stop(true) end
            say("You are at the big gun. Hold K and keep holding: I aim at the anti-aircraft gun.", true)
        end
        if now - w.gun_at > 0.6 and now - (w.gaim or 0) > 0.25 then w.gaim = now C.aim(V(115.3, 42.6, -286.6)) end
    elseif alive == false and not w.gun_dead then
        w.gun_dead = true
        say("The anti-aircraft gun is destroyed! Let go of K. Press Escape to leave this gun, then press N.", true)
    end
end

-- The cranks. Leon must stand almost exactly at them: half a meter off, F is offered but nothing turns.
function C.crank(now, pos)
    for _, k in ipairs({ W1, W2 }) do
        local dw = d2(pos, k.stand)
        if math.abs(pos.y - 39.5) < 2.6 and (dw < 3 or C.running == k) then
            local v, pv, rt = wheel(k)
            if not v then return end
            local last = k.last or v
            if v > last + 0.0005 then
                k.turn_at, k.start = now, nil
                if v >= 0.97 and C.running ~= k then
                    C.running, k.said_at = k, now
                    say("Open! Let go of F. Hold Shift and W now.", true)
                    RE4Access.speak_hold = true
                    pcall(function()
                        RE4Access.route.no_block_until = os.clock() + 4
                        RE4Access.route.go(run_step(k, pos))
                    end)
                    RE4Access.speak_hold = nil
                elseif v < 0.97 and now - (k.pct_at or 0) > 1.4 then
                    k.pct_at = now
                    say(math.floor(v * 10 + 0.5) * 10 .. " percent. Keep holding F.", true)
                end
            elseif v < last then
                -- a perfect sprint needs the game's whole 13 seconds: it sinks at a third of the speed
                if C.running == k and v > 0.3 then
                    local nv = last - (last - v) * 0.33
                    pcall(function() pv:set_field("Value", nv) end)
                    v = nv
                end
                if C.running ~= k and v > 0.1 and k.turn_at and now - k.turn_at < 4 and not k.early then
                    k.early = true
                    say("You let go too early. Hold F until I say open.", true)
                end
            end
            if v < 0.02 then k.early = nil end
            -- F held, nothing turns
            if v < 0.02 and dw < 2 and RE4Access.is_down(0x46) then
                k.start = k.start or now
                if now - k.start > 2.2 then
                    k.start = now
                    if dw > 0.25 then
                        say("Not close enough. Let go of F. I walk you: hold W.", true)
                        pcall(RE4Access.route.go, path("the crank", (function() local s = V(k.stand.x, k.stand.y, k.stand.z) s.trap = true return { strict = true, s } end)(), pos, "", "ch15_near" .. k.id, "Hold F.", k.face))
                    end
                end
            else k.start = nil end
            if C.running == k then
                if k.through(pos) then
                    C.running = nil
                    if RE4Access.route and RE4Access.route.active() then RE4Access.route.stop(true) end
                    say("You are through. Press N.", true)
                elseif v < C.LOW then
                    C.running = nil
                    if RE4Access.route and RE4Access.route.active() then RE4Access.route.stop(true) end
                    say("The shutter is too low now. No harm done. Press N: back to the crank.", true)
                elseif now - (k.said_at or 0) > 8 and v < 0.95 then
                    k.said_at = now
                    say(string.format("%d seconds left.", math.max(1, math.floor((v - C.LOW) / 0.0155))), false)
                end
            end
            k.last = v
            return
        end
    end
end

-- behind the laser turret on the stairs: which way does it point? The way to the temple is open or not
local TUR = V(-52.7, 54.6, -166.9)
function C.turret(now, pos)
    if d2(pos, TUR) > 3 or math.abs(pos.y - TUR.y) > 1.5 then C.tur_open, C.tur_f = nil, nil return end
    local nd = os.clock()
    if RE4Access.is_down(0x46) then C.tur_f = nd end
    if C.tur_f and nd - C.tur_f < 1.2 then return end
    local open = reach(V(-72.0, 58.5, -171.5), pos, "temple")
    if open == C.tur_open then return end
    local first = C.tur_open == nil
    C.tur_open = open
    if open then
        if RE4Access.route and RE4Access.route.active() and not first then RE4Access.route.stop(true) end
        say("The laser turret points away now, the stairs to the temple are free. Do not press F here again. Press N.", true)
    elseif not first then say("The laser turret blocks the stairs again. Press F once more.", true) end
end

-- Carrying Ashley: twice Leon stands still for up to 40 s (his own infection) and W does nothing.
-- "Blocked, finding another way" again and again is wrong there (12/30 live).
local function carrying(pos) return pos.x < -85.6 and pos.z > -165 and pos.x > -145 and pos.y > 60.4 end
function C.carry(now, pos)
    if not RE4Access.is_down(0x57) then w.carry = nil return end
    local m = w.carry
    if not m or d2(m.pos, pos) > 0.35 then w.carry = { pos = V(pos.x, pos.y, pos.z), at = now, said = m and m.said } m = w.carry end
    if now - m.at < 60 and RE4Access.route then RE4Access.route.no_block_until = os.clock() + 1.5 end
    if now - m.at > 4 and now - (m.said or -99) > 15 and d2(pos, V(-86.1, 0, -136.4)) > 2.5 then
        m.said = now
        say("Leon is weak and stands still for a moment. This is not a wall. Keep holding W, he goes on by himself.", true)
    end
end

function C.watch(now)
    if not here() then C.running = nil return end
    local pos = G.player_pos()
    if not pos or (G.is_paused and G.is_paused()) then return end
    if C.running then C.crank(now, pos) end   -- every frame: the shutter sinks every frame
    if now - w.at < 0.15 then return end
    w.at = now
    if not C.running and inb(pos, 2, 24, -235, -223, 38, 42) then C.crank(now, pos) end
    -- N pressed while still falling: the route led straight back up the ladder (12/30 live)
    if C.updrop and pos.y < 51.2 and math.abs(pos.x + 42.3) < 3 and math.abs(pos.z + 173.3) < 3 then
        C.updrop = nil
        if RE4Access.route and RE4Access.route.active() then RE4Access.route.stop(true) end
        say("You are down. Press N.", true)
    end
    if carrying(pos) then C.carry(now, pos) else w.carry = nil end
    if pos.x < -45 and pos.y > 53 then C.turret(now, pos) end
    if inb(pos, 86, 101, -270, -255, 46, 51) then C.gun(now, pos) else w.gun, w.gun_dead = nil, nil end
    if inb(pos, 118, 124.5, -277.5, -272, 33.5, 36) or pos.x < 118 then C.aa_seen = true end
    if pos.x > 175 or pos.z > -214 and pos.x > 128 then C.aa_seen, C.tower_gone, C.m2 = nil, nil, nil end
    if pos.x < 140 then C.tower_gone = true end
end

RE4Access.ch15 = C
if not RE4Access.ch15_watch_on then
    RE4Access.ch15_watch_on = true
    re.on_frame(function()
        local M = RE4Access.ch15
        if not M then return end
        local ok, err = pcall(M.watch, os.clock())
        if not ok and os.clock() - (M.err_at or -60) > 30 then
            M.err_at = os.clock()
            log.info("[RE4Access] ch15 watch error: " .. tostring(err))
        end
    end)
end
log.info("[RE4Access] ch15 steps loaded")
return C
