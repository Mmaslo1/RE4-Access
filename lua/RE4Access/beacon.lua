-- RE4 Access: direction sound (0.35.0, 12/22/2026; asked for by three players on the
-- forum, the idea is known from the Resident Access mod for RE1). OFF by default.
--
-- A soft knock from the side where the target is: the next point of your route, else the
-- enemy you follow, else the thing you picked in a list. In the middle with a second,
-- higher knock = you face it. Faster = closer. Duller = behind you.
-- The plugin plays it (REAccess_beacon.txt, rewritten 10 times a second).

local B = {}
local FILE, SET = "REAccess_beacon.txt", "REAccess_beacon_set.txt"
B.LEVELS = { "off", "quiet", "medium", "loud" }
local VOL = { quiet = 0.25, medium = 0.5, loud = 1.0 }
B.level = (fs.read(SET) or ""):match("%a+") or "off"
if not VOL[B.level] then B.level = "off" end

local function say(t) RE4Access.speak(t, true) end
-- d = 1 louder, -1 quieter, both stop at the end; without d round and round (A, Enter)
local function step(level, d)
    local i = 1
    for k, v in ipairs(B.LEVELS) do if v == level then i = k end end
    if d then return B.LEVELS[math.max(1, math.min(#B.LEVELS, i + d))] end
    return B.LEVELS[i % #B.LEVELS + 1]
end
function B.next_level(d)
    B.level = step(B.level, d)
    pcall(fs.write, SET, B.level)
    if B.level == "off" then say("Direction sound off.")
    else say("Direction sound " .. B.level .. ". It knocks from the side where your route or the picked thing is. Two knocks in the middle: you face it. Faster: you are closer.") end
end

-- where the sound comes from now, or nil for silence
function B.target(pos)
    local G, R = RE4Access.game, RE4Access.route
    if R and R.active() then
        local p = R.steer_point and R.steer_point() or R.next_point()
        if p then return p, R.left(pos) end
        return nil
    end
    local K = RE4Access.stalk
    local t = K and K.position and K.position() or G.selected_pos and G.selected_pos()
    if not t then return nil end
    local d = math.sqrt((t.x - pos.x) ^ 2 + (t.z - pos.z) ^ 2)
    if d < 1.2 or d > 80 then return nil end
    return t, d
end

-- 12/24 attack sound (forum: words are too slow when five enemies close in). The same knocks, very
-- fast, for 0.7 s from the side an enemy runs at you from. OFF by default, its own setting.
local ASET = "REAccess_attacksound_set.txt"
B.attack = (fs.read(ASET) or ""):match("%a+") or "off"
if not VOL[B.attack] then B.attack = "off" end
function B.next_attack_level(d)
    B.attack = step(B.attack, d)
    pcall(fs.write, ASET, B.attack)
    if B.attack == "off" then say("Attack sound off.")
    else say("Attack sound " .. B.attack .. ". Fast knocks from the side an enemy runs at you from. Duller means behind you.") end
end
-- 12/26 enemy sound (Discord: like Silent Hill f): a low double knock from the nearest enemy within 15 m,
-- also while you hold the knife. OFF by default. It has priority over the direction sound.
local ESET = "REAccess_enemysound_set.txt"
B.enemy = (fs.read(ESET) or ""):match("%a+") or "off"
if not VOL[B.enemy] then B.enemy = "off" end
function B.next_enemy_level(d)
    B.enemy = step(B.enemy, d)
    pcall(fs.write, ESET, B.enemy)
    if B.enemy == "off" then say("Enemy sound off.")
    else say("Enemy sound " .. B.enemy .. ". A low growl from the nearest enemy, up to 15 meters. Faster means closer, duller means behind you.") end
end
-- 1/1/2027 stun sound (Discord): quick bright pings from an enemy Leon can kick now (stun.lua), until
-- the chance is over. OFF by default. Only the attack sound goes before it.
local SSET = "REAccess_stunsound_set.txt"
B.stun = (fs.read(SSET) or ""):match("%a+") or "off"
if not VOL[B.stun] then B.stun = "off" end
function B.next_stun_level(d)
    B.stun = step(B.stun, d)
    pcall(fs.write, SSET, B.stun)
    if B.stun == "off" then say("Stun sound off.")
    else say("Stun sound " .. B.stun .. ". Quick bright pings from a stunned enemy, as long as you can kick it. A third ping: you face it. Faster means closer, duller means behind you.") end
end
local near = { at = 0 }
local function nearest_enemy(G, pos, now)
    if now - near.at > 0.25 then
        near.at, near.ctx = now, nil
        for _, e in ipairs(G.enemies(pos, 15)) do   -- nearest first is not promised: compare
            if math.abs(e.pos.y - pos.y) < 4 and e.ctx:call("get_HitPoint"):call("get_IsLive") and (not near.ctx or e.dist < near.d) then
                near.ctx, near.d = e.ctx, e.dist
            end
        end
    end
    if not near.ctx then return nil end
    local q = near.ctx:call("get_Position")
    return q, math.sqrt((q.x - pos.x) ^ 2 + (q.z - pos.z) ^ 2)
end
local foe   -- { pos =, till = }
function B.attack_from(p)
    if B.attack ~= "off" then foe = { pos = { x = p.x, z = p.z }, till = os.clock() + 0.7 } end
end

local at = 0
re.on_frame(function()
    if RE4Access.beacon ~= B or B.level == "off" and B.enemy == "off" and B.stun == "off" and not foe then return end
    local now = os.clock()
    if now - at < 0.1 then return end
    at = now
    local G = RE4Access.game
    if foe then
        if now > foe.till or not G or G.is_dead or G.halted() then foe = nil return end
        local pos, f = G.player_pos(), G.facing()
        if not pos or not f then return end
        local h = math.deg(math.atan(foe.pos.x - pos.x, foe.pos.z - pos.z))
        fs.write(FILE, string.format("%.0f %.1f %.2f END\n", -((h - f + 540) % 360 - 180), 1.0, VOL[B.attack]))
        return
    end
    if not G or G.state_text ~= "In control" or G.is_dead or RE4Access.controls and RE4Access.controls.menu_open then return end
    local okp, paused = pcall(G.halted)   -- 12/27: also while the case is open
    if B.stun ~= "off" and not (okp and paused) and RE4Access.stun and G.has_focus() then
        local ok, q, d = pcall(RE4Access.stun.target)
        local pos, f = G.player_pos(), G.facing()
        if ok and q and pos and f then
            local h = math.deg(math.atan(q.x - pos.x, q.z - pos.z))
            fs.write(FILE, string.format("%.0f %.1f %.2f STUN\n", -((h - f + 540) % 360 - 180), d, VOL[B.stun]))
            return
        end
    end
    if B.enemy ~= "off" and not (okp and paused) and G.has_focus() then
        local pos, f = G.player_pos(), G.facing()
        if pos and f then
            local ok, q, d = pcall(nearest_enemy, G, pos, now)
            if ok and q then
                local h = math.deg(math.atan(q.x - pos.x, q.z - pos.z))
                fs.write(FILE, string.format("%.0f %.1f %.2f ENEMY\n", -((h - f + 540) % 360 - 180), d, VOL[B.enemy]))
                if now - (near.wrote or -100) > 5 then log.info(string.format("[RE4Access] enemy sound on, %.1f m", d)) end
                near.wrote = now
                return
            end
        end
    end
    if B.level == "off" then return end
    if okp and paused or G.aim_held() or RE4Access.menu and RE4Access.menu.item_picture then return end
    if not G.has_focus() then return end
    local pos, f = G.player_pos(), G.facing()
    if not pos or not f then return end
    local ok, t, d = pcall(B.target, pos)
    if not ok or not t then return end
    local h = math.deg(math.atan(t.x - pos.x, t.z - pos.z))
    -- compass headings here grow to the LEFT (see relative() in game.lua), the sound wants right = plus
    local a = -((h - f + 540) % 360 - 180)
    fs.write(FILE, string.format("%.0f %.1f %.2f END\n", a, d or 10, VOL[B.level]))
end)

RE4Access.beacon = B
return B
