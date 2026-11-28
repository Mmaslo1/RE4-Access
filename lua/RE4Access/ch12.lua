-- RE4 Access: Chapter 12 step by step (N). Claude PLAYED Chapter 12 live on 11/28 from the
-- user's Chapter 12 start and took every spot from the game (tools/ch12/notes.txt).
-- Chapter id 24300. Verified legs: start -> lift up -> Merchant room -> gondola -> gate ->
-- clock tower -> (fight) -> lift lever -> lift ride -> top door -> binoculars -> ladder
-- down -> wooden planks (WALKED) -> cathedral gate -> Ramon boss -> dock elevator -> boat.
local G = RE4Access.game
if not G then return {} end
local C = {}

local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function V(x, y, z) return { x = x, y = y, z = z } end
local function say(t, i) if RE4Access.speak then RE4Access.speak(t, i ~= false) end end

local function gm_by_name(part)
    local found, core0
    pcall(function()
        local gm = sdk.get_managed_singleton("chainsaw.GimmickManager")
        for _, e in ipairs(gm:get_field("_Core"):get_field("_entries"):get_elements()) do
            local core = e:get_field("value")
            if core and not found then
                pcall(function()
                    local go = core:call("get_GameObject")
                    if go:call("get_Name"):find(part, 1, true) then found, core0 = go, core end
                end)
            end
        end
    end)
    return found, core0
end

-- The clock tower lift (gm81_516 荷重感知リフト): start flag (true once the cultists
-- around the lift are dead) and routine (0 waiting, 1 moving, 2 at the top).
function C.lift_state()
    local go = gm_by_name("gm81_516")
    if not go then return nil end
    local st = {}
    pcall(function()
        local c = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.GmLiftFloor"))
        st.ready = c:get_field("_CkStart"):get_field("_FlagCondition"):call("checkCondition") == true
        st.routine = tonumber(c:get_field("_Routine")) or 0
    end)
    return st
end

local function live_enemies(pos, r, dy)
    local n = 0
    pcall(function()
        for _, e in ipairs(G.enemies(pos, r)) do
            local h = 0
            pcall(function() h = e.ctx:call("get_HitPoint"):call("get_CurrentHitPoint") end)
            if h > 0 and math.abs(e.pos.y - pos.y) < (dy or 4) then n = n + 1 end
        end
    end)
    return n
end

local function spot(name, stand, face, after, key, pos, extra)
    local t = { name = name, pos = stand, dist = d2(stand, pos), face = face, latch = true, fname = name,
        spoken = name:gsub("^the ", ""), after = after, key = key, tip = "" }
    if extra then for k, v in pairs(extra) do t[k] = v end end
    return t
end
local function walk(name, p, pos, tip, key)
    return { name = name, pos = p, dist = d2(p, pos), key = key, walk_point = true, tip = tip or "" }
end

C.LIFT1_BOX = V(175.65, 0.69, 31.97)
C.LIFT1_STAND = V(174.7, 0.69, 31.2)
C.LIFT1_BUTTON = V(173.95, 1.77, 30.69)
C.GONDOLA_STAND = V(182.3, 26.3, 24.5)
C.GONDOLA_FACE = V(183.25, 27.12, 24.30)
C.MERCHANT = V(176.6, 26.3, 22.8)
C.TYPEWRITER = V(177.0, 27.1, 27.4)
C.GATE_STAND = V(183.9, 28.1, -79.6)
C.LEVER_STAND = V(185.1, 43.01, -111.83)
C.LEVER = V(185.23, 43.74, -112.59)
C.TOP_DOOR = V(178.1, 69.1, -91.3)
C.SCOPE_STAND = V(193.2, 66.0, -90.3)
C.SCOPE = V(193.7, 66.6, -90.5)
C.PLANKS2 = { V(202.4, 58.2, -110.7), V(203.1, 58.2, -111.6), V(203.15, 58.21, -114.0), V(203.12, 58.19, -115.2) }
C.TO_CATHEDRAL = { V(203.15, 58.21, -114.0), V(203.12, 58.19, -117.16), V(204.71, 58.39, -118.38), V(207.92, 57.99, -118.46),
    V(211.13, 56.39, -118.46), V(214.34, 54.79, -118.56), V(218.12, 54.39, -118.61), V(221.42, 54.39, -118.46), V(223.82, 53.19, -118.46), V(226.67, 51.69, -118.31), V(228.37, 50.79, -118.36), V(229.82, 50.59, -117.96), V(230.62, 50.59, -116.26),
    V(230.42, 50.59, -113.76), V(231.77, 50.59, -112.46), V(231.82, 50.59, -110.26), V(232.5, 50.4, -109.8) }
C.FROM_MERCHANT = { V(195.6, 58.2, -115.0), V(196.6, 58.2, -115.4), V(197.7, 58.2, -115.9), V(199.2, 58.2, -116.9), V(199.9, 58.2, -117.4), V(200.6, 58.2, -117.9), V(201.9, 58.2, -118.0) }
for i = 2, #C.TO_CATHEDRAL do C.FROM_MERCHANT[#C.FROM_MERCHANT + 1] = C.TO_CATHEDRAL[i] end
C.CATHEDRAL_STAND = V(232.5, 50.4, -109.8)
C.CATHEDRAL = V(233.1, 51.5, -110.3)
C.DOCK_LIFT_STAND = V(301.5, 48.23, -104.75)
C.DOCK_LIFT_BUTTON = V(301.84, 49.3, -103.98)
C.BOAT = V(346.1, -7.5, -67.9)

