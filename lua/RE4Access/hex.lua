-- RE4 Access: emblem crank stand puzzle (CustomGmCrankHexCrest2).
-- After "Use" on the Hexagonal Emblem the emblem sits in the stand and must be
-- turned (Q / E, 6 positions) and flipped (A / D) until it fits; F pushes it
-- in. Live-checked 10/14: _ManiRno 10 -> 11 -> 0 = does not fit, 21 -> 22 =
-- fits. The factory stand fits flipped and turned once with Q (roll 5).

local H = {}
local function say(text, interrupt) RE4Access.speak(text, interrupt) end

-- Known solutions by stand object name (found while playing).
local KNOWN = {
    ["六角クランクの台座Ver2"] = { flip = true, roll = 5 },
}

-- 12/29 measured with the keyboard and a controller: Q (LB) turns one step back, E (RB) one step on;
-- once the emblem is flipped it is the other way round. (The old fixed text "flip, then Q once" ended
-- in the wrong place.) So the next move is worked out from how the emblem lies now.
local function on_pad() local c = RE4Access.controls return c and c.last_input == "pad" and not (RE4Access.lang and RE4Access.lang.loaded) end
function H.next_move(k, roll, flip, pad)
    if not k then return "" end
    if (flip == true) ~= k.flip then return pad and " Now the left stick to the left flips it." or " Now press A to flip it." end
    local d = (k.roll - roll) % 6
    if d == 0 then return pad and " Now the A button pushes it in." or " Now press F to push it in." end
    local on, back = flip and "Q" or "E", flip and "E" or "Q"
    local key, n = on, d
    if d > 3 then key, n = back, 6 - d end
    if pad then key = key == "Q" and "LB" or "RB" end
    return " Now " .. key .. (n == 1 and " once." or n == 2 and " twice." or " 3 times.")
end
local crests, scan_at, tick_at = {}, -10, 0
local active, prev, said_fit

