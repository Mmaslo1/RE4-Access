-- RE4 Access: generic menu reader (shared RE Engine core).
-- Watches every GUI the game draws. In any visible ScrollList it speaks the
-- selected item ("Option: value"), and speaks the value again when it changes.
-- Needs RE4Access.speak (set by RE4Access.lua).

local M = {}

local msgT = sdk.find_type_definition("via.gui.message")
local m_get = msgT:get_method("get(System.Guid)")
local m_guid_by_name = msgT:get_method("getGuidByName(System.String)")

-- Spoken names for button icons that appear inside menu text.
local ICONS = {
    DECIDE = "confirm", CANCEL = "back",
}
-- 12/26: the game's own tips and prompts name their button only with a picture ("<ICON MOVE> Walk", seen
-- live). While M.icon_words is on, the picture is said: { keyboard, controller }, else the game's name for it.
local TIP_ICONS = { RUN = { "Shift", "left stick, clicked in" }, FIXED_RUN = { "Shift", "left stick, clicked in" }, MOVE = { "W, A, S, D", "left stick" }, CAMERA = { "mouse", "right stick" } }
local function tip_icon(icon)
    local t = TIP_ICONS[icon]
    if t then return t[(RE4Access.controls and RE4Access.controls.last_input == "pad") and 2 or 1] end
    return ICONS[icon] or (icon:lower():gsub("_", " ") .. " button")
end

local ref_cache = {}
local function resolve_ref(name)
    local c = ref_cache[name]
    if c ~= nil then return c end
    local s = ""
    pcall(function()
        local g = m_guid_by_name:call(nil, name)
        if g then s = m_get:call(nil, g) or "" end
    end)
    ref_cache[name] = s
    return s
end

