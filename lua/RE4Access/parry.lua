-- RE4 Access: parry sound (1/1/2027; asked for on the forum by Weston).
--
-- The game shows a knife picture when an attack can be parried: screen Gui_ui2192_2, only
-- the icon PARRY-F, no words ("-F" is a picture style, not the F key). Seen in 5 logs during
-- fights. When the picture comes up: a short ring of metal. ON by default, like Evade.
-- NOT KNOWN yet: how long before the hit it comes. The log says it: "parry icon on",
-- "parry icon: Space after", "parry icon: hit after", "parry icon off after".

--
-- EARLY RING (1/1/2027, forum: no time to react to plain swings up close). Measured in the user's
-- log: 26 of 78 pictures with an enemy within 3 m were up for less than 0.4 s, the shortest 0.1 s. When it
-- comes up varies (it waits until Leon is in reach), but it goes away at the same point of the enemy's
-- animation. So: learn that end frame for each animation, and once two pictures agree, ring P.LEAD seconds
-- before it, if the picture has not rung by then. Anything unreadable = the old way, ring with the picture.
-- NOT KNOWN: whether the blow lands exactly when the picture goes away (no hit in the log).

local P = {}
P.LEAD = 0.4
local SET = "REAccess_parrysound_set.txt"
P.on = not (fs.read(SET) or ""):find("off", 1, true)
P.texts = {}
local KEY_SPACE = 0x20   -- is_down also gives LB on the controller

function P.toggle()
    P.on = not P.on
    pcall(fs.write, SET, P.on and "on" or "off")
    if P.on then RE4Access.sound("parry") end
    RE4Access.speak(P.on and "Parry sound on. A short ring of metal: press Space now to parry." or "Parry sound off.", true)
end

-- is a visible text of this screen the parry picture?
local function has_icon(go)
    local gui = go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI"))
    local view = gui and gui:call("get_View")
    if not view then return false end
    local mg = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
    local function walk(c, d)
        if not c or d > 16 then return false end
        local ok, hit = pcall(function()
            local tn = c:get_type_definition():get_full_name()
            if tn ~= "via.gui.Text" and tn ~= "via.gui.MaterialText" or not c:call("get_ActualVisible") then return false end
            local s = mg:call(nil, c:call("get_MessageId"))
            if not s or s == "" then s = c:call("get_Message") end
            s = tostring(s or "")
            if s ~= "" and not P.texts[s] then   -- each text once: would show another picture on the controller
                P.texts[s] = true
                log.info("[RE4Access] parry screen text: " .. s .. ", input " .. tostring(RE4Access.controls and RE4Access.controls.last_input))
            end
            return s:find("PARRY", 1, true) ~= nil
        end)
        if ok and hit then return true end
        local ch; pcall(function() ch = c:call("get_Child") end)
        while ch do
            if walk(ch, d + 1) then return true end
            local nx; pcall(function() nx = ch:call("get_Next") end)
            ch = nx
        end
        return false
    end
    return walk(view, 0)
end

