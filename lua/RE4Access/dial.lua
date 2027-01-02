-- RE4 Access: dial locks on cabinets (chainsaw.GmDialLock inside GmLocker._DialLocks).
-- Each ring (DigitBlock) shows 6 pictures; _Index is the picture showing now,
-- _Correct the one that opens it. _CurDigit is the ring being turned (-1 = not
-- in use). Live-read 10/17 at the Chief's closet (rings 3, Correct "PYB").
-- Pictures are named where the clue names them (the Iluminados page: the
-- farmer's crop, the swineherd's pig, the grandam's babe); other pictures by number.

local D = {}
local function say(text, interrupt) RE4Access.speak(text, interrupt) end

local CLUE_WORDS = {
    ["村長家クローゼット"] = { "crop", "pig", "baby" },
}

local locks, scan_at = {}, -10
local cur, prev

local function scan(now)
    if now - scan_at < 2 then return end
    scan_at = now
    locks = {}
    pcall(function()
        local pos = RE4Access.game.player_pos()
        if not pos then return end
        for _, t in ipairs(RE4Access.game.scan_things(pos, 4)) do
            pcall(function()
                local lk = t.go:call("getComponent(System.Type)", sdk.typeof("chainsaw.GmLocker"))
                if not lk then return end
                for _, dl in ipairs(lk:get_field("_DialLocks"):get_elements()) do
                    local words
                    pcall(function()
                        local n = dl:call("get_GameObject"):call("get_Name")
                        for k, v in pairs(CLUE_WORDS) do if n:find(k, 1, true) then words = v end end
                    end)
                    locks[#locks + 1] = { dl = dl, words = words }
                end
            end)
        end
    end)
end

local off_blocks
local function off() return RE4Access.answers and not RE4Access.answers.on end
local function picture(l, ring, b)
    if off() then
        local w = off_blocks and l.words and RE4Access.answers.dial_picture(off_blocks, b:get_field("_Index"))
        return w or "picture " .. (b:get_field("_Index") + 1) .. " of " .. #tostring(b:get_field("_String"))
    end
    local idx, correct = b:get_field("_Index"), b:get_field("_Correct")
    if l.words and l.words[ring] and idx == correct then return l.words[ring] end
    return "picture " .. (idx + 1) .. " of " .. #tostring(b:get_field("_String"))
end
-- 12/31: he turned the rings for three minutes, "picture 4 of 6" does not say how far it is. Which key counts up is
-- learned from the first turn (D.up = the key that raises the number).
D.up = D.up or "W"
local function hint(l, ring, b)
    local idx, correct, n = b:get_field("_Index"), b:get_field("_Correct"), #tostring(b:get_field("_String"))
    if off() or not (l.words and l.words[ring]) then return "" end
    if idx == correct then return ", right" end
    local up = (correct - idx) % n
    local key, k = D.up, up
    if up > n - up then key, k = D.up == "W" and "S" or "W", n - up end
    return ". For " .. l.words[ring] .. " tap " .. key .. " " .. (k == 1 and "once" or k == 2 and "twice" or k .. " times")
end
function D.status()
    if not cur then return nil end
    local bl = cur.dl:get_field("_Blocks"):get_elements()
    if off() then
        off_blocks = bl
        local w = {}
        for i, b in ipairs(bl) do w[#w + 1] = "ring " .. i .. ", " .. picture(cur, i, b) end
        return "Now: " .. table.concat(w, "; ") .. ". Ring " .. (cur.dl:get_field("_CurDigit") + 1) .. " is chosen. Press F to try the lock."
    end
    for i, b in ipairs(bl) do
        if b:get_field("_Index") ~= b:get_field("_Correct") then
            local ring = cur.dl:get_field("_CurDigit") + 1
            return "Ring " .. i .. " is not right yet" .. (cur.words and (ring == i and hint(cur, i, b) or ". Tap " .. (i > ring and "D" or "A") .. " to go to it") or "") .. "."
        end
    end
    return "All rings are right. Press F to open it."
end

local function rings_text(l, blocks)
    local parts = {}
    for i, b in ipairs(blocks) do parts[#parts + 1] = picture(l, i, b) end
    return table.concat(parts, ", ")
end

re.on_frame(function()
    local now = os.clock()
    scan(now)
    local active
    for _, l in ipairs(locks) do
        local ok, d = pcall(function() return l.dl:get_field("_CurDigit") end)
        if ok and d and d >= 0 then active = l break end
    end
    if not active then
        if cur then
            -- left the lock: opened if every ring is on its picture
            local open = true
            pcall(function()
                for _, b in ipairs(cur.dl:get_field("_Blocks"):get_elements()) do
                    if b:get_field("_Index") ~= b:get_field("_Correct") then open = false end
                end
            end)
            if open then
                pcall(function() RE4Access.route.stop(true) RE4Access.game.want_clear() end)
                say("Dial lock opened. Press N for what is inside.", true)
            end
        end
        cur, prev = nil, nil
        return
    end
    RE4Access.dial_at = os.clock()
    pcall(function()
        local blocks = active.dl:get_field("_Blocks"):get_elements()
        off_blocks = blocks
        local ring = active.dl:get_field("_CurDigit") + 1
        local idx = {}
        for i, b in ipairs(blocks) do idx[i] = b:get_field("_Index") end
        -- same lock = same address (the scan builds new tables every 2 s; 10/17 the
        -- whole intro was repeated after every key press)
        local addr = active.dl:get_address()
        if not cur or cur.addr ~= addr then
            cur = active
            cur.addr = addr
            say("Dial lock, " .. #blocks .. " rings. A and D pick a ring, W and S turn it. Make the rings say crop, pig, baby, then press F. Now: " .. rings_text(active, blocks)
                .. ". Ring " .. ring .. " selected" .. hint(active, ring, blocks[ring]) .. ".", true)
        elseif prev then
            if ring ~= prev.ring then
                say("Ring " .. ring .. ": " .. picture(active, ring, blocks[ring]) .. hint(active, ring, blocks[ring]) .. ".", true)
            elseif idx[ring] ~= prev.idx[ring] then
                local n = #tostring(blocks[ring]:get_field("_String"))
                local w, sd = RE4Access.is_down(0x57), RE4Access.is_down(0x53)
                if w ~= sd then
                    local up = (idx[ring] - prev.idx[ring]) % n
                    if up == 1 then D.up = w and "W" or "S" elseif up == n - 1 then D.up = w and "S" or "W" end
                end
                local all = true
                for _, b in ipairs(blocks) do if b:get_field("_Index") ~= b:get_field("_Correct") then all = false end end
                say(picture(active, ring, blocks[ring]) .. (all and not off() and ". All rings are right. Press F to open it." or hint(active, ring, blocks[ring]) .. "."), true)
            end
        end
        prev = { ring = ring, idx = idx }
    end)
end)

RE4Access.dial = D
return D
