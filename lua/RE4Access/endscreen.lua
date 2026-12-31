-- RE4 Access: end-of-chapter screens. 10/17 the user finished Chapter 2 and
-- heard nothing: the "END CHAPTER" screen (Gui_ui5010) and its key line
-- (Gui_ui0200: Pause Menu, Chapter Results, Typewriter, Next) were never read,
-- nor the Chapter Results page. While the end screen is up, this reads it once,
-- and then reads every new screen that opens over it (results, save, ...).

local E = {}
local function say(text, interrupt) RE4Access.speak(text, interrupt) end

local SKIP = { Gui_ui0300 = true, Gui_ui2041 = true, WhiteFade = true, BlackFade = true }
local drawn, seen = {}, {}
local active, check_at = false, 0

re.on_pre_gui_draw_element(function(el, ctx)
    pcall(function()
        local go = el:call("get_GameObject")
        drawn[go:call("get_Name")] = go
    end)
    return true
end)

local function texts_of(go)
    local out = {}
    local M = RE4Access.menu
    local mg = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
    local gui = go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI"))
    if not gui then return out end
    local function walk(c, d)
        if not c or d > 18 then return end
        pcall(function()
            local tn = c:get_type_definition():get_full_name()
            if (tn == "via.gui.Text" or tn == "via.gui.MaterialText") and c:call("get_ActualVisible") then
                local raw = mg:call(nil, c:call("get_MessageId")) or ""
                if raw == "" then raw = c:call("get_Message") or "" end
                local s = M and M.clean(raw) or raw
                if s ~= "" and s ~= "back" and s ~= "confirm" then out[#out + 1] = s end
            end
        end)
        local ch; pcall(function() ch = c:call("get_Child") end)
        while ch do walk(ch, d + 1); local nx; pcall(function() nx = ch:call("get_Next") end); ch = nx end
    end
    walk(gui:call("get_View"), 0)
    return out
end

-- Results pages draw the value before its label ("13. TIMES DAMAGED") and
-- leave placeholders ("{0} CP", "NEW", Japanese layout names). 10/17: "did not
-- read very well". Drop the junk, say label then value, in reading order.
local function tidy(t)
    local out = {}
    for _, x in ipairs(t) do
        local ok = x ~= "NEW" and not x:find("{%d") and not x:find("[\128-\255]") and x ~= ""
        if ok then out[#out + 1] = x end
    end
    local res, i = {}, 1
    while i <= #out do
        local v, l = out[i], out[i + 1]
        if l == "GAME MODE" then
            res[#res + 1] = "Game mode " .. v:lower()
            i = i + 2
        elseif l and v:match("^[%d%.:%%,]+$") and not l:match("^[%d%.:%%,]+$") then
            res[#res + 1] = l:sub(1, 1) .. l:sub(2):lower() .. " " .. v
            i = i + 2
        else
            res[#res + 1] = v
            i = i + 1
        end
    end
    -- the page title comes last in the layout: say it first
    if #res > 1 and res[#res]:match("^RESULTS$") then
        local title = (res[#res - 1] or "") .. " " .. res[#res]
        table.remove(res) table.remove(res)
        table.insert(res, 1, title)
    end
    return res
end

-- 12/30: the page after the credits of the last chapter (Gui_ui5021) was silent. The rank is only a
-- picture there; its panel c_rank is in a state with the name of the rank ("B", "A", "S+").
local function rank_of(go)
    local found
    local function walk(c, d)
        while c and d < 10 and not found do
            pcall(function() if c:call("get_Name") == "c_rank" then found = c:call("get_PlayState") end end)
            local ch; pcall(function() ch = c:call("get_Child") end)
            if ch then walk(ch, d + 1) end
            local nx; pcall(function() nx = c:call("get_Next") end)
            c = nx
        end
    end
    pcall(function() walk(go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI")):call("get_View"), 0) end)
    return found
end
-- 33:47:54 -> 33 hours 47 minutes
local function spoken_time(t)
    local h, m = t:match("(%d+):(%d%d):%d%d")
    if not h then return t end
    h, m = tonumber(h), tonumber(m)
    return (h > 0 and h .. (h == 1 and " hour " or " hours ") or "") .. m .. (m == 1 and " minute" or " minutes")
end
function E.final_words(t, rank, pad)
    local r = tidy(t)
    for i = #r, 1, -1 do
        r[i] = r[i]:gsub("%s*RESULTS$", ""):gsub("%d+:%d%d:%d%d", spoken_time)
        if r[i] == "" then table.remove(r, i) end
    end
    -- the layout lists them from the bottom up
    local out = {}
    for i = #r, 1, -1 do out[#out + 1] = r[i] end
    if rank and rank ~= "" and rank ~= "DEFAULT" then table.insert(out, 1, "Rank " .. rank:gsub("%+", " plus")) end
    return "The game is finished. Results: " .. table.concat(out, ". ") .. ". " .. (pad
        and "Press A to go on. Y shows the results of every chapter." or "Press Enter to go on. Tab shows the results of every chapter.")
end
function E.chapter_words(t, pad)
    local title, body = "", {}
    for _, x in ipairs(tidy(t)) do
        if x:find("RESULTS", 1, true) then title = x:lower():gsub("^%l", string.upper) else body[#body + 1] = (x:gsub("%d+:%d%d:%d%d", spoken_time)) end
    end
    local out = {}
    for i = #body, 1, -1 do out[#out + 1] = body[i] end
    return title .. ". " .. table.concat(out, ". ") .. ".", pad and "Left and right change the chapter. B goes back." or "Left and Right arrow change the chapter. Escape goes back."
end
local F = { }
E.F = F
-- true while one of the final pages is up
local function final_pages(guis, now)
    if not guis.Gui_ui5021 then
        if F.on and now - (F.at or 0) > 2 then F.on, F.said, F.chap, F.hint = nil, nil, nil, nil end
        return F.on
    end
    F.on, F.at = true, now
    local pad = RE4Access.controls and RE4Access.controls.last_input == "pad"
    if guis.Gui_ui0211 then F.wait = now + 0.8 return true end      -- challenges and unlocked things lie on top: menu.lua reads them
    if now < (F.wait or 0) then return true end
    local five = guis.Gui_ui5011
    if five then
        local t = texts_of(five)
        local text, hint = E.chapter_words(t, pad)
        if text ~= F.chap_new then F.chap_new = text return true end   -- the same twice: finished changing
        if text ~= F.chap and #t > 4 then
            F.chap = text
            say(text .. (F.hint and "" or " " .. hint), true)
            F.hint = true
        end
        return true
    end
    if F.chap then F.chap, F.chap_new, F.hint, F.said = nil, nil, nil, nil end
    if not F.said then
        local t = texts_of(guis.Gui_ui5021)
        local rank = rank_of(guis.Gui_ui5021)
        F.since = F.since or now
        if #t >= 8 and ((rank and rank ~= "" and rank ~= "DEFAULT") or now - F.since > 6) then
            F.said, F.since = true, nil
            log.info("[RE4Access] final results: " .. table.concat(t, " | ") .. " rank " .. tostring(rank))
            say(E.final_words(t, rank, pad), true)
        end
    end
    return true
end

re.on_frame(function()
    local now = os.clock()
    if now < check_at then return end
    check_at = now + 0.4
    local guis = drawn
    drawn = {}
    local okf, fin = pcall(final_pages, guis, now)
    if not okf and now - (F.err or -60) > 30 then F.err = now log.info("[RE4Access] final results error: " .. tostring(fin)) end
    if okf and fin then return end
    pcall(function()
        local at_end = guis.Gui_ui5010 ~= nil
        -- the next chapter loads after this screen: that is no pause (menu.lua "Paused")
        if at_end and RE4Access.menu then RE4Access.menu.chapter_at = os.clock() end
        if at_end and not active then
            active = true
            E.on = true
            seen = { Gui_ui5010 = true, Gui_ui0200 = true }
            local ct = RE4Access.controls
            -- 12/27 (Discord): only keyboard keys were named. Buttons checked live 12/27 with a virtual controller.
            say(ct and ct.last_input == "pad" and "End of the chapter. X opens the typewriter to save. Y shows the chapter results, B closes them. The A button goes on to the next chapter. The Menu button opens the pause menu." or "End of the chapter. "
                -- keys found by testing 10/19 (Escape and Backspace do nothing here)
                .. "Keys on this screen: Shift opens the Typewriter to save: Enter on Save Game, pick a slot with the arrows, Enter, then Yes. "
                .. "Tab or I shows the chapter results; the right mouse button closes them. "
                .. "P opens the pause menu. Enter goes on to the next chapter.", true)
            log.info("[RE4Access] end of chapter screen")
        elseif not at_end and active then
            active = false
            E.on = false
            seen = {}
            log.info("[RE4Access] end of chapter screen closed")
        end
        if not active then return end
        -- anything new on top of the end screen: read it once
        for name, go in pairs(guis) do
            if not seen[name] and not SKIP[name] then
                local t = tidy(texts_of(go))
                if #t > 0 then
                    seen[name] = true
                    log.info("[RE4Access] end screen read " .. name)
                    local text = table.concat(t, ". ")
                    if text:find("confirm Next", 1, true) or text:find("Next", 1, true) then
                        text = text:gsub("%.? ?confirm Next", "") .. ". Press Enter to go on."
                    end
                    say(text, false)
                end
            end
        end
        for name in pairs(seen) do if not guis[name] and name ~= "Gui_ui5010" and name ~= "Gui_ui0200" then seen[name] = nil end end
    end)
end)

RE4Access.endscreen = E
return E
