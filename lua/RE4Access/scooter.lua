-- RE4 Access: the water scooter at the end of Chapter 16.
-- The course is 2600 m long and lasts about 75 seconds. Every obstacle stands where it always stands, so
-- LINE is one safe way through, ridden live by Claude on 12/30 (tools/ch16/notes.txt): distance along the
-- course, meters beside its middle (plus = left, minus = right; proven live 12/30 with A and D).
-- The player holds W. Before an obstacle the mod says "Left" or "Right"; once that side is pressed, the mod
-- steers exactly along the line and keeps the scooter there. Backslash: the mod does all the steering.
local G = RE4Access.game
if not G then return {} end
local J = { at = 0 }
local function say(t, i) RE4Access.speak(t, i ~= false) end

J.LINE = { {0,0},{385,0},{402,-2.5},{430,-2.5},{448,0},{480,0},{500,0.8},{512,3},{524,3},{530,2.3},{538,2.5},{548,2.9},{553,2.6},{575,0},{592,-2.6},
    {620,-3.2},{635,-3.5},{655,-1.5},{670,0},{690,0},{1085,0.5},{1118,2},{1124,4.3},{1140,4.3},{1158,4},{1175,5},{1188,6.5},{1212,7},{1230,5},{1250,1},
    {1262,0},{1289,0.8},{1303,2.8},{1326,2.8},{1345,0},{1690,0},{1712,-2.5},{1730,-2.5},{1750,0},{2060,0.5},{2090,0.5},
    {2110,0.3},{2195,0.3},{2252,10.5},{2275,10.5},{2290,10},{2330,10.5},{2375,9.2},{2420,9.4},{2433,5.5},{2445,3},{2465,0},{2700,0} }
-- the calls: from, to (distance), side (1 = left, A; -1 = right, D)
J.CALLS = { {385,402,-1},{430,528,1},{552,592,-1},{635,670,1},{1085,1188,1},{1212,1262,-1},{1289,1303,1},
    {1326,1345,-1},{1690,1712,-1},{1730,1750,1},{2195,2252,1},{2412,2465,-1} }
J.EARLY = 1.9   -- seconds before the turn
J.FINISH = 2540

function J.line(d)
    local L = J.LINE
    for i = 1, #L - 1 do
        local a, b = L[i], L[i + 1]
        if d >= a[1] and d < b[1] then return a[2] + (b[2] - a[2]) * (d - a[1]) / (b[1] - a[1]) end
    end
    return 0
end

-- the scooter Leon rides, or nil
function J.ski()
    local ok, s = pcall(function()
        local m = sdk.get_managed_singleton("chainsaw.JetSkiManager")
        local k = m and m:get_field("<MainJetSki>k__BackingField")
        if k and k:get_field("_IsActivated") then return k end
    end)
    return ok and s or nil
end
function J.riding()
    local now = os.clock()
    if not J.r_at or now - J.r_at > 0.3 then J.r_at = now J.r = J.ski() ~= nil end
    return J.r
end

local function course(k)
    return k:get_field("_CourseSetSettings"):call("GetValue(System.Int32)", 0):get_field("_JetSkiRouteUserdata"):call("GetValue(System.Int32)", 0)
end
-- distance along the course, meters beside the middle, speed
function J.where(k)
    local d = k:get_field("_CurrentCourseCursor"):get_field("RouteDistance")
    local m = course(k):call("getWorldMatrixAtRouteDistance", d + 0.0)
    local v = k:call("get_GameObject"):call("get_Transform"):call("get_Position")
    -- the bigger numbers are on the LEFT: A makes this grow, D makes it shrink (measured 12/30)
    return d, (v.x - m[3].x) * m[0].x + (v.z - m[3].z) * m[0].z, k:call("get_CurrentSpeed")
end

local function pad() return RE4Access.controls and RE4Access.controls.last_input == "pad" end
-- 12/30 live with a pad: the right trigger accelerates (31), the stick only steers (20 without the trigger).
-- "K" becomes RT or R2 in controls.lua
local function gas(w) return w .. (pad() and " K" or " W") end
local function reset()
    J.on, J.steer, J.raw, J.pl, J.pt, J.lv, J.off = false, nil, nil, nil, nil, 0, nil
    J.call, J.done_to, J.hp, J.w_at, J.drive = nil, 0, nil, nil, false
end
reset()

function J.toggle()
    J.drive = not J.drive
    say(J.drive and gas("I steer. Just keep holding") .. ". Backslash gives you the steering back." or "You steer. I say left or right.", true)
end