local function scan(now)
    if now - scan_at < 2 then return end
    scan_at = now
    crests = {}
    pcall(function()
        local gm = sdk.get_managed_singleton("chainsaw.GimmickManager")
        for _, e in ipairs(gm:get_field("_Core"):get_field("_entries"):get_elements()) do
            local core = e:get_field("value")
            if core then pcall(function()
                local go = core:call("get_GameObject")
                local c = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.CustomGmCrankHexCrest2"))
                if c then crests[#crests + 1] = { c = c, name = go:call("get_Name") } end
            end) end
        end
    end)
end

local function known_for(name)
    for k, v in pairs(KNOWN) do if name:find(k, 1, true) then return v end end
end

re.on_frame(function()
    local now = os.clock()
    if now - tick_at < 0.15 then return end
    tick_at = now
    scan(now)
    local cur
    for _, t in ipairs(crests) do
        local ok, u = pcall(function() return t.c:get_field("_User") end)
        if ok and u then cur = t break end
    end
    if not cur then active, prev = nil, nil return end
    local ok, roll, flip, mani = pcall(function()
        return cur.c:get_field("_CrestRoll"), cur.c:get_field("_CrestFlip"), cur.c:get_field("_ManiRno")
    end)
    if not ok then return end
    local k, pad = known_for(cur.name), on_pad()
    if RE4Access.answers and not RE4Access.answers.on then k = nil end   -- 1/2/2027: only how it lies, and whether it fits
    -- by name: the list is made new every 2 s, and the whole text was said again each time (12/29)
    if active ~= cur.name then
        active, said_fit = cur.name, false
        prev = { roll = roll, flip = flip, mani = mani }
        H.told, H.dirty, H.moved_at, H.key_at, H.keys = { roll = roll, flip = flip }, nil, nil, nil, {}
        local hint = k and H.next_move(k, roll, flip, pad) or pad and " Try the A button; if it does not fit, RB and A again, all 6 turns, then flip it and try the 6 turns again." or " Try F; if it does not fit, press E and F again, all 6 turns, then A to flip and try the 6 turns again."
        say((pad and "Emblem puzzle. LB and RB turn it, the left stick to the left flips it, the A button pushes it in." or "Emblem puzzle. Q and E turn it, A flips it, F pushes it in.") .. hint, true)
        log.info("[RE4Access] hex puzzle open: " .. cur.name)
        return
    end
    -- 12/31: the game needs almost a second for a move. The next move was said while a key was still at work,
    -- so a quick player was one step behind for ever ("Flipped", "Flipped back", ...). Now: only when it lies still.
    for _, vk in ipairs({ 0x41, 0x44, 0x51, 0x45 }) do
        local dn = RE4Access.is_down and RE4Access.is_down(vk) or false
        if dn and not H.keys[vk] then H.key_at = now end
        H.keys[vk] = dn
    end
    if roll ~= prev.roll or flip ~= prev.flip then H.moved_at, H.dirty = now, true end
    local busy = H.key_at and H.key_at > (H.moved_at or 0) and now - H.key_at < 1.5
    if H.dirty and now - H.moved_at > 0.3 and not busy then
        H.dirty = nil
        local w = flip ~= H.told.flip and (flip and "Flipped." or "Flipped back.") or roll ~= H.told.roll and ("Turn " .. (roll + 1) .. " of 6.") or "As before."
        H.told = { roll = roll, flip = flip }
        say(w .. H.next_move(k, roll, flip, pad), true)
    end
    if mani ~= prev.mani then
        log.info(string.format("[RE4Access] hex mani %s -> %s roll %s flip %s", tostring(prev.mani), tostring(mani), tostring(roll), tostring(flip)))
        if prev.mani == 11 and mani == 0 then say("Does not fit." .. H.next_move(k, roll, flip, pad), true) end
        if (mani == 21 or mani == 22) and not said_fit then said_fit = true say("It fits!", true) end
    end
    prev = { roll = roll, flip = flip, mani = mani }
    H.hint_text, H.hint_at = "Emblem puzzle, turn " .. (roll + 1) .. " of 6, " .. (flip and "flipped." or "not flipped.") .. H.next_move(k, roll, flip, pad), now
end)
-- N while the puzzle is open: the next move, not the way to the stand he is using
function H.hint() if active and H.hint_at and os.clock() - H.hint_at < 1 then return H.hint_text end end

-- ---------------- 12/31: what the user missed when he played this part himself ----------------
-- 1. "Picked up Hexagonal Emblem" was drowned by "You have control" and a fight. 2. At the stand N said
-- "Arrived. Press N for the next step" for ever. 3. Nobody said that the crank was done and the bars open.
-- 4. After that N only searched for "Objective, 113 meters" and every new N started the search again.
local EMBLEM = 119203200
H.SPOT = { x = 17.0, y = -1.11, z = 170.15 }     -- F came here in his game
H.FACE = { x = 16.89, y = -0.1, z = 169.4 }
local function G() return RE4Access.game end
local function d2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
-- the stand and the Valley crank: { stand = { set, v }, fence = { v } }, looked up at most 5 times a second
local cr = { at = -10, scan_at = -10 }
function H.cranks()
    local now = os.clock()
    if now - cr.at < 0.2 then return cr end
    cr.at = now
    if now - cr.scan_at > 3 then
        cr.scan_at, cr.s, cr.f = now, nil, nil
        pcall(function()
            local gm = sdk.get_managed_singleton("chainsaw.GimmickManager")
            for _, e in ipairs(gm:get_field("_Core"):get_field("_entries"):get_elements()) do
                local core = e:get_field("value")
                if core then pcall(function()
                    local go = core:call("get_GameObject")
                    local n = go:call("get_Name")
                    if n:find("六角クランクの台座Ver2", 1, true) then
                        cr.s = { hex = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.CustomGmCrankHexCrest2")), h = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.GmHoldHandle")) }
                    elseif n:find("渓谷入り口柵のハンドル", 1, true) then
                        cr.f = { h = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.GmHoldHandle")), pos = go:call("get_Transform"):call("get_Position") }
                    end
                end) end
            end
        end)
    end
    cr.stand, cr.fence = nil, nil
    if cr.s then pcall(function()
        local m = cr.s.hex:get_field("_ManiRno")
        local v = cr.s.h:get_field("_ProcessValue"):get_field("Value")
        local gone = H.gone and not G().has_item(EMBLEM) or false
        -- _NoHandle: false = a handle is in, on the Halo Wheel stands (flee.lua). NOT read on this stand yet, so it
        -- counts only once the roof was close enough to be listed (31 m at the Valley entrance; at 78 m it was not,
        -- 12/31) and the emblem was not there. Then it is remembered until a load.
        local nh = cr.s.h:get_field("_NoHandle")
        local inside = nh == false and H.roof_empty and not G().has_item(EMBLEM) or false
        cr.stand = { set = m == 21 or m == 22 or v >= 0.99 or gone or inside, v = v, nh = nh, m = m }   -- after a load the number is 0 again, the turned crank stays
    end) end
    if cr.f then pcall(function() cr.fence = { v = cr.f.h:get_field("_ProcessValue"):get_field("Value"), pos = { x = cr.f.pos.x, y = cr.f.pos.y, z = cr.f.pos.z } } end) end
    return cr
