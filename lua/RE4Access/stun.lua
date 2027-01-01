-- RE4 Access: stunned enemies and cue sounds (0.39.6, 1/1/2027; asked for on Discord).
--
-- STUNNED: the game decides per enemy whether Leon's kick is possible ("Fatal" in its own
-- names: EnemyHeadUpdater.isEnableFatal(attacker), field _EnableFatalState). When that turns on
-- for an enemy within 15 m: "Stunned, 4 meters, ahead right.", and with the stun sound on, quick
-- bright pings from its side (beacon.lua) until it is over. The names come from the game's own
-- type table, NOT yet seen live: every change writes a log line "stunned:" with both values.
--
-- CUE SOUNDS (OFF by default): L locked on an enemy / on a thing, stealth kill ready, way shut.

local S = {}
local RANGE = 15
local WSET, CSET = "REAccess_stunwords_set.txt", "REAccess_cues_set.txt"
S.words = not (fs.read(WSET) or ""):find("off", 1, true)
S.cues = (fs.read(CSET) or ""):find("on", 1, true) ~= nil
local function say(t, i) RE4Access.speak(t, i) end

function S.toggle_words()
    S.words = not S.words
    pcall(fs.write, WSET, S.words and "on" or "off")
    say(S.words and "Stunned enemies are announced, with their distance and side." or "Stunned enemies are no longer announced.", true)
end
function S.toggle_cues()
    S.cues = not S.cues
    pcall(fs.write, CSET, S.cues and "on" or "off")
    if S.cues then RE4Access.sound("lock") end
    say(S.cues and "Cue sounds on. Two quick high clicks: the aim is on an enemy. One low click: the aim is on a thing. Three rising notes: stealth kill ready. A low falling buzz: you can't get there or open it now." or "Cue sounds off.", true)
end
-- name: lock, lockthing, stealth, shut
function S.cue(name)
    if S.cues then RE4Access.sound(name) end
end

-- "Shut" goes with the sentence that says why. text = the English sentence, before translation.
local SHUT = { "later in the story", "^No walking route", "no walking way", ", locked, needs the ", "which you don't have yet", "a key you don't have yet" }
local shut_at = -10
function S.on_text(text)
    if not S.cues or type(text) ~= "string" then return end
    local G = RE4Access.game
    if not G or G.state_text ~= "In control" or RE4Access.controls and RE4Access.controls.menu_open then return end
    for _, p in ipairs(SHUT) do
        if text:find(p) then
            local now = os.clock()
            if now - shut_at > 0.8 then shut_at = now RE4Access.sound("shut") end
            return
        end
    end
end

-- true / false, and the raw field for the log
function S.state(ctx, me)
    local hu = ctx:call("get_HeadUpdater")
    if not hu then return false end
    local okf, f = pcall(function() return tonumber(hu:get_field("_EnableFatalState")) end)
    local okm, m = pcall(function() return hu:call("isEnableFatal", me) end)
    f = okf and f or nil
    if okm and type(m) == "boolean" then return m, f, m end
    return f ~= nil and f ~= 0, f, nil
end

local on, said_n, at = {}, 0, 0   -- on[key] = { since =, said =, pos =, dist =, seen = }
function S.target()   -- the nearest stunned enemy: position, distance
    local best
    for _, o in pairs(on) do if o.live and (not best or o.dist < best.dist) then best = o end end
    if best then return best.pos, best.dist end
end
function S.reset() on = {} end

function S.update(now)
    if now - at < 0.1 then return end
    at = now
    local G = RE4Access.game
    if not G or G.state_text ~= "In control" or G.is_dead or G.halted() or RE4Access.is_ashley and RE4Access.is_ashley() then on = {} return end
    if not S.words and not (RE4Access.beacon and RE4Access.beacon.stun ~= "off") then on = {} return end
    local pos = G.player_pos()
    if not pos then return end
    local me = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
    if not me then return end
    local danger = false
    for _, o in pairs(on) do o.live = false end
    for _, e in ipairs(G.enemies(pos, RANGE)) do
        if math.abs(e.pos.y - pos.y) < 3 then
            -- one that has not noticed Leon is a stealth kill, not a stunned one
            local oka, aware = pcall(function() return tonumber(e.ctx:get_field("<TargetFindState>k__BackingField")) end)
            local ok, st, f, m = pcall(S.state, e.ctx, me)
            st = ok and st and not (oka and aware == 0)
            local o = on[e.key]
            if st then
                if not o then
                    o = { since = now }
                    on[e.key] = o
                    log.info(string.format("[RE4Access] stunned: yes, %.1f m, game says %s, field %s", e.dist, tostring(m), tostring(f)))
                end
                o.live, o.seen, o.pos, o.dist = true, now, e.pos, e.dist
            elseif e.dist < 3.5 and aware ~= 0 then danger = true end
        end
    end
    local new
    for k, o in pairs(on) do
        -- a flicker of a few frames is the same stun
        if not o.live and now - o.seen > 0.5 then
            log.info(string.format("[RE4Access] stunned: over after %.1f s", o.seen - o.since))
            on[k] = nil
        elseif o.live and not o.said and now - o.since >= 0.1 and (not new or o.dist < new.dist) then new = o end
    end
    if not new then return end
    for _, o in pairs(on) do o.said = true end
    if not S.words or G.combat_quiet then return end
    said_n = said_n + 1
    say("Stunned, " .. G.describe_position(new.pos, pos, G.facing()) .. "." .. (said_n <= 3 and " Run to it and press F to kick." or ""), not danger)
end

re.on_frame(function()
    if RE4Access.stun ~= S then return end
    local ok, e = pcall(S.update, os.clock())
    if not ok and not S.err then S.err = true log.info("[RE4Access] stun: " .. tostring(e)) end
end)

RE4Access.stun = S
return S
