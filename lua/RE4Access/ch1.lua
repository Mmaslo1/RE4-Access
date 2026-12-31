-- RE4 Access: Chapter 1, the hunter's lodge, step by step (N). 0.35.2, 12/23/2026, after
-- a forum player could not find the room with the radio talk while the enemies chased him.
-- Claude PLAYED it live on 12/23 from a new game. Chapter id 21100. Two objectives:
-- "See what's taking so long" (go in, key, basement) and "Escape from the hunter's lodge".
-- Without these steps N skipped the lodge's story scenes for anyone who had played it
-- before (REAccess_story.txt keeps the finished ones, also in a new game).
local G = RE4Access.game
if not G then return {} end
local C = {}

local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function V(x, y, z) return { x = x, y = y, z = z } end

local function spot(name, stand, face, after, key, pos, extra)
    local t = { name = name, pos = stand, dist = d2(stand, pos), face = face, latch = true, fname = name,
        spoken = name:gsub("^the ", ""), after = after, key = key, tip = "" }
    if extra then for k, v in pairs(extra) do t[k] = v end end
    return t
end

local function has_lodge_key()
    local has = false
    pcall(function()
        local im = sdk.get_managed_singleton("chainsaw.InventoryManager")
        local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
        local mg = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
        for _, e in ipairs(im:get_field("_ControllerTable"):get_field("_entries"):get_elements()) do
            local c = e:get_field("value")
            if c and c:get_type_definition():get_full_name() == "chainsaw.KeyItemInventoryController" then
                local l = c:call("getInventoryItems")
                for i = 0, l:call("get_Count") - 1 do
                    local id = l:call("get_Item", i):get_field("<Item>k__BackingField"):get_field("_ItemId")
                    if id == C.KEY_ID or tostring(mg:call(nil, mm:call("getItemNameMsgId", id))):find("Hunter's Lodge Key", 1, true) then
                        C.KEY_ID = id
                        has = true
                    end
                end
                break
            end
        end
    end)
    return has
end
C.has_lodge_key = has_lodge_key

-- The locked door's key hole (gm84_860 小屋の鍵用アタッチメント): done once the key is used.
local function door_unlocked()
    local done = false
    pcall(function()
        local gm = sdk.get_managed_singleton("chainsaw.GimmickManager")
        for _, e in ipairs(gm:get_field("_Core"):get_field("_entries"):get_elements()) do
            local core = e:get_field("value")
            if core then pcall(function()
                if core:call("get_GameObject"):call("get_Name"):find("gm84_860_00_0_小屋の鍵用", 1, true) then
                    done = core:call("get_Context"):call("hasDoneForMap") == true
                end
            end) end
        end
    end)
    return done
end

C.FIRE_STAND, C.FIRE_DOOR = V(-180.35, 10.03, 77.75), V(-180.34, 11.0, 78.6)
C.KEY_STAND, C.KEY = V(-180.35, 10.03, 84.0), V(-180.7, 10.9, 85.8)
C.BASEMENT_STAND, C.BASEMENT = V(-182.5, 6.55, 85.5), V(-183.6, 7.6, 85.9)
C.RADIO_FACE = V(-180.0, 14.5, 67.65)
-- The way Leon ran it: round the basement, up the stairs, through the door he unlocked,
-- west along the hall, left at the end, up the inner stairs, the wooden door on top.
C.ESCAPE = {
    V(-187.3, 6.55, 92.2), V(-188.7, 6.53, 91.1), V(-189.0, 6.54, 90.0), V(-187.8, 6.53, 88.6), V(-186.8, 6.53, 86.6),
    V(-186.0, 6.53, 85.6), V(-184.4, 6.53, 85.4), V(-182.2, 6.53, 86.25), V(-181.1, 6.53, 86.9), V(-180.2, 6.53, 88.4),
    V(-178.9, 6.57, 88.75), V(-177.0, 6.53, 88.8), V(-175.3, 6.53, 87.6), V(-174.2, 6.55, 86.2), V(-173.7, 6.53, 84.5),
    V(-173.6, 6.66, 83.1), V(-173.65, 8.37, 80.1), V(-173.65, 10.03, 77.3), V(-173.6, 10.03, 74.0), V(-173.8, 10.03, 72.2),
    V(-174.5, 10.03, 71.45), V(-175.6, 10.03, 71.4), V(-176.6, 10.1, 71.4), V(-177.8, 10.03, 71.4), V(-179.0, 10.03, 71.1), V(-181.0, 10.03, 71.15),
    V(-183.4, 10.03, 71.45), V(-186.1, 10.03, 71.05), V(-189.0, 10.03, 70.75), V(-191.5, 10.03, 70.8), V(-193.2, 10.03, 70.5),
    V(-192.9, 10.03, 69.3), V(-192.45, 10.03, 68.2), V(-192.4, 10.03, 66.4), V(-191.6, 10.1, 65.95), V(-190.2, 10.81, 66.45),
    V(-188.9, 11.56, 66.85), V(-186.5, 12.99, 66.87), V(-185.0, 13.47, 66.87), V(-183.0, 13.47, 67.2), V(-181.8, 13.47, 67.56),
}