function C.step(pos)
    local okc, ch = pcall(G.chapter)
    if not (okc and ch == 24300) then return nil end
    local oko, obj = pcall(G.objective_text)
    obj = (oko and obj and tostring(obj):lower()) or ""

    -- ---------- start: the lift up to the Merchant room ----------
    if obj:find("surface", 1, true) or (obj == "" or obj == "nil") and pos.y < 5 then
        if pos.y > 2 and pos.y < 26.3 and d2(pos, C.LIFT1_BOX) < 3 then
            return { name = "the lift ride", pos = pos, dist = 0, no_route = true, key = "ch12_lift1ride",
                tip = "The lift is going up. Wait about 20 seconds. At the top press N." }
        end
        if pos.y < 5 then
            return spot("the lift button", C.LIFT1_STAND, C.LIFT1_BUTTON,
                "Press F. The lift goes up for about 20 seconds; at the top press N.", "ch12_lift1", pos,
                { spoken = "lift button", tip = "First walk into the lift, then the button is inside on the left." })
        end
    end

    -- ---------- the Merchant room and the gondola ----------
    if obj:find("clock tower", 1, true) and not obj:find("top", 1, true) then
        -- back down the first lift (or riding it): up again first
        if pos.y < 25.5 and d2(pos, C.LIFT1_BOX) < 6 then
            if pos.y > 2 then
                return { name = "the lift ride", pos = pos, dist = 0, no_route = true, key = "ch12_lift1ride2",
                    tip = "The lift is moving. Wait. At the top press N." }
            end
            return spot("the lift button", C.LIFT1_STAND, C.LIFT1_BUTTON,
                "Press F. The lift goes up for about 20 seconds; at the top press N.", "ch12_lift1b", pos, { spoken = "lift button" })
        end
        if pos.z > -50 then
            if not C.shop_told then
                C.shop_told = true
                say("The Merchant and a typewriter are in this room. Shift F2 walks you to the Merchant, Shift F3 to the typewriter. After the gondola you can not come back to this part of the castle.", false)
            end
            return spot("the gondola", C.GONDOLA_STAND, C.GONDOLA_FACE,
                "Press F. Leon gets in and rides about 15 seconds to the clock tower. Then press N.", "ch12_gondola", pos,
                { spoken = "gondola" })
        end
        if pos.z > -80.3 then
            return spot("the gate", C.GATE_STAND, V(183.9, 29.0, -80.6),
                "Press F to open it, then press N.", "ch12_gate", pos, { spoken = "gate" })
        end
        return walk("the clock tower entrance", V(183.9, 29.5, -101.5), pos,
            "Walk in. A short cutscene starts.", "ch12_tower")
    end

    -- ---------- inside the clock tower ----------
    if obj:find("top of the clock tower", 1, true) then
        local ls = C.lift_state() or {}
        if pos.y > 60 or ls.routine == 2 then
            if pos.y > 64 and d2(pos, C.SCOPE) > 3 and pos.x < 186 and pos.z < -93.0 then
                return walk("the door out at the top", C.TOP_DOOR, pos, "Through the door, outside.", "ch12_topdoor")
            end
            return spot("the binoculars", C.SCOPE_STAND, C.SCOPE,
                "Press F to look. A view of Ashley plays. Then press Escape to put the binoculars down, and press N.",
                "ch12_scope", pos, { spoken = "binoculars" })
        end
        if ls.routine == 1 then
            return { name = "the lift ride", pos = pos, dist = 0, no_route = true, key = "ch12_lift2ride",
                tip = "The lift is going up. Cultists jump onto it: hold L and press K at every enemy close to you. If one stays on the lift, it stops until he is dead. It takes about a minute." }
        end
        if pos.y < 41.5 then
            return walk("the lift lever, up the tower", C.LEVER_STAND, pos,
                "A long climb with ladders. A big statue in the middle breathes fire: keep moving past it. Cultists attack on the way; can't die helps.",
                "ch12_climb")
        end
        -- 11/28 validation: coming from the east the route walked into the lever's post
        -- ("Blocked" twice). From there go round its north side first.
        if pos.x > 185.7 and pos.z < -111.0 and d2(pos, C.LEVER_STAND) < 4 then
            return walk("the north side of the lever", V(185.2, 43.0, -110.3), pos,
                "Round the lever post first, then press N again.", "ch12_lever_round")
        end
        -- 11/28: the lever only reacts from its NORTH side, facing south (from the west side
        -- there is no F at all, even though the lever model faces west). Pulling it starts
        -- the lift; nothing else is needed.
        return spot("the lift lever", C.LEVER_STAND, C.LEVER,
            "HOLD F down for 1 second. The lift rises; shoot every cultist who jumps on. Then press N.",
            "ch12_lever", pos, { spoken = "lift lever" })
    end

    -- ---------- boss ----------
    if obj:find("defeat ram", 1, true) then
        return { name = "Ramon", pos = pos, dist = 0, no_route = true, key = "ch12_boss",
            tip = "Boss fight with Ramon Salazar. Hold L: I aim at him. Press K again and again; the shotgun works well. When he comes close, back away with S. When he falls, I may say F: press it to stab him. Can't die keeps you alive. Press U for his health." }
    end

    -- ---------- Go after Ashley: before and after the boss ----------
    if obj:find("after ashley", 1, true) then
        -- 11/28 validation: the walking map does not cross the second wooden walkway
        -- (gm82_599, x 200.9-203.2, z -111.5 to -114) and sends you up the Merchant's
        -- ladder instead. Walk to its north end, then a fixed path over it (walked).
        -- From the Merchant's corner (west of the walkway) the way on is south-east, past
        -- the doorway at (197.6,-115.9), onto the slope path (walked 11/28).
        if pos.y > 56 and pos.x < 200 and pos.z < -104 and pos.z > -123 then
            return { name = "the cathedral gate", pos = C.CATHEDRAL_STAND, dist = d2(C.CATHEDRAL_STAND, pos),
                key = "ch12_cathedral_merch", fixed_path = C.FROM_MERCHANT, face = C.CATHEDRAL,
                after = "Press F at the gate. A cutscene, then the boss fight with Ramon.",
                tip = "Walk, do not hold Shift. Out of the Merchant's corner, then down a long slope to a big spiked gate." }
        end
        if pos.x < 244 and pos.y > 56 and not (pos.x > 202.5 and pos.z < -112.8) then
            if not C.shop2_told and pos.z < -104 then
                C.shop2_told = true
                say("A Merchant and a typewriter are just west of the wooden walkway. Shift F2 walks you to the Merchant.", false)
            end
            if d2(pos, C.PLANKS2[1]) < 2.0 then
                return { name = "across the wooden walkway", pos = C.PLANKS2[#C.PLANKS2], dist = d2(C.PLANKS2[#C.PLANKS2], pos),
                    key = "ch12_planks2", fixed_path = C.PLANKS2, after = "Across. Press N.",
                    tip = "WALK slowly, do NOT hold Shift: running breaks the planks and the fall kills you." }
            end
            return walk("the end of the wooden walkway", C.PLANKS2[1], pos,
                "WALK, do NOT hold Shift: the wooden planks break if you run, and the fall kills you. Down a ladder first.",
                "ch12_walkway")
        end
        -- 11/28: from the walkway's south end the gate is 8 m lower and the route finder
        -- picked the Merchant's ladder; the sloped path (from the walking map, walked) instead.
        if pos.x < 244 and pos.y > 56 then
            return { name = "the cathedral gate", pos = C.CATHEDRAL_STAND, dist = d2(C.CATHEDRAL_STAND, pos),
                key = "ch12_cathedral_path", fixed_path = C.TO_CATHEDRAL, face = C.CATHEDRAL,
                after = "Press F at the gate. A cutscene, then the boss fight with Ramon.",
                tip = "Walk, do not hold Shift. Down a long slope to a big spiked gate." }
        end
        if pos.x < 244 and pos.y > 45 then
            return spot("the cathedral gate", C.CATHEDRAL_STAND, C.CATHEDRAL,
                "Press F. A cutscene, then the boss fight with Ramon.", "ch12_cathedral", pos,
                { spoken = "cathedral gate",
                  tip = "WALK, do NOT hold Shift: on the way there are wooden planks that break if you run, and the fall kills you. Down a ladder first." })
        end
        if pos.y > 40 then
            return spot("the dock elevator button", C.DOCK_LIFT_STAND, C.DOCK_LIFT_BUTTON,
                "Press F. The elevator goes down about 30 seconds; at the bottom press N. A typewriter is down there.",
                "ch12_docklift", pos, { spoken = "elevator button" })
        end
        if pos.y > 0 and pos.y < 40 then
            return { name = "the elevator ride", pos = pos, dist = 0, no_route = true, key = "ch12_dockride",
                tip = "Going down. Wait, then press N." }
        end
        return spot("the boat", V(348.0, -7.45, -67.6), C.BOAT,
            "Press F to get in the boat. That ends Chapter 12.", "ch12_boat", pos, { spoken = "boat" })
    end
    return nil
end

-- Runs before the other chapters' steps (Chapter 12 shares objective texts with 10 and 11).
if not G.hole_step_before_ch12 then G.hole_step_before_ch12 = G.hole_step end
G.hole_step = function(pos)
    local okc, ch = pcall(G.chapter)
    if okc and ch == 24300 then
        local ok, st = pcall((RE4Access.ch12 or C).step, pos)
        if ok and st then return st end
        if not ok then log.info("[RE4Access] ch12 step error: " .. tostring(st)) end
        return nil
    end
    return G.hole_step_before_ch12(pos)
end

RE4Access.ch12 = C
log.info("[RE4Access] ch12 steps loaded")
return C