end
-- N: where the emblem is now
function H.where(step)
    if G().has_item(EMBLEM) then return "You have the emblem. " end
    local c = H.cranks()
    if step == "Crank stand" and c.stand and c.stand.set then return H.gone and "The emblem should be in the crank stand already. " or "The emblem is in the crank stand already. " end
    if step == "Hexagonal Emblem" or step == "Ladder to the emblem roof" or step == "Valley entrance" then return "You don't have the emblem yet. " end
    return ""
end
local function near_stand(pos, r) return math.abs(pos.y - H.SPOT.y) < 1.5 and d2(pos, H.SPOT) < (r or 2) end
-- N: the stand as a place with a spot in front of it, and what to do there
function H.stand_step(pos)
    local c = H.cranks()
    if not c.stand or c.stand.v >= 0.99 then return nil end
    local tail = c.stand.set and H.gone and "The emblem should be in it already. Hold F and keep holding, until I say the bars are open."
        or c.stand.set and "The emblem is in. Hold F and keep holding, until I say the bars are open."
        or "Press F, then Enter on the Hexagonal Emblem, then Enter on Use."
    return { name = "Crank stand", tip = near_stand(pos) and "" or "It opens the iron bars beside it.", pos = H.SPOT, dist = d2(pos, H.SPOT), key = "hex_stand", face = H.FACE,
        latch = true, fname = "Crank stand", spoken = "crank stand", after = tail }
end
-- the bars are open: the way of the story is the Village Chief's house, in by its back door
H.YARD = { x = -8.0, y = 8.6, z = 106.5 }
H.BACK = { x = 15.6, y = 8.8, z = 99.5 }
H.DOOR = { x = 13.6, y = 9.9, z = 98.8 }        -- walked live 12/31: W alone goes through it
function H.inside_house(pos)
    if pos.y > 8 and pos.y < 11 and pos.x >= 14.2 and pos.x < 15 and pos.z > 97.6 and pos.z < 100.3 then return true end   -- in the back doorway (the autosave stands him at 14.4)
    return pos.y > 8 and pos.x > -0.5 and pos.x < 14.3 and pos.z > 94.4 and pos.z < 111 end   -- 12/31: 98.6 left out the back door and the kitchen
