-- RE4 Access: following an enemy and sneaking up on it (0.35.0, 12/22/2026).
--
-- Forum: "the tracker lost the enemy at about 7 meters", and "I crouch-walk toward him,
-- but he spots me first". Before, the walk to an enemy was forgotten without a word as
-- soon as its route ended for any reason, and it led straight at the enemy's face.
--
-- Pick an enemy in the Enemies list, then Shift+Backslash (controller: Walk there).
--   It has seen you: the walk follows it wherever it goes, stops 3 meters short, and goes
--     on when it moves away, until it is dead or you press Shift+Backslash again.
--   It has NOT seen you: the walk goes round behind its back, out of its view where there
--     is a way. You hear when to crouch, when it gets suspicious, when it saw you, and
--     when to press K for the stealth kill (the game shows a knife icon, Gui_ui2200, from
--     about 0.9 m; K = slash does it, found live 12/22).

local K = {}
local function G() return RE4Access.game end
local function R() return RE4Access.route end
local function say(t, i) RE4Access.speak(t, i ~= false) end
local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function xyz(q) return { x = q.x, y = q.y, z = q.z } end
local NAME = "the enemy"
K.NAME = NAME
-- walking walls (layer 2) can be invisible fences you see through; layer 8 is what stops bullets
-- and looks (12/22 live: open from 25 m, he noticed Leon crouched at 16 m)
local SIGHT = { layer = 8, mask = 0xFFFFFFFF, group = 0 }
local VIEW, VIEW_COS = 25, math.cos(math.rad(65))   -- how far and how wide it is taken to see

-- ---------------- facts about an enemy ----------------
function K.awareness(ctx)   -- 0 has not seen you, 1 suspicious, 2 alerted; nil unknown
    local ok, v = pcall(function() return ctx:get_field("<TargetFindState>k__BackingField") end)
    return ok and tonumber(v) or nil
end
function K.live(ctx)
    local ok, v = pcall(function() return ctx:call("get_HitPoint"):call("get_IsLive") end)
    return ok and v
end
-- where it looks, on the ground (length 1), or nil
function K.forward(ctx)
    local ok, f = pcall(function()
        local q = ctx:call("get_BodyGameObject"):call("get_Transform"):call("get_Rotation")
        return { x = 2 * (q.x * q.z + q.w * q.y), z = 1 - 2 * (q.x * q.x + q.y * q.y) }
    end)
    if not ok or not f then return nil end
    local l = math.sqrt(f.x * f.x + f.z * f.z)
    if l < 0.2 then return nil end
    return { x = f.x / l, z = f.z / l }
end
-- "back" / "side" / "front": which part of it you are at
function K.side_of(ctx, pos)
    local f = K.forward(ctx)
    local ok, q = pcall(function() return ctx:call("get_Position") end)
    if not f or not ok or not q then return nil end
    local dx, dz = pos.x - q.x, pos.z - q.z
    local l = math.sqrt(dx * dx + dz * dz)
    if l < 0.05 then return "back" end
    local c = (dx * f.x + dz * f.z) / l
    return c < -0.5 and "back" or c < 0.35 and "side" or "front"
end
-- spoken after an enemy in the lists
function K.note(ctx, pos)
    if K.awareness(ctx) ~= 0 then return "" end
    local s = K.side_of(ctx, pos)
    return s == "back" and ", has not seen you, its back is to you"
        or s == "front" and ", has not seen you, but looks your way" or ", has not seen you"