C.CORNER = {}
for i = 1, 12 do C.CORNER[i] = C.ESCAPE[i] end
C.CORNER[13] = V(-175.1, 6.53, 87.35)
-- the first enemy waits on the basement stairs until Leon comes close
function C.stairs_enemy(pos)
    if pos.y > 9 then return nil end
    for _, e in ipairs(G.enemies(pos, 30)) do
        local hp = 0
        pcall(function() hp = e.ctx:call("get_HitPoint"):call("get_CurrentHitPoint") end)
        if hp > 0 and e.pos.y < 10.5 and math.abs(e.pos.x + 174.3) < 3 and e.pos.z > 74 and e.pos.z < 88 then return e end
    end
end

function C.objective()
    local ok, o = pcall(G.objective_text)
    return ok and tostring(o or ""):lower() or ""
end
-- true while the lodge is the objective: the saved list of finished scenes is from an older game
function C.in_lodge()
    if G.chapter() ~= 21100 then return false end
    local o = C.objective()
    return o:find("taking so long", 1, true) ~= nil or o:find("hunter's lodge", 1, true) ~= nil
end

-- 12/24 live (forum: "couldn't get into the house with the shotgun, ladder not found"). The village house
-- with the shotgun is shut until Leon walks up to its front door (a stand-in object, no door the mod
-- lists): that starts the scene and he is inside. Before it the walking map has no way in and the mod
-- chose the ladder at the back, which can't be climbed yet. Returns the spot in front of the door.
function C.house_door(target, pos)
    local q = target and target.pos
    if G.chapter() ~= 21100 or not q or not pos then return nil end
    local function inside(v) return v.x > 0.8 and v.x < 12 and v.z > -22.5 and v.z < -9.6 and v.y > -1.5 and v.y < 9 end
    if not inside(q) or inside(pos) then return nil end
    local ok, pts = pcall(RE4Access.route.nav_points, pos, V(6.5, 0.1, -12))
    if not ok or pts then return nil end
    local ok2, way = pcall(RE4Access.route.nav_points, pos, V(9.7, 0.1, -8.5))
    if not ok2 or not way then return nil end
    return { name = "the front door of the house", pos = V(9.7, 0.1, -8.5), key = "ch1_house_door", walk_point = true, dist = d2(pos, V(9.7, 0.1, -8.5)) }
end

-- 12/24 live: after the jump out of the radio room no way leads back into the lodge (the walking map
-- has none, the player on the forum tried for two minutes to reach the Green Herb chest in there).
function C.shut_in(q)
    if G.chapter() ~= 21100 or not q then return false end
    if q.x < -198 or q.x > -172 or q.z < 63 or q.z > 95 or q.y < 5 then return false end
    if not C.objective():find("head for the lake", 1, true) then return false end
    local p = G.player_pos()
    if not p then return false end
    local ok, pts = pcall(RE4Access.route.nav_points, p, V(-192.7, 10, 71))
    return ok and not pts
end

