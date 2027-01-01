-- RE4 Access: parry sound (1/1/2027; asked for on the forum by Weston).
--
-- The game shows a knife picture when an attack can be parried: screen Gui_ui2192_2, only
-- the icon PARRY-F, no words ("-F" is a picture style, not the F key). Seen in 5 logs during
-- fights. When the picture comes up: a short ring of metal. ON by default, like Evade.
-- NOT KNOWN yet: how long before the hit it comes. The log says it: "parry icon on",
-- "parry icon: Space after", "parry icon: hit after", "parry icon off after".

local P = {}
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

local cur, last        -- cur = the picture that is up now; last = the newest one
-- game.lua, when Leon loses health
function P.on_hit(lost)
    if last and os.clock() - last.since < 3 then
        log.info(string.format("[RE4Access] parry icon: hit after %.2f s, -%s percent", os.clock() - last.since, tostring(lost)))
    end
end
-- the thud and this sound share one player, the newer one cuts the older one off
function P.just_rang() return P.on and last ~= nil and os.clock() - last.since < 0.5 end

function P.update(now)
    local G, M = RE4Access.game, RE4Access.menu
    if not G or not M or not M.drawn_named then return end
    local go = M.drawn_named("^Gui_ui2192")
    local shown = go and G.state_text == "In control" and not G.is_dead and has_icon(go)
    if shown then
        if not cur then
            cur = { since = now, space = RE4Access.is_down(KEY_SPACE) }
            last = cur
            if P.on then RE4Access.sound("parry") end
            local near
            pcall(function()
                for _, e in ipairs(G.enemies(G.player_pos(), 15)) do if not near or e.dist < near then near = e.dist end end
            end)
            log.info(string.format("[RE4Access] parry icon on, nearest enemy %s m, Space %s", near and string.format("%.1f", near) or "?", cur.space and "held already" or "up"))
        end
        cur.seen = now
    elseif cur and now - cur.seen > 0.15 then   -- one dropped frame is the same picture
        log.info(string.format("[RE4Access] parry icon off after %.2f s", cur.seen - cur.since))
        cur = nil
    end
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
