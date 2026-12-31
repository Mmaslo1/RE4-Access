-- RE4 Access: Chapter 16 step by step (N), the fight with Saddler and the escape. Claude PLAYED
-- Chapter 16 live on 12/30 from the start to the ending; every spot comes from there
-- (tools/ch16/notes.txt). Id 25400. The water scooter: scooter.lua.
local G = RE4Access.game
if not G then return {} end
local C = {}
local AIM_HEIGHT = 1.4   -- game.lua adds this to every enemy position

local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function V(x, y, z) return { x = x, y = y, z = z } end
local function say(t, i) if RE4Access.speak then RE4Access.speak(t, i ~= false) end end
local function here() local ok, c = pcall(G.chapter) return ok and c == 25400 end
C.here = here
local function inb(p, x0, x1, z0, z1, y0, y1)
    return p.x >= x0 and p.x <= x1 and p.z >= z0 and p.z <= z1 and p.y >= y0 and p.y <= y1
end
local function pad() return RE4Access.controls and RE4Access.controls.last_input == "pad" end

-- ---------------- the game's objects, looked up at most every 2 s ----------------
local gmc = { at = -10, list = {} }
local WANT = { "^gm80_561", "^gm91_021", "^gm84_911", "^gm91_036", "^gm82_555" }
local function gm(part)
    local now = os.clock()
    if now - gmc.at > 2 then
        gmc.at, gmc.list = now, {}
        pcall(function()
            local m = sdk.get_managed_singleton("chainsaw.GimmickManager")
            for _, e in ipairs(m:get_field("_Core"):get_field("_entries"):get_elements()) do
                local core = e:get_field("value")
                if core then pcall(function()
                    local go = core:call("get_GameObject")
                    local n = go:call("get_Name")
                    for _, w in ipairs(WANT) do
                        if n:find(w) then gmc.list[#gmc.list + 1] = { go = go, name = n } break end
                    end
                end) end
            end
        end)
    end
    for _, g in ipairs(gmc.list) do if g.name:find(part, 1, true) then return g end end
end
local function done(part) local g = gm(part) return g and G.gimmick_done(g.go) or false end

-- ---------------- Saddler ----------------
-- kind 200018 = the big one with eyes on his legs, 200026 = phase 2 (the eye in the middle of the mass)
local B = { at = -10 }
C.boss = B
local function foes()
    local now = os.clock()
    if now - B.at < 0.5 then return end
    B.at, B.one, B.two = now, nil, nil
    pcall(function()
        local list = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_EnemyContextList")
        for i = 0, list:call("get_Count") - 1 do
            local c = list:call("get_Item", i)
            local k = c and tonumber(c:call("get_KindID"))
            if k == 200018 or k == 200026 then
                local live = true
                pcall(function() live = c:call("get_HitPoint"):call("get_IsLive") end)
                if live ~= false then
                    local t = k == 200018 and "chainsaw.Ch1f8z0BodyUpdater" or "chainsaw.Ch1fcz0BodyUpdater"
                    local b = c:call("get_BodyGameObject"):call("getComponent(System.Type)", sdk.typeof(t))
                    if b then B[k == 200018 and "one" or "two"] = { ctx = c, body = b } end
                end
            end
        end
    end)
    -- 12/30 live: the one from part two already waits far below while part one is fought
    if B.one then B.two = nil end
end
local function at(o) local p = o:call("get_Transform"):call("get_Position") return V(p.x, p.y, p.z) end
-- open eyes: 1 to 4 on the legs (the hind ones open later), 9 = the one in his head
function C.eyes()
    local out = {}
    if not B.one then return out end
    pcall(function()
        local arr = B.one.body:get_field("_FootEye")
        for i = 0, arr:call("get_Length") - 1 do
            local e = arr:call("GetValue(System.Int32)", i)
            if e:get_field("<_Active>k__BackingField") and e:get_field("_NowFootEyeState") == 2 then
                out[#out + 1] = { id = i + 1, pos = at(e:get_field("<_WeakEye>k__BackingField")), o = e }
            end
        end
        local h = B.one.body:get_field("<_HeadArm>k__BackingField")
        if h:get_field("_EyeState") ~= 0 then out[#out + 1] = { id = 9, pos = at(h:get_field("<_WeakEye>k__BackingField")), o = h } end
    end)
    return out
end
function C.head()
    local ok, p = pcall(function() return at(B.one.body:get_field("<_HeadArm>k__BackingField"):get_field("<_WeakEye>k__BackingField")) end)
    return ok and p or nil
end
function C.core()
    local ok, p = pcall(function()
        local q = B.two.body:get_field("<_CoreJoint>k__BackingField"):call("get_Position")
        return V(q.x, q.y, q.z)
    end)
    return ok and p or nil
end
function C.action()
    local ok, a = pcall(function() return B.one.ctx:get_field("<ActionState>k__BackingField"):get_field("<Action>k__BackingField") end)
    return ok and tonumber(a) or nil
end
local DOWN, TOWER = 2311674127, 3034892821

-- L: which point to aim at (called by game.lua before its own choice)
function C.aim_target(pos)
    if not here() then return nil end
    foes()
    if not B.one and not B.two then return nil end
    for _, e in ipairs(G.enemies and G.enemies(pos, 3) or {}) do   -- an insect right at Leon first
        local k = 0
        pcall(function() k = tonumber(e.ctx:call("get_KindID")) end)
        if k == 200005 and math.abs(e.pos.y - pos.y) < 2.5 then return nil end
    end
    local function T(p, key, track, text)
        return { name = "Saddler", pos = V(p.x, p.y - AIM_HEIGHT, p.z), dist = d2(p, pos), key = key, picked = true, track = track, say = text }
    end
    if B.two then
        local c = C.core()
        if not c then return nil end
        return T(c, "ch16core", C.core, C.launcher and "On him. Wait for fire." or "On the big eye. K.")
    end
    if C.action() == TOWER then return nil end
    local eye = V(pos.x, pos.y + 1.4, pos.z)
    local best, bs
    for _, e in ipairs(C.eyes()) do
        local d = d2(e.pos, pos)
        local score = d + (e.id == 9 and -8 or 0) + (C.eye_id == e.id and -4 or 0)
        local okc, _, hit = pcall(G.clear_shot, eye, e.pos)
        local full = math.sqrt(d * d + (e.pos.y - eye.y) ^ 2)
        if okc and hit and hit < full - 2.5 then score = score + 40 end   -- something in between
        if not bs or score < bs then best, bs = e, score end
    end
    if not best then return nil end
    C.eye_id = best.id
    local id = best.id
    return T(best.pos, "ch16eye" .. id, function()
        for _, e in ipairs(C.eyes()) do if e.id == id then return e.pos end end
    end, id == 9 and "On the eye in his head. K." or "On an eye. K.")
end

-- ---------------- the steps ----------------
local function spot(name, stand, face, after, key, pos, extra)
    local t = { name = name, pos = stand, dist = d2(stand, pos), face = face, latch = true, fname = name,
        spoken = name:gsub("^the ", ""), after = after, key = key, tip = "" }
    if extra then for k, v in pairs(extra) do t[k] = v end end
    return t
end
local function walk(name, p, pos, tip, key)
    return { name = name, pos = p, dist = d2(p, pos), key = key, walk_point = true, tip = tip or "" }
end
local function info(name, pos, tip, key, face)
    return { name = name, pos = pos, dist = 0, no_route = true, key = key, tip = tip, face = face }
end
local SKI = V(-303.7, 23.6, -186.0)
local LAUNCHER = V(-218.33, 54.97, -201.2)

function C.step(pos)
    foes()
    if RE4Access.scooter and RE4Access.scooter.riding() then
        return info("the way out", pos, "Hold W. Press A or D when I say left or right.", "ch16_ride")
    end
    -- ==== Saddler ====
    if B.two then
        if C.ada and not C.launcher then
            return walk("the rocket launcher", LAUNCHER, pos, "Hold W. When I say F ready, press F.", "ch16_launcher")
        end
        if C.launcher then return info("fire the rocket launcher", pos, "Hold L, wait until I say fire, then press K.", "ch16_fire") end
        return info("hold out", pos, "Hold L and press K: I aim at the big eye. Press E when I say evade. After about 45 seconds Ada throws you a rocket launcher.", "ch16_core")
    end
    if B.one then
        return info("fight Saddler", pos, "Hold L: I aim at the open eyes on his legs. Press K. When all of them have burst he falls. Then run to him and stab him.", "ch16_saddler")
    end
    -- ==== the escape ====
    if pos.y < 45 then
        -- 12/30 full run: 1.5 m beside the spot there is no F, but N said "jump, press F" until the time was over
        local at_gap = pos.x <= -246.8 and pos.x > -251.5
        if at_gap and G.prompt_active and G.prompt_active() then return info("jump", pos, "Press F.", "ch16_gap2") end
        if pos.x > -246.8 or at_gap then
            return spot("the gap", V(-247.6, 30.2, -219.7), V(-250.5, 31.2, -220.2), "Press F: you both jump over it.", "ch16_gap", pos, { tip = "Run, hold Shift. The time is short." })
        end
        if pos.x > -272.2 and pos.x < -251.5 then
            return walk("the iron door", V(-274.2, 30.5, -221.8), pos, "Run through, it opens by itself. The enemies are weak now, just run past.", "ch16_door")
        end
        if pos.x <= -251.5 then
            if pos.x > -300.9 and pos.y > 26 and not done("gm84_911") and not C.shelf then
                return spot("the fallen shelf", V(-299.6, 27.0, -205.9), V(-301.0, 28.0, -206.3), "Hold F for 6 seconds, until I say the way is free.", "ch16_shelf", pos, { spoken = "shelf", tip = "Run past the enemies, down the steps." })
            end
            return spot("the water scooter", V(-306.6, 23.2, -187.2), SKI, "Press F. The key page opens: press Enter on the Water Scooter Key, wait a second, then press Enter on Use.", "ch16_scooter", pos, { spoken = "scooter" })
        end
        return info("jump", pos, "Press F.", "ch16_gap2")
    end
    -- ==== after the double doors: the way to the lift ====
    if pos.x < -172 and pos.z > -192 then
        if d2(pos, V(-173.9, 0, -177.9)) < 4 then C.m1 = true end
        if not C.m1 and pos.x > -181 then
            return walk("the Merchant", V(-173.9, 65.9, -177.9), pos, "The last merchant and the last typewriter before Saddler. Take ammunition and healing, and sell what you do not need: you need a strong gun.", "ch16_merchant")
        end
        return walk("the lift", V(-184.8, 65.9, -177.0), pos, "It starts by itself. The last fight begins at the bottom. Reload first.", "ch16_lift")
    end
    if pos.z < -183.2 or pos.z < -181.4 and pos.x < -118.5 and pos.x > -125 then
        return walk("the Merchant", V(-173.9, 65.9, -177.9), pos, "Flying insects on the way. At the fallen column press E to crouch and hold W.", "ch16_way2")
    end
    -- ==== upstairs and through the ruin ====
    if pos.y > 64.3 and pos.z > -156 or pos.z <= -156 then
        if pos.z > -156 then
            return walk("the iron door upstairs", V(-121.9, 65.9, -157.5), pos, "It opens by itself.", "ch16_door1")
        end
        -- 12/30 live: two ledges in the rubble. The game shows no F there; F works only at the very edge, looking straight ahead
        if pos.y > 65.3 and pos.x < -103.6 and pos.z > -162.5 then
            return spot("the edge", V(-104.4, 65.9, -159.2), V(-95, 66.0, -160.2), "Hold W and tap F again and again, until Leon jumps down. Then press N.", "ch16_edge1", pos)
        end
        if pos.y > 63.3 and pos.y < 65.3 and pos.x > -104.5 and pos.x < -100.6 and pos.z > -163 then
            return spot("the second edge", V(-101.35, 63.9, -160.1), V(-95, 64.0, -161), "Again hold W and tap F, until Leon jumps down. Then press N.", "ch16_edge2", pos)
        end
        return walk("the double door", V(-121.2, 65.9, -184.5), pos, "Through the ruin and up again on the other side. Flying insects. Hold W at the door, Leon pushes it open.", "ch16_door2")
    end
    -- ==== the laboratory ====
    if pos.x > -85.95 and not done("gm80_561") then
        return spot("the gate", V(-85.4, 61.5, -136.6), V(-85.9, 62.6, -136.0), "Press F to open it.", "ch16_gate", pos, { spoken = "gate" })
    end
    if not done("gm91_021") then
        return spot("the ledge", V(-95.0, 61.5, -132.9), V(-95.7, 63.0, -132.4), "Press F: Leon lifts Ashley up. Wait about 12 seconds, she lets a ladder down.", "ch16_boost", pos, { spoken = "ledge" })
    end
    if pos.y < 63.5 then
        return spot("the ladder", V(-95.7, 61.5, -133.1), V(-95.7, 63.0, -132.2), "When Ashley has let it down, hold F for one second. Leon climbs up.", "ch16_ladder", pos, { spoken = "ladder" })
    end
    return walk("the top of the ladder", V(-102.3, 65.6, -131.2), pos, "", "ch16_ladder_top")
end

if not G.hole_step_before_ch16 then G.hole_step_before_ch16 = G.hole_step end
G.hole_step = function(pos)
    if here() then
        local ok, st = pcall((RE4Access.ch16 or C).step, pos)
        if ok and st then return st end
        if not ok then log.info("[RE4Access] ch16 step error: " .. tostring(st)) end
        return nil
    end
    return G.hole_step_before_ch16(pos)
end

-- The game's own names for these say nothing useful.
C.RENAME = { ["Jet Ski"] = "the water scooter", ["Coop Jump2"] = "the gap", ["Fallen shelf"] = "the fallen shelf", ["Ladder"] = "the ladder" }
-- 12/30 live: at the scooter the F spot is called "Path point, Story event": it turned Leon away from it for a minute
function C.name_of(n)
    if n:sub(1, 10) == "Path point" then
        local p = G.player_pos()
        if p and inb(p, -311, -302, -191, -183, 21, 25) then return "the water scooter" end
    end
    return C.RENAME[n]
end
if not G.owner_rename_before_ch16 then G.owner_rename_before_ch16 = G.owner_rename or function() end end
G.owner_rename = function(n)
    if here() then return (RE4Access.ch16 or C).name_of(tostring(n)) end
    return G.owner_rename_before_ch16(n)
end
if G.icon_owner and not G.icon_owner_before_ch16 then
    G.icon_owner_before_ch16 = G.icon_owner
    G.icon_owner = function()
        local n, go = G.icon_owner_before_ch16()
        if n and here() then n = (RE4Access.ch16 or C).name_of(tostring(n)) or n end
        return n, go
    end
end

C.QUIET = { "^Blocked", "^F ready", "^Finding a", "^Story event", "^Water route", "Turn %a+ with [AD]", "^Stop, you went past", "^the water scooter", "^Route ", "^Slow down", "^Off route" }
function C.words(text)
    if not here() then return text end
    if text:find("^In the boat%.") then return "" end   -- only the water scooter is in this chapter
    if text:find("^Stealth kill, press K now") then return B.one and "Stab him, press K now!" or text end
    if text:find("^Dropped: Rocket Launcher") then C.ada_now = true return "" end
    if text:find("^No F yet") then
        local p = G.player_pos()   -- the two ledges have no F sign
        if p and inb(p, -106, -100, -163, -157, 63, 67) then return "" end
    end
    -- 12/30 controller run: in the lift after Saddler "No walking route found", and "Press F" where F must be held
    if text:find("^No walking route found to the gap") then
        local p = G.player_pos()
        if p and inb(p, -225, -212, -173, -159, 32, 70) then return "The lift is going down. Wait until it stops, then press N." end
    end
    if text:find("^F ready: the fallen shelf") then return "F ready: the fallen shelf. Hold F for 6 seconds." end
    if text:find("^F ready: the ladder") then return "F ready: the ladder. Hold F." end
    if text:find("^Low passage ahead") then
        local p = G.player_pos()
        for _, e in ipairs(p and G.enemies and G.enemies(p, 9) or {}) do
            if math.abs(e.pos.y - p.y) < 3 then return "Low passage ahead. Shoot the insects first: hold L, press K. Then press E to crouch and hold W." end
        end
    end
    if text:find("^Evade") then C.ev = os.clock() end
    if B.two and text:find("^Can't aim right now") and os.clock() - (C.ev or -9) < 3 then return "" end   -- that is his own jump aside
    if B.two and C.ada and text:find("^Rocket Launcher") then C.got = true end
    if B.one and C.down and (text:find("^F ready") or text:find("^Lunge")) then return "" end   -- loot beside him: F would open the full case
    if RE4Access.scooter and RE4Access.scooter.ski() then
        -- on the scooter only its own words: no rowing boat, no route, no F
        for _, q in ipairs(C.QUIET) do if text:find(q) then return "" end end
    end
    return text
end
if G.shorten and not G.shorten_before_ch16 then
    G.shorten_before_ch16 = G.shorten
    G.shorten = function(text)
        local M = RE4Access.ch16
        if M and M.words and type(text) == "string" and text:sub(1, 1) ~= "#" then
            local ok, t = pcall(M.words, text)
            if ok and t then
                if t == "" then return "" end
                text = t
            end
        end
        return G.shorten_before_ch16(text)
    end
end

-- ---------------- things to say and do while playing ----------------
local w = { at = 0 }
C.w = w

-- the countdown of the escape
local MARKS = { { 120, "2 minutes left." }, { 90, "1 minute 30 left." }, { 60, "1 minute left." }, { 45, "45 seconds left." }, { 30, "30 seconds left." }, { 20, "20 seconds left." }, { 10, "10 seconds left." } }
function C.clock(now)
    local ok, t = pcall(function() return sdk.get_managed_singleton("chainsaw.TimerManager"):get_field("<CurrentSecond>k__BackingField") end)
    t = ok and tonumber(t) or 0
    C.left = t
    if not w.t or t > w.t + 1 then w.t = t return end   -- a new countdown
    for _, m in ipairs(MARKS) do if w.t > m[1] and t <= m[1] and t > 0 then say(m[2], false) end end
    w.t = t
end

-- his heavy blows: action -> seconds after its start when the warning is said (measured live 12/30: the blow
-- lands 1.6 to 2.4 seconds after the start, the jump from afar after 4.3)
C.BLOWS = { [2525751492] = 0, [1092595404] = 0, [3987769608] = 0, [837450318] = 0.6, [3034372459] = 2,
    [24524187] = 0, [152971214] = 2.2, [1943887288] = 1.8, [44853740] = 0.5, [1047095415] = 0.3 }
-- 12/30 live, 40 blows: from the start of the arm's movement there are 1.6 to 2.4 seconds, Leon needs one to
-- get going, and the game shows no dodge for these. Without sight that is too short: the wind-up runs slower.
C.WINDUP = 0.5
C.WIND = { [2525751492] = 2.2, [1092595404] = 1.45, [3987769608] = 1.8, [837450318] = 2.8, [3034372459] = 4, [24524187] = 1.3, [44853740] = 2.6, [1047095415] = 2.9 }   -- its length at normal speed
function C.windup(now, a)
    local m = B.one.motion
    if not m then
        local ok, x = pcall(function() return B.one.ctx:call("get_BodyGameObject"):call("getComponent(System.Type)", sdk.typeof("via.motion.Motion")) end)
        if not ok or not x then return end
        m = x B.one.motion = x
    end
    local len = C.WIND[a or 0]
    local on = len and now - (w.act_at or now) < len / (a == 1092595404 and 0.33 or C.WINDUP)
    if on or w.windup then
        m:call("set_PlaySpeed", on and (a == 1092595404 and 0.33 or C.WINDUP) or 1.0)
        w.windup = on or nil
    end
end
-- where to run from a blow: the side with the most room (Leon often stands with his back to the railing)
function C.free(pos, dx, dz)
    local best = 10
    for _, h in ipairs({ 0.5, 1.1 }) do
        local ok, _, hit = pcall(G.clear_shot, V(pos.x, pos.y + h, pos.z), V(pos.x + dx * 10, pos.y + h, pos.z + dz * 10))
        if ok and hit and hit < best then best = hit end
    end
    return best
end
C.FSIGN = 1
function C.flee_key(pos)
    local key, best = "S", nil
    pcall(function()
        local b = B.one.ctx:call("get_BodyGameObject"):call("get_Transform"):call("get_Position")
        -- A, D and S go by where the view points, not by where he stands
        local f = math.rad(G.facing())
        local fx, fz = math.sin(f) * C.FSIGN, math.cos(f)
        local text = ""
        for _, o in ipairs({ { "S", -fx, -fz }, { "A", fz, -fx }, { "D", -fz, fx }, { "W", fx, fz } }) do
            local go = math.max(0, math.min(8, C.free(pos, o[2], o[3]) - 0.6))
            local near = 99   -- how close the way there comes to him
            for q = 1, 4 do near = math.min(near, d2(V(pos.x + o[2] * go * q / 4, 0, pos.z + o[3] * go * q / 4), b)) end
            local score = d2(V(pos.x + o[2] * go, 0, pos.z + o[3] * go), b) + math.min(near, 5) + (o[1] == "S" and 1 or 0)
            text = text .. string.format("%s room %.1f score %.1f, ", o[1], go, score)
            if not best or score > best then best, key = score, o[1] end
        end
        log.info("[RE4Access] blow: " .. text .. key)
    end)
    return key
end
function C.phase1(now, pos)
    if not w.one then
        w.one, C.down, w.tower, w.n = true, nil, nil, nil
        say("Saddler. He has eyes on his legs. Hold L: I aim at them. Press K until each one bursts. When all have burst he falls: then run to him.", true)
        return
    end
    local a = C.action()
    if a == DOWN then
        local h = C.head()
        if not C.down then
            C.down, w.tip = now, nil
            if RE4Access.route and RE4Access.route.active() then RE4Access.route.stop(true) end
            say(pad() and "He is down! Let go of aim. Run to him, I turn you. Fire when I say now." or "He is down! Let go of L. Hold Shift and W, I turn you to him.", true)
        end
        if h and not G.aim_held() and now - (w.turn or 0) > 0.12 and d2(h, pos) > 0.7 then
            w.turn = now
            pcall(G.face_point, V(h.x, pos.y + 1.45, h.z), true, true)
        end
        if h and RE4Access.route then RE4Access.route.no_block_until = os.clock() + 1 end
        return
    end
    if a ~= w.act then w.act, w.act_at, w.warned = a, now, nil end
    pcall(C.windup, now, a)
    local lead = C.BLOWS[a or 0]
    if lead and not w.warned and now - w.act_at >= lead then
        w.warned = true
        local k = C.flee_key(pos)
        say(pad() and ("Strike! Run " .. (k == "S" and "back!" or k == "A" and "left!" or k == "D" and "right!" or "forward!")) or "Strike! Shift and " .. k .. "!", true)
    end
    if C.down then
        C.down = nil
        say(a == 3502501052 and "Good hit. Back away from him, his eyes open again." or "He gets up. Back away.", true)
    end
    if a == TOWER and not w.tower then
        w.tower = now
        say("He is up on a tower, out of reach. Flying insects come: shoot them. He comes back in about 30 seconds.", true)
    elseif w.tower and a ~= TOWER and now - w.tower > 3 then
        w.tower = nil
        say("He is down in the yard again.", true)
    end
    local n = 0
    for _, e in ipairs(C.eyes()) do if e.id < 9 then n = n + 1 end end
    if w.n and n < w.n and now - (w.burst or 0) > 0.5 then
        w.burst = now
        say(n > 0 and "Eye burst. " .. n .. " left." or "Eye burst.", true)
    end
    w.n = n
end

-- 12/30 live: 14 seconds after the launcher lands he kills Leon for certain, wherever he stands (3 of 3; the
-- head's own clock _TimeFlagOnTimer). Too short without sight: the clock runs at a third of its speed and
-- waits at 11 seconds, before the blow.
C.CLOCK_SPEED, C.CLOCK_STOP = 0.33, 11
function C.slow_clock()
    local h = B.two and B.two.body:get_field("_CharaHead") or nil
    if not h then
        pcall(function() h = B.two.ctx:call("get_HeadGameObject"):call("getComponent(System.Type)", sdk.typeof("chainsaw.Ch1fcz0HeadUpdater")) end)
    end
    if not h then return end
    local t = tonumber(h:call("get__TimeFlagOnTimer")) or 0
    if C.clk and t > C.clk and t - C.clk < 2 then
        t = math.min(C.clk + (t - C.clk) * C.CLOCK_SPEED, math.max(C.clk, C.CLOCK_STOP))
        h:call("set__TimeFlagOnTimer", t + 0.0)
    end
    C.clk = t
end
function C.phase2(now, pos)
    if not w.two then
        w.two, C.ada, C.launcher, C.ada_now, C.got = true, nil, nil, nil, nil
        say("Saddler is one huge mass now. Hold L: I aim at the big eye. Press K. When I say evade, press E. Soon Ada brings a rocket launcher.", true)
        return
    end
    if C.ada_now and not C.ada and G.state_text == "In control" then
        C.ada = now
        RE4Access.speak_hold = nil
        say("Ada threw you a rocket launcher! Hold W. When I say F ready, press F.", true)
        RE4Access.speak_hold = true
        pcall(function() RE4Access.route.go(walk("the rocket launcher", LAUNCHER, pos, "", "ch16_launcher")) end)
        RE4Access.speak_hold = nil
    end
    if C.ada and not C.launcher and C.got and now - C.ada > 1 then
        C.launcher = now
        if RE4Access.route and RE4Access.route.active() then RE4Access.route.stop(true) end
        say("You have it. Now hold L and wait for fire.", true)
    end
    if C.launcher then
        if G.aim_held() then
            w.l_at = w.l_at or now
            local can = false
            pcall(function() can = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_IsShootEnable") end)
            if can and now - w.l_at > 0.9 and now - (w.fire or -10) > 2.5 then w.fire = now say("Fire! Press K!", true) end
        else
            w.l_at = nil
            if now - math.max(C.launcher, w.nag or 0) > 5 then w.nag = now say("Hold L.", true) end
        end
    end
end

function C.watch(now)
    if not here() then w.one, w.two, w.t = nil, nil, nil return end
    local pos = G.player_pos()
    if not pos or (G.is_paused and G.is_paused()) then return end
    if now - w.at < 0.06 then return end
    w.at = now
    foes()
    if B.two and C.ada then
        local okc, e = pcall(C.slow_clock)
        if not okc and not C.clk_err then C.clk_err = true log.info("[RE4Access] ch16 launcher clock: " .. tostring(e)) end
    else C.clk = nil end
    if pos.y < 45 then C.clock(now) else w.t = nil end
    if G.state_text ~= "In control" then return end
    if B.one then C.phase1(now, pos) else w.one, C.down = nil, nil end
    if B.two then C.phase2(now, pos) else w.two = nil end
    -- the shelf
    if inb(pos, -301.5, -298.5, -207.5, -204, 26, 28.5) and not C.shelf then
        local f = RE4Access.is_down(0x46)
        if f then w.f = w.f or now else
            if w.f and now - w.f > 0.7 and now - w.f < 5 then say("Too early. Hold F for 6 seconds.", true) end
            w.f = nil
        end
        if done("gm84_911") then C.shelf = true say("The way is free. Press N.", true) end
    elseif pos.x > -290 then C.shelf = nil end
    if pos.x > -100 then C.m1 = nil end
end

RE4Access.ch16 = C
if not RE4Access.ch16_watch_on then
    RE4Access.ch16_watch_on = true
    re.on_frame(function()
        local M = RE4Access.ch16
        if not M then return end
        local ok, err = pcall(M.watch, os.clock())
        if not ok and os.clock() - (M.err_at or -60) > 30 then
            M.err_at = os.clock()
            log.info("[RE4Access] ch16 watch error: " .. tostring(err))
        end
    end)
end
log.info("[RE4Access] ch16 steps loaded")
return C