function C.step(pos)
    local o = C.objective()
    if o:find("escape from the hunter", 1, true) then
        local e = C.stairs_enemy(pos)
        if e and (C.fight_told or 0) < 2 then
            if d2(pos, C.CORNER[13]) < 1.6 then
                C.fight_told = (C.fight_told or 0) + 1
                return { name = "the enemy on the stairs", pos = e.pos, dist = e.dist, no_route = true, key = "ch1_stairs", face = e.pos,
                    tip = "It blocks the way up, you can't run past it. Hold L and press K until I say Enemy down. Then press N." }
            end
            return { name = "the corner before the stairs", pos = C.CORNER[13], dist = d2(C.CORNER[13], pos), key = "ch1_corner",
                fixed_path = C.CORNER, face = V(-174.3, 8.2, 81.4), spoken = "corner",
                after = "The enemy is on the stairs. Hold L and press K until I say Enemy down. Then press N.",
                tip = "An enemy waits on the stairs out." }
        end
        local tip = ""
        if not C.told then
            C.told = true
            tip = "It is upstairs. On the way, the chest at the foot of the inner stairs has a Green Herb: there, press Comma, then Shift Backslash."
        end
        return { name = "the radio room", pos = C.ESCAPE[#C.ESCAPE], dist = d2(C.ESCAPE[#C.ESCAPE], pos), key = "ch1_radio",
            fixed_path = C.ESCAPE, face = C.RADIO_FACE, spoken = "radio room door",
            after = "Press F, then hold W to go in. Leon shuts the door and you are safe.", tip = tip }
    end
    if o:find("taking so long", 1, true) then
        if not has_lodge_key() and not door_unlocked() then
            if pos.z > 78.6 and pos.x > -187 and pos.x < -174 and pos.y > 9 then
                return spot("the Hunter's Lodge Key", C.KEY_STAND, C.KEY, "Press F to take it, then F to close the picture. Then press N.", "ch1_key", pos)
            end
            return spot("the door to the room with the fireplace", C.FIRE_STAND, C.FIRE_DOOR,
                "Press F to open it. A scene starts. Then press N.", "ch1_fire", pos, { spoken = "door" })
        end
        if door_unlocked() then
            return spot("the basement", C.BASEMENT_STAND, C.BASEMENT,
                "Press F. A scene starts, then enemies come. Then press N.", "ch1_basement", pos, { spoken = "curtain" })
        end
    end
    return nil   -- with the key in hand N already goes to the key hole
end

-- 12/23 live: running at the stairs with the first enemy alive = grabbed on the steps and dead
-- in 9 seconds (no room to pass). Said while it is still a few meters off, again every 5 s.
C.warn_at = -10
function C.update(now)
    if G.is_dead then C.fight_told, C.told = 0, nil end   -- a new try: say it all again
    local pos = G.player_pos()
    if not pos or pos.y > 9.5 or pos.y < 5 or G.is_dead or G.aim_held() then return end
    -- the corner step says it itself
    local R = RE4Access.route
    if R and R.active() and R.name and R.name() == "the corner before the stairs" then
        C.warn_at = now
        -- running, Leon shot past the exact spot (12/23): near enough counts
        if d2(pos, C.CORNER[13]) < 1.7 then
            R.stop(true)
            local e = C.stairs_enemy(pos)
            if e then G.face_point(e.pos, true) end
            RE4Access.sound("stopf")
            RE4Access.speak("Stop, let go of W. " .. (e and "The enemy is on the stairs, " .. math.max(1, math.floor(e.dist + 0.5)) .. " meters. Hold L and press K until I say Enemy down. Then press N." or "Press N."), true)
            RE4Access.protect_until = now + 3
        end
        return
    end
    -- (by the corner in front of the stairs; before it a wall is in between)
    if pos.x < -176.6 or pos.x > -172 or pos.z < 76 or pos.z > 90 or now - C.warn_at < 5 then return end
    if not C.in_lodge() or not C.objective():find("escape", 1, true) then return end
    for _, e in ipairs(G.enemies(pos, 9)) do
        if math.abs(e.pos.y - pos.y) < 3 then
            C.warn_at = now
            RE4Access.speak("Stop, let go of W. The enemy blocks the stairs, " .. math.max(1, math.floor(e.dist + 0.5)) .. " meters. Hold L and press K.", true)
            return
        end
    end
end
if not RE4Access.ch1_frame then
    RE4Access.ch1_frame = true
    local at = 0
    re.on_frame(function()
        local now = os.clock()
        if now - at < 0.1 then return end
        at = now
        local M = RE4Access.ch1
        if M and M.update and G.state_text == "In control" then
            local ok, err = pcall(M.update, now)
            if not ok and not M.err then M.err = true log.info("[RE4Access] ch1 update error: " .. tostring(err)) end
        end
    end)
end

-- 12/27 (Discord player, log): the end of Chapter 1. After the bookshelf and the trapdoor N led back up to a
-- key hole for a much later key, although Leon stood at the last spot (F at the end of the tunnel starts
-- the scene that ends the chapter). Positions from that log: F spot (256,-142), ladder top (242,-3.6,-142).
C.TUNNEL_END = V(256.0, -7.2, -142.0)
C.HOUSES = V(209.9, -4.6, -122.3)
function C.lake()
    return G.chapter() == 21100 and C.objective():find("head for the lake", 1, true) ~= nil
end
function C.tunnel_step(pos)
    if not C.lake() or d2(pos, C.TUNNEL_END) > 90 then return nil end
    local below = pos.y < -5.8 and pos.x > 238 and pos.x < 260 and pos.z > -152 and pos.z < -136
    local open = below
    if not open then
        for _, t in ipairs(G.scan_things(pos, 90)) do
            if t.name == "Trapdoor" and d2(t.pos, V(242, 0, -142)) < 5 and G.gimmick_done(t.go) then open = true break end
        end
    end
    if not open then return nil end
    local tip = (below and "" or "Down the ladder at the trapdoor, then through the tunnel. ") .. "Press F there: a scene starts and the chapter ends."
    for _, t in ipairs(G.scan_things(pos, 90)) do
        if tostring(t.name):find("Story event", 1, true) and d2(t.pos, C.TUNNEL_END) < 4 and math.abs(t.pos.y - C.TUNNEL_END.y) < 4 then
            local c = {}
            for k, v in pairs(t) do c[k] = v end   -- a copy: the list may keep the original
            c.name, c.tip = "the end of the tunnel", tip
            return c
        end
    end
    return { name = "the end of the tunnel", pos = C.TUNNEL_END, dist = d2(C.TUNNEL_END, pos), key = "ch1_tunnel", tip = tip }
end
-- the key hole was also what drew N from the valley to the abandoned houses: keep that part of the way
function C.houses_step(pos)
    if not C.lake() then return nil end
    local d = d2(pos, C.HOUSES)
    if d < 12 or d > 125 or pos.x > 215 then return nil end
    local ok, pts = pcall(RE4Access.route.nav_points, pos, C.HOUSES)
    if not ok or not pts then return nil end
    return { name = "the abandoned houses", spoken = "the abandoned houses", pos = C.HOUSES, face = V(212.0, -3.6, -123.0), dist = d, key = "ch1_houses",
        walk_point = true, tip = "The way on is through them. Bear traps and tripwire bombs are there." }
end
-- The farm barn with the Wooden Cog (user 12/31: N led him round and round to a padlocked door).
-- Ground floor windows are locked, the west door's padlock hangs INSIDE, the big double door is only
-- broken open by a giant. Way in: ladder in the house south of it, walkway, upper window, ladder down.
-- u and v = the barn's own axes (it stands at an angle).
function C.farm_uv(p) return p.x * 0.63 - p.z * 0.78, p.x * 0.78 + p.z * 0.63 end
function C.farm_step(pos, it)
    if G.chapter() ~= 21100 or d2(it.pos, V(62.49, 0, -71.63)) > 2 then return it end
    local u, v = C.farm_uv(pos)
    local inside = u > 93.2 and u < 100.55 and v > -2.7 and v < 9.15
    if inside then return it end
    local lock
    for _, q in ipairs(G.scan_things(V(68.3, 4.3, -74.1), 1.5)) do if q.name == "Padlock" then lock = q end end
    -- the yard behind the barn: here the padlock hangs on your side
    if pos.y < 5 and u > 100.55 and u < 107 and v > 5 and pos.z > -80 then
        if lock and G.lock_broken(lock.go) then return it end
        if lock then
            return spot("the padlock on the barn door", V(70.5, 3.1, -76.0), lock.pos, "Hold L, and press K when I say fire. Two hits. Then press N.", "ch1_farm_lock", pos)
        end
        return it
    end
    local why = " The Wooden Cog lies in the barn. Its doors are locked, so you go in at the top."
    if pos.y > 5 then
        return { name = "the upper window of the barn", spoken = "the upper window of the barn", pos = V(67.9, 6.88, -72.69), dist = d2(pos, V(67.9, 0, -72.69)),
            key = "ch1_farm_window", walk_point = true, tip = "Over the walkway. At the window press F." .. why }
    end
    return { name = "the ladder in the house", spoken = "the ladder in the house", pos = V(62.4, 6.8, -94.0), dist = d2(pos, V(62.4, 0, -94.0)),
        key = "ch1_farm_ladder", walk_point = true, tip = "Hold F at the ladder to climb up." .. why }
end

if not G.keyhole_step_before_ch1 then G.keyhole_step_before_ch1 = G.keyhole_step end
G.keyhole_step = function(pos)
    local ok, st = pcall((RE4Access.ch1 or C).houses_step, pos)
    if ok and st then return st end
    return G.keyhole_step_before_ch1(pos)
end

if not G.hole_step_before_ch1 then G.hole_step_before_ch1 = G.hole_step end
G.hole_step = function(pos)
    local okc, lodge = pcall((RE4Access.ch1 or C).in_lodge)
    if okc and lodge then
        local ok, st = pcall((RE4Access.ch1 or C).step, pos)
        if ok and st then return st end
        if not ok then log.info("[RE4Access] ch1 step error: " .. tostring(st)) end
        return nil
    end
    local okt, tn = pcall((RE4Access.ch1 or C).tunnel_step, pos)
    if okt and tn then return tn end
    if not okt then log.info("[RE4Access] ch1 tunnel error: " .. tostring(tn)) end
    return G.hole_step_before_ch1(pos)
end

RE4Access.ch1 = C
log.info("[RE4Access] ch1 steps loaded")
return C