function J.update(now)
    local k = J.ski()
    local gs = k and k:call("get_CurrentGameState")
    if not k or gs ~= 1 then
        if J.on then reset() end
        J.steer = nil
        return
    end
    if G.is_paused and G.is_paused() then return end
    local d, lat, sp = J.where(k)
    if not J.on then
        reset()
        J.on, J.start = true, now
        if RE4Access.route and RE4Access.route.active() then RE4Access.route.stop(true) end
        say(pad() and "Water scooter. Hold K all the way. Tap the left stick left or right when I say so. Backslash: I steer." or
            "Water scooter. Hold W all the way. Tap A or D when I say left or right. Backslash: I steer.", true)
    end
    -- sideways speed, measured over 4 frames
    J.fr = (J.fr or 0) + 1
    if J.fr % 4 == 0 or not J.pl then
        J.lv = J.pl and now > J.pt and math.max(-15, math.min(15, (lat - J.pl) / (now - J.pt))) or 0
        J.pl, J.pt = lat, now
    end
    local v = math.max(sp, 5)
    -- the player's own steering (keys or stick; J.raw comes from the game)
    local raw = J.raw or 0
    local side = raw > 0.3 and 1 or raw < -0.3 and -1 or 0
    -- a short tap only gets a small number (the game lets the steering grow slowly)
    local tap = raw > 0.05 and 1 or raw < -0.05 and -1 or 0
    -- the next call
    local c = J.call
    if not c or c.ok then   -- followed: the next one is said in time, also when this turn is not finished
        for _, q in ipairs(J.CALLS) do
            if d > q[1] - v * J.EARLY and d < q[2] and q[1] >= (c and c.to or J.done_to) then
                c = { from = q[1], to = q[2], side = q[3], at = now }
                J.call = c
                if not J.drive then say(c.side > 0 and "Left!" or "Right!", true) end
                break
            end
        end
    end
    if c then
        if not c.ok and (J.drive or tap == c.side) then c.ok = true if J.log then J.log(string.format("ok d%.0f lat%.1f for %d", d, lat, c.from)) end end
        if d >= c.to then
            J.done_to, J.let = c.to, now
            if J.log and not c.ok then J.log("missed " .. c.from) end
            J.call, c = nil, nil
        elseif not c.ok and d > c.from and now - (c.again or c.at) > 0.9 then
            c.again = now
            say(c.side > 0 and "Left!" or "Right!", true)
        end
    end
    -- where the scooter should be a moment from now
    local ahead = d + math.max(8, sp * 0.6)
    if c and not c.ok then ahead = math.min(ahead, c.from) end   -- not pressed: it goes straight on
    local e = J.line(ahead) - lat
    local s = math.max(-1, math.min(1, e * 0.45 - (J.lv or 0) * 0.08))
    -- pressing the other way, not on a call: his hand counts, but not in the first second after a call
    local own = side ~= 0 and not J.drive and not (c and (side == c.side or not c.ok and d < c.from)) and now - (J.let or -10) > 1.2
    J.steer = not own and s or nil
    -- W
    if not pad() and RE4Access.is_down(0x57) or sp > 22 then J.w_at = now end
    if now - (J.w_at or now) > (pad() and 4 or 2.5) then J.w_at = now say(gas("Hold") .. ".", true) end
    -- hits
    local hp = tonumber(k:call("get_CurrentHP"))
    if hp then
        if J.hp and hp < J.hp and hp > 0 then
            say("Hit. " .. math.max(1, math.floor(hp / 12 + 0.5)) .. " percent left.", false)
        end
        J.hp = hp
    end
    if d > J.FINISH and not J.fin then J.fin = true say(gas("The exit! Keep holding") .. ".", true) elseif d < 1000 then J.fin = nil end
end

RE4Access.scooter = J
if not RE4Access.scooter_hooked then
    RE4Access.scooter_hooked = true
    pcall(function()
        sdk.hook(sdk.find_type_definition("chainsaw.GmJetSki"):get_method("get_SteeringInput"), function() end, function(r)
            local M = RE4Access.scooter
            if not M then return r end
            local ok, f = pcall(sdk.to_float, r)
            if ok then M.raw = f end
            if M.on and M.steer then return sdk.float_to_ptr(M.steer) end
            return r
        end)
    end)
    re.on_frame(function()
        local M = RE4Access.scooter
        if not M then return end
        local ok, err = pcall(M.update, os.clock())
        if not ok then
            M.steer = nil
            if os.clock() - (M.err_at or -60) > 30 then M.err_at = os.clock() log.info("[RE4Access] scooter error: " .. tostring(err)) end
        end
    end)
end
-- the rowing boat's words and help are wrong here
if G.update_boat and not G.update_boat_before_ski then
    G.update_boat_before_ski = G.update_boat
    G.update_boat = function(now, ...)
        local M = RE4Access.scooter
        if M and M.riding() then G.in_boat = false return end
        return G.update_boat_before_ski(now, ...)
    end
end
log.info("[RE4Access] scooter loaded")
return J