function H.chief_step(pos)
    if not (G().chapter and G().chapter() == 21200) then return nil end
    local c = H.cranks()
    local opened = c.stand and c.stand.set and c.stand.v >= 0.99
    -- up at the house the stand is too far away and not loaded; there is no other way up than through the bars
    if not c.stand and pos.y > 4 and pos.z < 145 and pos.x < 25 then opened = true end
    if not opened or H.inside_house(pos) or pos.y < -3 or G().has_item(H.KEY) then return nil end
    local ok, pts = pcall(RE4Access.route.nav_points, pos, H.BACK)
    local e = ok and pts and pts[#pts]
    -- the walking map goes through the locked front door from the yard side: only a way that stays outside counts
    local through = false
    for _, q in ipairs(ok and pts or {}) do if H.inside_house(q) then through = true end end
    if e and d2(e, H.BACK) < 1.5 and not through or pos.y > 7 and d2(pos, H.YARD) < 6 or pos.z < 100 then
        local far = d2(pos, H.BACK) > 4
        return { name = "the back door of the Village Chief's house", tip = far and "The front door is locked. The way goes round the south side; there are bear traps, stay on my route." or "", pos = H.BACK, dist = d2(pos, H.BACK), key = "chief_back",
            latch = true, face = H.DOOR, fname = "Back door", spoken = "back door", after = "Hold W and walk into it: it opens. Then press N." }
    end
    return { name = "the yard of the Village Chief's house", tip = "Through the open iron bars, then along the path uphill.", pos = H.YARD, dist = d2(pos, H.YARD), key = "chief_yard", walk_point = true }
end
-- 12/31, the user in the house: after the closet lock N led to the front gate, whose key he did not have yet.
-- The order in there: closet lock, Crystal Marble, crystal ball upstairs, Insignia Key.
H.KEY, H.MARBLE = 119204800, 119217600
local function item_near(id, pos)
    for _, it in ipairs(G().items(pos, 60) or {}) do if it.id == id and H.inside_house(it.pos) then return it end end
end
function H.house_step(pos)
    local g = G()
    if not (g.chapter and g.chapter() == 21200) or not H.inside_house(pos) or g.has_item(H.KEY) then return nil end
    local lock, ball
    for _, t in ipairs(g.scan_things(pos, 40)) do
        if H.inside_house(t.pos) then
            local tip = (t.name == "Locker" or t.name == "Puzzle Crystal Ball") and RE4Access.guide.tip_for(t)
            if tip == "dial_chief" then lock = t elseif tip == "crystal_need" or tip == "crystal_have" or tip == "crystal_turn" then ball = { t = t, tip = tip } end
        end
    end
    if ball and ball.tip == "crystal_need" then
        if lock then
            local spot = { x = 10.6, y = 8.9, z = 108.9 }
            local near = d2(pos, spot) < 1.5 and math.abs(pos.y - spot.y) < 1.5
            return { name = "Dial lock on the closet", tip = near and "" or "Set the rings to crop, pig, baby. The Crystal Marble is inside.", pos = spot, dist = d2(pos, spot), key = lock.key, go = lock.go, face = lock.pos, latch = true,
                fname = "Dial lock on the closet", spoken = "dial lock", after = "Press F to use it. A and D pick a ring, W and S turn it; I say how often. When all three are right, press F." }
        end
        local m = item_near(H.MARBLE, pos)
        if m then return { name = "Crystal Marble", tip = "It lies in the open closet. Press F to take it. You need it for the crystal ball upstairs.", pos = m.pos, dist = d2(pos, m.pos), key = m.key, go = m.go, item = true } end
    elseif ball then
        return { name = "Crystal ball puzzle", tip = ball.tip == "crystal_have" and "It is upstairs. Press F there and choose the Crystal Marble. Then press F again, and when you hear Turning the crystal ball, press Backslash: I turn it for you."
            or "It is upstairs. Press F there, and when you hear Turning the crystal ball, press Backslash: I turn it for you.", pos = ball.t.pos, dist = ball.t.dist, key = ball.t.key, go = ball.t.go }
    else
        local k = item_near(H.KEY, pos)
        if k then return { name = "Insignia Key", tip = "It is upstairs, behind the crystal ball door, under a lid: hold F to open it, then press F to take the key. It opens the front gate.", pos = k.pos, dist = d2(pos, k.pos), key = k.key, go = k.go, item = true, hold = k.hold } end
    end
end
-- 12/31, a player's log (0.39.3): N led to the roof, "Wait for F ready", and F never came. The emblem was not in the
-- game's list: it lay there no more. After a load the stand forgets _ManiRno, so an emblem already in the stand looked
-- like one never taken. Now: right at its spot for 3 s, not there and not in the case = it was taken, N leads to the stand.
function H.look_gone(now, pos)
    local g, p = G(), G().HEX_POS
    if g.is_dead or g.has_item(EMBLEM) then H.gone, H.miss_at = nil, nil return end
    if not p or d2(pos, p) > 3 or math.abs(pos.y - p.y) > 2.5 or g.state_text ~= "In control" then H.miss_at = nil return end
    if now < (H.look_at or 0) then return end
    H.look_at = now + 0.5
    for _, it in ipairs(g.items(pos, 15) or {}) do
        if it.id == EMBLEM or g.is_item(it, "Hexagonal Emblem") then H.gone, H.miss_at = nil, nil return end
    end
    if H.gone then return end
    H.miss_at = H.miss_at or now
    local c = H.cranks()
    if now - H.miss_at < 3 or not c.stand or c.stand.v >= 0.99 then return end
    H.gone, cr.at = true, -10
    log.info("[RE4Access] hex emblem gone from the roof and not in the case: taken before, N leads to the stand")
    say("The Hexagonal Emblem is not here any more, so it was taken before. It should be in the crank stand already. Press N: I lead you there. At the stand, hold F.", true)
end
-- an important thing was picked up: said again when it is quiet
function H.taken(name)
    local id = ({ ["Hexagonal Emblem"] = EMBLEM, ["Crystal Marble"] = 119217600, ["Insignia Key"] = 119204800 })[name]
    if id then pcall(G().want_clear) end   -- "F stays on ... the cabinet with Crystal Marble again" came after he had it
    if id then H.again = { at = os.clock(), id = id, name = name } end
end
function H.words(text)
    -- 12/31 live: "Press F" at the Valley crank; a tap does nothing there, it has to be held
    if text:find("Valley fence crank", 1, true) then
        if text:find("^F ready") or text:find("^F is on the Valley fence crank now") then return "F ready: Valley fence crank. Hold F and keep holding, until I say it is open." end
        text = text:gsub("Wait for F ready, then press F%.", "Hold F and keep holding, until I say it is open.")
    end
    if text:find("^F ready: Crank, hold F to turn it") or text:find("^F ready: Crank stand") or text:find("^F is on the Crank stand now") then
        local p = G().player_pos()
        if p and near_stand(p, 2.5) then
            local c = H.cranks()
            if c.stand and c.stand.v >= 0.99 then return "" end
            if c.stand and c.stand.set then return "F ready. The emblem is in. Hold F and keep holding, until I say the bars are open." end
            if G().has_item(EMBLEM) then return "F ready: the crank stand. Press F, then Enter on the Hexagonal Emblem, then Enter on Use." end
            return "F ready: the crank stand, but it is empty. It needs the Hexagonal Emblem. Press N."
        end
    end
    return text
end
local tr = {}
local function turning(key, c, near, now, done_words)
    local t = tr[key]
    if not c then return end
    if not t then tr[key] = { v = c.v, said = 0 } return end
    if near and c.v > t.v + 0.001 then
        if c.v >= 0.99 and t.v < 0.99 then say(done_words, true)
        elseif c.v < 0.95 and now - t.said > 1.5 then t.said = now say("Turning, " .. math.floor(c.v * 10 + 0.5) * 10 .. " percent. Keep holding F.", true) end
    end
    t.v = c.v
end
function H.watch(now)
    local g = G()
    if not g or not g.chapter or g.chapter() ~= 21200 then tr, H.again, H.gone, H.miss_at, H.roof_empty = {}, nil, nil, nil, nil return end
    local pos = g.player_pos()
    if not pos then H.gone, H.miss_at, H.roof_empty, H.was_set, H.in_at = nil, nil, nil, nil, nil return end   -- loading: maybe an older save
    if g.is_paused and g.is_paused() then return end
    H.look_gone(now, pos)
    local c = H.cranks()
    turning("stand", c.stand, near_stand(pos, 2.5), now, "The iron bars are open. Let go of F. Press N for the way to the Village Chief's house.")
    turning("fence", c.fence, c.fence and d2(pos, c.fence.pos) < 3, now, "The way out of the Valley is open. Let go of F. Press N: next is the crank stand.")
    -- the emblem went in: what to do now, once Leon can move again
    if c.stand then
        if c.stand.set and H.was_set == false and not H.gone then H.in_at = now end
        H.was_set = c.stand.set
        if H.in_at and g.state_text == "In control" and now - H.in_at > 2 then
            H.in_at = nil
            if c.stand.v < 0.05 and near_stand(pos, 3) then say("The emblem is in the stand. Now hold F and keep holding, until I say the bars are open.", true) end
        end
    end
    local a = H.again
    if a then
        if not g.has_item(a.id) or now - a.at > 120 then H.again = nil
        elseif now - a.at > 1.2 and g.state_text == "In control" and not g.in_fight() then
            H.again = nil
            say("You have the " .. a.name .. ", it is in your case. Press N for the way on.", false)
        end
    end
end
RE4Access.hex = H
if not RE4Access.hex_watch_on then
    RE4Access.hex_watch_on = true
    re.on_frame(function()
        local M, now = RE4Access.hex, os.clock()
        if not M or now < (M.next_at or 0) then return end
        M.next_at = now + 0.1
        local ok, e = pcall(M.watch, now)
        if not ok and now - (M.err_at or -60) > 30 then M.err_at = now log.info("[RE4Access] hex watch error: " .. tostring(e)) end
    end)
end
return H
