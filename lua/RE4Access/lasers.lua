-- RE4 Access: red laser beams from laser turrets (GmLaserTurret). Touching one kills at once.
-- 12/22: the user died twice on the way to the Pearl Bangle, because
-- only the N paths knew the beams; item routes led straight through, warned 1.8 m before.
-- Used by route.lua (planning + a check while walking) and by the lists; warns early by itself.
local G = RE4Access.game
if not G then return {} end
local L = {}
local t_turret = sdk.typeof("chainsaw.GmLaserTurret")
local function V(x, y, z) return { x = x, y = y, z = z } end
local function say(t, i) if RE4Access.speak then RE4Access.speak(t, i ~= false) end end

-- ---------------- the live beams ----------------
local tc = { at = -10, list = {} }
local function turrets()
    local now = os.clock()
    if now - tc.at < 3 then return tc.list end
    tc.at = now
    local out = {}
    pcall(function()
        local gm = sdk.get_managed_singleton("chainsaw.GimmickManager")
        for _, e in ipairs(gm:get_field("_Core"):get_field("_entries"):get_elements()) do
            local core = e:get_field("value")
            if core then
                pcall(function()
                    local go = core:call("get_GameObject")
                    local gn = go:call("get_Name")
                    if not gn:find("gm84_587", 1, true) and not gn:find("レーザータレット", 1, true) then return end   -- 12/30 Ch15: this one has no number
                    local c = go:call("getComponent(System.Type)", t_turret)
                    local p = go:call("get_Transform"):call("get_Position")
                    if c then out[#out + 1] = { go = go, c = c, pos = V(p.x, p.y, p.z), key = string.format("%.0f,%.0f", p.x, p.z) } end
                end)
            end
        end
    end)
    tc.list = out
    return out
end
-- Each beam is a flat triangle: origin o, ends a and b. No IsDie test here: that flag means
-- "this turret killed Leon", not "broken" (it hid turret 1's beam, live 12/22).
local sc = { at = -10, list = {} }
function L.sheets()
    local now = os.clock()
    if now - sc.at < 0.15 then return sc.list end
    sc.at = now
    local out = {}
    for _, t in ipairs(turrets()) do
        pcall(function()
            local ls, len, ends, o = t.c:get_field("_Lasers"), t.c:get_field("_LaserLength"), {}, nil
            pcall(function() len = t.c:get_field("_LaserEffectLengths"):call("get_Item", t.c:get_field("_NowIndex")) + 0.3 end)
            -- (a beam cut short by a wall keeps its short length; otherwise the longer of the two)
            pcall(function() local full = t.c:get_field("_LaserLength") if len > full * 0.75 then len = math.max(len, full + 0.2) end end)
            for i = 0, ls:call("get_Count") - 1 do
                local lo = ls:call("get_Item", i)
                if lo:call("get_DrawSelf") then
                    local tr = lo:call("get_Transform")
                    local a, r = tr:call("get_Position"), tr:call("get_Rotation")
                    o = V(a.x, a.y, a.z)
                    ends[#ends + 1] = V(a.x + 2 * (r.x * r.z + r.w * r.y) * len, a.y + 2 * (r.y * r.z - r.w * r.x) * len, a.z + (1 - 2 * (r.x * r.x + r.y * r.y)) * len)
                end
            end
            if not o or #ends ~= 2 then return end
            local s = { o = o, a = ends[1], b = ends[2], turret = t }
            for _, k in ipairs({ "x", "y", "z" }) do
                s["min" .. k] = math.min(o[k], ends[1][k], ends[2][k])
                s["max" .. k] = math.max(o[k], ends[1][k], ends[2][k])
            end
            out[#out + 1] = s
        end)
    end
    sc.list = out
    return out
end

local function seg_tri(ax, ay, az, bx, by, bz, t)
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local e1x, e1y, e1z = t.a.x - t.o.x, t.a.y - t.o.y, t.a.z - t.o.z
    local e2x, e2y, e2z = t.b.x - t.o.x, t.b.y - t.o.y, t.b.z - t.o.z
    local hx, hy, hz = dy * e2z - dz * e2y, dz * e2x - dx * e2z, dx * e2y - dy * e2x
    local a = e1x * hx + e1y * hy + e1z * hz
    if math.abs(a) < 1e-6 then return false end
    local f = 1 / a
    local sx, sy, sz = ax - t.o.x, ay - t.o.y, az - t.o.z
    local u = f * (sx * hx + sy * hy + sz * hz)
    if u < 0 or u > 1 then return false end
    local qx, qy, qz = sy * e1z - sz * e1y, sz * e1x - sx * e1z, sx * e1y - sy * e1x
    local v = f * (dx * qx + dy * qy + dz * qz)
    if v < 0 or u + v > 1 then return false end
    local tt = f * (e2x * qx + e2y * qy + e2z * qz)
    return tt >= 0 and tt <= 1
end
-- Leon standing at (x,y,z), `pad` metres of room on every side: the beam he touches, or nil.
local HEIGHTS = { 0.1, 0.6, 1.1, 1.7 }
function L.body_hit(x, y, z, pad, sheets)
    local g = pad * 0.7071
    for _, t in ipairs(sheets or L.sheets()) do
        if x > t.minx - pad and x < t.maxx + pad and z > t.minz - pad and z < t.maxz + pad and y + 1.9 > t.miny and y < t.maxy then
            for _, h in ipairs(HEIGHTS) do
                local yy = y + h
                if seg_tri(x - pad, yy, z, x + pad, yy, z, t) or seg_tri(x, yy, z - pad, x, yy, z + pad, t)
                    or seg_tri(x - g, yy, z - g, x + g, yy, z + g, t) or seg_tri(x - g, yy, z + g, x + g, yy, z - g, t) then return t end
            end
            if seg_tri(x, y + 0.05, z, x, y + 1.85, z, t) then return t end
        end
    end
    return nil
end
-- Walking a -> b: the first beam touched and the metres walked until then.
function L.crosses(a, b, pad, sheets)
    sheets = sheets or L.sheets()
    if #sheets == 0 then return nil end
    local near = false
    for _, t in ipairs(sheets) do
        if math.max(a.x, b.x) > t.minx - pad and math.min(a.x, b.x) < t.maxx + pad
            and math.max(a.z, b.z) > t.minz - pad and math.min(a.z, b.z) < t.maxz + pad then near = true break end
    end
    if not near then return nil end
    local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
    local len = math.sqrt(dx * dx + dz * dz)
    local n = math.max(1, math.ceil(len / 0.25))
    for k = 0, n do
        local s = k / n
        local t = L.body_hit(a.x + dx * s, a.y + dy * s, a.z + dz * s, pad, sheets)
        if t then return t, len * s end
    end
    return nil
end
-- A whole path (from point i0): the first beam it touches and the metres to it.
function L.path_hit(pts, pad, i0, max)
    local sheets, d = L.sheets(), 0
    if #sheets == 0 then return nil end
    for i = (i0 or 1) + 1, #pts do
        local a, b = pts[i - 1], pts[i]
        local t, at = L.crosses(a, b, pad, sheets)
        if t then return t, d + at end
        d = d + math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
        if max and d > max then return nil end
    end
    return nil
end
-- Is this spot within r metres of a beam?
function L.near(p, r)
    return L.body_hit(p.x, p.y - 0.9, p.z, r) ~= nil or L.body_hit(p.x, p.y, p.z, r) ~= nil
end

-- ---------------- words ----------------
local function where(p)
    local pos = G.player_pos()
    if not pos then return "" end
    local ok, w = pcall(G.describe_position, p, pos, G.facing())
    return ok and w and (", " .. w) or ""
end
function L.can_turn(t)
    local n
    pcall(function() n = tonumber(t.c:get_field("_NowIndex")) end)
    return n == 0
end
-- Does N lead to a laser turret now?
local function n_leads()
    local r = false
    pcall(function()
        local M = RE4Access.ch13
        if not (M and M.here()) then return end
        for _, i in ipairs({ 1, 2, 3 }) do if M.turret_index(i) == 0 then r = true end end
    end)
    return r
end
function L.explain(name, sheet)
    name = tostring(name):gsub(", next to a laser beam", "")
    local s = "A red laser beam blocks the way to " .. tostring(name) .. ". Touching it kills at once. It comes from a laser turret" .. where(sheet.turret.pos) .. ". "
    if n_leads() then
        return s .. "Press N until I bring you to the turret, and press F there: the beam turns away. Then pick " .. tostring(name) .. " again."
    end
    return s .. "Press F behind the turret to turn the beam. It is in the Traps list."
end
L.NEXT_TO = "A laser beam is right beside it: do not walk past it. Wait for F ready, then press F. Then turn around before you walk on."

-- Turrets as things to walk to: the spot behind the turret where F works.
local STANDS = { { -17.78, 39.37, V(-17.16, 1.85, 38.56) }, { -26.93, 14.68, V(-25.9, 4.95, 15.2) }, { -24.40, -1.46, V(-24.27, 3.05, -2.57) } }
function L.stand(pos)
    for _, s in ipairs(STANDS) do
        if (s[1] - pos.x) ^ 2 + (s[2] - pos.z) ^ 2 < 1 then return s[3] end
    end
    for _, s in ipairs(L.sheets()) do
        local t = s.turret.pos
        if (t.x - pos.x) ^ 2 + (t.z - pos.z) ^ 2 < 1 then
            local dx, dz = (s.a.x + s.b.x) / 2 - s.o.x, (s.a.z + s.b.z) / 2 - s.o.z
            local l = math.max(0.1, math.sqrt(dx * dx + dz * dz))
            return V(t.x - dx / l * 1.05, t.y, t.z - dz / l * 1.05)
        end
    end
    return nil
end

-- ---------------- warnings while walking, in every mode ----------------
-- 8 m: what is ahead and what to do. Close (3 m, more when running): the route stops and the
-- view turns away from the beam, so a held key carries Leon away from it, not into it.
L.w = L.w or { at = 0, said = {} }
function L.tick()
    local w, now = L.w, os.clock()
    if now - w.at < 0.1 then return end
    local dt = now - w.at
    w.at = now
    local pos = G.player_pos()
    if not pos or G.state_text ~= "In control" or G.is_dead or (G.is_paused and G.is_paused()) then w.p = nil return end
    local sheets = L.sheets()
    if #sheets == 0 then w.p = nil return end
    local was = w.p
    w.p = V(pos.x, pos.y, pos.z)
    if not was or dt > 0.6 then return end
    local mx, mz = pos.x - was.x, pos.z - was.z
    local m = math.sqrt(mx * mx + mz * mz)
    if m < 0.05 or m > 3 then return end
    mx, mz = mx / m, mz / m
    local speed = m / dt
    local R = RE4Access.route
    -- on a route whose own next metres are free of beams, only a real drift counts
    local safe, fixed = false, false
    if R and R.laser_status then
        local st = R.laser_status(w.p)
        if st == "hit" then
            w.stop_at = now
            RE4Access.sound("stopf")
            say("Stop! Laser beam on this route. Let go of W. Then press N, or pick your target again.", true)
            log.info(string.format("[RE4Access] laser on the running route at (%.1f,%.1f,%.1f)", pos.x, pos.y, pos.z))
            R.stop(true)
            G.face_point(V(pos.x - mx * 5, pos.y, pos.z - mz * 5), true, true)
            return
        end
        safe, fixed = st == "clear" or st == "fixed", st == "fixed"
    end
    local reach = safe and 1.2 or 8
    local t, d = L.crosses(w.p, V(pos.x + mx * reach, pos.y, pos.z + mz * reach), 0.3, sheets)
    if not t then return end
    -- a wall between Leon and the beam: no danger this way
    if R and R.cast(pos.x, pos.y + 1.0, pos.z, pos.x + mx * d, pos.y + 1.0, pos.z + mz * d) then return end
    local close = safe and 1.2 or math.max(3.0, speed * 1.0)
    if d <= close then
        if now - (w.stop_at or -10) < (safe and 4 or 1.0) then return end
        w.stop_at = now
        log.info(string.format("[RE4Access] laser %.1f m ahead at (%.1f,%.1f,%.1f), speed %.1f, %s", d, pos.x, pos.y, pos.z, speed, fixed and "fixed" or safe and "safe route" or "free"))
        if safe then
            say("Careful, laser beam close. Walk slowly.", true)
            return
        end
        RE4Access.sound("stopf")
        if R then R.stop(true) end
        G.face_point(V(pos.x - mx * 5, pos.y, pos.z - mz * 5), true, true)
        w.said[t.turret.key] = now
        say("Stop! Laser beam! I turned you away from it. Let go of W.", true)
    elseif now - (w.said[t.turret.key] or -30) > 12 then
        w.said[t.turret.key] = now
        log.info(string.format("[RE4Access] laser %.1f m ahead (early) at (%.1f,%.1f,%.1f)", d, pos.x, pos.y, pos.z))
        say(string.format("Danger! Laser beam across your way, %d meters ahead. It kills at once. Stop and turn.%s", math.floor(d + 0.5),
            n_leads() and " Press N: it leads to the turret that turns it away." or ""), true)
    end
end
RE4Access.lasers = L
if not RE4Access.laser_tick_on then
    RE4Access.laser_tick_on = true
    re.on_frame(function()
        local M = RE4Access.lasers
        if not M then return end
        local ok, err = pcall(M.tick)
        if not ok and os.clock() - (M.err_at or -60) > 30 then
            M.err_at = os.clock()
            log.info("[RE4Access] laser tick error: " .. tostring(err))
        end
    end)
end
log.info("[RE4Access] lasers loaded")
return L