end
local function crouched()
    local ok, c = pcall(function() return sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_IsCrouch") end)
    return not ok or c == true
end

-- ---------------- the way round behind it ----------------
-- everyone near who has not seen Leon yet: { pos, fwd }
local function watchers(pos)
    local out = {}
    for _, e in ipairs(G().enemies(pos, 30)) do
        if (K.awareness(e.ctx) or 2) < 2 then
            local f = K.forward(e.ctx)
            if f then out[#out + 1] = { pos = e.pos, f = f } end
        end
    end
    return out
end
local function seen_at(p, ws)
    for _, w in ipairs(ws) do
        local dx, dz = p.x - w.pos.x, p.z - w.pos.z
        local l = math.sqrt(dx * dx + dz * dz)
        if l < VIEW and l > 0.3 and math.abs((p.y or w.pos.y) - w.pos.y) < 4 and (dx * w.f.x + dz * w.f.z) / l > VIEW_COS then
            local hit = R().cast(w.pos.x, w.pos.y + 1.5, w.pos.z, p.x, (p.y or w.pos.y) + 0.9, p.z, SIGHT)
            if not hit then return true end
        end
    end
    return false
end
local function score(pts, ws)
    local len, seen = 0, 0
    for i = 2, #pts do
        local a, b = pts[i - 1], pts[i]
        local l = d2(a, b)
        len = len + l
        local n = math.max(1, math.floor(l / 1.2 + 0.5))
        for k = 1, n do
            local t = k / n
            if seen_at({ x = a.x + (b.x - a.x) * t, y = (a.y or 0) + ((b.y or 0) - (a.y or 0)) * t, z = a.z + (b.z - a.z) * t }, ws) then seen = seen + l / n end
        end
    end
    return len + seen * 6, len, seen
end
local function leg(a, b)
    local ok, pts = pcall(R().nav_points, a, b)
    if not ok or not pts or #pts == 0 then return nil end
    local e = pts[#pts]
    if pts.snap and d2(pts.snap, b) > 0.8 then return nil end
    if R().split_at_link then local _, link = R().split_at_link(pts) if link then return nil end end
    return pts
end
-- best path to a spot behind the enemy: points, length, metres in view
function K.plan_behind(pos, q, f)
    local from, ws = xyz(pos), watchers(pos)
    local goal
    for _, back in ipairs({ 1.1, 0.8, 1.6 }) do
        for _, turn in ipairs({ 0, 35, -35 }) do
            local a = math.rad(turn)
            local bx, bz = -(f.x * math.cos(a) + f.z * math.sin(a)), -(-f.x * math.sin(a) + f.z * math.cos(a))
            local g = { x = q.x + bx * back, y = q.y, z = q.z + bz * back }
            if leg(from, g) then goal = g break end
        end
        if goal then break end
    end
    if not goal then return nil end
    local best, bs, bl, bseen
    local function try(pts)
        local s, l, seen = score(pts, ws)
        if not bs or s < bs then best, bs, bl, bseen = pts, s, l, seen end
    end
    try(leg(from, goal))
    if bseen > 0.5 then
        local base = math.atan(-f.x, -f.z)   -- heading of its back
        for _, r in ipairs({ 5, 9 }) do
            for _, turn in ipairs({ 0, 50, -50, 95, -95 }) do
                local a = base + math.rad(turn)
                local v = { x = q.x + math.sin(a) * r, y = q.y, z = q.z + math.cos(a) * r }
                local l1 = leg(from, v)
                local l2 = l1 and leg(v, goal)
                if l2 then
                    local pts = {}
                    for _, p in ipairs(l1) do pts[#pts + 1] = p end
                    for i = 2, #l2 do pts[#pts + 1] = l2[i] end
                    try(pts)
                end
            end
        end
    end
    if best then best.strict = true end   -- go_points must not cut the corners into its view
    return best, bl, bseen
end

-- ---------------- following ----------------
local S = nil    -- { ctx, key, goal, fwd, at, plan_at, near, aware, ... }
function K.active() return S ~= nil end
function K.sneaking() return S ~= nil and S.aware == 0 end
function K.position()
    if not S then return nil end
    local ok, q = pcall(function() return S.ctx:call("get_Position") end)
    return ok and q and xyz(q) or nil
end
local function quiet(fn)
    RE4Access.speak_mute = true
    local ok, r = pcall(fn)
    RE4Access.speak_mute = nil
    if not ok then log.info("[RE4Access] stalk: " .. tostring(r)) end
    return ok and r
end
local function stop_route() if R().active() then R().stop(true) end end
function K.stop(text)
    S = nil
    G().chase = nil
    stop_route()
    if text then say(text) end
end
-- Shift+Backslash while following: stop. True = handled here.
function K.toggle_off()
    if not S then return false end
    local sel = G().get_selected and G().get_selected()
    if sel and sel.key ~= S.key and not RE4Access.is_down(0x57) then K.stop() return false end   -- another thing was picked: go there
    if R().active() and G().keep_route() then return true end
    K.stop("Stopped following the enemy.")
    return true
end

local function plan(pos, q, now, keep)
    S.plan_at, S.goal, S.fwd = now, q, K.forward(S.ctx)
    if S.aware ~= 2 and S.fwd and d2(pos, q) < 40 then
        local ok, pts, len, seen = pcall(K.plan_behind, pos, q, S.fwd)
        if not ok then log.info("[RE4Access] stalk plan: " .. tostring(pts)) pts = nil end
        if pts then
            S.how, S.len, S.seen = "behind", len, seen
            log.info(string.format("[RE4Access] stalk: behind, %.1f m, %.1f m in view", len, seen))
            quiet(function() R().go_points(pts, NAME, nil, nil, true) end)
            if R().active() then return true end
        end
    end
    if keep and R().active() then return true end   -- only looking for a way behind it: none yet, stay on this route
    S.how = "direct"
    quiet(function() R().go({ name = NAME, pos = q }) end)
    if R().active() then S.fails = 0 return true end
    S.fails = (S.fails or 0) + 1
    log.info(string.format("[RE4Access] stalk: no route, try %d, enemy (%.1f,%.1f,%.1f) %.1f m", S.fails, q.x, q.y, q.z, d2(pos, q)))
    return false
end

function K.start(sel)
    local pos = G().player_pos()
    if not pos or not sel or not sel.ctx then return end
    stop_route()
    S = { ctx = sel.ctx, key = sel.key, at = 0, aware = K.awareness(sel.ctx), mark = 99 }
    local q = K.position()
    if not q then S = nil return end
    if not K.live(S.ctx) then S = nil say("This enemy is already dead.") return end
    local now = os.clock()
    local ok = plan(pos, q, now)
    S.mark = d2(pos, q) - 1   -- no "10 meters" when it starts at 4
    local m = math.max(1, math.floor(d2(pos, q) + 0.5))
    if S.aware == 0 or S.aware == 1 then
        local way = S.how == "behind" and ((S.seen or 0) > 1.5 and " I lead you behind it. Part of the way is in its view." or " I lead you behind it, out of its view.") or ""
        say("Enemy, " .. m .. (m == 1 and " meter" or " meters") .. (S.aware == 1 and ". It is suspicious, but has not found you." or ". It has not seen you.") .. way .. (crouched() and "" or " Press E to crouch.") .. " Then hold W.")
        S.crouch_at = now
    else
        say("Following the enemy, " .. m .. (m == 1 and " meter. " or " meters. ") .. (ok and "Hold W." or "No walking way to it right now, I keep watching it."))
    end
end

-- the game's own "stealth kill possible" icon
local icon = {}
function K.ready()
    local ok, on = pcall(function()
        if not icon.gui or os.clock() - icon.at > 20 then
            local sm = sdk.get_native_singleton("via.SceneManager")
            local sc = sdk.call_native_func(sm, sdk.find_type_definition("via.SceneManager"), "get_CurrentScene")
            local go = sc:call("findGameObject(System.String)", "Gui_ui2200")
            icon.gui, icon.at = go and go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI")), os.clock()
            icon.beh = go and go:call("getComponent(System.Type)", sdk.typeof("chainsaw.StealthKillIconGuiBehavior"))
        end
        -- "enabled" is also true before its first use, but then it holds no knife (-1)
        return icon.gui and icon.beh and icon.gui:call("get_Enabled") and icon.beh:get_field("<CurrItemId>k__BackingField") ~= -1 or false
    end)
    if not ok then icon.gui = nil end
    return ok and on or false
end
local ready_at, ready_was = -10, false
local function watch_icon(now)
    local on = K.ready()
    if on and (not ready_was or now - ready_at > 4) then
        ready_at = now
        if RE4Access.stun then RE4Access.stun.cue("stealth") end
        say("Stealth kill, press K now!")
    end
    if on then K.on_at = now end
    ready_was = on
    return on
end
-- K was pressed on the cue a moment ago
function K.killing() return K.k_at ~= nil and os.clock() - K.k_at < 4 end
local function face(q, pos) G().face_point({ x = q.x, y = pos.y + 1.45, z = q.z }, true, true) end
local function off_heading(q, pos)
    local w = math.deg(math.atan(q.x - pos.x, q.z - pos.z))
    return math.abs((w - (G().facing() or w) + 180) % 360 - 180)
end

local AWARE_TEXT = { [0] = "It calmed down. Go on with W.", [1] = "It is suspicious! Stop, let go of W.", [2] = "It saw you! Hold L and press K." }
function K.update(pos, now)
    if RE4Access.is_down(0x4B) and now - (K.on_at or -10) < 0.6 then K.k_at = now end
    if now - (K.icon_at or 0) > 0.2 then
        K.icon_at = now
        if not G().aim_held() then K.is_ready = watch_icon(now) end
    end
    if not S or now - S.at < 0.2 then return end
    S.at = now
    -- N or another walk was started: that one goes first
    if R().active() and R().name() and R().name() ~= NAME then log.info("[RE4Access] stalk: other route " .. tostring(R().name())) S = nil return end
    if not K.live(S.ctx) then log.info("[RE4Access] stalk: enemy dead") K.stop() return end   -- game.lua says "Enemy down"
    local q = K.position()
    if not q then
        -- unloaded for a moment (another room): keep it for 5 s before giving up, and say so
        S.gone = S.gone or now
        if now - S.gone > 5 then log.info("[RE4Access] stalk: enemy unloaded") K.stop("Lost the enemy.") end
        return
    end
    S.gone = nil
    local d = math.sqrt((q.x - pos.x) ^ 2 + (q.z - pos.z) ^ 2)
    if d > 60 then log.info("[RE4Access] stalk: too far") K.stop("The enemy is too far away. Stopped following.") return end
    local dir = G().describe_position(q, pos, G().facing())
    -- has it noticed?
    local aw = K.awareness(S.ctx)
    if aw ~= S.aware then
        log.info(string.format("[RE4Access] stalk: awareness %s -> %s at %.1f m, %s, crouched %s", tostring(S.aware), tostring(aw), d, tostring(K.side_of(S.ctx, pos)), tostring(crouched())))
        local was = S.aware
        S.aware, S.behind_said = aw, nil
        if AWARE_TEXT[aw] and was then say(AWARE_TEXT[aw]) end
        if aw ~= 1 then S.plan_at = nil stop_route() end
    end
    if G().aim_held() then return end   -- aiming: leave the camera alone
    if S.aware == 0 or S.aware == 1 then
        local side = K.side_of(S.ctx, pos)
        if d < 15 and not crouched() and now - (S.crouch_at or -100) > 8 then
            S.crouch_at = now
            say("Press E to crouch, or it hears you.")
        end
        if d < 2.0 and math.abs(q.y - pos.y) < 1.5 then
            stop_route()
            -- keep Leon turned to it: the kill only works facing it from under 1 m
            if off_heading(q, pos) > 12 and now - (S.face_at or -10) > 0.5 then S.face_at = now face(q, pos) end
            if not K.is_ready and (not S.behind_said or now - S.behind_said > 6) then
                S.behind_said = now
                say(side == "back" and "Right behind it. Tap W, small steps, until I say press K." or "Right next to it. Tap W, small steps, until I say press K.")
            end
            return
        end
        S.behind_said = nil
        -- the way ahead comes into somebody's view: wait here until he looks away
        if S.aware == 0 and d > 2.5 and now - (S.eye_at or -10) > 0.4 then
            S.eye_at = now
            local ws, risky = watchers(pos), false
            local here = seen_at(xyz(pos), ws)
            for _, far in ipairs({ 1.2, 2.4 }) do
                local p = R().spot_ahead(far)
                if p and seen_at(p, ws) then risky = true break end
            end
            if K.debug then
                local f = K.forward(S.ctx) or { x = 0, z = 0 }
                local l = math.max(d, 0.01)
                local h1, d1 = R().cast(q.x, q.y + 1.5, q.z, pos.x, pos.y + 1.0, pos.z)
                local h2, d2x = R().cast(q.x, q.y + 1.5, q.z, pos.x, pos.y + 1.0, pos.z, { layer = 8, mask = 0xFFFFFFFF, group = 0 })
                log.info(string.format("[RE4Access] stalk dbg: d %.1f me (%.1f %.1f %.1f) him (%.1f %.1f %.1f) angle %.0f wall %s l8 %s watchers %d here %s ahead %s", d, pos.x, pos.y, pos.z, q.x, q.y, q.z,
                    math.deg(math.acos(math.max(-1, math.min(1, ((pos.x - q.x) * f.x + (pos.z - q.z) * f.z) / l)))), h1 and string.format("%.1f", d1) or "free", h2 and string.format("%.1f", d2x) or "free", #ws, tostring(here), tostring(risky)))
            end
            if risky or here then
                S.clear_since = nil
                if not S.eyes then
                    S.eyes = now
                    log.info(string.format("[RE4Access] stalk: in view ahead at %.1f m, here %s", d, tostring(here)))
                    say(here and "It looks your way! Step back with S, out of its view." or "Stop here. The next steps are in its view. Wait until I say go.")
                elseif here and d < 20 and now - (S.here_at or S.eyes) > 5 then
                    S.here_at = now
                    say("It can see you here. Step back with S.")
                elseif now - S.eyes > 12 and not S.eyes_long then
                    S.eyes_long = true
                    say("It keeps looking this way. You can wait, shoot it from here, or go on and fight.")
                end
            elseif S.eyes then
                S.clear_since = S.clear_since or now
                if now - S.clear_since > 0.7 then
                    S.eyes, S.eyes_long, S.clear_since = nil, nil, nil
                    say("Go now, it looks away.")
                end
            end
        end
        for _, m in ipairs({ 4, 6, 10 }) do   -- the nearest mark only
            if d <= m and S.mark > m then S.mark = m say("Enemy " .. m .. " meters. " .. (m == 4 and "Slowly." or ""), false) break end
        end
        if d > S.mark + 4 then S.mark = 99 end
        -- it walked on or turned: a new way behind it
        local f = K.forward(S.ctx)
        local turned = f and S.fwd and (f.x * S.fwd.x + f.z * S.fwd.z) < 0.6
        local since = now - (S.plan_at or -100)
        if since > 1.2 and (not R().active() or d2(q, S.goal) > 1.5 or turned) then plan(pos, q, now)
        elseif S.how == "direct" and since > 3 and not (R().current_action and R().current_action()) then plan(pos, q, now, true)
            if S and S.how == "behind" and not S.way_said then S.way_said = true say("I lead you behind it now.", false) end
        end
        return
    end
    -- it knows about you: follow until it is dead
    if d < 3.2 and math.abs(q.y - pos.y) < 2 then
        S.far_since = nil
        if not S.near then
            S.near = true
            stop_route()
            G().face_point({ x = q.x, y = q.y + 1.2, z = q.z }, false, true)
            say("Enemy right in front, " .. math.floor(d + 0.5) .. " meters. Hold L and press K to shoot, or hold Space and press K to slash.")
        end
        return
    end
    if S.near then
        -- stepped back a little: no talk until it is really away
        if d < 4.5 then return end
        S.far_since = S.far_since or now
        if now - S.far_since < 0.8 then return end
        S.near, S.far_since, S.plan_at = nil, nil, nil
        say("It moved away, " .. dir .. ". Hold W to follow.")
    end
    local since = now - (S.plan_at or -100)
    local moved = S.goal and d2(q, S.goal) or 99
    local gap = (S.fails or 0) > 2 and 3 or 1
    if since > gap and (moved > 2 or not R().active()) then
        local ok = plan(pos, q, now)
        if S and not ok and now - (S.no_way_at or -100) > 12 then
            S.no_way_at = now
            say("No walking way to the enemy right now. It is " .. dir .. ". I keep watching it.")
        end
    end
end

RE4Access.stalk = K
return K