-- ---------------- learned swings ----------------
local TIMES = "REAccess_parry_timing.txt"   -- type:bank/id | reach | rings that were right | wrong | end frames
local learned, near, listed_at, early = {}, {}, -1, nil
P.learned = learned
for l in (fs.read(TIMES) or ""):gmatch("[^\r\n]+") do
    local k, d, r, w, e = l:match("^(%S+) | ([%d.]+) | (%d+) | (%d+) | ([%d., ]+)$")
    if k then
        local t = { reach = tonumber(d), right = tonumber(r), wrong = tonumber(w), ends = {} }
        for x in e:gmatch("[%d.]+") do t.ends[#t.ends + 1] = tonumber(x) end
        learned[k] = t
    end
end
local function save()
    local o = {}
    for k, t in pairs(learned) do
        local e = {}
        for _, x in ipairs(t.ends) do e[#e + 1] = string.format("%.1f", x) end
        o[#o + 1] = string.format("%s | %.1f | %d | %d | %s", k, t.reach, t.right, t.wrong, table.concat(e, ", "))
    end
    table.sort(o)
    pcall(fs.write, TIMES, table.concat(o, "\n"))
end
-- The end frame: the latest one that a second picture agrees with. (Leon stepping out of reach ends a picture
-- too early, so the latest counts, and one alone never counts.)
function P.end_of(t)
    local best
    for i, a in ipairs(t.ends) do
        for j, b in ipairs(t.ends) do
            if i ~= j and math.abs(a - b) <= 8 and (not best or math.min(a, b) > best) then best = math.min(a, b) end
        end
    end
    return best
end
-- enemies within 5 m: which animation, which frame, how fast it runs
local function watch(now, G)
    if now - listed_at > 0.1 then
        listed_at = now
        local pos, keep = G.player_pos(), {}
        for _, e in ipairs(pos and G.enemies(pos, 5) or {}) do
            if e.key and e.ctx and math.abs(e.pos.y - pos.y) < 2 then
                local w = near[e.key] or {}
                w.ctx, w.dist = e.ctx, e.dist
                keep[e.key] = w
            end
        end
        near = keep
    end
    for k, w in pairs(near) do
        local ok = pcall(function()
            local l = w.ctx:call("get_BodyGameObject"):call("getComponent(System.Type)", sdk.typeof("via.motion.Motion")):call("getLayer", 0)
            local id = w.ctx:get_type_definition():get_name() .. ":" .. tostring(l:call("get_MotionBankID")) .. "/" .. tostring(l:call("get_MotionID"))
            local f = l:call("get_Frame")
            if id ~= w.id or f < w.f - 5 then w.id, w.f0, w.t0, w.rate, w.rang = id, f, now, nil, nil end
            if now - w.t0 > 0.08 then w.rate = (f - w.f0) / (now - w.t0) end
            if now - w.t0 > 0.3 then w.f0, w.t0 = f, now end
            w.f = f
        end)
        if not ok then near[k] = nil end
    end
end
local function sign_on(w)   -- true / false from the game, nil = can't read it
    local ok, v = pcall(function() return w.ctx:call("get_BodyUpdater"):call("get__EnemyActionSignUtility"):get_field("_IsEnableActionSign") end)
    if ok and type(v) == "boolean" then return v end
end
-- whose picture is it: the only one near with the sign on, or the only one near at all
local function owner()
    local on, n_on, any, n = nil, 0, nil, 0
    for _, w in pairs(near) do
        if w.id then
            any, n = w, n + 1
            if sign_on(w) then on, n_on = w, n_on + 1 end
        end
    end
    if n_on == 1 then return on, "sign" end
    if n == 1 then return any, "alone" end
    return nil, n_on .. " signs, " .. n .. " near"
end
local function learn(c)
    local w = c.owner
    -- a press ends the picture early; another animation = staggered or dead
    if not w or c.pressed or not c.f_end then return end
    local t = learned[c.id] or { reach = 0, right = 0, wrong = 0, ends = {} }
    learned[c.id] = t
    t.reach = math.max(t.reach, c.dist)
    t.ends[#t.ends + 1] = c.f_end
    if #t.ends > 8 then table.remove(t.ends, 1) end
    save()
    log.info(string.format("[RE4Access] parry learned %s: frame %.1f to %.1f, %d pictures, end %s", c.id, c.f_on, c.f_end, #t.ends, tostring(P.end_of(t))))
end
local cur, last        -- cur = the picture that is up now; last = the newest one
-- game.lua, when Leon loses health
function P.on_hit(lost)
    if last and os.clock() - last.since < 3 then
        log.info(string.format("[RE4Access] parry icon: hit after %.2f s, -%s percent", os.clock() - last.since, tostring(lost)))
    end
end
-- the thud and this sound share one player, the newer one cuts the older one off
function P.just_rang()
    local now = os.clock()
    return P.on and (last ~= nil and now - last.since < 0.5 or early ~= nil and now - early.at < 0.5)
end
local function ring_early(now, G)
    for _, w in pairs(near) do
        local t = w.id and learned[w.id]
        local stop = t and not w.rang and w.rate and w.rate > 5 and w.dist <= t.reach + 0.5
            and not (t.wrong >= 3 and t.wrong > t.right) and P.end_of(t)
        if stop then
            local left = (stop - w.f) / w.rate
            -- under 0.15 s is too late to help
            if left <= P.LEAD and left > 0.15 and not (RE4Access.stalk and RE4Access.stalk.awareness and RE4Access.stalk.awareness(w.ctx) == 0) then
                w.rang = true
                if not cur and not early then
                    early = { at = now, id = w.id, t = t }
                    if P.on then RE4Access.sound("parry") end
                    log.info(string.format("[RE4Access] parry early ring, %.2f s before the end, %s, %.1f m", left, w.id, w.dist))
                end
            end
        end
    end
    if early and now - early.at > 0.5 then   -- no picture came
        if not early.seen then
            early.t.wrong = early.t.wrong + 1
            save()
            log.info("[RE4Access] parry early ring without a picture, " .. early.id .. ", wrong " .. early.t.wrong .. ", right " .. early.t.right)
        end
        early = nil
    end
end

function P.update(now)
    local G, M = RE4Access.game, RE4Access.menu
    if not G or not M or not M.drawn_named then return end
    local play = G.state_text == "In control" and not G.is_dead
    if play then pcall(watch, now, G) else near, early = {}, nil end
    local go = M.drawn_named("^Gui_ui2192")
    local shown = go and G.state_text == "In control" and not G.is_dead and has_icon(go)
    if shown then
        if not cur then
            cur = { since = now, space = RE4Access.is_down(KEY_SPACE) }
            last = cur
            local how
            cur.owner, how = owner()
            if cur.owner then cur.id, cur.f_on, cur.dist = cur.owner.id, cur.owner.f, cur.owner.dist end
            local lead = early and now - early.at
            if early then
                if not early.seen then early.seen = true early.t.right = early.t.right + 1 end
            elseif P.on then RE4Access.sound("parry") end
            log.info(string.format("[RE4Access] parry picture of %s (%s)%s", tostring(cur.id), how, lead and string.format(", rang %.2f s before it", lead) or ""))
            local near
            pcall(function()
                for _, e in ipairs(G.enemies(G.player_pos(), 15)) do if not near or e.dist < near then near = e.dist end end
            end)
            log.info(string.format("[RE4Access] parry icon on, nearest enemy %s m, Space %s", near and string.format("%.1f", near) or "?", cur.space and "held already" or "up"))
        end
        cur.seen = now
        if cur.owner then
            if cur.owner.id == cur.id and cur.owner.f >= (cur.f_end or 0) then cur.f_end = cur.owner.f else cur.owner = nil end
        end
    elseif cur and now - cur.seen > 0.15 then   -- one dropped frame is the same picture
        log.info(string.format("[RE4Access] parry icon off after %.2f s", cur.seen - cur.since))
        pcall(learn, cur)
        cur = nil
    end
    if play then pcall(ring_early, now, G) end
    if last and now - last.since < 3 then
        local down = RE4Access.is_down(KEY_SPACE)
        if down and not last.space and not last.pressed then
            last.pressed = true
            log.info(string.format("[RE4Access] parry icon: Space after %.2f s", now - last.since))
        end
        last.space = down
    end
end

re.on_frame(function()
    if RE4Access.parry ~= P then return end
    local ok, e = pcall(P.update, os.clock())
    if not ok and not P.err then P.err = true log.info("[RE4Access] parry: " .. tostring(e)) end
end)

RE4Access.parry = P
return P