-- Combine recipes are drawn as ingredient pictures with "have: need" numbers; the
-- reader saw only "Mixed Herb (G+R): 0: 1: +: 1". Herb recipes are spelled out.
local HERB_LETTERS = { G = "Green Herb", R = "Red Herb", Y = "Yellow Herb" }
function M.readable_recipe(text)
    local name, letters = text:match("^(Mixed Herb %(([GRY%+]+)%))")
    if not name then return nil end
    local parts = {}
    for l in letters:gmatch("[GRY]") do parts[#parts + 1] = HERB_LETTERS[l] end
    return name .. ": combine " .. table.concat(parts, " and ") .. ". You need each one in your case."
end

-- Turn game message text into plain speech text.
function M.clean(s)
    if s == nil then return "" end
    s = tostring(s)
    for _ = 1, 4 do
        local n
        s, n = s:gsub("<REF%s+([^>]+)>", function(name) return resolve_ref(name) end)
        if n == 0 then break end
    end
    if M.icon_words then
        s = s:gsub("<ICON%s+FIXED_RUN>[^<]*<ICON%s+RUN>", "<ICON RUN>")   -- 1/1/2027: "fixed run button: or run button Run"
        s = s:gsub("^%s*<ICON%s+([^>]+)>%s*(%S)", function(icon, c) return tip_icon(icon) .. ": " .. c end)
    end
    s = s:gsub("<ICON%s+([^>]+)>", function(icon)
        if M.icon_words then return " " .. tip_icon(icon) .. " " end
        if icon:find("BUTTONRAPID", 1, true) then M.rapid_icon = icon end   -- 12/31: "tap this fast"; see the quick prompts
        -- 12/26: other button pictures are left out of the speech; their names go to the log once
        if not ICONS[icon] and not (M.icons_seen or {})[icon] then M.icons_seen = M.icons_seen or {} M.icons_seen[icon] = true log.info("[RE4Access] icon left out: " .. tostring(icon)) end
        return ICONS[icon] and (" " .. ICONS[icon] .. " ") or ""
    end)
    s = s:gsub("<[^>]*>", "")         -- any other tag (colors, etc.)
    s = s:gsub("%s+", " ")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The same game text in English, whatever language the game runs in (10/31 live:
-- Language 1 = English). The mod's own logic compares English words like objectives.
local m_get_lang = msgT:get_method("get(System.Guid, via.Language)")
function M.text_en(guid)
    local s = m_get_lang:call(nil, guid, 1) or ""
    for _ = 1, 4 do
        local n
        s, n = s:gsub("<REF%s+([^>]+)>", function(name) return m_get_lang:call(nil, m_guid_by_name:call(nil, name), 1) or "" end)
        if n == 0 then break end
    end
    return M.clean(s)
end

-- 12/22: some screens hold leftover design text that nobody sees on the screen:
-- "x{0} | {0} ptas. | Wtiwtiwti...", or Japanese lines while the game runs in another language.
function M.is_junk(s)
    s = tostring(s)
    if s:find("[Ww]tiwti") or s:find("^%s*x?{%d}[%s%.ptas]*$") then return true end
    if s:find("\227[\129-\131]") then   -- Japanese kana
        return not (RE4Access.lang and RE4Access.lang.current == "Japanese")
    end
    return false
end
-- get_Message often holds only the layout's placeholder text; the real
-- (translated) text comes from the message id.
local function text_of(ctrl)
    local msg
    pcall(function()
        local id = ctrl:call("get_MessageId")
        if id then msg = m_get:call(nil, id) end
    end)
    if msg == nil or msg == "" then
        pcall(function() msg = ctrl:call("get_Message") end)
    end
    msg = M.clean(msg)
    return M.is_junk(msg) and "" or msg
end

local function type_name(ctrl)
    return ctrl:get_type_definition():get_full_name()
end

local function is_text(tn) return tn == "via.gui.Text" or tn == "via.gui.MaterialText" end

-- Visible text inside a control, in tree order, deduplicated.
local function collect_texts(ctrl, out, depth)
    local guard = 0
    while ctrl and guard < 200 do
        guard = guard + 1
        if ctrl:call("get_Visible") then
            if is_text(type_name(ctrl)) then
                local t = text_of(ctrl)
                if t ~= "" and out[#out] ~= t then out[#out + 1] = t end
            end
            local child = ctrl:call("get_Child")
            if child and depth < 10 then collect_texts(child, out, depth + 1) end
        end
        ctrl = ctrl:call("get_Next")
    end
    return out
end

-- Find visible ScrollLists and header texts in a GUI tree.
local function find_lists(ctrl, lists, depth)
    local guard = 0
    while ctrl and guard < 400 do
        guard = guard + 1
        if ctrl:call("get_Visible") then
            if type_name(ctrl) == "via.gui.ScrollList" then
                lists[#lists + 1] = ctrl
            else
                local child = ctrl:call("get_Child")
                if child and depth < 14 then find_lists(child, lists, depth + 1) end
            end
        end
        ctrl = ctrl:call("get_Next")
    end
    return lists
end

local function header_of(view)
    -- Most RE4 screens name the title text "m_header" or "m_title".
    local found
    local function walk(ctrl, depth)
        while ctrl and not found do
            local name = ctrl:call("get_Name")
            if (name == "m_header" or name == "m_title") and ctrl:call("get_Visible") then
                local t = text_of(ctrl)
                if t ~= "" then found = t return end
            end
            local child = ctrl:call("get_Child")
            -- 10/31: a row's own title is not the screen's header ("HDR Mode. HDR Mode: Off")
            if child and depth < 8 and type_name(ctrl) ~= "via.gui.ScrollList" then walk(child, depth + 1) end
            ctrl = ctrl:call("get_Next")
        end
    end
    walk(view, 0)
    return found
end

-- Description text that belongs to the selected option but sits outside
-- the list (e.g. the difficulty explanation on the GAME MODE screen).
local INFO_NAMES = { m_info = true, m_explain = true, m_description = true, m_desc = true, m_detail = true }
local function info_of(view)
    local found
    local function walk(ctrl, depth)
        local guard = 0
        while ctrl and not found and guard < 400 do
            guard = guard + 1
            if ctrl:call("get_Visible") then
                if INFO_NAMES[ctrl:call("get_Name")] then
                    local t = text_of(ctrl)
                    if t ~= "" then found = t return end
                end
                local child = ctrl:call("get_Child")
                if child and depth < 10 then walk(child, depth + 1) end
            end
            ctrl = ctrl:call("get_Next")
        end
    end
    walk(view, 0)
    return found
end

-- Item text: the option name, then its current value, without the
-- help text that sits outside the item.
local function describe_item(item)
    local child = item:call("get_Child")
    local parts = child and collect_texts(child, {}, 0) or {}
    return table.concat(parts, ": ")
end

-- Some values are drawn as pictures (the language names on the setup
-- screen). These providers return the spoken value for such items.
local LANGUAGE_NAMES = {
    JAPANESE = "Japanese", ENGLISH = "English", FRENCH = "French", ITALIAN = "Italian",
    GERMAN = "German", SPANISH = "Spanish", LATIN_AMERICAN_SPANISH = "Latin American Spanish",
    RUSSIAN = "Russian", CHINESE_TRADITIONAL = "Chinese Traditional",
    CHINESE_SIMPLIFIED = "Chinese Simplified", KOREAN = "Korean",
    BRAZILIAN_PORTUGUESE = "Brazilian Portuguese", ARABIC = "Arabic", POLISH = "Polish",
}
local lang_enum_names
local function language_name(value)
    if not lang_enum_names then
        lang_enum_names = {}
        local t = sdk.find_type_definition("chainsaw.option.AppLanguage")
        for _, f in ipairs(t:get_fields()) do
            if f:is_static() then
                pcall(function() lang_enum_names[f:get_data(nil)] = f:get_name() end)
            end
        end
    end
    local n = lang_enum_names[value]
    return n and (LANGUAGE_NAMES[n] or n) or tostring(value)
end

local function contains_control(root, target)
    local function walk(ctrl, depth)
        while ctrl do
            if ctrl:get_address() == target then return true end
            local child = ctrl:call("get_Child")
            if child and depth < 10 and walk(child, depth + 1) then return true end
            ctrl = ctrl:call("get_Next")
        end
        return false
    end
    return walk(root:call("get_Child"), 0)
end

local function picture_value(go, item)
    local beh = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.InitLanguageSettingGuiBehavior"))
    if not beh then return nil end
    local sw = beh:get_field("ItemText")
    local guide = sw and sw:get_field("guideText")
    if not guide or not contains_control(item, guide:get_address()) then return nil end
    local langs = sw:call("get_MessageLangues"):get_elements()
    local l = langs[sw:call("get_SelectedIdx") + 1]
    if l == nil then return nil end
    if type(l) == "userdata" then l = l:get_field("value__") end
    return language_name(l)
end

-- State
local drawn = {}          -- GUI game objects drawn since last scan
-- Per-list memory, so two lists on screen at once (a menu and a popup)
-- don't make each other speak again and again.
local lists_state = {}    -- list address -> { item = addr, text = s, seen = scan_no }
local last_item_text      -- last thing spoken, for repeat
local last_header
local last_info
local pending_info        -- { view =, due = scan_no } : read description a moment later
local scan_tick = 0
local scan_no = 0
M.list_cache = {}         -- screen -> its lists, found in this step of 4 frames
M.settle = {}             -- list address -> what the last scan saw, not spoken yet

function M.on_draw(el)
    local ok, go = pcall(function() return el:call("get_GameObject") end)
    if ok and go then drawn[go:get_address()] = { go = go, at = scan_tick } end
end
-- a screen drawn in the last frames, by name (parry.lua asks every frame, faster than scan)
function M.drawn_named(pat)
    for _, d in pairs(drawn) do
        if scan_tick - d.at < 4 then
            local ok, n = pcall(function() return d.go:call("get_Name") end)
            if ok and n and n:find(pat) then return d.go end
        end
    end
end

-- Key Bindings screen (Gui_ui0416): keys are drawn as pictures, so read them from
-- the screen's own data. Spoken after the action: "Aim Weapon: L, or right mouse".
local KEY_SPOKEN = {
    LButton = "left mouse", RButton = "right mouse", MButton = "middle mouse",
    XButton1 = "mouse back button", XButton2 = "mouse forward button",
    LShift = "left shift", RShift = "right shift", LControl = "left control", RControl = "right control",
    LMenu = "left alt", RMenu = "right alt", Return = "Enter", Back = "Backspace",
    Up = "up arrow", Down = "down arrow", Left = "left arrow", Right = "right arrow",
}
local key_names
local function key_name(v)
    if not key_names then
        key_names = {}
        local t = sdk.find_type_definition("via.hid.KeyboardKey")
        for _, f in ipairs(t:get_fields()) do
            if f:is_static() then
                pcall(function()
                    local n = f:get_data(nil)
                    if type(n) == "number" and not key_names[n] then key_names[n] = f:get_name() end
                end)
            end
        end
    end
    local n = key_names[v]
    if not n or v == 0 then return nil end
    if KEY_SPOKEN[n] then return KEY_SPOKEN[n] end
    return (n:gsub("^Alpha", ""))
end

local function key_binding_text(go)
    local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.OptionKeyAssignBehavior"))
    if not b then return nil end
    local cmd = b:call("getSelectedCommand")
    local kb = b:get_field("_KeyBindData")
    for i = 0, kb:call("getSettingCount") - 1 do
        local st = kb:call("getChangedSetting", i)
        if st:get_field("_Command") == cmd then
            local a, c = key_name(st:get_field("_PrimaryKey")), key_name(st:get_field("_SecondaryKey"))
            if a and c then return a .. ", or " .. c end
            return a or c or "no key"
        end
    end
    return nil
end
M.key_binding_text = key_binding_text

-- Attache case (Tab): a grid of item pictures. The cursor's slot comes from
-- chainsaw.AcGridControlBehavior (Gui_ui3004) CurrSlotIndex Row/Column; the item
-- in that slot from the player's chainsaw.CsInventoryController item list
-- (ConnectedSlotIndexes = every square an item covers).
local case_state = { key = nil }
-- 10/22: chapter 5 has TWO CsInventoryControllers, the first one empty (Ashley's?);
-- the case read "Empty" everywhere and "No healing items" with herbs in it.
-- Leon's is the one holding items.
local function inventory_controller()
    local im = sdk.get_managed_singleton("chainsaw.InventoryManager")
    local best, bn
    for _, e in ipairs(im:get_field("_ControllerTable"):get_field("_entries"):get_elements()) do
        local c = e:get_field("value")
        if c and c:get_type_definition():get_full_name() == "chainsaw.CsInventoryController" then
            local ok, n = pcall(function() return c:call("getInventoryItemList()"):call("get_Count") end)
            n = ok and n or 0
            if not bn or n > bn then best, bn = c, n end
        end
    end
    return best
end
local function item_display_name(item)
    local id = item:get_field("_ItemId")
    local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
    local name = M.clean(sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)"):call(nil, mm:call("getItemNameMsgId", id)))
    return name ~= "" and name or "Item"
end
local function case_slot_text(row, col, slot_type)
    local ctrl = inventory_controller()
    if not ctrl then return nil end
    local lst = ctrl:call("getInventoryItemList()")
    for i = 0, lst:call("get_Count") - 1 do
        local it = lst:call("get_Item", i)
        if it:get_field("<CurrSlotType>k__BackingField") == slot_type then
            local idx = it:get_field("<ConnectedSlotIndexes>k__BackingField")
            for _, si in ipairs(RE4Access.elements(idx)) do
                if si:get_field("Row") == row and si:get_field("Column") == col then
                    local item = it:get_field("<Item>k__BackingField")
                    local text = item_display_name(item)
                    local okw, ammo = pcall(function() return it:call("get_CurrentAmmoCount") end)
                    local okm, amax = pcall(function() return it:call("get_CurrentAmmoMax") end)
                    if text:find("Knife", 1, true) then
                        -- Knives report durability as "ammo" (10/13: Kitchen Knife read
                        -- "0 of 1000 loaded"). Knives equip themselves; no Equip choice.
                        text = text .. ", knife, used automatically with Space"
                        local okl, left = pcall(function() return RE4Access.game.knife_left(it) end)
                        if okl and left then text = text .. (left == 0 and ", broken" or ", " .. left .. " percent left") end
                    elseif okw and okm and amax and amax > 1 then
                        text = text .. ", " .. ammo .. " of " .. amax .. " loaded"
                    else
                        local count = item:get_field("_CurrentItemCount")
                        if count and count > 1 then text = text .. ", " .. count end
                    end
                    if text == "Red Herb" or text == "Yellow Herb" then
                        text = text .. ", can't be used alone, combine it with a Green Herb"
                    end
                    return text
                end
            end
        end
    end
    return "Empty"
end
-- Healing items in the case, said when it opens ("Healing: Green Herb, row 2 column 1").
local HEAL_WORDS = { "Herb", "First Aid", "Spray", "Egg", "Fish", "Viper", "Bass" }
local function heal_summary()
    local ctrl = inventory_controller()
    if not ctrl then return nil end
    local lst = ctrl:call("getInventoryItemList()")
    local out = {}
    for i = 0, lst:call("get_Count") - 1 do
        local it = lst:call("get_Item", i)
        if it:get_field("<CurrSlotType>k__BackingField") == 0 then
            local item = it:get_field("<Item>k__BackingField")
            local name = item_display_name(item)
            for _, w in ipairs(HEAL_WORDS) do
                if name:find(w, 1, true) then
                    local si = it:get_field("<SlotIndex>k__BackingField")
                    local note = ""
                    if name == "Red Herb" or name == "Yellow Herb" then note = " (can't be used alone, combine it with a Green Herb)" end
                    out[#out + 1] = string.format("%s%s, row %d column %d", name, note, si:get_field("Row") + 1, si:get_field("Column") + 1)
                    break
                end
            end
        end
    end
    if #out == 0 then return "No healing items." end
    return "Healing: " .. table.concat(out, "; ") .. ". The game is paused while the case is open."
end

-- 12/26 Ch14: an item that finds no room lies in the tray beside the case (slot type not 0) and
-- hangs on the cursor. Live: Alt (auto-sort) packs it in, Escape closes the case.
local function tray_item()
    local ctrl = inventory_controller()
    local lst = ctrl and ctrl:call("getInventoryItemList()")
    for i = 0, (lst and lst:call("get_Count") or 0) - 1 do
        local it = lst:call("get_Item", i)
        local st = it:get_field("<CurrSlotType>k__BackingField")
        if st and st > 0 then return item_display_name(it:get_field("<Item>k__BackingField")) end
    end
    return nil
end
-- 12/28 (player comment: "a full case can't be sorted"), live with 96 of 96 squares used: Alt does
-- sort, but the mod said nothing about it, and nothing at all while an item is carried: the game
-- keeps the carried item's place in Temp fields, the normal cursor stands still.
-- The keys as the player's own device has them (each one read from the game's help line).
local CASE_KEYS = {
    keyboard = { sort = "Alt", lift = "Shift", put = "Space", turn = "Q", tray = "Ctrl", back = "Escape" },
    pad = { sort = "the left stick click (L3)", lift = "X (square)", put = "A (cross)", turn = "LB (L1)", tray = "LT (L2)", back = "B (circle)" },
}
local function case_keys()
    local c = RE4Access.controls
    return CASE_KEYS[c and c.last_input == "pad" and "pad" or "keyboard"]
end
local move = {}   -- what is carried now
M.case_move = move
local function row_col(si) return si:get_field("Row"), si:get_field("Column") end
local function case_parts()
    local am = sdk.get_managed_singleton("chainsaw.AttacheCaseManager")
    local gui, cursor
    for _, e in ipairs(am:get_field("_AcControlBehaviorTable"):get_field("_entries"):get_elements()) do
        local b = e:get_field("value")
        local n = b and b:get_type_definition():get_full_name()
        if n == "chainsaw.AttacheCaseGuiController" then gui = b elseif n == "chainsaw.AcCursorController" then cursor = b end
    end
    return gui, cursor, am:call("get_AttacheCaseGuiDataHolder")
end
-- the second kind of cursor (CursorGuiType.DupMove = 2) has the focus only while an item is carried
local function carrying(cursor)
    local all = cursor and cursor:get_field("_CursorAllGui")
    local lst = all and all:get_field("_AllCursors")
    for i = 0, (lst and lst:call("get_Count") or 0) - 1 do
        local c = lst:call("get_Item", i)
        if c and c:get_field("<CursorType>k__BackingField") == 2 then
            local p = c:get_field("_CursorPanel")
            return p ~= nil and p:call("get_PlayState") == "FOCUS"
        end
    end
    return false
end
local function place_words(st, row, col)
    return (st == 1 and "Tray, row " or "Row ") .. (row + 1) .. ", column " .. (col + 1)
end
local function cells_of(it)
    local out = {}
    for _, x in ipairs(RE4Access.elements(it:get_field("<ConnectedSlotIndexes>k__BackingField"))) do
        local r, c = row_col(x)
        out[#out + 1] = { r, c }
    end
    return out
end
-- The carried item among the case's working copy: it starts where the Temp cursor stands. After a
-- swap the item put down can start on the same square: the game has then noted one more operation.
-- An item is known by its number in the list: the list gives a new copy of it at every look.
local function carried_item(items, tt, tr, tc, ops)
    local found = {}
    for i = 0, items:call("get_Count") - 1 do
        local it = items:call("get_Item", i)
        if it:get_field("<CurrSlotType>k__BackingField") == tt then
            local r, c = row_col(it:get_field("<SlotIndex>k__BackingField"))
            if r == tr and c == tc then found[#found + 1] = { it = it, id = i } end
        end
    end
    -- the game itself said which item it moved last: that is the one in hand
    for _, f in ipairs(found) do
        if f.id == RE4Access.case_held then return f.it, f.id end
    end
    local pick = found[1]
    if #found > 1 then
        local old, other
        for _, f in ipairs(found) do
            if f.id == move.id then old = f else other = f end
        end
        pick = old and move.ops == ops and old or other
    end
    if pick then return pick.it, pick.id end
end
-- 12/28 live: put on a fitting herb, a herb is combined at once; it is no swap. The herbs in each
-- item, and the mixtures the game has (item numbers 114400000 to 114414400).
local HERBS = { [114400000] = "G", [114401600] = "R", [114403200] = "Y", [114404800] = "GG", [114406400] = "GGG",
    [114408000] = "GR", [114409600] = "GY", [114411200] = "RY", [114412800] = "GRY", [114414400] = "GGY" }
local MIXES = { GG = true, GGG = true, GR = true, GY = true, RY = true, GRY = true, GGY = true }
local function on_one(held, other, name)
    local a, b = held:get_field("<Item>k__BackingField"), other:get_field("<Item>k__BackingField")
    local ia, ib = a:get_field("_ItemId"), b:get_field("_ItemId")
    if HERBS[ia] and HERBS[ib] then
        local l = {}
        for ch in (HERBS[ia] .. HERBS[ib]):gmatch(".") do l[#l + 1] = ch end
        table.sort(l)
        if MIXES[table.concat(l)] then return "Combines with " .. name end
    end
    if ia == ib and b:call("get_StackMax") > 1 and b:call("get_RemainingStackableCount") > 0 then return "Adds to " .. name end
    return "Swaps with " .. name
end
-- What lies under the carried item: names, and whether part of it sticks out
local function under_it(items, held, id, tt, size)
    local mine, out, names, one = {}, false, {}, nil
    for _, c in ipairs(cells_of(held)) do
        mine[c[1] * 100 + c[2]] = true
        if c[1] < 0 or c[2] < 0 or c[1] >= size:get_field("h") or c[2] >= size:get_field("w") then out = true end
    end
    for i = 0, items:call("get_Count") - 1 do
        local it = items:call("get_Item", i)
        if i ~= id and it:get_field("<CurrSlotType>k__BackingField") == tt then
            for _, c in ipairs(cells_of(it)) do
                if mine[c[1] * 100 + c[2]] then names[#names + 1] = item_display_name(it:get_field("<Item>k__BackingField")) one = it break end
            end
        end
    end
    return names, out, one
end
local function free_squares()
    local ctrl = inventory_controller()
    local inv = ctrl:get_field("<_CsInventory>k__BackingField")
    local used, lst = 0, ctrl:call("getInventoryItemList()")
    for i = 0, lst:call("get_Count") - 1 do
        local it = lst:call("get_Item", i)
        if it:get_field("<CurrSlotType>k__BackingField") == 0 then used = used + #cells_of(it) end
    end
    return inv:call("get_CurrRowSize") * inv:call("get_CurrColumnSize") - used
end
-- true while an item is carried: the normal case reading then stays quiet
local function move_update(gui, cursor, holder)
    if not carrying(cursor) then
        if move.id then
            move.id, move.ops, move.pend, move.count, move.try = nil, nil, nil, nil, nil
            move.done = true
        end
        return false
    end
    local tt = gui:get_field("<TempCurrSlotType>k__BackingField")
    local tr, tc = row_col(gui:get_field("<TempCurrSlotIndex>k__BackingField"))
    local items = holder:get_field("_Inventory"):call("getInventoryItems")
    local ops = holder:get_field("_CurrOperationList"):call("get_Count")
    local held, id = carried_item(items, tt, tr, tc, ops)
    if not held then return true end
    local dir = held:get_field("<CurrDirection>k__BackingField")
    local new = id ~= move.id
    local count = held:call("get_ItemCount")
    local added = not new and move.count and count < move.count
    -- for a moment a combined item looks swapped: a swap counts when it lasts
    if new and move.id then
        if move.pend ~= id then move.pend, move.pend_at = id, os.clock() end
        if os.clock() - move.pend_at < 0.15 then return true end
    end
    move.pend = nil
    local where = tt .. ":" .. tr .. "," .. tc .. "," .. dir
    -- the full look through the case only when something moved
    if new or added or where ~= move.where or ops ~= move.ops then
        local moved = new or added or where ~= move.where   -- putting it down also counts as an operation: not news
        local names, out, one = under_it(items, held, id, tt, holder:call("getCurrentSize", tt))
        local r0, r1, c0, c1 = 999, -1, 999, -1
        for _, c in ipairs(cells_of(held)) do
            r0, r1, c0, c1 = math.min(r0, c[1]), math.max(r1, c[1]), math.min(c0, c[2]), math.max(c1, c[2])
        end
        local size = (c1 - c0 + 1) .. " wide, " .. (r1 - r0 + 1) .. " high"
        -- where it was lifted from: the game's own list still has the old place then
        if new then
            move.from = nil
            local lst = not move.id and inventory_controller():call("getInventoryItemList()")
            local old = lst and id < lst:call("get_Count") and lst:call("get_Item", id)
            if old and old:call("get_ItemId") == held:call("get_ItemId") then
                local r, c = row_col(old:get_field("<SlotIndex>k__BackingField"))
                move.from, move.from_dir = old:get_field("<CurrSlotType>k__BackingField") .. ":" .. r .. "," .. c, dir
            end
        end
        local fit
        if out then fit = "Sticks out, doesn't fit"
        elseif #names == 0 and not new and dir ~= move.from_dir and tt .. ":" .. tr .. "," .. tc == move.from then
            fit = "Can't be turned on its old place, move it one square"   -- the game refuses it (live 12/28)
        elseif #names == 0 then fit = "Free"
        elseif #names == 1 then fit = on_one(held, one, names[1])
        else fit = "Doesn't fit, on " .. table.concat(names, ", ", 1, math.min(3, #names)) .. (#names > 3 and (" and " .. (#names - 3) .. " more") or "") end
        local text = place_words(tt, tr, tc) .. ". " .. fit .. "."
        local k = case_keys()
        if new then
            local name = item_display_name(held:get_field("<Item>k__BackingField"))
            text = (move.id and "Swapped. Now you hold " or "You hold ") .. name .. ", " .. size .. ". " .. text
            if not move.id then
                text = text .. " " .. k.put .. " puts it down, " .. k.back .. " takes it back."
                if not M.move_help then
                    M.move_help = true
                    text = text .. " " .. k.turn .. " turns it, " .. k.tray .. " moves it to the tray beside the case and back."
                end
            end
        elseif added then
            text = "Added. You still hold " .. count .. " " .. item_display_name(held:get_field("<Item>k__BackingField")) .. ". " .. text
        elseif move.dir ~= dir then
            text = "Turned, " .. size .. ". " .. text
        end
        move.id, move.where, move.ops, move.dir, move.count = id, where, ops, dir, count
        move.bad, move.taken = out or #names > 1, out or #names > 0
        if moved then RE4Access.speak(text, true) end
    end
    local c = RE4Access.controls
    local pad = c and c.last_input == "pad" and c.pad_key or {}
    local press = reframework:is_key_down(0x20) or reframework:is_key_down(0x0D) or pad[0x46] == true
    -- Nothing moved half a second after the press: the game refused it. The tray key needs a free
    -- place on the other side.
    local tray = reframework:is_key_down(0x11) or pad[0x4C] == true or pad[0x4B] == true
    if press and not move.press and not new then
        if move.bad then RE4Access.speak("It doesn't fit here.", true)
        else move.try, move.try_at, move.try_where = "It can't be put down here.", os.clock(), where .. ops .. count end
    elseif tray and not move.tray and not new then
        move.try, move.try_at, move.try_where = tt == 1 and "No free place for it in the case." or "No free place for it in the tray.", os.clock(), where .. ops .. count
    end
    move.press, move.tray = press, tray
    if new or move.try_where ~= where .. ops .. count then move.try = nil end
    if move.try and os.clock() - move.try_at > 0.5 then
        RE4Access.speak(move.try, true)
        move.try = nil
    end
    -- After a swap the item's old place can be taken: Escape then does nothing and the case can't be
    -- sorted or closed (live 12/28). Say the way out.
    local esc = reframework:is_key_down(0x1B) or pad[0x45] == true
    if esc and not move.esc then move.esc_at, move.esc_where = os.clock(), where end
    move.esc = esc
    if where ~= move.esc_where or new then move.esc_at = nil end
    if move.esc_at and os.clock() - move.esc_at > 0.7 then
        move.esc_at = nil
        local k = case_keys()
        if move.taken then RE4Access.speak("You still hold it, its old place is taken. Find a free place, or use the tray: " .. k.tray .. ", then " .. k.put .. ". Then you can sort with " .. k.sort .. ".", true) end
    end
    return true
end
-- the item the game moves (12/28: two items on one square, the place alone named the wrong one)
if not RE4Access.case_move_hooked then
    RE4Access.case_move_hooked = true
    pcall(function()
        for _, m in ipairs(sdk.find_type_definition("chainsaw.AttacheCaseGuiDataHolder"):get_methods()) do
            if m:get_name() == "move" then
                sdk.hook(m, function(args)
                    pcall(function()
                        local guid = sdk.to_valuetype(args[3], "System.Guid")
                        local items = sdk.to_managed_object(args[2]):get_field("_Inventory"):call("getInventoryItems")
                        for i = 0, items:call("get_Count") - 1 do
                            if items:call("get_Item", i):call("isSameId", guid) then RE4Access.case_held = i break end
                        end
                    end)
                end, function(r) return r end)
            end
        end
    end)
end
-- the game's own sorting, by key or by button
if not RE4Access.case_sort_hooked then
    RE4Access.case_sort_hooked = true
    pcall(function()
        for _, m in ipairs(sdk.find_type_definition("chainsaw.CsInventoryController"):get_methods()) do
            if m:get_name() == "sort" then
                sdk.hook(m, function() RE4Access.case_sorted = true end, function(r) return r end)
            end
        end
    end)
end

function M.tray_text()
    local ok, n = pcall(tray_item)
    if not ok or not n then return nil end
    local k = case_keys()
    return "Your case is full. " .. n .. " lies in the tray beside it. To sort the case and pack it in: " .. k.sort .. ". "
        .. "If there is still no room, use or combine something, or choose Send to Storage in an item's menu, then sort again. "
        .. "To move one item yourself: " .. k.lift .. ". To close the case: " .. k.back .. ". What you just found then stays on the floor."
end
function M.case_open()
    if not case_state.key or scan_no - (case_state.seen or -99) > 6 then return nil end
    return M.tray_text() or "The case is open, Leon can't move. To close it: " .. case_keys().back .. "."
end

local function case_update(go)
    local grid = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.AcGridControlBehavior"))
    if not grid then return end
    -- The real cursor (keyboard and mouse) is kept by chainsaw.AttacheCaseGuiController,
    -- entry 3 of AttacheCaseManager._AcControlBehaviorTable (live-checked 10/11).
    local row, col, st
    pcall(function()
        local am = sdk.get_managed_singleton("chainsaw.AttacheCaseManager")
        for _, e in ipairs(am:get_field("_AcControlBehaviorTable"):get_field("_entries"):get_elements()) do
            local b = e:get_field("value")
            if b and b:get_type_definition():get_full_name() == "chainsaw.AttacheCaseGuiController" then
                local si = b:get_field("<CurrSlotIndex>k__BackingField")
                row, col = si:get_field("Row"), si:get_field("Column")
                st = b:get_field("<CurrSlotType>k__BackingField")
                break
            end
        end
    end)
    if not row or not st or st < 0 then
        local si = grid:call("get_CurrSlotIndex")
        row, col, st = si:get_field("Row"), si:get_field("Column"), grid:call("get_CurrSlotType")
    end
    case_state.seen = scan_no
    local okp, gui, cursor, holder = pcall(case_parts)
    if okp and gui and holder then
        local okm, busy = pcall(move_update, gui, cursor, holder)
        if not okm and not move.err then move.err = true log.info("[RE4Access] case move error: " .. tostring(busy)) end
        if okm and busy then return end
    end
    local sorted = RE4Access.case_sorted
    RE4Access.case_sorted = nil
    if case_state.tray and scan_no % 10 == 0 and M.new_step then
        local okt, tn = pcall(tray_item)
        -- three empty looks in a row: closing the case empties the tray too (it said "everything
        -- is in the case" while the knife went back to the floor)
        case_state.tray_n = okt and not tn and (case_state.tray_n or 0) + 1 or 0
        if case_state.tray_n >= 3 then
            case_state.tray, case_state.tray_n = nil, nil
            RE4Access.speak("Everything is in the case now. To close it: " .. case_keys().back .. ".", false)
        end
    end
    local key = row .. "," .. col .. "," .. st
    local text = case_slot_text(row, col, st) or ""
    local done = move.done
    move.done = nil
    if key ~= case_state.key or text ~= case_state.text or done or sorted then
        local just_opened = case_state.key == nil
        if just_opened then case_state.tray = nil end
        case_state.key, case_state.text = key, text
        local lead = ""
        if sorted then
            local okf, n = pcall(free_squares)
            local okt, left = pcall(tray_item)
            if okt and not left then case_state.tray, case_state.tray_n = nil, nil end
            lead = "Sorted. " .. (okt and left and (left .. " still found no room, it lies in the tray. ") or "")
                .. (okf and (n > 0 and (n .. (n == 1 and " square" or " squares") .. " free. ") or "No free squares. ") or "")
        elseif done then lead = "Put down. " end
        -- 12/28 live: a moment after a pick-up the cursor jumps to the tray and cut the explanation off
        local explaining = case_state.told_at and os.clock() - case_state.told_at < 1.5 and not sorted and not done
        RE4Access.speak(lead .. text .. ". " .. place_words(st, row, col), not explaining)
        if just_opened then
            local tray = M.tray_text()
            local okh, hs = pcall(heal_summary)
            if tray then RE4Access.speak(tray, false) case_state.told_at = os.clock() case_state.tray, case_state.tray_n = true, 0
            elseif okh and hs then RE4Access.speak(hs, false) end
        end
    end
end

-- Item command menu (Enter on a case item: Use, Combine, Discard...). Its
-- ScrollList selection doesn't follow the arrow keys; the real cursor is
-- AcCommandMenuGuiBehavior._ItemCommandMenuGui get_CurrSelectedCommandType
-- (chainsaw.ItemCommandType), live-checked 10/12.
local COMMAND_WORDS = { [0] = "Use", [1] = "Equip", [2] = "Unequip", [3] = "Attachments", [4] = "Attach part",
    [5] = "Remove part", [6] = "Shortcut", [7] = "Craft", [8] = "Examine", [9] = "Combine", [10] = "Discard",
    [11] = "Remove gem", [12] = "Sell", [13] = "Store", [14] = "Buy", [15] = "Send to storage",
    [16] = "Equip case", [17] = "Charm slot 1", [18] = "Charm slot 2", [19] = "Charm slot 3", [20] = "Remove charm" }
local command_state = { key = nil, seen = -1 }

-- How many of an item are in the case (all stacks).
local function count_in_case(id)
    local n = 0
    pcall(function()
        local lst = inventory_controller():call("getInventoryItemList()")
        for i = 0, lst:call("get_Count") - 1 do
            local item = lst:call("get_Item", i):get_field("<Item>k__BackingField")
            if item and item:get_field("_ItemId") == id then n = n + (item:get_field("_CurrentItemCount") or 0) end
        end
    end)
    return n
end

-- "Needs 1 Gunpowder, you have 9; 1 Resources (S), you have 0." for the
-- recipe under the cursor (ItemCraftRecipe _RequiredItems).
local function recipe_needs(craft)
    local out, miss = {}, {}
    pcall(function()
        local want = craft:call("get_CurrSelectedRecipeID")
        local list = craft:call("get__CurrRecipeList")
        local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
        local msg = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
        for i = 0, list:call("get_Count") - 1 do
            local r = list:call("get_Item", i)
            if r:call("get_RecipeID") == want then
                for _, m in ipairs(r:call("get_RequiredItems"):get_elements()) do
                    local id, need = m:call("get_ItemID"), m:call("get_RequiredNum")
                    local name = M.clean(msg:call(nil, mm:call("getItemNameMsgId", id)))
                    local have = count_in_case(id)
                    out[#out + 1] = string.format("%d %s, you have %d", need, name, have)
                    if have < need then miss[#miss + 1] = string.format("%d %s", need - have, name) end
                end
                break
            end
        end
    end)
    if #out == 0 then return nil end
    return "Needs " .. table.concat(out, "; ") .. ".", #miss > 0 and table.concat(miss, " and ") or nil
end
-- 12/30 (user, after Chapter 15): back at the main menu the game shows a "Completed Challenges" page once. Only
-- "MAIN STORY. I'll Do My Job. confirm Next" was heard: not what the page is, nor why a key is needed.
-- Texts in layout order: "1,000 CP", "Total CP", the condition, "Completed Challenges", then "500 CP", name, ..., "confirm Next".
function M.challenge_words(t, pad)
    local rows, total = {}, nil
    for i = 1, #t - 1 do
        if t[i]:match("^%d[%d%.,%s]*%a*$") then
            if not total then total = t[i] else table.insert(rows, 1, t[i + 1] .. ", " .. t[i]) end
        end
    end
    if #rows == 0 then return nil end
    return (#rows == 1 and "Challenge completed: " or #rows .. " challenges completed: ") .. table.concat(rows, ". ")
        .. ". Total " .. total .. ", points for the Extra Content Shop. " .. (pad and "Press A to go on." or "Press Enter to go on.")
end
-- the names at the very end of the game
M.CREDITS_WORDS = "The names of the makers roll by, for several minutes. Nothing to press. After them I read your results."
function M.credits_on() return os.clock() - (M.credits_at or -100) < 1.5 end
-- 12/31: the Steam window (overlay) lay over the game: every key was dead, and nothing said so
M.OVERLAY_WORDS = "The Steam window is open over the game, so the game hears no keys. Press Shift and Tab together to close it."
function M.overlay_step(open, now, key)
    if open then
        if not M.ov_since then M.ov_since, M.ov_said = now, nil end
        -- it can flicker while Steam starts; later again only when the player presses keys of the game
        if not M.ov_said and now - M.ov_since > 0.7 or M.ov_said and key and now - M.ov_said > 10 then
            M.ov_said = now
            return M.OVERLAY_WORDS
        end
    elseif M.ov_since then
        local said = M.ov_said
        M.ov_since, M.ov_said = nil, nil
        if said then return "The Steam window is closed. The game hears your keys again." end
    end
end
function M.overlay_watch()
    local now = os.clock()
    if now < (M.ov_next or 0) then return end
    M.ov_next = now + 0.15
    if M.ov_m == nil then
        local t = sdk.find_type_definition("via.Steam")
        M.ov_m = t and t:get_method("get_GameOverlayActivated") or false
    end
    if not M.ov_m then return end
    local ok, open = pcall(function() return M.ov_m:call(nil) end)
    if not ok then return end
    local key = false
    if open == true then for _, vk in ipairs({ 0x57, 0x41, 0x53, 0x44, 0x46, 0x4E, 0x1B, 0x0D }) do key = key or RE4Access.is_down(vk) end end
    local w = M.overlay_step(open == true, now, key)
    if w then RE4Access.speak(w, true) end
end
function M.challenge_update(go)
    local t, named = {}, {}
    local function walk(c, d)
        while c and d < 18 do
            pcall(function()
                local tn = c:get_type_definition():get_full_name()
                if (tn == "via.gui.Text" or tn == "via.gui.MaterialText") and c:call("get_ActualVisible") then
                    -- the names are message ids (their own text is a Japanese filler), the points are filled-in texts ("{0} CP")
                    local raw = ""
                    pcall(function() raw = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)"):call(nil, c:call("get_MessageId")) or "" end)
                    if raw == "" or raw:find("{%d") then raw = c:call("get_Message") or "" end
                    local w = M.clean(raw)
                    if w ~= "" then t[#t + 1] = w named[c:call("get_Name")] = w end
                end
            end)
            walk(c:call("get_Child"), d + 1)
            c = c:call("get_Next")
        end
    end
    walk(go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI")):call("get_View"):call("get_Child"), 0)
    local ct = RE4Access.controls
    local words = M.challenge_words(t, ct and ct.last_input == "pad")
    -- 12/30: "Unlocked Costume", "Pinstripe" after the credits was read as "Pinstripe. confirm Next"
    if not words and named.m_title and named.m_header then
        words = named.m_header .. ": " .. named.m_title .. ". " .. (ct and ct.last_input == "pad" and "Press A to go on." or "Press Enter to go on.")
    end
    if not words then return false end
    M.challenge_seen = os.clock()
    -- the page fades in: speak what is the same for half a second
    if words ~= M.challenge_text then M.challenge_text, M.challenge_at = words, os.clock() end
    if M.challenge_said ~= words and os.clock() - M.challenge_at > 0.5 then
        M.challenge_said = words
        log.info("[RE4Access] challenge page: " .. table.concat(t, " | "))
        RE4Access.speak(words, true)
    end
    return true
end
local t_cmd = sdk.typeof("chainsaw.AcCommandMenuGuiBehavior")
local t_popup = sdk.typeof("chainsaw.InventoryPopupGuiBehavior")
local function command_update(go)
    local beh = go:call("getComponent(System.Type)", t_cmd)
    local popup = false
    if not beh then
        -- the same command list over the key item window
        beh = go:call("getComponent(System.Type)", t_popup)
        popup = true
    end
    if not beh then return false end
    command_state.seen = scan_no
    local mode = beh:get_field("<CurrMode>k__BackingField")   -- CommandMenuMode: 1 COMMAND, 2 CRAFT
    if popup then mode = 1 end
    if mode < 0 then command_state.key = nil return true end
    if mode == 2 then
        -- Craft list (Craft on a herb): the recipe under the cursor, as words.
        local craft = beh:get_field("_CraftListGui")
        local idx = craft:call("get_CurrSelectedSlotIndex")
        local key = "craft:" .. tostring(idx)
        if key ~= command_state.key then
            command_state.key = key
            local items = craft:get_field("_AppSelectItems")
            local entry = items and idx and idx >= 0 and idx < items:call("get_Count") and items:call("get_Item", idx)
            local sel = entry and entry:get_field("_SelectItem")
            local text = sel and describe_item(sel) or ""
            text = M.readable_recipe(text) or text
            -- Crafting needs the confirm key HELD until the gauge fills (CraftListGui
            -- setCraftGauge); a tap does nothing (10/12).
            local okc, can = pcall(function() return craft:call("isCraftable", craft:call("get_CurrSelectedRecipeID")) end)
            local needs, miss = recipe_needs(craft)
            local how = (okc and can == false) and (miss and (" You can't craft it yet, missing " .. miss .. ". ") or " You're missing an ingredient. ") .. (needs or "")
                or (" " .. (needs and (needs .. " ") or "") .. "Hold Enter for about 2 seconds to craft.")
            text = text:gsub("%.+$", "")
            -- 12/24: "Handgun Ammo x15: 0: 1: +: 5": the picture numbers, said in words by needs
            if needs then
                local n = 1
                while n > 0 do text, n = text:gsub(":%s*[%d%+]+%s*$", "") end
            end
            if text ~= "" then RE4Access.speak(text .. "." .. how, true) end
        end
        return true
    end
    local menu = beh:get_field("_ItemCommandMenuGui")
    if not menu then return true end
    local ctype = menu:call("get_CurrSelectedCommandType")
    if ctype < 0 then command_state.key = nil return true end
    local slot = menu:call("get_CurrSelectedSlotIndex")
    local key = tostring(ctype) .. ":" .. tostring(slot)
    if key ~= command_state.key then
        command_state.key = key
        local word = COMMAND_WORDS[ctype] or ("Command " .. tostring(ctype))
        if ctype == 7 then word = word .. " (combine herbs and make ammo)" end
        RE4Access.speak(word, true)
    end
    return true
end

-- Key items / treasures window (Gui_ui3080, KeyTreasureInventoryGuiBehavior):
-- opens when F is pressed at a machine slot, wayshrine or locked door, and from
-- the case. Reads the selected item and whether it can be used here
-- (CurrUsableItemIds), live-checked 10/12 at the windmill machine.
local keywin_state = { key = nil }
-- 12/27 (NVDA player log): the game's list holds what the lock takes, not what Leon carries, so
-- "Pick the one that says can be used here" was said with no key at all. True only when every
-- item on that list was looked up and none is carried.
function M.none_fits(beh)
    local ok, none = pcall(function()
        local u = beh:get_field("CurrUsableItemIds")
        local keys = beh:get_field("<_KeyItemInventoryController>k__BackingField")
        local n = u:call("get_Count")
        for i = 0, n - 1 do
            local v = u:call("get_Item", i)
            local id = type(v) == "number" and v or v:get_field("value__")
            if keys:call("existsItem(chainsaw.ItemID)", id) ~= false or RE4Access.game.has_item(id) then return false end
            local okt, t = pcall(function() return beh:get_field("<_TreasureInventoryController>k__BackingField"):call("existsItem(chainsaw.ItemID)", id) end)
            if okt and t then return false end
        end
        return n > 0
    end)
    return ok and none == true
end
local t_keywin = sdk.typeof("chainsaw.KeyTreasureInventoryGuiBehavior")
local function keywin_update(go)
    local beh = go:call("getComponent(System.Type)", t_keywin)
    if not beh then return false end
    keywin_state.seen = scan_no
    M.key_page_at = os.clock()
    if not keywin_state.intro then
        local okn, cnt = pcall(function() return beh:get_field("CurrUsableItemIds"):call("get_Count") end)
        M.key_page_none = okn and (cnt == 0 or M.none_fits(beh))
    end
    if not keywin_state.intro then
        -- 10/13: a locked drawer opened this window and only "Empty, row 1" was read.
        keywin_state.intro = true
        local n = 0
        pcall(function() n = beh:get_field("CurrUsableItemIds"):call("get_Count") end)
        local mode = 1
        pcall(function() mode = beh:get_field("<CurrMode>k__BackingField") end)
        if mode == 0 then
            -- 11/15: opened from the case (Mode DEFAULT), not at a lock or slot
            RE4Access.speak("Key items and treasures. Key items on the left, treasures on the right. W A S D move. On a gem or a piece of jewelry, Enter then Combine puts gems into jewelry; it sells for more.", true)
        elseif n == 0 then
            RE4Access.speak("Use a key item. Nothing you carry fits here; you need a key you don't have yet. Press Escape to close.", true)
        elseif M.none_fits(beh) then
            local text = "Use a key item. None of your key items fits here. You may need a key you don't have yet. Press Escape to close."
            pcall(function()   -- 12/31: at the boat the user was told he needs a key; it needs fuel
                local G = RE4Access.game
                if G.chapter() == 21300 and G.objective_text():lower():find("cross the lake", 1, true) and G.fuel_taken() == false then
                    text = "The boat needs Boat Fuel, and you don't have it yet. Press Escape to close, then N: I lead you to it."
                end
            end)
            RE4Access.speak(text, true)
        else
            keywin_state.want = nil
            pcall(function()
                local w, wn = RE4Access.flee.sword_wall_want(RE4Access.game.player_pos())
                if w then keywin_state.want = w keywin_state.want_n = wn end
            end)
            if keywin_state.want then
                RE4Access.speak("Use a key item. Painting " .. keywin_state.want_n .. " needs the " .. keywin_state.want .. ". Move with the arrow keys until I say " .. keywin_state.want .. ", this one. Other swords also fit but are wrong.", true)
            else
                RE4Access.speak("Use a key item. Pick the one that says can be used here.", true)
            end
        end
    end
    local info = beh:call("getCurrSelectedItemInfo")
    if not info then return true end
    local guid = info:get_field("ID")
    local si = info:get_field("SelectedSlotIndex")
    local inv = info:get_field("InventoryType")
    local row, col = si and si:get_field("Row") or 0, si and si:get_field("Column") or 0
    local key = tostring(inv) .. ":" .. row .. ":" .. col
    if key == keywin_state.key then return true end
    keywin_state.key = key
    local id
    for _, f in ipairs({ "<_KeyItemInventoryController>k__BackingField", "<_TreasureInventoryController>k__BackingField" }) do
        local ok, v = pcall(function() return beh:get_field(f):call("getItemId(System.Guid)", guid) end)
        if ok and v and v ~= -1 and v ~= 0 then id = v break end
    end
    if not id and (row < 0 or col < 0 or (row == 0 and col == 0)) then keywin_state.key = nil return true end
    local name = "Empty"
    local usable = false
    if id then
        local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
        name = M.clean(sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)"):call(nil, mm:call("getItemNameMsgId", id)))
        pcall(function()
            local u = beh:get_field("CurrUsableItemIds")
            for i = 0, u:call("get_Count") - 1 do
                local v = u:call("get_Item", i)
                if (type(v) == "number" and v or v:get_field("value__")) == id then usable = true end
            end
        end)
    end
    local text = name .. (usable and ", can be used here. Press Enter, then choose Use." or "") .. " Row " .. (row + 1) .. ", column " .. (col + 1)
    -- 11/15: say "Treasures" / "Key items" when the cursor crosses to the other grid
    if inv ~= keywin_state.inv then
        do
            text = (inv == 2 and "Treasures: " or inv == 1 and "Key items: " or "") .. text
        end
        keywin_state.inv = inv
    end
    if keywin_state.want and id then
        if name == keywin_state.want then
            text = name .. ", this one. Press Enter, then choose Use. Row " .. (row + 1) .. ", column " .. (col + 1)
        elseif name:find("Sword", 1, true) then
            text = name .. ", wrong sword for this painting, keep moving. Row " .. (row + 1) .. ", column " .. (col + 1)
        end
    end
    RE4Access.speak(text, true)
    return true
end

-- 11/15: putting gems into jewelry (Gui_ui3090, KeyTreasureCombineGuiBehavior). Left: the
-- gems you carry (_SlotsGui._CurrSlotItems, ItemId each, CurrSelectedIndex); right: the
-- jewelry (text m_item), its value (m_price) and one "+N ptas." per gem hole (m_price0..2,
-- "+0" = empty). Q and E switch the jewelry. Live-inspected with the Elegant Mask.
local combine_state = { }
local function combine_texts(go)
    local t = { holes = {} }
    local mg = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
    local gui = go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI"))
    local function walk(c, d)
        if not c or d > 18 then return end
        pcall(function()
            local tn = c:get_type_definition():get_full_name()
            if (tn == "via.gui.Text" or tn == "via.gui.MaterialText") and c:call("get_ActualVisible") then
                local s = M.clean(mg:call(nil, c:call("get_MessageId")))
                if s == "" then s = tostring(c:call("get_Message") or "") end
                local n = c:call("get_Name")
                if n == "m_item" then t.item = s
                elseif n == "m_price" then t.price = M.clean(s)
                elseif n:match("^m_price%d$") then t.holes[#t.holes + 1] = s
                -- 11/15: the total (base + gems + bonus) is the m_num text with "ptas"
                -- (_InfoGui._PriceGui._PriceText); m_price is only the base value
                elseif n == "m_num" and M.clean(tostring(c:call("get_Message") or "")):find("ptas", 1, true) and M.clean(tostring(c:call("get_Message") or "")):find("%d") then t.total = M.clean(tostring(c:call("get_Message")))
                elseif n == "mtxt_bonus" then
                    local raw = tostring(c:call("get_Message") or "")
                    local x = raw:match("%(x[%d%.]+%)")
                    t.bonus = (s ~= "" and s:match("^[%w%s%p]+$") and s) or (x and ("bonus " .. x:sub(2, -2))) or "a bonus"
                end
            end
        end)
        local ch = nil
        pcall(function() ch = c:call("get_Child") end)
        while ch do
            walk(ch, d + 1)
            local nx
            pcall(function() nx = ch:call("get_Next") end)
            ch = nx
        end
    end
    walk(gui:call("get_View"), 0)
    return t
end
-- Gem holes of a piece of jewelry, from the carried item (CombinableTreasureItem
-- ._TreasureCombineInfo._Datas: _Shape 0 round / 1 rectangle, _CombinedItemId -1 = empty).
-- 11/15: the user pressed Enter on gems that did not fit (wrong shape) and thought they went in.
local GEM_SHAPE = { Ruby = 0, Sapphire = 0, ["Yellow Diamond"] = 0, Emerald = 1, Alexandrite = 1, ["Red Beryl"] = 1 }
local SHAPE_WORD = { [0] = "round", [1] = "rectangle" }
local function jewel_holes(jname, gname)
    local holes = {}
    local im = sdk.get_managed_singleton("chainsaw.InventoryManager")
    for _, en in ipairs(im:get_field("_ControllerTable"):get_field("_entries"):get_elements()) do
        local c = en:get_field("value")
        if c and c:get_type_definition():get_name() == "TreasureInventoryController" then
            local lst = c:call("getItems")
            for k = 0, lst:call("get_Count") - 1 do
                local it = lst:call("get_Item", k)
                if it:get_type_definition():get_name() == "CombinableTreasureItem" and gname(it:get_field("_ItemId")) == jname then
                    local d = it:get_field("_TreasureCombineInfo"):get_field("_Datas")
                    for i = 0, d:call("get_Count") - 1 do
                        local e = d:call("get_Item", i)
                        local gid = e:get_field("_CombinedItemId")
                        holes[#holes + 1] = { shape = e:get_field("_Shape"), gem = (gid and gid ~= -1) and gname(gid) or nil, pos = e:get_field("_Position") }
                    end
                    return holes
                end
            end
        end
    end
    return holes
end
local function holes_text(holes)
    local out = {}
    for _, h in ipairs(holes) do out[#out + 1] = (SHAPE_WORD[h.shape] or "odd") .. " hole " .. (h.gem and ("with " .. h.gem) or "empty") end
    return table.concat(out, ", ")
end
local function fit_text(holes, gem)
    local sh = GEM_SHAPE[gem]
    if sh == nil then return "" end
    for _, h in ipairs(holes) do if h.shape == sh and not h.gem then return ", " .. SHAPE_WORD[sh] .. ", fits here" end end
    for _, h in ipairs(holes) do if h.shape == sh then return ", " .. SHAPE_WORD[sh] .. ", no empty " .. SHAPE_WORD[sh] .. " hole left here" end end
    return ", " .. SHAPE_WORD[sh] .. ", does not fit here, the holes are " .. SHAPE_WORD[1 - sh]
end

local function combine_update(go)
    local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.KeyTreasureCombineGuiBehavior"))
    if not b then return false end
    combine_state.seen = scan_no
    local slots = b:get_field("_SlotsGui")
    local list = slots:get_field("_CurrSlotItems")
    local sel = slots:get_field("<CurrSelectedIndex>k__BackingField")
    local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
    local mg = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
    local function gem(i)
        local e = list:call("get_Item", i)
        local id = e:get_field("<ItemId>k__BackingField")
        local name = M.clean(mg:call(nil, mm:call("getItemNameMsgId", id)))
        -- count = the treasure stack's _CurrentItemCount (_Items holds one entry per stack)
        local cnt = 0
        pcall(function()
            local im = sdk.get_managed_singleton("chainsaw.InventoryManager")
            for _, en in ipairs(im:get_field("_ControllerTable"):get_field("_entries"):get_elements()) do
                local c = en:get_field("value")
                if c and c:get_type_definition():get_name() == "TreasureInventoryController" then
                    local lst = c:call("getItems")   -- List<chainsaw.Item>
                    for k = 0, lst:call("get_Count") - 1 do
                        local item = lst:call("get_Item", k)
                        if item and item:get_field("_ItemId") == id then cnt = cnt + (item:get_field("_CurrentItemCount") or 1) end
                    end
                end
            end
        end)
        return name, cnt
    end
    local t = combine_texts(go)
    local hl = {}
    if t.item then pcall(function() hl = jewel_holes(t.item, function(id) return M.clean(mg:call(nil, mm:call("getItemNameMsgId", id))) end) end) end
    local filled, holes = 0, #t.holes
    if #hl > 0 then holes = #hl for _, h in ipairs(hl) do if h.gem then filled = filled + 1 end end
    else for _, h in ipairs(t.holes) do if not h:find("+0 ", 1, true) and h:find("%d") then filled = filled + 1 end end end
    local parts = {}
    if t.item and t.item ~= combine_state.item then
        local n = list:call("get_Count")
        local gems = {}
        for i = 0, n - 1 do local nm, c = gem(i) gems[#gems + 1] = nm .. (c > 1 and (" " .. c) or "") end
        local intro = combine_state.item == nil and "Combine gems. Q and E switch the jewelry. A and D move through your gems, Enter puts the gem into the jewelry. Escape goes back. " or ""
        parts[#parts + 1] = intro .. t.item .. ", worth " .. tostring(t.total or t.price or "?") .. (t.bonus and (", with " .. t.bonus) or "") .. ", " .. holes .. (holes == 1 and " gem hole: " or " gem holes: ") .. (#hl > 0 and holes_text(hl) or (filled .. " filled")) .. "."
        parts[#parts + 1] = "Your gems: " .. table.concat(gems, ", ") .. "."
        combine_state.item = t.item
        combine_state.sel = nil
        combine_state.price = t.total or t.price
        combine_state.slots = filled
    elseif (t.total or t.price) and (t.total or t.price) ~= combine_state.price then
        parts[#parts + 1] = (filled ~= combine_state.slots and "Gem put in. " or "") .. "Now worth " .. (t.total or t.price) .. (t.bonus and (", with " .. t.bonus) or "") .. ". " .. (#hl > 0 and holes_text(hl) or (filled .. " of " .. holes .. " holes filled")) .. "."
        combine_state.price = t.total or t.price
        combine_state.slots = filled
    end
    -- 11/15: Enter on a gem opens the hole picker (TempJewelCombineGuideGui, CombinePositionSelectGui
    -- CurrPosition); A and D pick the hole, Enter puts the gem in (a gem already there comes back
    -- out: the user's Yellow Diamond was swapped out by the Ruby this way).
    local picking, ppos = false, nil
    pcall(function()
        local guide = b:get_field("_CombineGuideGui"):get_field("_JewelCombineGui")
        if guide:get_field("_RootPanel"):call("get_ActualVisible") then
            picking = true
            ppos = guide:get_field("_PositionSelectGui"):get_field("<CurrPosition>k__BackingField")
        end
    end)
    if picking and ppos ~= combine_state.ppos then
        local h
        -- CurrPosition counts from 1 (live 11/15: 1..3 on the mask; 3 = _Position 2)
        for _, x in ipairs(hl) do if x.pos == ppos - 1 then h = x end end
        local w = "Hole " .. ppos .. " of " .. holes .. (h and (", " .. (SHAPE_WORD[h.shape] or "") .. ", " .. (h.gem and ("has " .. h.gem .. ", it would be swapped out") or "empty")) or "")
        if combine_state.ppos == nil then w = "Pick a hole with A and D. Enter puts the gem in, Escape cancels. " .. w end
        parts[#parts + 1] = w .. "."
        combine_state.ppos = ppos
    elseif not picking then
        combine_state.ppos = nil
    end
    if sel and sel >= 0 and sel ~= combine_state.sel then
        local ok, nm, c = pcall(gem, sel)
        if ok and nm then parts[#parts + 1] = nm .. ", you have " .. c .. fit_text(hl, nm) .. "." end
        combine_state.sel = sel
    end
    if #parts > 0 then RE4Access.speak(table.concat(parts, " "), #parts > 1 or combine_state.sel == sel) end
    return true
end

-- Pop-ups read once when they appear (10/13: the "Blue Request Notes" tutorial
-- and the request details under a Pest Control note were silent).
local READ_ONCE = { Gui_ui2300 = "Tip", Gui_ui3210 = "Request", Gui_ui0410 = "Picture", Gui_ui0417 = "Picture" }
local read_once_seen = {}
local function visible_texts(go)
    local out = {}
    local gui = go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI"))
    if not gui then return out end
    local mg = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
    local function walk(c, d)
        if not c or d > 16 then return end
        pcall(function()
            local tn = c:get_type_definition():get_full_name()
            if (tn == "via.gui.Text" or tn == "via.gui.MaterialText") and c:call("get_ActualVisible") then
                local s = M.clean(mg:call(nil, c:call("get_MessageId")))
                if s == "" then s = M.clean(c:call("get_Message") or "") end
                if s ~= "" and s ~= "back" and s ~= "Close" and s ~= "back Close" then out[#out + 1] = s end
            end
        end)
        local ch; pcall(function() ch = c:call("get_Child") end)
        while ch do walk(ch, d + 1); local nx; pcall(function() nx = ch:call("get_Next") end); ch = nx end
    end
    walk(gui:call("get_View"), 0)
    return out
end
local function tip_texts(go)
    M.icon_words = true
    local ok, t = pcall(visible_texts, go)
    M.icon_words = nil
    return ok and t or {}
end
-- The small prompts at the edge of the screen (Gui_ui2310: "Walk", "Look") were never spoken.
local prompt_last, prompt_at
local function read_prompt(go)
    local now = os.clock()
    local t = table.concat(tip_texts(go), ". ")
    if t ~= "" and (t ~= prompt_last or now - prompt_at > 20) then
        RE4Access.speak("Game tip: " .. t .. ".", false)
        prompt_last = t
    end
    if t ~= "" then prompt_at = now end
end
local function read_once(go, gname, now_seen)
    local kind = READ_ONCE[gname]
    if not kind then return end
    now_seen[gname] = true
    if read_once_seen[gname] then return end
    local texts = kind == "Tip" and tip_texts(go) or visible_texts(go)
    if #texts == 0 then return end
    read_once_seen[gname] = true
    if kind == "Picture" then
        -- Brightness and Display Area: adjusted by looking at a test picture.
        RE4Access.speak(table.concat(texts, ". ") .. ". This screen is set by looking at a picture. Left and right change it. Escape goes back.", false)
    elseif kind == "Tip" then
        -- title first: the shortest line is the title in these pop-ups
        RE4Access.speak("Tip: " .. table.concat(texts, ". ") .. ". Press Escape to close it.", false)
    else
        RE4Access.speak(texts[1], false)   -- "Request: ... Area: ... Reward: ... Progress: ..."
    end
end

-- ---------------- Merchant ----------------
-- 10/14: the shop list read "{0}: NEW: Bolt Thrower" with no price, and there
-- was no way to hear your money. Prices come from InGameShopManager's item
-- settings (matched by the spoken item name); money from InventoryManager.
local function commas(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
function M.money_text()
    local t = "No money info"
    pcall(function()
        local ptas = sdk.get_managed_singleton("chainsaw.InventoryManager"):call("get_CurrPTAS")
        t = "You have " .. commas(ptas) .. " pesetas"
    end)
    pcall(function()
        local sp = sdk.get_managed_singleton("chainsaw.InGameShopManager"):call("get_CurrSpinelCount")
        t = t .. " and " .. sp .. (sp == 1 and " spinel" or " spinels")
    end)
    return t .. "."
end
local shop_prices, shop_gui_cache = nil, {}
local function build_shop_prices()
    local map = {}
    local sm = sdk.get_managed_singleton("chainsaw.InGameShopManager")
    local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
    for _, e in ipairs(sm:get_field("_ShopItemSettingTable"):get_field("_entries"):get_elements()) do
        local v = e:get_field("value")
        if v then pcall(function()
            local id = e:get_field("key")
            local nm = M.clean(m_get:call(nil, mm:call("getItemNameMsgId", id)))
            if nm ~= "" then
                local buy, sell = -1, -1
                pcall(function() buy = v:call("getPurchasePrice") end)
                pcall(function() sell = v:call("getSellingPrice") end)
                -- 12/28 live: the Striker is in the table twice, once without a price
                local old = map[nm:lower()]
                if not (old and old.buy and old.buy > 0 and (buy or -1) <= 0) then map[nm:lower()] = { buy = buy, sell = sell } end
            end
        end) end
    end
    return map
end
local function is_shop_gui(go, gname)
    if shop_gui_cache[gname] == nil then
        local c
        pcall(function() c = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.InGameShopGuiBehavior")) end)
        shop_gui_cache[gname] = c ~= nil
        if c then log.info("[RE4Access] shop gui: " .. tostring(gname)) end
    end
    return shop_gui_cache[gname]
end
-- "{0}: NEW: Bolt Thrower" -> "Bolt Thrower, new, 10,000 pesetas. Sells for 5,000."
local function shop_text(text)
    -- "あああ...B" is the game's placeholder for an entry with no text yet.
    text = text:gsub("{%d}:?%s*", ""):gsub("\227\129\130", "")
    text = text:gsub("^%a$", ""):gsub("^[:%s]+", ""):gsub("[:%s]+$", "")
    text = text:gsub(":%s*%a$", "")
    local new = false
    text = text:gsub("NEW:%s*", function() new = true return "" end)
    if text == "" then return "Empty row" end   -- 12/28 live: the blank rows under the last item
    -- SELL rows, 11/1: "3,000: Ruby: 0/4" = price, name, marked to sell / owned
    do
        local price, nm, marked, owned = text:match("^([%d,]+):%s*(.-):%s*(%d+)/(%d+)$")
        if not nm then nm, marked, owned = text:match("^(.-):%s*(%d+)/(%d+)$") end
        if nm then
            return nm .. (price and (", " .. price .. " pesetas each") or "") .. ", you have " .. owned .. ", marked to sell " .. marked
        end
    end
    shop_prices = shop_prices or build_shop_prices()
    local pr = shop_prices[text:lower()] or shop_prices[((text:match("^([^:]+)") or text):lower():gsub("%s+$", ""))]
    -- 12/28 live: "NO SPACE: Blacktail" and "NO SPACE: 38,000: Striker" had no price, and the name
    -- came last: the name first, then the note. The price on the screen counts.
    local note
    if not pr then
        local pre, nm = text:match("^(.+):%s*([^:]+)$")
        if nm and shop_prices[nm:lower()] then
            local known, best, notes = shop_prices[nm:lower()], nil, {}
            for part in (pre .. ":"):gmatch("%s*([^:]+):") do
                local n = part:match("^[%d,]+$") and tonumber((part:gsub(",", "")))
                if n and n >= 100 and not best then best = n else notes[#notes + 1] = part == "NO SPACE" and "no space in the case" or part end
            end
            pr = { buy = best or known.buy, sell = not pre:find("Recipe") and known.sell or nil }
            if #notes > 0 then note = table.concat(notes, ", ") end
            text = note == "Recipe" and ("Recipe: " .. nm) or nm .. (note and (", " .. note) or "")
            if note == "Recipe" then note = nil end
        end
    end
    local out = text .. (new and ", new" or "")
    if pr then
        local ptas = 0
        pcall(function() ptas = sdk.get_managed_singleton("chainsaw.InventoryManager"):call("get_CurrPTAS") end)
        if pr.buy and pr.buy > 0 then
            out = out .. ", " .. commas(pr.buy) .. " pesetas"
            -- PurchaseItemListGui.setDecideGauge: buying fills a gauge, so a tap does nothing.
            if pr.buy > ptas then out = out .. ", you can't afford it" elseif not note then out = out .. ", hold F to buy" end
            if pr.sell and pr.sell > 0 then out = out .. ". Sells for " .. commas(pr.sell) end
        elseif pr.sell and pr.sell > 0 then
            out = out .. ", sells for " .. commas(pr.sell) .. " pesetas"
        end
    end
    return out
end
M.shop_text = shop_text

-- Merchant tabs and BUY categories (10/22 live-read): InGameShopGuiBehavior
-- (Gui_ui3500) -> InGameShopRootGui -> TabGui._TabListGui CurrFocusType
-- (InGameShopWindowType: Purchase 0 BUY, Custom 1 TUNE UP, Sell 2 SELL,
-- Reward 3 TRADE; names in _WindowTypeNameTable) and PurchaseRootGui.
-- _PurchaseCategoryListGui CurrSelectedCategory (names in InGameShopManager
-- _CategorySettingTable: ALL, STANDARD POWER, HIGH POWER, MISC, CASES, RECIPES,
-- REPURCHASE). The user heard only prices and stat rows and could not find
-- healing or a case. The keys that switch tabs are logged (not known yet).
local TAB_HELP = { [0] = "Weapons, ammo, healing and cases to buy.", [1] = "Upgrade your weapons.",
    [2] = "Pick an item with W and S. D marks one more to sell, A one less; A on an unmarked item marks all of it, D on a fully marked item unmarks it. Then hold F until I say Sold.",[3] = "Trade spinels for special items." }
local CAT_HELP = { MISC = "healing sprays and other items are usually here", CASES = "bigger attache cases" }
-- TUNE UP rows (12/22 live-read, the user could not upgrade): the generic reader skipped every
-- "Lv. 2" row, so only Repair and the locked Exclusive row were heard. Read the shop's own data:
-- CustomRootGui -> ItemListGui (weapons, side by side) and ParamListGui (upgrades, one above the other).
-- InitialLevel = the level you own; CurrLevel is a preview on the selected row.
function M.tune_read(row)
    local c = M.shop_beh:get_field("<InGameShopRootGui>k__BackingField"):get_field("<CustomRootGui>k__BackingField")
    local il = c:get_field("<ItemListGui>k__BackingField")
    local pl = c:get_field("<ParamGui>k__BackingField"):get_field("<ParamListGui>k__BackingField")
    local items, wi = il:get_field("_CurrItemList"), il:get_field("<CurrSelectedIndex>k__BackingField")
    local rows, ri = pl:get_field("_CustomParams"), row or pl:get_field("<CurrSelectedIndex>k__BackingField")
    if wi < 0 or ri < 0 or wi >= items:call("get_Count") or ri >= rows:call("get_Count") then return nil end
    local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
    local function name_of(g) return M.clean(m_get:call(nil, g:get_field("_NameText"):call("get_MessageId"))) end
    local r = { wi = wi, wn = items:call("get_Count"), ri = ri, rn = rows:call("get_Count") }
    r.weapon = M.clean(m_get:call(nil, mm:call("getItemNameMsgId", items:call("get_Item", wi):call("get_ItemId"))))
    local g = rows:call("get_Item", ri)
    r.name = name_of(g)
    if r.name == "" then return nil end
    local lv, unl, max = g:call("get_InitialLevel"), g:call("get_CurrUnlockMaxLevel"), g:call("get_CurrMaxLevel")
    local cost, has = g:call("get_CurrCost"), g:call("get_HasCost")
    local cat = g:call("get_CustomCategory")
    local caption = ""
    pcall(function() caption = M.clean(m_get:call(nil, g:get_field("_CaptionText"):call("get_MessageId"))):gsub("%.$", "") end)
    local exclusive = cat == 23 or (max == 1 and cat ~= 8)
    local price = commas(cost) .. " pesetas"
    local s
    if cat == 8 then
        s = r.name .. ". " .. caption .. ". "
        if not g:call("get_IsRepairable") then r.no = "Not needed, it is not worn." 
        elseif not has then r.no = price .. ", you can't afford it."
        else s = s .. price .. ". Hold F to repair." end
    elseif exclusive then
        s = r.name .. " upgrade. " .. caption .. ". "
        if lv >= max then r.no = "You already have it."
        elseif not g:call("get_IsOtherParamMaxCustomized") and not g:call("get_HasAnyTicket") then
            local todo = {}
            for i = 0, r.rn - 1 do
                local o = rows:call("get_Item", i)
                local oc = o:call("get_CustomCategory")
                if i ~= ri and oc ~= 8 and o:call("get_InitialLevel") < o:call("get_CurrMaxLevel") then todo[#todo + 1] = name_of(o) end
            end
            r.no = "Locked, F does nothing. First upgrade " .. (#todo > 0 and table.concat(todo, ", ") or "everything else") .. " to the top level, or get an Exclusive Upgrade Ticket. Then it costs " .. price .. "."
        elseif not has and not g:call("get_HasAnyTicket") then r.no = price .. ", you can't afford it."
        else s = s .. (g:call("get_HasAnyTicket") and "Unlocked, or use your ticket. " or (price .. ". ")) .. "Hold F to upgrade." end
    else
        s = r.name .. ", level " .. (lv + 1) .. " of " .. (max + 1)
        pcall(function()
            local sp = g:get_field("_SelectorParamGui")
            local a, b = M.clean(sp:get_field("_CurrPowerText"):call("get_Message")), M.clean(sp:get_field("_NextPowerText"):call("get_Message"))
            if a:find("^[%d%.]+$") then
                s = s .. ", now " .. a
                if lv < unl and b:find("^[%d%.]+$") and b ~= a then s = s .. ", next " .. b end
            end
        end)
        s = s .. ". "
        if lv >= max then r.no = "Fully upgraded."
        elseif lv >= unl then r.no = "The next level is not for sale yet. The Merchant gets it later."
        elseif not has then r.no = price .. ", you can't afford it."
        else s = s .. price .. ". Hold F to upgrade." end
    end
    r.text = s .. (r.no or "")
    r.key = wi .. "/" .. r.weapon .. "/" .. ri .. "/" .. r.text
    return r
end

function M.tune_update(nav)
    local ok, r = pcall(M.tune_read, nil)
    if not ok then
        if not nav.tune_err then nav.tune_err = true log.info("[RE4Access] tune up reader error: " .. tostring(r)) end
        return
    end
    if not r then return end
    -- the rows are filled over a few frames when the weapon changes: wait until they hold still
    if nav.tune_seen ~= r.key then nav.tune_seen, nav.tune_same = r.key, 0 return end
    nav.tune_same = nav.tune_same + 1
    if nav.tune_same < 2 then return end
    -- 12/31 (user): after A or D the rows keep the old weapon's numbers for about 0.15 s: "Killer7 ... now 0.60" was the
    -- knife's, then the right row cut it off. Wait 0.35 s after the weapon changed and say it once.
    local wk = r.wi .. r.weapon
    if nav.tune_wk ~= wk then nav.tune_wk, nav.tune_wk_at = wk, os.clock() end
    if os.clock() - nav.tune_wk_at < 0.35 then return end
    if nav.tune_said ~= r.key then
        local s = ""
        if nav.tune_weapon ~= r.wi .. r.weapon then
            s = r.weapon .. ", weapon " .. (r.wi + 1) .. " of " .. r.wn .. ". "
            if nav.tune_weapon == nil then s = "W and S choose the upgrade, A and D the weapon. " .. s end
        end
        s = s .. r.text .. " " .. (r.ri + 1) .. " of " .. r.rn .. "."
        nav.tune_weapon, nav.tune_said = r.wi .. r.weapon, r.key
        RE4Access.speak(s, not (nav.paid_at and os.clock() - nav.paid_at < 2))
    end
    -- F on a row that can't be bought: say why (the game only shows it)
    local focus = false
    pcall(function() focus = sdk.call_native_func(sdk.get_native_singleton("via.Application"), sdk.find_type_definition("via.Application"), "get_HasFocus") end)
    local f = focus and RE4Access.is_down(0x46)
    if f and not nav.f_down and r.no then RE4Access.speak(r.name .. ". " .. r.no, true) end
    nav.f_down = f
end

-- TRADE, 12/28 live: a grid of pictures, 4 in a row; nothing on it was ever read. The game keeps the
-- chosen item: RewardRootGui._RewardScrollGrid.CurrSelectedItem.
function M.trade_update(nav, root)
    local grid = root:get_field("<RewardRootGui>k__BackingField"):get_field("_RewardScrollGrid")
    local it, i = grid:get_field("<CurrSelectedItem>k__BackingField"), grid:get_field("<CurrSelectedIndex>k__BackingField")
    local have = sdk.get_managed_singleton("chainsaw.InGameShopManager"):get_field("<CurrSpinelCount>k__BackingField")
    if not it or not i or i < 0 then return end
    local set = it:get_field("_Setting")
    if not set then return end
    local got = it:call("get_IsRecieved")
    local key = i .. "|" .. tostring(set:get_field("_RewardId")) .. "|" .. tostring(got) .. "|" .. tostring(have)
    if key == nav.trade_key then return end
    local first, traded = nav.trade_key == nil, nav.spinels and have < nav.spinels
    nav.trade_key, nav.spinels = key, have
    local mm = sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager")
    local name = M.clean(m_get:call(nil, mm:call("getItemNameMsgId", set:get_field("_RewardItemId"))))
    local n, cost = set:get_field("_ItemCount") or 1, set:get_field("_SpinelCount") or 0
    local s = (n > 1 and (n .. " ") or "") .. name .. ", " .. cost .. (cost == 1 and " spinel" or " spinels")
    if got then s = s .. ", already traded"
    elseif cost > have then s = s .. ", you need " .. (cost - have) .. " more"
    else s = s .. ", hold F to trade" end
    s = s .. ". Row " .. (i // 4 + 1) .. ", column " .. (i % 4 + 1)
    if first or traded then s = (traded and "Traded. " or "") .. "You have " .. have .. (have == 1 and " spinel. " or " spinels. ") .. s end
    RE4Access.speak(s, not first)
end

-- 1/1/2027 (forum: in the SELL list the arrow keys were silent at times, until A or D): the game's own
-- cursor number is watched. It moved and no row was spoken within 0.35 s: the list is read again without
-- any waiting; still nothing after 0.35 s more: name, price and count straight from the game's data.
function M.shop_cursor(nav, root, tab)
    M.row_force = nil
    if tab ~= 2 then nav.cur = nil return end
    local sl = root:get_field("<SellRootGui>k__BackingField"):get_field("<SellListGui>k__BackingField")
    local idx = sl:get_field("<CurrSelectedIndex>k__BackingField")
    local now = os.clock()
    local c = nav.cur
    if not c then nav.cur = { idx = idx } return end   -- just opened: the list is still filling
    if idx ~= c.idx then c.idx, c.at, c.step = idx, now, 0 return end
    if not c.at then return end
    if M.said and M.said.at >= c.at - 0.1 then c.at = nil return end
    if now - c.at < 0.35 then return end
    if c.step == 0 then
        c.step, c.at = 1, now
        log.info("[RE4Access] shop cursor on row " .. tostring(idx) .. " was silent, reading it again")
        lists_state, M.settle, M.list_cache, M.row_force = {}, {}, {}, true
        return
    end
    c.at = nil
    local text
    pcall(function()
        local it = sl:call("getCurrSelectedSellItem")
        local g = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
        local nm = M.clean(g:call(nil, sdk.get_managed_singleton("chainsaw.ItemManager"):call("get_ItemMessageManager"):call("getItemNameMsgId", it:call("get_ItemId"))))
        if nm == "" then return end
        text = nm
        pcall(function() text = text .. ", " .. commas(it:call("get_Price")) .. " pesetas each" end)
        pcall(function() text = text .. ", you have " .. it:call("get_CurrMaxSellCount") .. ", marked to sell " .. it:call("get_CurrSellCountSum") end)
    end)
    log.info("[RE4Access] shop cursor on row " .. tostring(idx) .. " still silent, from the game's data: " .. tostring(text))
    if text then RE4Access.speak(text, true) last_item_text = text end
end
function M.shop_nav_update()
    local sc = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene")
    -- 10/27 live: findComponents returns nil every other frame while the shop
    -- is open, so the opening tab (TUNE UP) was never said. Keep the last one.
    if not M.shop_beh or M.new_step and scan_no % 8 == 0 then
        local arr = sc:call("findComponents(System.Type)", sdk.typeof("chainsaw.InGameShopGuiBehavior"))
        local el = {}
        pcall(function() el = arr:get_elements() end)
        if #el > 0 then M.shop_beh = el[1] end
    end
    if not M.shop_beh then return end
    local root = M.shop_beh:get_field("<InGameShopRootGui>k__BackingField")
    local tl = root:get_field("<TabGui>k__BackingField"):get_field("_TabListGui")
    local tab = tl:get_field("<CurrFocusType>k__BackingField")
    local cl = root:get_field("<PurchaseRootGui>k__BackingField"):get_field("_PurchaseCategoryListGui")
    local cat = cl:get_field("<CurrSelectedCategory>k__BackingField")
    local nav = M.shop_nav or {}
    M.shop_nav = nav
    if not nav.tab_names then
        nav.tab_names, nav.cat_names = {}, {}
        local getm = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)")
        for _, e in ipairs(tl:get_field("_WindowTypeNameTable"):get_field("_entries"):get_elements()) do
            pcall(function()
                local n = M.clean(getm:call(nil, e:get_field("value")))
                if n ~= "" then nav.tab_names[e:get_field("key")] = n end
            end)
        end
        for _, e in ipairs(sdk.get_managed_singleton("chainsaw.InGameShopManager"):get_field("_CategorySettingTable"):get_field("_entries"):get_elements()) do
            pcall(function()
                local v = e:get_field("value")
                nav.cat_names[e:get_field("key")] = M.clean(getm:call(nil, v:get_field("_MessageId")))
            end)
        end
    end
    local function keys_down()
        local d = {}
        for vk = 0x08, 0xDE do if RE4Access.is_down(vk) then d[#d + 1] = string.format("%02X", vk) end end
        return table.concat(d, " ")
    end
    -- 11/15: "Tab BUY" was cut off at once by the row text ("RECIPES", "Item not unlocked
    -- yet") spoken in the same frame with interrupt; the user never heard BUY. For 2 s after a
    -- tab or category announcement other speech queues behind it instead of cutting it.
    if nav.hold_until and os.clock() > nav.hold_until then RE4Access.speak_hold = nil nav.hold_until = nil end
    if tab ~= nav.tab then
        local name = nav.tab_names[tab] or tostring(tab)
        local list = {}
        for i = 0, 3 do if nav.tab_names[i] then list[#list + 1] = nav.tab_names[i] end end
        RE4Access.speak("Tab " .. name .. ", " .. ((tab or 0) + 1) .. " of " .. #list .. ". " .. (TAB_HELP[tab] or "")
            .. (tab == 0 and cat and cat >= 0 and (" Category " .. tostring(nav.cat_names[cat] or cat) .. ". A and D change the category, W and S the items.") or "")
            .. (nav.tab == nil and (" Tabs: " .. table.concat(list, ", ") .. ". Q and E switch tabs.") or ""), true)
        RE4Access.speak_hold = true
        nav.hold_until, nav.held = os.clock() + 2, nil
        log.info(string.format("[RE4Access] shop tab %s -> %s keys %s", tostring(nav.tab), tostring(tab), keys_down()))
        nav.tab = tab
    end
    if tab == 0 and cat ~= nav.cat and cat and cat >= 0 then
        local name = nav.cat_names[cat] or tostring(cat)
        RE4Access.speak("Category " .. name .. (CAT_HELP[name] and (", " .. CAT_HELP[name]) or "") .. ".", true)
        RE4Access.speak_hold = true
        nav.hold_until, nav.held = os.clock() + 1.5, nil
        log.info(string.format("[RE4Access] shop category %s -> %s keys %s", tostring(nav.cat), tostring(cat), keys_down()))
    end
    nav.cat = cat
    -- SELL, 11/1: marking changes only a number on the row, so say the total
    -- (SellItemScrollList: addSellCount, calcTotalPrice, setDecideGauge).
    if tab == 2 then
        local sl = root:get_field("<SellRootGui>k__BackingField"):get_field("<SellListGui>k__BackingField")
        local total = sl:get_field("<CurrTotalPrice>k__BackingField")
        if nav.sell_total and total ~= nav.sell_total and total >= 0 and not (total == 0 and nav.paid_at and os.clock() - nav.paid_at < 1.5) then
            RE4Access.speak(total > 0 and ("Marked to sell, total " .. commas(total) .. " pesetas. Now hold F until I say Sold. Going left or right again can unmark it.") or "Nothing marked to sell. It was unmarked.", true)
            log.info(string.format("[RE4Access] shop sell total %s -> %s keys %s", tostring(nav.sell_total), tostring(total), keys_down()))
        end
        nav.sell_total = total
    else
        nav.sell_total = nil
    end
    -- money changed in the shop: the sale or purchase went through
    local ptas = sdk.get_managed_singleton("chainsaw.InventoryManager"):call("get_CurrPTAS")
    if nav.ptas and ptas ~= nav.ptas then
        nav.paid_at = os.clock()
        RE4Access.speak((ptas > nav.ptas and "Sold. " or "Paid. ") .. "You have " .. commas(ptas) .. " pesetas.", true)
        log.info(string.format("[RE4Access] shop money %s -> %s keys %s", tostring(nav.ptas), tostring(ptas), keys_down()))
    end
    nav.ptas = ptas
    local okc, errc = pcall(M.shop_cursor, nav, root, tab)
    if not okc and not nav.cursor_err then nav.cursor_err = true log.info("[RE4Access] shop cursor: " .. tostring(errc)) end
    if tab == 3 then M.trade_update(nav, root) else nav.trade_key = nil end
    if tab == 1 then M.tune_update(nav) else nav.tune_said, nav.tune_weapon, nav.tune_seen = nil, nil, nil end
end

-- Options (Gui_ui0400, chainsaw.OptionBehavior), read from the game's own data (10/31 live):
-- SubMenuControl.CurrMenuList = the rows, getSelectedIndex = the real cursor. The screen draws
-- two ScrollLists for its tab animation, one stale, and some values are pictures (languages).
local function element_text(v)
    if v == nil then return "" end
    if type(v) == "string" then return M.clean(v) end
    local s = ""
    pcall(function() s = v:call("ToString") end)
    return M.clean(s)
end
function M.option_value(row)
    local tn = row:get_type_definition():get_full_name()
    if tn:find("Slider", 1, true) then
        return tostring(row:get_field("CurrentStep"))
    end
    local idx
    pcall(function() idx = row:call("get_SelectedIdx") end)
    if idx == nil then return nil end
    local out
    pcall(function()
        local ids = row:call("get_MessageIDs")
        if ids then out = M.clean(m_get:call(nil, ids:get_elements()[idx + 1])) end
    end)
    if not out or out == "" then
        pcall(function()
            local ms = row:call("get_Messages")
            if ms then out = element_text(ms:get_elements()[idx + 1]) end
        end)
    end
    if not out or out == "" then
        pcall(function()
            local ls = row:call("get_MessageLangs")
            if ls then
                local l = ls:get_elements()[idx + 1]
                if type(l) == "userdata" then l = l:get_field("value__") end
                out = language_name(l)
            end
        end)
    end
    return (out ~= "" and out) or nil
end
function M.option_row_text(row)
    local caption = ""
    pcall(function() caption = M.clean(m_get:call(nil, row:call("get_CaptionMsgID"))) end)
    local value = M.option_value(row)
    return caption, value
end
local option_state = {}
-- PC Specifications: CPU, RAM, GPU... The values live in get_Message of m_num; two copies, one empty.
local function pc_info_text(go)
    local gui = go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI"))
    local out, seen = {}, {}
    local function walk(c, d)
        while c do
            local nm = c:call("get_Name")
            if nm and nm:find("^si_info") then
                local cat, num = "", ""
                local ch = c:call("get_Child")
                while ch do
                    local n2 = ch:call("get_Name")
                    if n2 == "m_category" then cat = text_of(ch)
                    elseif n2 == "m_num" then num = M.clean(ch:call("get_Message")) end
                    ch = ch:call("get_Next")
                end
                if cat ~= "" and num ~= "" and not seen[cat] then
                    seen[cat] = true
                    table.insert(out, 1, cat .. ": " .. num)
                end
            else
                local ch = c:call("get_Child")
                if ch and d < 14 then walk(ch, d + 1) end
            end
            c = c:call("get_Next")
        end
    end
    walk(gui:call("get_View"), 0)
    return table.concat(out, ". ")
end
local function options_update(go)
    local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.OptionBehavior"))
    if not b then return false end
    option_state.seen = scan_no
    local sub = b:get_field("<SubMenuControl>k__BackingField")
    local lst = sub:get_field("CurrMenuList")
    local menu_id = sub:get_field("CurrMenu")   -- changes when the rows do; the tab name moves earlier
    local idx = b:call("getSelectedIndex")
    if not lst or not idx or idx < 0 or idx >= lst:call("get_Count") then return true end
    local tab = ""
    pcall(function() tab = describe_item(b:get_field("<MainTabGuiList>k__BackingField"):call("get_SelectedItem")) end)
    local row = lst:call("get_Item", idx)
    local caption, value = M.option_row_text(row)
    if caption == "" and value == nil then return true end
    local pos, total = 0, 0
    for i = 0, lst:call("get_Count") - 1 do
        if lst:call("get_Item", i):call("get_EnableSelect") then
            total = total + 1
            if i <= idx then pos = total end
        end
    end
    local text = caption .. (value and (": " .. value) or "")
    local key = tostring(menu_id) .. "|" .. idx
    -- Camera has several "Normal Gameplay" rows: say the group heading above them when it changes.
    local group
    if row:call("get_IsSubContent") then
        for i = idx - 1, 0, -1 do
            local r2 = lst:call("get_Item", i)
            if not r2:call("get_IsSubContent") then
                group = M.option_row_text(r2)
                break
            end
        end
    end
    if key ~= option_state.key then
        local say = text .. ", " .. pos .. " of " .. total
        if group and group ~= "" and group ~= option_state.group then say = group .. ". " .. say end
        if row:call("get_IsEnable") == false then say = say .. ", not available" end
        if row:get_type_definition():get_full_name():find("Default", 1, true) then say = say .. ". Enter opens it" end
        if menu_id ~= option_state.menu and tab ~= "" then say = tab .. ". " .. say end
        RE4Access.speak(say, true)
        last_item_text = text
        local guide = ""
        pcall(function() guide = M.clean(m_get:call(nil, row:call("get_Detail"):call("get_GuideText"))) end)
        if guide ~= "" and guide ~= last_info then
            RE4Access.speak(guide, false)
            last_info = guide
        end
        option_state.pc_due = row:get_type_definition():get_full_name():find("GraphicsEnvionment", 1, true) and scan_no + 4 or nil
    elseif text ~= option_state.text then
        RE4Access.speak(value or text, true)   -- left or right changed the value
        last_item_text = text
    end
    if option_state.pc_due and scan_no >= option_state.pc_due then
        option_state.pc_due = nil
        local okp, pc = pcall(pc_info_text, go)
        if okp and pc ~= "" then RE4Access.speak(pc, false) end
    end
    option_state.key, option_state.text, option_state.menu, option_state.group = key, text, menu_id, group
    return true
end

local function scan()
    -- 0.37.0: menus are read every frame. Some screens are not drawn on every frame, so a screen
    -- counts as open for 4 frames after it was drawn, and scan_no still counts steps of 4 frames
    -- (all the waiting times below are in those steps). new_step = the first scan in a step.
    local guis = {}
    for a, d in pairs(drawn) do
        if scan_tick - d.at < 4 then guis[a] = d.go else drawn[a] = nil end
    end
    local step = math.floor(scan_tick / 4)
    local new_step = step ~= scan_no
    scan_no = step
    M.new_step = new_step
    -- The Options list stays drawn behind the Key Bindings screen; read only the front one.
    local front_keys = false
    for _, go in pairs(guis) do
        pcall(function() if go:call("get_Name") == "Gui_ui0416" then front_keys = true end end)
    end
    -- Photo mode (Gui_ui0700): Shift in the pause menu opens it. After Alt+Tab
    -- the game is paused, so Shift+Backslash there opened it by accident (10/13).
    local photo = false
    for _, go in pairs(guis) do
        pcall(function() if go:call("get_Name") == "Gui_ui0700" then photo = true end end)
    end
    if photo and not M.in_photo then
        RE4Access.speak("Photo mode. You pressed Shift while the game was paused. To leave: press the right mouse button, then W to move up to Yes, then Enter.", true)  -- 10/19: Escape did nothing; Yes is above No
    elseif not photo and M.in_photo then
        RE4Access.speak("Photo mode closed.", true)
    end
    M.in_photo = photo
    -- The map (M key, Gui_ui3100): Leon can't move while it is up (10/18: the
    -- map stayed open unnoticed and every key "did nothing" at the barn ladder).
    local map = false
    for _, go in pairs(guis) do
        pcall(function() if go:call("get_Name") == "Gui_ui3100" then map = true end end)
    end
    if map and not M.in_map then
        -- mapread.lua reads the map (places, objective, typewriter, ways out)
        if RE4Access.mapread then RE4Access.mapread.on_map(true)
        else RE4Access.speak("Map screen open. Leon can't move. Press M to close it.", true) end
    elseif not map and M.in_map then
        if RE4Access.mapread then RE4Access.mapread.on_map(false) end
        RE4Access.speak("Map closed.", true)
    end
    M.in_map = map
    -- Picture of a found item (Gui_ui3040, ItemSearchGuiBehavior; 12/22 Black Bass): Leon can't
    -- move or turn until it is closed, the mod said nothing and then "Blocked" over and over.
    local pic
    for _, go in pairs(guis) do
        pcall(function()
            if go:call("get_Name") ~= "Gui_ui3040" then return end
            local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.ItemSearchGuiBehavior"))
            if b:get_field("<_Phase>k__BackingField") ~= 2 then return end
            pic = M.clean(m_get:call(nil, b:get_field("_NameText"):call("get_MessageId")))
            if pic == "" then pic = "the item" end
        end)
    end
    local control = RE4Access.game and RE4Access.game.state_text == "In control" and not RE4Access.game.is_paused()
    -- 12/22: in scenes, and where the pause menu is not allowed yet, Escape shows only the word
    -- "Paused". Nothing was said and every key seemed dead.
    local plain = false
    pcall(function()
        -- 12/29: a scene adds the bits 3072 of its own (14696415): the pause was silent there
        plain = (math.tointeger(sdk.get_managed_singleton("share.PauseManager"):get_field("_CurrentTargetPauseUpdate")) or 0) | 3072 == 14693343 | 3072
            and not RE4Access.game.is_paused()
    end)
    -- loading a save passes through the same state for about a second
    for _, go in pairs(guis) do pcall(function() if go:call("get_Name") == "Gui_ui0610" then M.load_list_at = os.clock() end end) end
    if plain and os.clock() - (M.load_list_at or -100) < 8 then plain = false end
    if plain and os.clock() - (M.chapter_at or -100) < 25 and RE4Access.game.state_text ~= "Cutscene" then plain = false end
    -- 12/31: the names after the last scene (Gui_ui5110) run in the same state: no pause, nothing to press
    for _, go in pairs(guis) do pcall(function() if go:call("get_Name") == "Gui_ui5110" then M.credits_at = os.clock() end end) end
    if M.credits_on() then
        plain = false
        if not M.credits_said then
            M.credits_said = true
            RE4Access.speak(M.CREDITS_WORDS, false)
        end
    elseif M.credits_said and os.clock() - (M.credits_at or -100) > 60 then M.credits_said = nil end
    M.overlay_watch()
    if plain then M.plain_since = M.plain_since or os.clock() else M.plain_since = nil end
    if plain then if new_step then M.plain_n = (M.plain_n or 0) + 1 end else
        if M.plain_said then RE4Access.speak("Going on.", true) end
        M.plain_n, M.plain_said = 0, nil
    end
    -- 12/31: between two scenes this state lasts a moment only ("Paused", "Going on" at the end of the game)
    if M.plain_n >= 6 and os.clock() - (M.plain_since or os.clock()) > 0.6 and not M.plain_said then M.plain_said = true
        local c, sc = RE4Access.controls, RE4Access.game and RE4Access.game.state_text == "Cutscene"
        local pad = c and c.last_input == "pad" and not (RE4Access.lang and RE4Access.lang.loaded)
        RE4Access.speak("Paused. Press Escape to go on." .. (sc and (pad and " The Y button skips the scene." or " Tab skips the scene.") or ""), true)
    end
    if pic and control then
        if not M.item_picture then
            M.item_picture = pic
            M.picture_at = os.clock()
            RE4Access.speak("A picture of " .. pic .. " is open. Leon can't move. Press F to close it.", false)
            log.info("[RE4Access] item picture open: " .. pic)
        end
        M.picture_seen = scan_no
    elseif M.item_picture and scan_no - (M.picture_seen or 0) > 3 then
        M.item_picture = nil
        log.info("[RE4Access] item picture closed")
        RE4Access.speak("Picture closed.", false)
    end
    -- Typewriter menu (Gui_ui0620, ArmourySelectGuiBehavior) and the save slots
    -- (Gui_ui0610, SaveLoadMenuGuiBehavior): their lists are drawn as one text,
    -- so the selection was never said (10/22 live: _SelectList SelectedIndex
    -- 0 Save Game, 1 Storage, 2 Customize Case; CurrSelectedIndex with
    -- _CurrSaveSlotDetails[i] IsEmpty).
    local tw_now, slot_now
    for _, go in pairs(guis) do
        local gn = ""
        pcall(function() gn = go:call("get_Name") end)
        if gn == "Gui_ui0620" then
            pcall(function()
                local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.ArmourySelectGuiBehavior"))
                tw_now = b:get_field("_SelectList"):call("get_SelectedIndex")
            end)
        elseif gn == "Gui_ui0610" then
            pcall(function()
                local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.SaveLoadMenuGuiBehavior"))
                local i = b:get_field("<CurrSelectedIndex>k__BackingField")
                local d = b:get_field("_CurrSaveSlotDetails")
                local empty = d and i < d:call("get_Count") and d:call("get_Item", i):get_field("<IsEmpty>k__BackingField")
                local mode = b:get_field("<CurrMode>k__BackingField")
                slot_now = { i = i, empty = empty, load = mode == 0 or mode == 2 or mode == 4 or mode == 7, max = b:get_field("<CurrItemMax>k__BackingField") or 20 }
            end)
        end
    end
    local TW = { [0] = "Save Game", [1] = "Storage", [2] = "Customize Case" }
    if tw_now and tw_now ~= M.tw_idx and not slot_now then
        RE4Access.speak((TW[tw_now] or tostring(tw_now)) .. ", " .. (tw_now + 1) .. " of 3", true)
    end
    M.tw_idx = tw_now
    if slot_now and slot_now.i < 0 then slot_now = nil end   -- 12/22: "Slot 0 of 21" while the list closes
    if slot_now and (not M.slot_idx or slot_now.i ~= M.slot_idx) then
        RE4Access.speak("Slot " .. (slot_now.i + 1) .. " of " .. slot_now.max .. ", "
            .. (slot_now.load and (slot_now.empty and "empty." or "has a save.")
                or slot_now.empty and "empty. Enter saves here." or "has a save. Saving here replaces it."), true)
    end
    M.slot_idx = slot_now and slot_now.i or nil
    -- Title screen (Gui_ui1001, "START GAME"): no list, so it was silent (10/31).
    -- It stays drawn behind the autosave notice (Gui_ui0210), so wait for that to close.
    local title_now, prompt_up = false, false
    for _, go in pairs(guis) do
        local gn = ""
        pcall(function() gn = go:call("get_Name") end)
        if gn == "Gui_ui0210" then prompt_up = true end
        if gn == "Gui_ui1001" then
            pcall(function()
                for _, s in ipairs(visible_texts(go)) do
                    if s == "START GAME" then title_now = true end
                end
                -- other languages: copyright line + the translated START GAME
                if RE4Access.lang and RE4Access.lang.current ~= "English" and #visible_texts(go) >= 2 then title_now = true end
            end)
        end
    end
    if title_now and not prompt_up and not M.at_title then
        M.at_title = true
        RE4Access.speak("Title screen. Press Enter to go to the main menu.", true)
    elseif not title_now then
        M.at_title = false
    end
    -- The game's own quick prompts (11/1 log: Gui_ui2191_3 "Evade" 1 s before a
    -- -14% hit, Gui_ui2191_Grab_3 "Break Free"). Key for Evade is unverified; the
    -- log records which keys were down during each prompt.
    -- 12/26 Ch14: Drop Down / Vault Over / Climb Up belong to no object; read the prompt screen itself.
    pcall(function()
        local G = RE4Access.game
        local txt
        if G.vault_near and G.vault_near() then
            for _, go in pairs(guis) do
                if go:call("get_Name") == "Gui_ui2160" then
                    for _, s in ipairs(visible_texts(go)) do if s:find("%a") then txt = s break end end
                end
            end
        end
        if txt and txt ~= M.act_prompt then RE4Access.speak(txt .. ". Press F now.", true) end
        M.act_prompt = txt
    end)
    local qte = {}
    for _, go in pairs(guis) do
        pcall(function()
            local gn = go:call("get_Name")
            if gn:find("^Gui_ui2191") then
                M.rapid_icon = nil
                for _, s in ipairs(visible_texts(go)) do
                    if s:find("%a") then qte[gn] = s break end
                end
                -- 12/31 lake monster: only a picture of the key, no words. Nothing was said, 3 seconds later the user was dead.
                if not qte[gn] and M.rapid_icon and gn:find("Grab", 1, true) then qte[gn] = "Break Free" end
            end
        end)
    end
    M.rapid_now = false
    for gn in pairs(qte) do if gn:find("Grab", 1, true) then M.rapid_now = true end end
    M.qte_keys = M.qte_keys or {}
    for gn, s in pairs(qte) do
        if not (M.qte and M.qte[gn] == s) then
            local low = s:lower()
            -- 11/1 log: 0.6 to 1 s from prompt to hit, too short for speech alone
            if low == "evade" and RE4Access.sound then RE4Access.sound("evade") end
            RE4Access.speak(low == "evade" and "Evade! E" or low == "break free" and "Break free! Tap F fast" or (s .. "!"), true)
            log.info("[RE4Access] game prompt: " .. gn .. " " .. s)
        end
        for name, vk in pairs({ E = 0x45, F = 0x46, Space = 0x20, Shift = 0x10, W = 0x57, A = 0x41, S = 0x53, D = 0x44, L = 0x4C, K = 0x4B }) do
            if RE4Access.is_down(vk) and not M.qte_keys[gn .. name] then
                M.qte_keys[gn .. name] = true
                log.info("[RE4Access] game prompt " .. s .. ": key down " .. name)
            end
        end
    end
    for gn in pairs(M.qte or {}) do
        if not qte[gn] then
            log.info("[RE4Access] game prompt ended: " .. gn)
            for k in pairs(M.qte_keys) do if k:sub(1, #gn) == gn then M.qte_keys[k] = nil end end
        end
    end
    M.qte = qte
    -- Diagnostic, log only (10/31, tester: resolution and graphics screens not read):
    -- each screen's visible text once, one screen per scan, to see what the reader misses.
    M.logged_guis = M.logged_guis or {}
    for _, go in pairs(guis) do
        local gn = ""
        pcall(function() gn = go:call("get_Name") end)
        if gn ~= "" and not M.logged_guis[gn] then
            M.logged_guis[gn] = true
            pcall(function()
                local n = 0
                local gui = go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI"))
                if gui and gui:call("get_View") then n = #find_lists(gui:call("get_View"), {}, 0) end
                log.info("[RE4Access] screen " .. gn .. " lists=" .. n .. " texts: " .. table.concat(visible_texts(go), " | "))
            end)
            break
        end
    end
    -- Back in Options from a screen opened over it: say the row again.
    local sub_open = false
    for _, go in pairs(guis) do
        pcall(function()
            local n = go:call("get_Name")
            if n == "Gui_ui0434" or n == "Gui_ui0410" or n == "Gui_ui0417" then sub_open = true end
        end)
    end
    if M.sub_open and not sub_open then option_state.key = nil end
    M.sub_open = sub_open
    local once_now = {}
    -- Merchant opened: say your money once (10/14).
    local shop_now = false
    for _, go in pairs(guis) do
        local gn = ""
        pcall(function() gn = go:call("get_Name") end)
        if is_shop_gui(go, gn) then shop_now = true end
    end
    pcall(function()
        local ph = sdk.get_managed_singleton("chainsaw.InGameShopManager"):call("get_CurrPhase")
        if ph and ph > 0 then shop_now = true end
    end)
    -- 10/22: neither check above saw the open shop (CurrPhase -1); the shop
    -- GUI behaviour's own phase is Active (2) while it is open, Deactive (6) after.
    -- 0.37.0: this looks through the whole scene and ran on every scan, shop or not: 3 times a second
    if not shop_now and M.in_shop and M.shop_beh then
        pcall(function() if M.shop_beh:get_field("<_Phase>k__BackingField") == 2 then shop_now = true end end)
    end
    if not shop_now and os.clock() - (M.shop_look or -1) > 0.33 then
        M.shop_look = os.clock()
        pcall(function()
            local sc = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene")
            local arr = sc:call("findComponents(System.Type)", sdk.typeof("chainsaw.InGameShopGuiBehavior"))
            local el = arr and arr:get_elements() or {}
            if #el > 0 and el[1]:get_field("<_Phase>k__BackingField") == 2 then shop_now = true end
        end)
    end
    if shop_now and not M.in_shop then
        shop_prices = nil
        RE4Access.speak("Merchant. " .. M.money_text() .. " Press Equals any time to hear your money.", false)
    end
    M.in_shop = shop_now
    if shop_now then
        local okn, en = pcall(M.shop_nav_update)
        if not okn then log.info("[RE4Access] shop nav error: " .. tostring(en)) end
    else
        if M.shop_nav and M.shop_nav.hold_until then RE4Access.speak_hold = nil end
        M.shop_nav = nil
        M.shop_beh = nil
    end
    -- the challenge page has closed: say where the cursor is in the menu behind it
    if M.challenge_seen and os.clock() - M.challenge_seen > 0.4 then
        M.challenge_seen, M.challenge_said, M.challenge_text = nil, nil, nil
        lists_state = {}
    end
    for _, go in pairs(guis) do
        local gname = ""
        pcall(function() gname = go:call("get_Name") end)
        if READ_ONCE[gname] then pcall(read_once, go, gname, once_now) end
        if gname == "Gui_ui2310" then pcall(read_prompt, go) end
        if gname == "Gui_ui0211" then
            local okc, is_c = pcall(M.challenge_update, go)
            if okc and is_c then goto next_gui end
            if not okc then log.info("[RE4Access] challenge page error: " .. tostring(is_c)) end
        end
        if front_keys and gname == "Gui_ui0400" then goto next_gui end
        if gname == "Gui_ui0400" then
            local oko, is_opt = pcall(options_update, go)
            if oko and is_opt then goto next_gui end
            if not oko then log.info("[RE4Access] options reader error: " .. tostring(is_opt)) end
        end
        if gname == "Gui_ui3090" then
            local okc, is_c = pcall(combine_update, go)
            if okc and is_c then goto next_gui end
            if not okc then log.info("[RE4Access] combine reader error: " .. tostring(is_c)) end
        end
        local okk, is_kw = pcall(keywin_update, go)
        if okk and is_kw then goto next_gui end
        if not okk then log.info("[RE4Access] key item window error: " .. tostring(is_kw)) end
        local okm, is_cmd = pcall(command_update, go)
        if okm and is_cmd then goto next_gui end
        if not okm then log.info("[RE4Access] command menu error: " .. tostring(is_cmd)) end
        if gname == "Gui_ui3004" then
            local okc, errc = pcall(case_update, go)
            if not okc then log.info("[RE4Access] case reader error: " .. tostring(errc)) end
        end
        if gname == "Gui_ui0416" then
            -- ListModeValue 1 = choosing an action; anything else = waiting for a key.
            pcall(function()
                local kb = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.OptionKeyAssignBehavior"))
                local mode = kb:get_field("ListModeValue")
                if M.key_mode ~= nil and mode ~= M.key_mode then
                    if mode ~= 1 then
                        RE4Access.speak("Press the new key now. Escape cancels.", true)
                    else
                        local okk, kt = pcall(key_binding_text, go)
                        RE4Access.speak("Key set: " .. (okk and kt or ""), true)
                    end
                end
                M.key_mode = mode
            end)
        end
        local ok, err = pcall(function()
            local gui = go:call("getComponent(System.Type)", sdk.typeof("via.gui.GUI"))
            if not gui then return end
            local view = gui:call("get_View")
            if not view then return end
            -- 12/28 live: looking through a big screen (the map tab) for its lists took 7 ms. The full
            -- look runs once in 4 frames; between those only the lists it found are read.
            local va = view:get_address()
            local lc = M.list_cache[va]
            if not lc or lc.step ~= scan_no then
                lc = { step = scan_no, lists = find_lists(view, {}, 0) }
                -- 12/28 live: the Merchant's first menu (Buy, Tune Up, Sell, Trade) is another kind of list: it was silent
                if gname == "Gui_ui3510" then
                    pcall(function()
                        local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.InGameShopSelectGuiBehavior"))
                        local l = b and b:get_field("_SelectList")
                        if l then lc.lists[#lc.lists + 1] = l end
                    end)
                end
                M.list_cache[va] = lc
            end
            local lists = lc.lists
            if #lists == 0 then return end

            local header
            -- 12/22: the "New Objective" pop-up has a hidden list with an old entry ("Obtained
            -- Level 1 Keycard", said at every pickup and objective). game.lua says the objective.
            if RE4Access.game and RE4Access.game.state_text == "In control" and not RE4Access.game.is_paused() then
                header = header_of(view)
                if header and header:find("Objective") then
                    if not M.obj_popup_logged then M.obj_popup_logged = true log.info("[RE4Access] objective pop-up list skipped: " .. gname) end
                    return
                end
            end
            for _, list in ipairs(lists) do
                local item = list:call("get_Visible") and list:call("get_SelectedItem")
                if item then
                    local laddr = list:get_address()
                    local st = lists_state[laddr]
                    local text = describe_item(item)
                    if gname == "Gui_ui0434" then
                        pcall(function()
                            local c = item:call("get_Child")
                            while c do
                                if c:call("get_Name") == "m_option" then text = M.clean(c:call("get_Message")) break end
                                c = c:call("get_Next")
                            end
                        end)
                    end
                    if text == "" and not (st and st.item == item:get_address()) then
                        log.info("[RE4Access] silent menu item in " .. gname .. " list " .. tostring(list:call("get_Name")))
                    end
                    local rr = M.readable_recipe(text)
                    if rr then text = rr end
                    if gname == "Gui_ui0416" then
                        local okk, kt = pcall(key_binding_text, go)
                        if okk and kt then text = text .. ": " .. kt end
                    end
                    if M.in_shop then
                        -- the weapon stats panel ("Lv. 2: 5.60: Lv. 1: Increase power.: Power")
                        -- is a list too; it buried the item names (10/22). Not spoken.
                        if text:find("Lv%. %d") then goto next_list end
                        -- TUNE UP is read by M.tune_update
                        if M.shop_nav and M.shop_nav.tab == 1 and (gname == "Gui_ui3500" or gname == "Gui_ui3540") then goto next_list end
                        -- the category's own row: M.shop_nav_update has just said it
                        if list:call("get_Name") == "sl_purchase_category" then goto next_list end
                        if gname == "Gui_ui3540" and M.shop_nav and (M.shop_nav.tab == 0 or M.shop_nav.tab == 2) then
                            -- BUY, SELL: the weapon's perk. 12/28 live: it cut off the weapon's name, and with no perk
                            -- it said "Item not unlocked yet". Now it follows the name.
                            local perk = text:gsub("{%d}:?%s*", ""):gsub("\227\129\130", ""):gsub("^[%-%s:]+", ""):gsub("[:%s]+$", "")
                            if #perk < 2 then perk = "" end
                            if perk ~= M.perk_text then M.perk_text, M.perk_due = perk, scan_tick + 4 end
                            goto next_list
                        end
                        local oks, st2 = pcall(shop_text, text)
                        if oks then text = st2 end
                        -- 12/28 live: the numbers of a SELL row come a moment after the tab opens ("Wrench: /")
                        if text:find(": /", 1, true) then
                            -- 1/1/2027: one clock for each list and row. With one clock for all, another list on the same
                            -- screen set it back every time: a row whose numbers never came stayed silent for good.
                            local rk = laddr .. "|" .. tostring(item:get_address()) .. "|" .. text
                            if not M.row_wait or M.row_wait.key ~= rk then M.row_wait = { key = rk, at = os.clock(), list = laddr } end
                            if os.clock() - M.row_wait.at < 0.3 and not M.row_force then goto next_list end
                            text = text:gsub(": /", "", 1)
                        else
                            if M.row_wait and M.row_wait.list == laddr then M.row_wait = nil end
                        end
                        -- 12/31: right after a sale the list is empty: "Empty row" cut off "Sold. You have ..."
                        if text == "Empty row" and M.shop_nav and M.shop_nav.paid_at and os.clock() - M.shop_nav.paid_at < 4 then goto next_list end
                        -- the empty twin of the list being read
                        if text == "Empty row" and M.said and M.said.list ~= laddr and os.clock() - M.said.at < 0.5 then goto next_list end
                    end
                    local pv = picture_value(go, item)
                    if pv then text = text .. ": " .. pv end
                    local iaddr = item:get_address()
                    -- 0.37.0: long lists use the same row object again: the number tells the move
                    local idx
                    pcall(function() idx = list:call("get_SelectedIndex") end)
                    -- the words follow the cursor a frame later: speak what is the same on two scans
                    local sig = tostring(iaddr) .. "|" .. tostring(idx) .. "|" .. text
                    if M.fast and not M.row_force and not (st and st.item == iaddr and st.idx == idx and st.text == text) and M.settle[laddr] ~= sig then
                        M.settle[laddr] = sig
                        if st then st.seen = scan_no end
                        goto next_list
                    end
                    M.settle[laddr] = nil
                    if not st or st.item ~= iaddr or st.idx ~= idx then
                        local say = text
                        header = header or header_of(view)
                        -- Yes/No/OK prompts: say the question too, once (10/31: exit
                        -- prompts and the OK screen before the main menu read only the button).
                        local question
                        if text == "Yes" or text == "No" or text == "OK" or gname == "Gui_ui0210" then
                            if scan_no - (M.prompt_seen or -100) > 25 and gname == "Gui_ui0210" and RE4Access.lang and RE4Access.lang.current ~= "English" then
                                -- other languages: the question is the window's first text
                                local first = visible_texts(go)[1]
                                if first and first ~= text then question = (first:gsub("%.$", "")) end
                            elseif scan_no - (M.prompt_seen or -100) > 25 then
                                local parts, seen = {}, {}
                                for _, s in ipairs(visible_texts(go)) do
                                    if s ~= "Yes" and s ~= "No" and s ~= "OK" and s ~= text and not seen[s] then
                                        seen[s] = true
                                        parts[#parts + 1] = s
                                    end
                                end
                                if #parts > 0 then question = (table.concat(parts, ". "):gsub("%.$", "")) end
                                log.info("[RE4Access] prompt " .. gname .. ": " .. tostring(question))
                            end
                        end
                        if question then
                            say = question .. ". " .. text
                        elseif header and header ~= last_header then
                            say = header .. ". " .. text
                            last_header = header
                        end
                        -- Two lists showing the same row in one screen: once is enough.
                        local now = os.clock()
                        local dup = M.said and M.said.list ~= laddr and now - M.said.at < 0.5 and (M.said.text == text or M.said.say == say)
                        if text ~= "" and not dup then
                            -- 0.37.0: rows after a tab name wait for it; moving on ends the wait
                            local nv = M.shop_nav
                            if nv and nv.hold_until then
                                if nv.held and scan_tick - nv.held > 8 then RE4Access.speak_hold, nv.hold_until = nil, nil else nv.held = nv.held or scan_tick end
                            end
                            RE4Access.speak(say, true)
                            M.said = { list = laddr, text = text, say = say, at = now }
                        end
                        last_item_text = text
                        -- The game updates the description a frame or two later.
                        pending_info = { view = view, due = scan_no + 2, guide = gname == "Gui_ui0434" }
                    elseif text ~= st.text then
                        -- Same option, value changed (left/right).
                        local value = text:match(":%s*(.*)$") or text
                        local now = os.clock()
                        if not (M.said and M.said.list ~= laddr and M.said.text == text and now - M.said.at < 1.2) then
                            RE4Access.speak(value, true)
                            M.said = { list = laddr, text = text, say = value, at = now }
                        end
                        last_item_text = text
                    end
                    -- still on the same prompt: moving from No to Yes does not repeat the question
                    if text == "Yes" or text == "No" or text == "OK" or gname == "Gui_ui0210" then M.prompt_seen = scan_no end
                    lists_state[laddr] = { item = iaddr, idx = idx, text = text, seen = scan_no }
                    ::next_list::
                end
            end
        end)
        -- a screen that closed between two looks: look for its lists again
        if not ok then M.list_cache = {} log.info("[RE4Access] menu scan error: " .. tostring(err)) end
        ::next_gui::
    end
    for k in pairs(read_once_seen) do if not once_now[k] then read_once_seen[k] = nil end end
    -- Case closed: forget the slot, so opening it again reads the current item.
    if case_state.seen ~= scan_no then case_state.key, move.id, move.done = nil, nil, nil end
    if keywin_state.seen ~= scan_no then keywin_state.key = nil keywin_state.intro = nil keywin_state.want = nil keywin_state.inv = nil end
    if combine_state.seen ~= scan_no then combine_state.item = nil combine_state.sel = nil combine_state.price = nil combine_state.slots = nil end
    if command_state.seen ~= scan_no then command_state.key = nil end
    if option_state.seen ~= scan_no then option_state.key, option_state.menu, option_state.text, option_state.group = nil, nil, nil, nil end
    if M.perk_due and scan_tick >= M.perk_due then
        M.perk_due = nil
        if M.in_shop and M.perk_text ~= "" then RE4Access.speak(M.perk_text, false) end
    end
    if not M.in_shop then M.perk_text, M.perk_due = nil, nil end
    if pending_info and scan_no >= pending_info.due then
        local pv, want_guide = pending_info.view, pending_info.guide
        pending_info = nil
        INFO_NAMES.m_guide = want_guide or nil
        local ok, info = pcall(info_of, pv)
        INFO_NAMES.m_guide = nil
        if ok and info and info ~= last_info then
            RE4Access.speak(info, false)
            last_info = info
        end
    end
    -- Forget lists that have been gone for a while (about 2 seconds), so a
    -- menu that comes back is announced again.
    if scan_no % 25 == 0 and new_step then
        M.settle, M.list_cache = {}, {}
        for k, st in pairs(lists_state) do
            if scan_no - st.seen > 25 then lists_state[k] = nil end
        end
    end
end

-- W while a picture is open: say how to close it, at most every 4 s. True = a picture is open.
function M.picture_block()
    if not M.item_picture then return false end
    if os.clock() - (M.picture_at or 0) > 4 then
        M.picture_at = os.clock()
        RE4Access.speak("The picture of " .. M.item_picture .. " is still open. Press F to close it. If F does nothing, press Escape once.", true)
    end
    return true
end

function M.on_frame()
    scan_tick = scan_tick + 1
    -- 0.37.0 (player comment: slow menus, missed rows). Every frame while the game is paused or in
    -- the shop; every 4 frames while playing. Every 4th frame is a full look, as before; the
    -- frames between are quick looks. A slow PC: fewer of those when one takes over 4 ms.
    local menu = M.in_shop
    if not menu then
        local G = RE4Access.game
        local ok, p = pcall(function() return G.is_paused() or G.state_text ~= "In control" or G.halted() end)
        menu = not ok or p
    end
    local every = 4
    if menu then every = math.max(1, math.min(4, math.ceil((M.cost or 0) / 0.004))) end
    M.fast = every < 3
    if scan_tick % every ~= 0 then return end
    local t0 = os.clock()
    scan()
    local c = os.clock() - t0
    if M.new_step then M.cost_full = (M.cost_full or c) * 0.9 + c * 0.1
    else M.cost = (M.cost or c) * 0.95 + c * 0.05 end
    if M.new_step and every == 4 then M.cost = (M.cost or 0) * 0.98 end   -- try again after a while
    if menu then
        M.cost_max = math.max(M.cost_max or 0, c)
        if t0 - (M.cost_at or -100) > 20 then
            M.cost_at = t0
            log.info(string.format("[RE4Access] menu scan: every %d frames, quick %.2f ms, full %.2f ms, longest %.2f ms", every, (M.cost or 0) * 1000, (M.cost_full or 0) * 1000, M.cost_max * 1000))
            M.cost_max = 0
        end
    end
end

-- Hooks are registered once; they always call the newest module, so the
-- module can be reloaded while the game runs.
if not RE4Access.menu_hooked then
    RE4Access.menu_hooked = true
    re.on_pre_gui_draw_element(function(el, ctx)
        RE4Access.menu.on_draw(el)
        return true
    end)
    re.on_frame(function() RE4Access.menu.on_frame() end)
end

-- Read the current menu item again (used by a hotkey later).
function M.repeat_current()
    if last_item_text then RE4Access.speak(last_item_text, true) end
end

-- Forget what was spoken so the next scan announces again.
function M.reset()
    lists_state, last_item_text, last_header, last_info = {}, nil, nil, nil
end

RE4Access.menu = M
log.info("[RE4Access] menu reader loaded")
return M
