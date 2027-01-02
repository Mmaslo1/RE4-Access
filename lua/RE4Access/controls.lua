-- RE4 Access controls (0.32.0, 12/21/2026): the mod menu, choosing your own
-- keys from inside the game, and controller (gamepad) support.
--
-- MOD MENU (F1): ] and [ move, Backslash or Enter chooses, Backspace goes back, F1 or Escape closes,
-- Y repeats. While it is open the mod's other keys are quiet, so ] [ \ only
-- move in the menu. Keys you choose go to reframework\data\REAccess_keys.txt
-- (the same file people could already edit by hand). Controller choices go to
-- REAccess_pad.txt.
--
-- CONTROLLER: off by default. Turn it on in the menu, or hold both sticks pressed
-- in for 2 seconds. Then hold the mod button (both bumpers by default) and press
-- another button: the mod does what that button is set to.
-- 12/22 (0.35.0, forum): the right stick walks the lists while the mod button is held, the
-- menu works with the controller alone, and what is pressed for the mod no longer reaches
-- the game (checked live with a virtual Xbox pad).

local C = {}
local function say(t, i) if RE4Access.speak then RE4Access.speak(t, i == nil and true or i) end end
local function G() return RE4Access.game end
local function X() return RE4Access.explore end

local KEYS_FILE, PAD_FILE = "REAccess_keys.txt", "REAccess_pad.txt"
local VK_SHIFT, VK_BACKSPACE, VK_BRACKET_R, VK_BRACKET_L, VK_BACKSLASH, VK_Y = 0x10, 0x08, 0xDD, 0xDB, 0xDC, 0x59

-- ---------------- key names ----------------
local KEYNAME, KEYCODE = {}, {}
local function addkey(code, file_name, spoken)
    KEYNAME[code] = { file = file_name, spoken = spoken or file_name }
    KEYCODE[file_name:upper()] = code
end
for c = 0x41, 0x5A do addkey(c, string.char(c)) end
for c = 0x30, 0x39 do addkey(c, string.char(c)) end
for n = 1, 12 do addkey(0x6F + n, "F" .. n) end
for n = 0, 9 do addkey(0x60 + n, "NUMPAD" .. n, "Numpad " .. n) end
addkey(0x6A, "NUMPAD*", "Numpad star") addkey(0x6B, "NUMPAD+", "Numpad plus") addkey(0x6D, "NUMPAD-", "Numpad minus")
addkey(0x6E, "NUMPAD.", "Numpad dot") addkey(0x6F, "NUMPAD/", "Numpad slash")
addkey(0xDB, "[", "Left bracket") addkey(0xDD, "]", "Right bracket") addkey(0xDC, "\\", "Backslash")
addkey(0xDE, "'", "Apostrophe") addkey(0xBA, ";", "Semicolon") addkey(0xBC, ",", "Comma") addkey(0xBE, ".", "Period")
addkey(0xBF, "/", "Slash") addkey(0xBB, "=", "Equals") addkey(0xBD, "-", "Minus") addkey(0xC0, "`", "Grave accent")
addkey(0x24, "HOME", "Home") addkey(0x23, "END", "End") addkey(0x21, "PAGEUP", "Page up") addkey(0x22, "PAGEDOWN", "Page down")
addkey(0x2E, "DELETE", "Delete") addkey(0x13, "PAUSE", "Pause") addkey(0x91, "SCROLLLOCK", "Scroll lock")
-- also understood in the file: the old names
KEYCODE["RBRACKET"], KEYCODE["LBRACKET"], KEYCODE["BACKSLASH"] = 0xDD, 0xDB, 0xDC

-- 12/21 (forum): on a Spanish keyboard (Spain and Latin America, same codes in Windows'
-- own tables) the symbol keys have other codes. This puts the mod's keys in the same
-- places as on an English keyboard. "keyboard = spanish" in the keys file keeps the names.
local SPANISH = { list = 0xC0, previous_thing = 0xBA, next_thing = 0xBB, walk = 0xBF, money = 0xDD, short_messages = 0xDC }
local SPANISH_NAMES = { [0xC0] = "N with tilde", [0xBA] = "First key right of P", [0xBB] = "Plus, second key right of P",
    [0xBF] = "C cedilla or closing brace, by Enter", [0xDB] = "First key right of zero", [0xDD] = "Second key right of zero",
    [0xDC] = "The key left of 1", [0xDE] = "The key right of N with tilde", [0xBD] = "Hyphen" }
C.keyboard = "english"
local function key_spoken(code)
    if C.keyboard == "spanish" and SPANISH_NAMES[code] then return SPANISH_NAMES[code] end
    local k = KEYNAME[code]
    return k and k.spoken or string.format("key %d", code or 0)
end
C.key_spoken = key_spoken

-- Keys a mod action may never get: the game's own keys, keys JAWS and NVDA need,
-- and Backspace (the menu's Back).
local FORBIDDEN = {}
for _, ch in ipairs({ "W", "A", "S", "D", "F", "K", "L", "R", "I", "Q", "E", "C", "V", "M", "P" }) do FORBIDDEN[ch:byte()] = "the game uses it" end
for c = 0x30, 0x39 do FORBIDDEN[c] = "the number keys pick weapons in the game" end
FORBIDDEN[0x20] = "Space is the knife"
FORBIDDEN[0x09], FORBIDDEN[0x1B], FORBIDDEN[0x0D] = "the game uses Tab", "the game uses Escape", "the game uses Enter"
FORBIDDEN[0x2D], FORBIDDEN[0x14] = "Insert belongs to your screen reader", "Caps Lock belongs to your screen reader"
FORBIDDEN[0x08] = "Backspace is Back in the mod menu"
for c = 0x25, 0x28 do FORBIDDEN[c] = "the arrow keys are used by the game" end

-- ---------------- the actions ----------------
-- where: "game" = G.VK[field], "explore" = explore.VK[field], "files" = files.VK_MINUS
C.ACTIONS = {
    { id = "mod_menu",       where = "game", field = "F1", key = 0x70, name = "Mod menu", shift = "check for an update" },
    { id = "combat_speech",  where = "game", field = "F2", key = 0x71, name = "Combat speech full or quiet", shift = "walk to the Merchant" },
    { id = "walk_reports",   where = "game", field = "F3", key = 0x72, name = "Walking reports on or off", shift = "walk to a typewriter" },
    { id = "messages",       where = "game", field = "F4", key = 0x73, name = "Short or full messages" },
    { id = "turning",        where = "game", field = "F5", key = 0x74, name = "Automatic or spoken turning" },
    { id = "fight_sound",    where = "game", field = "F6", key = 0x75, name = "Fight sound on or off" },
    { id = "hit_sound",      where = "game", field = "F7", key = 0x76, name = "Hit sound on or off" },
    { id = "list_range",     where = "game", field = "F8", key = 0x77, name = "List range" },
    { id = "explore_mode",   where = "explore", field = "F9", key = 0x78, name = "Explore mode on or off" },
    { id = "look_around",    where = "explore", field = "F10", key = 0x79, name = "Look around" },
    { id = "next_exit",      where = "explore", field = "F11", key = 0x7A, name = "Next exit", shift = "all exits" },
    { id = "side_quests",    where = "explore", field = "F12", key = 0x7B, name = "Side quests", shift = "the picked request" },
    { id = "next_step",      where = "game", field = "N", key = 0x4E, name = "Next step" },
    { id = "repeat",         where = "game", field = "Y", key = 0x59, name = "Repeat" },
    { id = "facing",         where = "game", field = "H", key = 0x48, name = "Where am I" },
    { id = "objective",      where = "game", field = "O", key = 0x4F, name = "Objective", shift = "map summary" },
    { id = "list",           where = "game", field = "SEMICOLON", key = 0xBA, name = "Next list category", shift = "previous category" },
    { id = "next_thing",     where = "game", field = "RBRACKET", key = 0xDD, name = "Next thing in the list" },
    { id = "previous_thing", where = "game", field = "LBRACKET", key = 0xDB, name = "Previous thing in the list" },
    { id = "walk",           where = "game", field = "BACKSLASH", key = 0xDC, name = "Face the thing you picked", shift = "walk there" },
    { id = "fight_advice",   where = "game", field = "QUOTE", key = 0xDE, name = "Enemies around you" },
    { id = "trail_back",     where = "game", field = "B", key = 0x42, name = "Walk back the way you came" },
    { id = "route_status",   where = "game", field = "J", key = 0x4A, name = "How far the route still is", shift = "walking reports" },
    { id = "health",         where = "game", field = "U", key = 0x55, name = "Health" },
    { id = "gun",            where = "game", field = "X", key = 0x58, name = "Your gun and ammo" },
    { id = "money",          where = "game", field = "EQUALS", key = 0xBB, name = "Money" },
    { id = "items",          where = "game", field = "COMMA", key = 0xBC, name = "Next loot nearby" },
    { id = "next_turn",      where = "game", field = "PERIOD", key = 0xBE, name = "Next turn", shift = "turning automatic or spoken" },
    { id = "short_messages", where = "game", field = "SLASH", key = 0xBF, name = "Short messages on or off", shift = "what now" },
    { id = "aim_part",       where = "game", field = "AIM_PART", key = 0x54, name = "Where L aims on an enemy", shift = "back one" },
    { id = "missed_document", where = "files", field = "MINUS", key = 0xBD, name = "Next missed document", shift = "your requests" },
}
local BY_ID = {}
for _, a in ipairs(C.ACTIONS) do BY_ID[a.id] = a a.default = a.key end

-- the key an action has right now
local function current_key(a)
    if a.where == "game" then local g = G() return g and g.VK and g.VK[a.field] or a.key end
    if a.where == "explore" then local x = X() return x and x.VK and x.VK[a.field] or a.key end
    if a.where == "files" then return RE4Access.files and RE4Access.files.VK_MINUS or a.key end
    return a.key
end
local function apply_key(a, code)
    a.key = code
    if a.where == "game" then local g = G() if g and g.VK then g.VK[a.field] = code end
    elseif a.where == "explore" then local x = X() if x and x.VK then x.VK[a.field] = code end
    elseif a.where == "files" then if RE4Access.files then RE4Access.files.VK_MINUS = code end end
end

local KEYS_HEADER = [[# RE 4 ACCESS - YOUR OWN KEYS
# Written by the mod menu (F1, Keyboard keys). You can also edit it by hand:
# one line per action, like "next_step = N". Lines starting with # are ignored.
# Delete this file to get the normal keys back.
]]
local function save_keys()
    local lines = { KEYS_HEADER }
    if C.keyboard == "spanish" then lines[#lines + 1] = "keyboard = spanish" end
    for _, a in ipairs(C.ACTIONS) do
        if a.key ~= a.default and KEYNAME[a.key] then lines[#lines + 1] = a.id .. " = " .. KEYNAME[a.key].file end
    end
    pcall(fs.write, KEYS_FILE, table.concat(lines, "\n") .. "\n")
end
local function load_keys()
    local text = fs.read(KEYS_FILE) or ""
    for line in text:gmatch("[^\r\n]+") do
        local id, key = line:match("^%s*([%a_]+)%s*=%s*(%S+)%s*$")
        local a = id and BY_ID[id:lower()]
        local code = key and KEYCODE[key:upper()]
        if id and id:lower() == "keyboard" then C.keyboard = key:lower() == "spanish" and "spanish" or "english"
        elseif a and code and not FORBIDDEN[code] then a.key = code
        elseif id then log.info("[RE4Access] keys file: did not understand: " .. line) end
    end
    for _, a in ipairs(C.ACTIONS) do apply_key(a, a.key) end
end

-- ---------------- pressing keys for the player ----------------
-- A press from the controller or the menu holds the key "down" for 3 frames, so
-- every module sees one press. While the menu is open real keys are hidden from
-- the other modules (the menu reads them itself).
C.virt = {}
C.menu_open = false
C.block = {}   -- keys still held when the menu closed: hidden until let go
function RE4Access.key_down(vk)
    if C.virt[vk] then return true end
    if C.menu_open then return false end
    local d = RE4Access.is_down(vk)
    if C.block[vk] then
        if d then return false end
        C.block[vk] = nil
    end
    return d
end
-- 12/22: a game key that is really down, or its button on the controller (left stick
-- = W A S D, left trigger = L, right trigger = K ...). The aim help, "Blocked", the
-- crank and so on work with a controller this way. Never while the mod button is held.
C.pad_key = {}
function RE4Access.is_down(vk)
    return reframework:is_key_down(vk) or C.pad_key[vk] == true
end
local function press_action(a, shift)
    if not a then return end
    local k = current_key(a)
    C.virt[k] = 3
    if shift then C.virt[VK_SHIFT] = 3 end
end
C.press_action = function(id, shift) press_action(BY_ID[id], shift) end

-- ---------------- controller ----------------
-- Our own button names. RE Engine calls them LUp.. (D-pad), RUp.. (face buttons),
-- LTrigTop (LB), LTrigBottom (LT), CLeft (View/Back), CRight (Menu/Start).
local PAD_IDS = {
    LUp = "DPadUp", LDown = "DPadDown", LLeft = "DPadLeft", LRight = "DPadRight",
    RUp = "Y", RDown = "A", RLeft = "X", RRight = "B",
    LTrigTop = "LB", RTrigTop = "RB", LTrigBottom = "LT", RTrigBottom = "RT",
    LStickPush = "L3", RStickPush = "R3", CLeft = "View", CRight = "Menu",
}
local PAD_SPOKEN = {
    DPadUp = "D-pad up", DPadDown = "D-pad down", DPadLeft = "D-pad left", DPadRight = "D-pad right",
    Y = "Y (triangle)", A = "A (cross)", X = "X (square)", B = "B (circle)",
    LB = "LB (L1)", RB = "RB (R1)", LT = "LT (L2)", RT = "RT (R2)",
    L3 = "left stick click", R3 = "right stick click", View = "View (Back, Share)", Menu = "Menu (Start, Options)",
}
-- fallback bit values if the game's enum can't be read
local PAD_FALLBACK = { LUp = 0x1, LDown = 0x2, LLeft = 0x4, LRight = 0x8, RUp = 0x10, RDown = 0x20, RLeft = 0x40, RRight = 0x80,
    LTrigTop = 0x100, RTrigTop = 0x200, LTrigBottom = 0x400, RTrigBottom = 0x800, LStickPush = 0x1000, RStickPush = 0x2000, CLeft = 0x4000, CRight = 0x8000 }
local PAD_BIT = {}   -- our id -> bit
PAD_SPOKEN.RSUp, PAD_SPOKEN.RSDown, PAD_SPOKEN.RSLeft, PAD_SPOKEN.RSRight = "right stick up", "right stick down", "right stick left", "right stick right"
local function pad_spoken(id) return PAD_SPOKEN[id] or tostring(id) end
C.pad_spoken = pad_spoken

C.MODIFIERS = {
    { id = "bumpers", name = "both bumpers (LB and RB)", bits = { "LB", "RB" } },
    { id = "LB", name = "LB (L1)", bits = { "LB" }, warn = "Careful: LB is also the knife. With this choice you can't use the knife or parry." },
    { id = "RB", name = "RB (R1)", bits = { "RB" } },
    { id = "View", name = "the View button (Back, Share)", bits = { "View" } },
    { id = "triggers", name = "both triggers (LT and RT)", bits = { "LT", "RT" }, warn = "Careful: LT and RT together also shoot. With this choice you can't shoot normally." },
}

-- Commands a button can do: an action, with or without Shift.
C.COMMANDS = {
    { id = "next_step", act = "next_step", name = "Next step" },
    { id = "repeat", act = "repeat", name = "Repeat" },
    { id = "next_thing", act = "next_thing", name = "Next thing in the list" },
    { id = "previous_thing", act = "previous_thing", name = "Previous thing in the list" },
    { id = "face", act = "walk", name = "Face the thing you picked" },
    { id = "walk_there", act = "walk", shift = true, name = "Walk there" },
    { id = "next_category", act = "list", name = "Next list category" },
    { id = "previous_category", act = "list", shift = true, name = "Previous list category" },
    { id = "where_am_i", act = "facing", name = "Where am I" },
    { id = "objective", act = "objective", name = "Objective" },
    { id = "map_summary", act = "objective", shift = true, name = "Map summary" },
    { id = "health", act = "health", name = "Health" },
    { id = "gun", act = "gun", name = "Gun and ammo" },
    { id = "fight_advice", act = "fight_advice", name = "Enemies around you" },
    { id = "route_status", act = "route_status", name = "How far the route still is" },
    { id = "trail_back", act = "trail_back", name = "Walk back the way you came" },
    { id = "next_turn", act = "next_turn", name = "Next turn" },
    { id = "what_now", act = "short_messages", shift = true, name = "What now" },
    { id = "items", act = "items", name = "Next loot nearby" },
    { id = "money", act = "money", name = "Money" },
    { id = "aim_part", act = "aim_part", name = "Where L aims on an enemy" },
    { id = "merchant", act = "combat_speech", shift = true, name = "Walk to the Merchant" },
    { id = "typewriter", act = "walk_reports", shift = true, name = "Walk to a typewriter" },
    { id = "look_around", act = "look_around", name = "Look around" },
    { id = "next_exit", act = "next_exit", name = "Next exit" },
    { id = "missed_document", act = "missed_document", name = "Next missed document" },
    { id = "mod_menu", act = "mod_menu", name = "Mod menu" },
}
local CMD_BY_ID = {}
for _, c in ipairs(C.COMMANDS) do CMD_BY_ID[c.id] = c end
C.PAD_DEFAULT = {
    DPadUp = "next_step", DPadDown = "repeat", DPadRight = "items", DPadLeft = "gun",
    A = "walk_there", X = "face", Y = "what_now", B = "where_am_i",
    L3 = "objective", R3 = "health", View = "fight_advice", Menu = "mod_menu",
    LT = "trail_back", RT = "route_status",
    -- 12/22 (forum): the right stick is free while the mod button is held
    RSLeft = "previous_category", RSRight = "next_category", RSUp = "previous_thing", RSDown = "next_thing",
}
C.pad = { on = false, modifier = "bumpers", map = {} }
local function reset_pad_map() C.pad.map = {} for b, c in pairs(C.PAD_DEFAULT) do C.pad.map[b] = c end end
reset_pad_map()

local function save_pad()
    local lines = { "# RE 4 ACCESS - CONTROLLER. Written by the mod menu (F1, Controller).",
        "# controller = on or off. modifier = bumpers, LB, RB, View or triggers.",
        "# Then: button = command. Buttons: DPadUp DPadDown DPadLeft DPadRight A B X Y LB RB LT RT L3 R3 View Menu, right stick RSUp RSDown RSLeft RSRight.",
        "layout = 2",
        "# Delete this file to get the normal controller layout back.",
        "controller = " .. (C.pad.on and "on" or "off"), "modifier = " .. C.pad.modifier }
    local ids = {}
    for b in pairs(PAD_SPOKEN) do ids[#ids + 1] = b end
    table.sort(ids)
    for _, b in ipairs(ids) do lines[#lines + 1] = b .. " = " .. (C.pad.map[b] or "none") end
    pcall(fs.write, PAD_FILE, table.concat(lines, "\n") .. "\n")
end
local function load_pad()
    local text = fs.read(PAD_FILE) or ""
    if text == "" then return end
    C.pad.known = true
    -- a file from 0.34 has no right stick; an untouched old layout gets the new one
    local old = not text:find("layout = 2", 1, true)
    if old then
        local OLD = { DPadRight = "next_thing", DPadLeft = "previous_thing", Y = "next_category", LT = "previous_category" }
        local same = true
        for b, c in pairs(OLD) do if not text:find(b .. " = " .. c, 1, true) then same = false end end
        if same then text = text:gsub("(\n)(%a+) = [%a_]+", function(nl, b) return OLD[b] and nl or nil end) end
    end
    for line in text:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(%S+)%s*$")
        if k == "controller" then C.pad.on = v:lower() == "on"
        elseif k == "modifier" then
            for _, m in ipairs(C.MODIFIERS) do if m.id:lower() == v:lower() then C.pad.modifier = m.id end end
        elseif k and PAD_SPOKEN[k] then
            if v == "none" then C.pad.map[k] = nil elseif CMD_BY_ID[v] then C.pad.map[k] = v end
        end
    end
end
local function modifier_def()
    for _, m in ipairs(C.MODIFIERS) do if m.id == C.pad.modifier then return m end end
    return C.MODIFIERS[1]
end
local function is_modifier_button(b)
    for _, x in ipairs(modifier_def().bits) do if x == b then return true end end
    return false
end

-- Reading the pad. Tried once a second until found; each working way is logged.
local pad = { how = nil, next_try = 0, logged = false, enum_read = false, missing_said = false }
local function read_enum()
    if pad.enum_read then return end
    pad.enum_read = true
    local names = {}
    local ok = pcall(function()
        local et = sdk.find_type_definition("via.hid.GamePadButton")
        for _, f in ipairs(et:get_fields()) do
            if f:is_static() then
                local v = f:get_data(nil)
                local id = PAD_IDS[f:get_name()]
                if id and type(v) == "number" and v > 0 then PAD_BIT[id] = math.tointeger(v) or v names[#names + 1] = f:get_name() .. "=" .. tostring(v) end
            end
        end
    end)
    local n = 0
    for _ in pairs(PAD_BIT) do n = n + 1 end
    if not ok or n < 12 then
        for name, v in pairs(PAD_FALLBACK) do if not PAD_BIT[PAD_IDS[name]] then PAD_BIT[PAD_IDS[name]] = v end end
        log.info("[RE4Access] pad: button enum not fully read (" .. n .. "), fallback values used")
    end
    log.info("[RE4Access] pad: buttons " .. table.concat(names, " "))
end
local function get_device()
    local td = sdk.find_type_definition("via.hid.GamePad")
    local single = sdk.get_native_singleton("via.hid.GamePad")
    if not td or not single then return nil end
    if pad.how then
        local ok, dev = pcall(sdk.call_native_func, single, td, pad.how.m, table.unpack(pad.how.args))
        if ok and dev then return dev end
        return nil
    end
    for _, t in ipairs({ { m = "getMergedDevice", args = { 0 } }, { m = "get_MergedDevice", args = {} },
                          { m = "get_LastInputDevice", args = {} }, { m = "getDevice", args = { 0 } }, { m = "get_Device", args = {} } }) do
        local has = pcall(function() assert(td:get_method(t.m)) end)
        if has then
            local ok, dev = pcall(sdk.call_native_func, single, td, t.m, table.unpack(t.args))
            if ok and dev then
                pad.how = t
                log.info("[RE4Access] pad: device found with via.hid.GamePad." .. t.m)
                return dev
            end
        end
    end
    return nil
end
-- 12/22: read right after the game reads the controller (UpdateHID), then take away from
-- the game what belongs to the mod: everything while the mod menu is open, and all buttons
-- plus the right stick while the mod button is held. Tested with a virtual Xbox pad: the
-- game's menus and Leon do not react to what was taken away.
local FACE_BITS
local hid = { mask = nil, raw = 0, rx = 0, ry = 0, lx = 0, ly = 0, l2 = 0, r2 = 0, kept = {}, last_game = 0 }
C.hid = hid
local function vec(v) return v and v.x or 0, v and v.y or 0 end
local STICK_ON, STICK_OFF = 0.6, 0.35
-- The game reads several copies of the same pad (one per user, the merged one, each real
-- device): all of them must lose the button (12/22: clearing one let D-pad down through).
local function all_devices(first)
    local td, single = sdk.find_type_definition("via.hid.GamePad"), sdk.get_native_singleton("via.hid.GamePad")
    local out, seen = { first }, { [first:get_address()] = true }
    local function add(m, ...)
        local ok, d = pcall(sdk.call_native_func, single, td, m, ...)
        if ok and type(d) == "userdata" and not seen[d:get_address()] then seen[d:get_address()] = true out[#out + 1] = d end
    end
    add("getMergedDevice", 0) add("get_MergedDevice") add("get_Device") add("get_LastInputDevice")
    local okn, n = pcall(sdk.call_native_func, single, td, "getConnectingDevicesCount")
    for i = 0, math.min(okn and tonumber(n) or 0, 8) - 1 do add("getConnectingDevices", i) end
    return out
end
local function hide_from_game(dev, all, take)
    if all then dev:call("clear") return end
    for _, m in ipairs({ "Button", "ButtonDown", "ButtonRepeat", "ButtonUp" }) do
        local o = math.tointeger(tonumber(dev:call("get_" .. m)) or 0) or 0
        if (o & take) ~= 0 then dev:call("set_" .. m, o & ~take) end
    end
    if hid.kept.LT then dev:call("set_AnalogL", 0.0) end
    if hid.kept.RT then dev:call("set_AnalogR", 0.0) end
    if hid.stick_kept then
        dev:call("set_AxisR", Vector2f.new(0, 0))
        dev:call("set_RawAxisR", Vector2f.new(0, 0))
    end
end
local function hid_frame()
    local now = os.clock()
    if not pad.how and now < pad.next_try then hid.mask = nil return end
    local dev = get_device()
    if not dev then pad.next_try = now + 1 hid.mask = nil return end
    local v = tonumber(dev:call("get_Button"))
    if not v then pad.next_try = now + 1 hid.mask = nil return end
    if not pad.bmethod then pad.bmethod = "get_Button" log.info("[RE4Access] pad: buttons read with get_Button") end
    read_enum()
    if not FACE_BITS then FACE_BITS = 0 for _, bit in pairs(PAD_BIT) do FACE_BITS = FACE_BITS | bit end end
    v = math.tointeger(v) or 0
    hid.raw = v
    hid.rx, hid.ry = vec(dev:call("get_AxisR"))
    hid.lx, hid.ly = vec(dev:call("get_AxisL"))
    hid.l2, hid.r2 = dev:call("get_AnalogL") or 0, dev:call("get_AnalogR") or 0
    hid.mask = v & FACE_BITS
    if v ~= 0 or math.abs(hid.lx) + math.abs(hid.ly) > 0.4 then hid.used_at = now end
    local all = C.menu_open
    local held = false
    if C.pad.on and not all then
        held = true
        for _, b in ipairs(modifier_def().bits) do if (v & (PAD_BIT[b] or 0)) == 0 then held = false end end
    end
    -- 1/1/2027 (Discord): with a controller nothing cut the speech off. The mod button does it now.
    if held and not hid.mod_held and RE4Access.stop_speech then RE4Access.stop_speech() end
    hid.mod_held = held
    -- a button pressed for the mod stays hidden from the game until it is let go
    for id, bit in pairs(PAD_BIT) do
        if (v & bit) == 0 then hid.kept[id] = nil elseif all or held then hid.kept[id] = true end
    end
    if held or all then hid.stick_kept = true elseif math.abs(hid.rx) + math.abs(hid.ry) < 0.2 then hid.stick_kept = nil end
    if not all and next(hid.kept) == nil and not hid.stick_kept then return end
    local take = 0
    for id in pairs(hid.kept) do take = take | PAD_BIT[id] end
    -- Decide and Cancel follow the face buttons, the Emu bits follow the sticks
    if hid.kept.A or hid.kept.B then take = take | 131072 | 262144 end
    if hid.stick_kept then take = take | 16777216 | 33554432 | 67108864 | 134217728 end
    for _, x in ipairs(all_devices(dev)) do pcall(hide_from_game, x, all, take) end
end
C.hid_frame = hid_frame
-- LB alone = the knife on a controller (with RB it is the mod button)
function C.knife_down()
    local m = hid.raw or 0
    if hid.mod_held or C.menu_open or not PAD_BIT.LB or C.pad.on and C.pad.modifier == "LB" then return false end
    return (m & PAD_BIT.LB) ~= 0 and (m & (PAD_BIT.RB or 0)) == 0
end
if not RE4Access.pad_hid_hooked then
    RE4Access.pad_hid_hooked = true
    re.on_application_entry("UpdateHID", function()
        local c = RE4Access.controls
        if not c or not c.hid_frame then return end
        local ok, e = pcall(c.hid_frame)
        if not ok and not c.hid_err then c.hid_err = true log.info("[RE4Access] pad hid: " .. tostring(e)) end
    end)
end
local function read_buttons() return hid.mask end
local function down_set(mask)
    local s = {}
    if not mask then return s end
    for id, bit in pairs(PAD_BIT) do if (mask & bit) ~= 0 then s[id] = true end end
    -- the right stick as four buttons, one push at a time
    local x, y = hid.rx, hid.ry
    local ax, ay = math.abs(x), math.abs(y)
    local lim = hid.rs and STICK_OFF or STICK_ON
    if math.max(ax, ay) < lim then hid.rs = nil
    elseif not hid.rs then hid.rs = ax > ay and (x > 0 and "RSRight" or "RSLeft") or (y > 0 and "RSUp" or "RSDown") end
    if hid.rs then s[hid.rs] = true end
    return s
end
C.pad_found = function() return pad.how ~= nil and pad.bmethod ~= nil end

-- ---------------- the menu ----------------
local menu = { stack = {}, was = {}, capture = nil }
local function current() return menu.stack[#menu.stack] end
local function onoff(b) return b and "on" or "off" end

local function settings_items()
    local g = G() or {}
    local items = {
        { text = function() return "Combat speech: " .. (g.combat_quiet and "quiet, only danger and enemy down" or "full") .. "." end, act = function() g.toggle_combat_quiet() end },
        { text = function() return "Walking reports, the distance every 10 meters: " .. onoff(g.walk_reports) .. "." end, act = function() g.toggle_walk_reports() end },
        { text = function() return "Messages: " .. (g.short and "short" or "full") .. ". Short drops the how-to tails once you know the keys." end, act = function() press_action(BY_ID.messages) end },
        { text = function() return "Only names and distances, no words about keys or the next step: " .. onoff(g.bare) .. "." end, act = function() g.toggle_bare() end },
        { text = function() return "Next loot also turns you to it: " .. onoff(g.loot_face) .. "." end, act = function() g.toggle_loot_face() end },
        { text = function() return "Turning: " .. (g.spoken and "spoken, the mod tells you which way" or "automatic, the mod turns Leon") .. "." end, act = function() press_action(BY_ID.turning) end },
        { text = function() return "Fight sound, a thud when an enemy is close or in your way: " .. onoff(g.fight_sound) .. "." end, act = function() g.toggle_fight_sound() end },
        { text = function() return "Hit sound, a click when you lose health: " .. onoff(g.hit_sound) .. "." end, act = function() g.toggle_hit_sound() end },
        { text = function() return "Direction sound, knocks from the side where your route or picked thing is: " .. (RE4Access.beacon and RE4Access.beacon.level or "off") .. "." end,
          act = function() if RE4Access.beacon then RE4Access.beacon.next_level() end end,
          adj = function(d) if RE4Access.beacon then RE4Access.beacon.next_level(d) end end },
        { text = function() return "Attack sound, fast knocks from the side an enemy runs at you from: " .. (RE4Access.beacon and RE4Access.beacon.attack or "off") .. "." end,
          act = function() if RE4Access.beacon then RE4Access.beacon.next_attack_level() end end,
          adj = function(d) if RE4Access.beacon then RE4Access.beacon.next_attack_level(d) end end },
        { text = function() return "Enemy sound, a low growl from the nearest enemy within 15 meters, all the time: " .. (RE4Access.beacon and RE4Access.beacon.enemy or "off") .. "." end,
          act = function() if RE4Access.beacon then RE4Access.beacon.next_enemy_level() end end,
          adj = function(d) if RE4Access.beacon then RE4Access.beacon.next_enemy_level(d) end end },
        { text = function() return "List range for single categories: " .. tostring(g.list_range) .. " meters." end, act = function() g.next_list_range() end, adj = function(d) g.next_list_range(d) end },
        { text = function() local x = X() return "Explore mode, find the way yourself: " .. onoff(x and x.explore) .. "." end,
          act = function() local x = X() if x then x.set_explore(not x.explore) end end },
        { text = function() return "Where L aims on an enemy: " .. tostring(g.aim_part or "body") .. ". Head or legs stun them." end, act = function() g.next_aim_part(false) end, adj = function(d) g.next_aim_part(d < 0) end },
        { text = function() return "Controller buttons: " .. onoff(C.pad.on) .. "." end, act = function() C.toggle_pad() end },
        { text = function() return "F sound, a short ding when you can press F: " .. onoff(RE4Access.fsound and RE4Access.fsound.on) .. "." end,
          act = function() if RE4Access.fsound then RE4Access.fsound.toggle() end end },
        { text = function() return "Quiet mod, one switch for short messages, only names, quiet combat and no walking reports: " .. onoff(g.is_quiet and g.is_quiet()) .. "." end, act = function() g.toggle_quiet() end },
        { text = function() return "Aiming at enemies: " .. (g.hand_aim and "by hand, I say what you point at" or "automatic") .. "." end, act = function() g.toggle_hand_aim() end },
        { text = function() return "Things you can't reach yet: " .. (RE4Access.reach and RE4Access.reach.show_all and "shown in the lists" or "left out of the lists") .. "." end, act = function() g.toggle_show_all() end },
        { text = function() return "Say where a stunned enemy is: " .. onoff(RE4Access.stun and RE4Access.stun.words) .. "." end, act = function() if RE4Access.stun then RE4Access.stun.toggle_words() end end },
        { text = function() return "Stun sound, quick bright pings from a stunned enemy you can kick: " .. (RE4Access.beacon and RE4Access.beacon.stun or "off") .. "." end,
          act = function() if RE4Access.beacon then RE4Access.beacon.next_stun_level() end end,
          adj = function(d) if RE4Access.beacon then RE4Access.beacon.next_stun_level(d) end end },
        { text = function() return "Audio description language: " .. (RE4Access.describe and RE4Access.describe.language_name() or "English") .. "." end,
          act = function() if RE4Access.describe then RE4Access.describe.next_language(1) end end,
          adj = function(d) if RE4Access.describe then RE4Access.describe.next_language(d) end end },
        { text = function() return "Cue sounds, for aim on target, stealth kill ready and a way that is shut: " .. onoff(RE4Access.stun and RE4Access.stun.cues) .. "." end, act = function() if RE4Access.stun then RE4Access.stun.toggle_cues() end end },
        { text = function() return "Parry sound, a short ring of metal when you can parry an attack: " .. onoff(RE4Access.parry and RE4Access.parry.on) .. "." end, act = function() if RE4Access.parry then RE4Access.parry.toggle() end end },
        { text = function() return "Puzzle answers. Off means I only say what there is to see, and you solve the puzzles yourself: " .. onoff(not RE4Access.answers or RE4Access.answers.on) .. "." end, act = function() if RE4Access.answers then RE4Access.answers.toggle() end end },
        { text = function() return "Wall sound, wind on the side of a wall and a hum when something is in front of you: " .. (RE4Access.walls and RE4Access.walls.level or "off") .. "." end,
          act = function() if RE4Access.walls then RE4Access.walls.next_level() end end,
          adj = function(d) if RE4Access.walls then RE4Access.walls.next_level(d) end end },
    }
    if RE4Access.owner then
        if RE4Access.private_menu then RE4Access.private_menu(items, onoff, press_action, BY_ID) end
        items[#items + 1] = { text = function() return "Unlimited ammo: " .. onoff(g.unlimited_ammo) .. "." end, act = function() press_action(BY_ID.gun, true) end }
    end
    -- every row here is a setting: left and right change it (12/29, forum); on/off rows just switch
    for _, it in ipairs(items) do it.adj = it.adj or function() it.act() end end
    return items
end

local function key_items()
    local items = {}
    items[1] = { text = function() return "Keyboard: " .. (C.keyboard == "spanish" and "Spanish" or "English") .. ". Choosing this switches it and resets the mod's keys to that keyboard." end,
        act = function()
            C.keyboard = C.keyboard == "spanish" and "english" or "spanish"
            for _, a in ipairs(C.ACTIONS) do apply_key(a, C.keyboard == "spanish" and SPANISH[a.id] or a.default) end
            save_keys()
            say(C.keyboard == "spanish" and "Spanish keyboard. The keys are in the same places as on an English keyboard: N with tilde is the next category, the two keys right of P are previous and next thing, and the key by Enter, C cedilla or closing brace, faces the thing."
                or "English keyboard. All keys are back to normal.", true)
        end }
    for _, a in ipairs(C.ACTIONS) do
        items[#items + 1] = {
            text = function()
                local k = current_key(a)
                return a.name .. ": " .. key_spoken(k) .. (a.shift and (". Shift " .. key_spoken(k) .. ": " .. a.shift) or "") .. "."
            end,
            act = function()
                menu.capture = { kind = "key", action = a, t = os.clock() }
                say("Press the new key for " .. a.name .. ". Backspace cancels.", true)
            end,
        }
    end
    items[#items + 1] = { text = function() return "Put all keys back to normal." end, act = function()
        C.keyboard = "english"
        for _, a in ipairs(C.ACTIONS) do apply_key(a, a.default) end
        save_keys()
        say("All keys are back to normal.", true)
    end }
    return items
end

-- by: how the menu is being used now, so only that way is explained
local function by_pad() return menu.by == "pad" end
local function cancel_text() return by_pad() and "To cancel, press nothing for 8 seconds." or "Backspace cancels." end
local function button_of(c)
    for b, cid in pairs(C.pad.map) do if cid == c.id and not is_modifier_button(b) then return b end end
end
local function next_modifier(d)
    local i = 1
    for k, m in ipairs(C.MODIFIERS) do if m.id == C.pad.modifier then i = k end end
    local m = C.MODIFIERS[(i - 1 + d) % #C.MODIFIERS + 1]
    -- the commands on these buttons stay in the layout: they rest while the button is the mod
    -- button. (Until 0.37.1 trying out the choices wiped View, LT and RT for good, 12/29.)
    C.pad.modifier = m.id
    save_pad()
    say("Mod button: " .. m.name .. "." .. (m.warn and " " .. m.warn or ""), true)
end
local function pad_items()
    local items = {
        { text = function() return "Controller buttons: " .. onoff(C.pad.on) .. (C.pad_found() and "" or ". No controller read yet") .. "." end, act = function() C.toggle_pad() end, adj = function() C.toggle_pad() end },
        { text = function() return "Mod button: " .. modifier_def().name .. ". Hold it together with the buttons below." end, act = function() next_modifier(1) end, adj = next_modifier },
        { text = function() return "Button test." end, act = function()
            menu.capture = { kind = "test", t = os.clock() }
            say("Button test. Press any button and hear its name. It ends when you press nothing for " .. (by_pad() and "5" or "15") .. " seconds.", true)
        end },
        { text = function() return "Say the whole controller layout." end, act = function() say(C.layout_text(), true) end },
    }
    -- 12/22 (forum): only the action and its controller button, no keyboard keys
    for _, c in ipairs(C.COMMANDS) do
        items[#items + 1] = {
            text = function()
                local btn = button_of(c)
                return c.name .. ": " .. (btn and pad_spoken(btn) or "no button") .. "."
            end,
            command = c,
            act = function()
                menu.capture = { kind = "pad", command = c, t = os.clock() }
                say("Press the new button for " .. c.name .. ". You don't need to hold the mod button now. " .. cancel_text(), true)
            end,
        }
    end
    items[#items + 1] = { text = function() return "Put the controller layout back to normal." end, act = function()
        reset_pad_map() C.pad.modifier = "bumpers" save_pad() say("Controller layout is back to normal.", true)
    end }
    return items
end

local function top_items()
    local settings = { text = function() return "Settings." end, sub = settings_items, title = "Settings" }
    local keys = { text = function() return "Keyboard keys: change which key does what." end, sub = key_items, title = "Keyboard keys" }
    local padi = { text = function() return "Controller." end, sub = pad_items, title = "Controller" }
    local close = { text = function() return "Close the menu." end, act = function() C.close_menu() end }
    if menu.by == "pad" then return { settings, padi, close } end
    return { settings, keys, padi,
        { text = function() return "Say all settings." end, act = function() local g = G() if g then g.settings_help() end end },
        close }
end

local function say_item(prefix)
    local lvl = current()
    if not lvl then return end
    local it = lvl.items[lvl.pos]
    local ok, t = pcall(it.text)
    say((prefix or "") .. (ok and t or "?") .. " " .. lvl.pos .. " of " .. #lvl.items, true)
end
local function enter(title, items)
    menu.stack[#menu.stack + 1] = { title = title, items = items, pos = 1 }
end

local CONTROLS_PAD = "Up and down move, left and right change a setting, A chooses, B goes back, Menu closes. "
function C.open_menu(by)
    if C.menu_open then C.close_menu() return end
    menu.by = by or "keys"
    C.menu_open = true
    menu.stack, menu.capture = {}, nil
    menu.was = { [0x70] = true }
    for vk = 0x08, 0xFE do if reframework:is_key_down(vk) then menu.was[vk] = true end end
    enter("Mod menu", top_items())
    if by == "pad" then say_item("Mod menu. " .. CONTROLS_PAD) return end
    say_item("Mod menu. Right and left bracket move, Enter or Backslash chooses, Backspace goes back, " .. key_spoken(current_key(BY_ID.mod_menu)) .. " closes. ")
end
function C.close_menu()
    C.menu_open, menu.capture, menu.stack = false, nil, {}
    for vk = 0x08, 0xFE do if reframework:is_key_down(vk) then C.block[vk] = true end end
    say("Menu closed.", true)
end
local function back()
    if #menu.stack <= 1 then C.close_menu() return end
    menu.stack[#menu.stack] = nil
    say_item()
end
local function move(d)
    local lvl = current()
    lvl.pos = (lvl.pos - 1 + d) % #lvl.items + 1
    say_item()
end
local function choose()
    local lvl = current()
    local it = lvl.items[lvl.pos]
    if it.sub then
        enter(it.title, it.sub())
        say_item(it.title .. ". ")
    elseif it.act then
        local ok, e = pcall(it.act)
        if not ok then log.info("[RE4Access] mod menu: " .. tostring(e)) say("That did not work.", true) end
    end
end

-- 12/29 (forum): left on the controller went back out of the list, right went from the loudest to off.
-- Now left and right only change a setting; right also opens a list; only B goes back.
local function adjust(d)
    local lvl = current()
    local it = lvl.items[lvl.pos]
    if it.adj then
        local ok, e = pcall(it.adj, d)
        if not ok then log.info("[RE4Access] mod menu: " .. tostring(e)) say("That did not work.", true) end
    elseif d > 0 and it.sub then choose()
    else say_item() end
end

-- a key pressed while choosing a key for an action
local function capture_key(code)
    local cap = menu.capture
    local a = cap.action
    if code == VK_BACKSPACE then menu.capture = nil say("Cancelled. " .. a.name .. " stays on " .. key_spoken(current_key(a)) .. ".", true) return end
    if code == VK_SHIFT or code == 0xA0 or code == 0xA1 or code == 0x11 or code == 0xA2 or code == 0xA3 or code == 0x12 or code == 0xA4 or code == 0xA5 or code == 0x5B or code == 0x5C then return end
    if not KEYNAME[code] then say("That key can't be used. Try another, or Backspace to cancel.", true) return end
    if FORBIDDEN[code] then say(key_spoken(code) .. " can't be used: " .. FORBIDDEN[code] .. ". Try another, or Backspace to cancel.", true) return end
    local old = current_key(a)
    local other
    for _, b in ipairs(C.ACTIONS) do if b ~= a and current_key(b) == code then other = b end end
    apply_key(a, code)
    local msg = a.name .. " is now " .. key_spoken(code) .. "."
    if other then apply_key(other, old) msg = msg .. " " .. other.name .. " moved to " .. key_spoken(old) .. "." end
    save_keys()
    menu.capture = nil
    say(msg .. " Spoken hints still name the normal keys.", true)
    log.info("[RE4Access] key changed: " .. a.id .. " = " .. key_spoken(code))
end

local function capture_pad(btn)
    local cap = menu.capture
    local c = cap.command
    cap.t = os.clock()
    if is_modifier_button(btn) then say(pad_spoken(btn) .. " is the mod button. Pick another button, or change the mod button first.", true) return end
    local had
    for b, cid in pairs(C.pad.map) do if cid == c.id and not is_modifier_button(b) then had = b end end
    for b in pairs(PAD_SPOKEN) do if C.pad.map[b] == c.id and b ~= had then C.pad.map[b] = nil end end
    local old = C.pad.map[btn]
    C.pad.map[btn] = c.id
    if had and had ~= btn then C.pad.map[had] = old end
    save_pad()
    menu.capture = nil
    local msg = c.name .. " is now " .. pad_spoken(btn) .. "."
    if old and old ~= c.id and CMD_BY_ID[old] then
        msg = msg .. " " .. CMD_BY_ID[old].name .. (had and had ~= btn and (" moved to " .. pad_spoken(had)) or " has no button now") .. "."
    end
    say(msg, true)
end

function C.layout_text()
    local parts = { "Controller buttons " .. onoff(C.pad.on) .. ". Hold " .. modifier_def().name .. ", then:" }
    for _, b in ipairs({ "DPadUp", "DPadDown", "DPadLeft", "DPadRight", "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "L3", "R3", "View", "Menu", "RSLeft", "RSRight", "RSUp", "RSDown" }) do
        local cid = C.pad.map[b]
        if cid and CMD_BY_ID[cid] and not is_modifier_button(b) then parts[#parts + 1] = pad_spoken(b) .. ", " .. CMD_BY_ID[cid].name .. "." end
    end
    parts[#parts + 1] = "Hold both sticks pressed in for 2 seconds to turn controller buttons on or off."
    return table.concat(parts, " ")
end

function C.toggle_pad()
    C.pad.on = not C.pad.on
    save_pad()
    if C.pad.on then
        -- 12/22: the first real-controller test stopped at "how do I go to the thing I picked?".
        -- Buttons come from the player's own layout. No "press A" here: pad_words would read
        -- that A as the keyboard key and turn it into the left stick.
        local tips = ""
        for _, t in ipairs({ { "walk_there", "walk to the thing you picked" }, { "next_step", "next step" }, { "mod_menu", "mod menu" } }) do
            for b, cid in pairs(C.pad.map) do
                if cid == t[1] and not is_modifier_button(b) then tips = tips .. " " .. pad_spoken(b) .. ": " .. t[2] .. "." break end
            end
        end
        say("Controller buttons on. Hold " .. modifier_def().name .. ", then: Right stick: the lists." .. tips
            .. (C.pad_found() and "" or " No controller read yet: plug it in, or use the button test in the menu."), true)
    else
        say("Controller buttons off.", true)
    end
end

-- ---------------- every frame ----------------
local pw = {}            -- pad buttons down last frame
local sticks_since, sticks_done = nil, false
local function menu_keys()
    if menu.capture and menu.capture.kind == "key" then
        for vk = 0x08, 0xFE do
            local d = reframework:is_key_down(vk)
            if d and not menu.was[vk] then capture_key(vk) end
            menu.was[vk] = d
        end
        return
    end
    local function edge(vk)
        local d = reframework:is_key_down(vk)
        local e = d and not menu.was[vk]
        menu.was[vk] = d
        return e
    end
    local shift = reframework:is_key_down(VK_SHIFT)
    local close_key = current_key(BY_ID.mod_menu)
    if edge(close_key) then C.close_menu() return end
    if menu.capture and menu.capture.kind ~= "key" then
        if edge(VK_BACKSPACE) then menu.capture = nil say("Done.", true) return end
        if menu.capture.kind == "pad" and edge(0x2E) then
            for b, cid in pairs(C.pad.map) do if cid == menu.capture.command.id then C.pad.map[b] = nil end end
            save_pad() say(menu.capture.command.name .. " has no button now.", true) menu.capture = nil
        end
        return
    end
    -- both the English and the Spanish keys in those places work, so a Spanish keyboard
    -- can use the menu before anything is set (12/21). Read every edge first.
    local nx, nx2, pv, pv2 = edge(VK_BRACKET_R), edge(0xBB), edge(VK_BRACKET_L), edge(0xBA)
    local ch, ch2 = edge(VK_BACKSLASH), edge(0xBF)
    -- 12/22: the user pressed Enter on "Close the menu" again and again, nothing happened.
    -- Escape also opens the game's pause menu, so the mod menu must not stay open under it.
    local en, esc = edge(0x0D), edge(0x1B)
    if esc then C.close_menu() return end
    if nx or nx2 then move(1) end
    if pv or pv2 then move(-1) end
    if en or ((ch or ch2) and not shift) then choose() end
    if not C.menu_open then return end
    if edge(VK_BACKSPACE) then back() end
    if edge(VK_Y) then RE4Access.repeat_last() end
end

-- What the pad does in the game (Xbox names), as the keys the mod watches.
local GAME_KEYS = { { "LT", 0x4C }, { "RT", 0x4B }, { "A", 0x46 }, { "B", 0x45 }, { "X", 0x52 }, { "LB", 0x20 },
    { "R3", 0xA2 }, { "R3", 0x11 } }   -- 1/1/2027: command Ashley (Left Control) was never noticed on the controller
local function pad_game_keys(d)
    local k = {}
    if not hid.mod_held and not C.menu_open then
        for _, g in ipairs(GAME_KEYS) do if d[g[1]] and not hid.kept[g[1]] then k[g[2]] = true end end
    end
    if not C.menu_open then
        if hid.ly > 0.5 then k[0x57] = true elseif hid.ly < -0.5 then k[0x53] = true end
        if hid.lx > 0.5 then k[0x44] = true elseif hid.lx < -0.5 then k[0x41] = true end
    end
    C.pad_key = k
end
local rep = { b = nil, at = 0 }   -- a held direction repeats
local side = nil                  -- a stick pushed left or right: once per push
local function stick_side(d)
    local v
    if math.abs(hid.lx) > 0.7 and math.abs(hid.ly) < 0.5 then v = hid.lx > 0 and 1 or -1
    elseif d.RSRight then v = 1 elseif d.RSLeft then v = -1 end
    if v then local new = side == nil side = v return new and v or nil end
    if math.abs(hid.lx) < 0.35 then side = nil end
end
local function menu_dir(d)
    if d.DPadDown or d.RSDown or hid.ly < -0.6 then return "down" end
    if d.DPadUp or d.RSUp or hid.ly > 0.6 then return "up" end
end
local function pad_frame(now)
    local mask = read_buttons()
    local d = down_set(mask)
    local news = {}
    for b in pairs(d) do if not pw[b] then news[#news + 1] = b end end
    pw = d
    if not mask then C.pad_key = {} return end
    pad_game_keys(d)
    if #news > 0 or math.abs(hid.lx) + math.abs(hid.ly) > 0.6 then C.last_input = "pad" end
    -- both sticks held 2 s: controller buttons on/off (works even when off)
    if d.L3 and d.R3 then
        sticks_since = sticks_since or now
        if not sticks_done and now - sticks_since >= 2 then sticks_done = true C.toggle_pad() end
    else
        sticks_since, sticks_done = nil, false
    end
    -- a controller in use, the mod's buttons never set up: say how, once
    if #news > 0 and not C.pad.on and not C.pad.known and not C.pad_hint then
        C.pad_hint = true
        say("Controller found. To use the mod with it, press both sticks in and hold them for 2 seconds.", false)
    end
    local cap = menu.capture
    if C.menu_open then
        -- the open menu owns the whole controller, nothing needs to be held (12/22, forum)
        if #news > 0 then menu.by = "pad" end
        if cap and cap.kind == "test" then
            for _, b in ipairs(news) do say(pad_spoken(b), true) cap.t = now end
            return
        end
        if cap then rep.wait = true end
        if cap and cap.kind == "pad" then if news[1] then capture_pad(news[1]) end return end
        if cap then return end
        local lr = stick_side(d)
        local dir = menu_dir(d)
        if rep.wait and dir == nil and not d.DPadLeft and not d.DPadRight and side == nil then rep.wait = nil end
        if lr and not rep.wait then adjust(lr) return end
        -- the direction just chosen for a command must not also move the menu
        if rep.wait then if dir then dir = nil else rep.wait = nil end end
        if dir ~= rep.b then
            rep.b, rep.at = dir, now + 0.5
            if dir then move(dir == "down" and 1 or -1) end
        elseif dir and now >= rep.at then
            rep.at = now + 0.25
            move(dir == "down" and 1 or -1)
        end
        for _, b in ipairs(news) do
            if not C.menu_open or menu.capture then break end
            if b == "A" then choose()
            elseif b == "DPadRight" then adjust(1)
            elseif b == "DPadLeft" then adjust(-1)
            elseif b == "B" then back()
            elseif b == "Menu" then C.close_menu()
            elseif b == "Y" then RE4Access.repeat_last()
            elseif b == "X" then
                local it = current() and current().items[current().pos]
                if it and it.command then
                    for k, cid in pairs(C.pad.map) do if cid == it.command.id then C.pad.map[k] = nil end end
                    save_pad() say(it.command.name .. " has no button now.", true)
                end
            end
        end
        return
    end
    rep.b = "wait"
    if not C.pad.on or not hid.mod_held then hid.rs_at = nil return end
    for _, b in ipairs(news) do
        if not is_modifier_button(b) then
            local c = CMD_BY_ID[C.pad.map[b] or ""]
            if c then
                if c.id == "mod_menu" then C.open_menu("pad") return end
                press_action(BY_ID[c.act], c.shift)
            end
            hid.rs_at = b:sub(1, 2) == "RS" and now + 0.6 or nil
        end
    end
    -- right stick held: keeps stepping through the list
    if hid.rs and hid.rs_at and now >= hid.rs_at then
        hid.rs_at = now + 0.45
        local c = CMD_BY_ID[C.pad.map[hid.rs] or ""]
        if c then press_action(BY_ID[c.act], c.shift) end
    end
end

local app_t = sdk.find_type_definition("via.Application")
local function has_focus()
    local ok, v = pcall(function() return sdk.call_native_func(sdk.get_native_singleton("via.Application"), app_t, "get_HasFocus") end)
    return ok and v
end
re.on_frame(function()
    if RE4Access.controls ~= C then return end
    if not has_focus() then
        C.virt, pw, C.pad_key = {}, {}, {}
        -- 12/22: after Alt+Tab the game is paused and Enter belongs to its own menu
        if C.menu_open then C.menu_open, menu.capture, menu.stack = false, nil, {} log.info("[RE4Access] mod menu closed, game not in front") end
        return
    end
    for vk, n in pairs(C.virt) do if n <= 1 then C.virt[vk] = nil else C.virt[vk] = n - 1 end end
    local now = os.clock()
    local okp, ep = pcall(pad_frame, now)
    if not okp and not pad.err_logged then pad.err_logged = true log.info("[RE4Access] pad error: " .. tostring(ep)) end
    pcall(C.watch_keyboard)
    if C.menu_open then
        local cap = menu.capture
        if cap and cap.kind == "test" and now - cap.t > (menu.by == "pad" and 5 or 15) then menu.capture = nil say("Button test ended.", true) end
        if cap and cap.kind == "pad" and menu.by == "pad" and now - cap.t > 8 then menu.capture = nil say("Cancelled.", true) end
        local ok, e = pcall(menu_keys)
        if not ok then log.info("[RE4Access] menu keys: " .. tostring(e)) end
    end
end)

-- ---------------- controller words in spoken hints ----------------
-- 12/22 (forum): a player with a controller heard "Hold W", "Press F", "Hold L and press K".
-- While the controller is what was used last, those keys are said as controller buttons
-- (the game's own layout, each button checked live). The mod's keys (N, Backslash ...) become
-- "the mod button and D-pad up", from the player's own layout.
local GAME_WORDS = {
    W = "the left stick forward", S = "the left stick back", A = "the left stick left", D = "the left stick right",
    F = "A", E = "B", R = "X", K = "RT", L = "LT", Space = "LB", Tab = "Y", Enter = "A", Escape = "B", M = "View", Q = "LB",
}
local SPOKEN_KEYS = { Backslash = 0xDC, Comma = 0xBC, Semicolon = 0xBA, Quote = 0xDE, Period = 0xBE, Slash = 0xBF, Equals = 0xBB, Minus = 0xBD }
local function mod_words(token)
    local shift, name = token:match("^(Shift%+)(.+)$")
    name = name or token
    local code = SPOKEN_KEYS[name] or KEYCODE[name:upper()]
    if not code then return nil end
    for _, a in ipairs(C.ACTIONS) do
        if current_key(a) == code then
            for b, cid in pairs(C.pad.map) do
                local c = CMD_BY_ID[cid]
                if c and c.act == a.id and (c.shift and true or false) == (shift ~= nil) then
                    return "the mod button and " .. pad_spoken(b)
                end
            end
            return nil
        end
    end
end
-- walking to the Merchant or a typewriter has no button in the normal layout: the lists always work
function C.pad_go_words(both)
    local function btn(id) for b, cid in pairs(C.pad.map) do if cid == id and not is_modifier_button(b) then return "the mod button and " .. pad_spoken(b) end end end
    local m, t = btn("merchant"), btn("typewriter")
    if C.pad.on and m and (t or not both) then return "\1" .. m .. "\2 walks you to the Merchant" .. (both and ", \1" .. t .. "\2 to the typewriter" or "") end
    return "You find " .. (both and "both" or "them") .. " in the lists, under People and places"
end
local VERBS = { "[Pp]ress", "PRESS", "[Hh]old", "HOLD", "[Hh]olding", "[Tt]ap", "[Tt]apping", "[Ll]et go of", "with", "[Uu]se" }
function C.pad_words(text)
    if C.last_input ~= "pad" or C.menu_open and menu.by ~= "pad" or type(text) ~= "string" then return text end
    if RE4Access.lang and RE4Access.lang.loaded then return text end
    local function word(tok, verb)
        if tok == "I" and verb and verb:find("[Pp]ress$") then return "Y" end   -- the case; elsewhere "I" is the mod speaking
        if GAME_WORDS[tok] then return GAME_WORDS[tok] end
        if tok == "brackets" and C.pad.on then return "the mod button and the right stick" end
        return C.pad.on and mod_words(tok) or nil
    end
    -- 12/26 (forum): key pairs and keys named without a verb. \1 \2 mark words that are done,
    -- so a button "A" is not read again as the keyboard key A.
    local named_mod_key = false
    -- 12/27: a player had LB as the mod button and was told to use the knife with LB
    if C.pad.on and C.pad.modifier == "LB" and text:find("Use the knife: hold Space and press K%.") then
        text = text:gsub("Use the knife: hold Space and press K%.", "The knife is off, because LB is your mod button. Change the mod button in the mod menu, under Controller.")
    end
    if not C.pad.on then
        for _, k in ipairs({ "N", "Backslash", "Comma", "Semicolon", "Shift%+Backslash", "brackets" }) do
            if text:find("[Pp]ress " .. k .. "%f[^%a]") or text:find("with the " .. k .. "%f[^%a]") then named_mod_key = true end
        end
    end
    -- 12/29: found by running every sentence of the mod through here (tools/release/padwords_sweep.py)
    text = text:gsub("Shift F2 walks you to the Merchant, Shift F3 to the typewriter", function() return C.pad_go_words(true) end)
        :gsub("Shift F2 walks you to the Merchant", function() return C.pad_go_words(false) end)
    -- 1/1/2027 (friend's log): at the Merchant "A one less; A on an unmarked item marks all" was read as the
    -- A button, which SELLS when held. He tried for minutes.
    text = text:gsub("D marks one more to sell, A one less; A on an unmarked item marks all of it, D on a fully marked item unmarks it%.",
        "Right on the left stick marks one more to sell, left one less. Left on an unmarked item marks all of it, right on a fully marked item unmarks it.")
    if not (C.pad.on and mod_words("Equals")) then text = text:gsub("%s*Press Equals any time to hear your money%.", "") end
    for _, r in ipairs({
        { "Sprint now: hold Shift and W%.", "Sprint now: hold the left stick forward, and click it in as soon as Leon moves." },
        { "([Hh]old) W and Shift%f[%A]", "%1 the left stick forward and click it in" },
        { "([Hh]olding) Shift and W%f[%A]", "%1 the left stick forward" },
        { "([Pp]ress) Left Control ONCE", "%1 the right stick in ONCE" }, { "([Pp]ress) Left Control", "%1 the right stick in" },
        { "[Hh]old Left Control", "hold the right stick pressed in" }, { "with Left Control", "with a click of the right stick" }, { "Left Control once", "Click the right stick once" },
        { "[Cc]lick the right mouse button", "Press \1B\2" }, { "[Pp]ress the right mouse button, then W to move up to Yes, then Enter", "Press \1B\2, then left stick up to Yes, then \1A\2" },
        { "Press Right arrow, then F", "Press right on the D-pad, then A" }, { "Press Left arrow, then F", "Press left on the D-pad, then A" }, { "Press Up arrow, then F", "Press up on the D-pad, then A" }, { "Press Down arrow, then F", "Press down on the D-pad, then A" },
        { "yourself with the arrow keys", "yourself with the right stick" }, { "with the arrow keys", "with the D-pad" }, { "with the arrows", "with the D-pad" },
        { "Up and Down Arrow move", "D-pad up and down move" }, { "W A S D move", "The left stick moves" },
        { "W goes forward, S backs up, A and D steer", "The left stick steers: forward to go, back to back up" },
        { "D goes to the next ring, A back", "the left stick right goes to the next ring, left goes back" },
        { "hold W and D together", "hold the left stick forward and right" }, { "hold W and A together", "hold the left stick forward and left" },
        { "hold S and D together", "hold the left stick back and right" }, { "hold S and A together", "hold the left stick back and left" },
        { "A flips it", "the left stick left flips it" }, { "then A to flip", "then the left stick left to flip" }, { "press E and F again", "press \1RB\2 and \1A\2 again" },
        { "Q once", "\1LB\2 once" }, { "Space when I say", "\1LB\2 when I say" },
        { "Enter opens it", "\1A\2 opens it" }, { "Enter reads", "\1A\2 reads" }, { "Enter to keep", "\1A\2 to keep" }, { "Enter then Combine", "\1A\2 then Combine" }, { ", Enter%.", ", \1A\2." },
        { "F10 look around, F11 exits%. F9 turns it off%.", "Look around and Next exit have no button yet: choose one in the mod menu, under Controller. Settings turns it off." },
        { "F9 turns it off", "The mod menu turns it off, under Settings" },
        { "Press Shift%+F1", "On the keyboard, press Shift+F1" },
        { "press Space, then Space on Use", "press \1A\2, then \1A\2 on Use" },
        { "[Rr]un with Shift and W%f[%A]", "run with the left stick clicked in" },
        { "([Hh]old) Shift and W%f[%A]", "%1 the left stick forward and click it in" },
        -- 12/27 (Discord log): "Thrown! Run sideways now, hold Shift.", "Evade! E", "Enter saves here"
        { "([Hh]old) Shift and A or D%f[%A]", "%1 the left stick left or right and click it in" },
        { "([Hh]old) Shift to run", "click the left stick in to run" }, { "NOT hold Shift%f[^%a%+]", "NOT click the left stick in" },
        { "[Hh]old Shift%f[^%a%+]", "click the left stick in" },
        { "Evade! E$", "Evade! \1B\2" }, { "Enter saves", "\1A\2 saves" },
        { "%f[%w]A and D%f[%W]", "left and right on the left stick" }, { "%f[%w]W and S%f[%W]", "up and down on the left stick" },
        { "%f[%w]Q and E%f[%W]", "\1LB and RB\2" }, { "%f[%w]L and K%f[%W]", "\1LT and RT\2" }, { "Space and K%f[%W]", "\1LB and RT\2" },
        { "once and W once", "once and up once" },
        { "then Enter%f[%W]", "then \1A\2" }, { "Enter puts", "\1A\2 puts" },
        { "F again%f[%W]", "\1A\2 again" }, { "then F to ", "then \1A\2 to " }, { "or F takes ", "or \1A\2 takes " },
        { "Escape goes back", "\1B\2 goes back" }, { "Escape cancels", "\1B\2 cancels" },
        { "Space turns you", "\1LB\2 turns you" }, { "Grabbed! Space$", "Grabbed! \1LB\2" },
        { "Where L aims", "Where \1LT\2 aims" }, { "Keep L held", "Keep \1LT\2 held" }, { "Lean A%f[%A]", "Lean left" }, { "Lean D%f[%A]", "Lean right" }, { "hold that key until", "hold the left stick that way until" },
        { "Left and Right arrows turn it", "The right stick turns it, left and right" }, { "Tap Up and Down arrows to raise and lower it", "Push it up and down to raise and lower it" },
        { "Left and Right arrows turn%. Tap Up and Down%.", "The right stick turns and raises it." },
        { "Arrows move, F picks up and puts down, Q turns", "The left stick moves, \1A\2 picks up and puts down, \1LB\2 turns" },
        { "W goes forward, left and right on the left stick steer", "The left stick goes forward and steers" },
        { "%f[%w]S stops it", "The left stick back stops it" }, { "^W, A, S, D$", "Left stick" },
        -- 12/29 live with the controller: "Lunge ahead right, A" (there A picks things up), "40, wrong way, D"
        { "^(Lunge.-), A or D%f[%W]", "%1, stick left or right" }, { "^(Lunge.-), A%f[%W]", "%1, stick left" }, { "^(Lunge.-), D%f[%W]", "%1, stick right" }, { "^(Lunge.-), W%f[%W]", "%1, stick forward" },
        { "Dodge: A or D%f[%W]", "Dodge: stick left or right" }, { "Dodge: A%f[%W]", "Dodge: stick left" }, { "Dodge: D%f[%W]", "Dodge: stick right" }, { "Dodge: W%f[%W]", "Dodge: stick forward" },
        { "wrong way, A%f[%W]", "wrong way, stick left" }, { "wrong way, D%f[%W]", "wrong way, stick right" },
        { "press the key I name", "do what I name" },
        -- 12/31: already the controller's A, was said as "the left stick left"
        { "([Pp]ress) A to go on", "%1 \1A\2 to go on" },
        -- the Steam window: keyboard keys, Tab is no controller button here
        { "Shift and Tab together", "\1Shift and Tab\2 together on the keyboard" },
        { "Shift and A or D%f[%A]", "the left stick left or right, clicked in" }, { "Shift and W%f[%A]", "the left stick forward, clicked in" },
    }) do text = text:gsub(r[1], r[2]) end
    text = " " .. text
    for _, v in ipairs(VERBS) do
        text = text:gsub("(%A" .. v .. ") ([%a%+]+)%f[^%a%+%-]", function(verb, tok)
            local w = word(tok, verb)
            return w and (verb .. " \1" .. w .. "\2") or nil
        end)
    end
    -- "tap A or D", "W and A": the second key of a pair
    for _ = 1, 3 do
        text = text:gsub("\2 (%l+) ([%a%+]+)%f[^%a%+%-]", function(j, tok)
            if j ~= "or" and j ~= "and" and j ~= "then" then return nil end
            local w = word(tok)
            return w and ("\2 " .. j .. " \1" .. w .. "\2") or nil
        end)
    end
    text = text:gsub("[\1\2]", ""):sub(2)
    -- F, K and L standing alone are always the game's keys here (not "F sound", a setting's name)
    text = text:gsub("%f[%w]F sound", "A sound"):gsub("an F spot", "an A spot"):gsub("then K%f[%W]", "then RT"):gsub("%f[%w]K does", "RT does"):gsub("%f[%w]L does", "LT does")
    for _, w in ipairs({ "If F ", "if F ", "no F ", "second F ", "than F ", "that F ", "or F ", "and F ", "then F ", ": F to " }) do text = text:gsub((w:sub(1, 1) == ":" and "" or "%f[%a]") .. w, (w:gsub("F", "A"))) end
    text = text:gsub("then F([%.,])", "then A%1"):gsub("([%.!?] )F ([jpt]%l+)", "%1A %2")
    -- 12/24 (NVDA + controller log): F and mod keys named without a verb in front
    for _, r in ipairs({
        { "%f[%w]F ready", "A ready" }, { "F spot (%d+ meters?) ahead", "The place to press A is %1 ahead" },
        { "No F yet", "No A prompt yet" }, { "No F here", "Nothing to press A for here" },
        { "%f[%w]F is on the ", "The A button is on the " }, { "%f[%w]F stays on the ", "The A button stays on the " },
        { "%f[%w]F is for the ", "The A button is for the " },
    }) do text = text:gsub(r[1], r[2]) end
    if C.pad.on then
        text = text:gsub("Shift[%+ ](%a+)", function(k) return mod_words("Shift+" .. k) end)
        text = text:gsub("Shift%+O ", "Map summary (give it a button in the mod menu, under Controller) ")
        for _, r in ipairs({ { "([%.;] )(N) (leads)" }, { "([%.;] )(N) (walks)" }, { "([%.;] )(N) (says)" }, { "([%.;] )(J) (tells)" } }) do
            text = text:gsub(r[1], function(a, k, v) local w = mod_words(k) return w and a .. w .. " " .. v or nil end)
        end
        for _, k in ipairs({ "Backslash", "Semicolon", "Comma" }) do
            text = text:gsub("%f[%a]" .. k .. "%f[%A]", function() return mod_words(k) end)
        end
        for b, cid in pairs(C.pad.map) do
            if cid == "what_now" then text = text:gsub("[Qq]uestion mark", "the mod button and " .. pad_spoken(b)) break end
        end
        text = text:gsub("^the mod button", "The mod button"):gsub("%. the mod button", ". The mod button")
    end
    -- 12/29 last net: a lone F, K, W or N that no rule caught ("Ready. K.", "K fires", "Then N."). Not in the
    -- sentences about the game's own keyboard keys, and not "Building F".
    if not text:find("Key Bindings", 1, true) then
        text = text:gsub("Building ([FKWN])%f[%W]", "Building \1%1")
            :gsub("([^%w\1'%-])F%f[^%w%-']", "%1A"):gsub("^F%f[^%w%-']", "A")
            :gsub("([^%w\1'%-])K%f[^%w%-']", "%1RT"):gsub("^K%f[^%w%-']", "RT")
            :gsub("([^%w\1'%-])W%f[^%w%-']", "%1left stick forward")
        local n = C.pad.on and mod_words("N")
        if n then text = text:gsub("([^%w\1'%-])N%f[^%w%-']", function(a) return a .. n end) end
        text = text:gsub("\1", "")
    end
    text = text:gsub("([Ll]et go of the left stick) %l+", "%1")
    text = text:gsub("([%.!%?:] )click the ", function(a) return (a == ": " and a .. "click the " or a .. "Click the ") end):gsub("^click the ", "Click the ")
    text = text:gsub("the left stick left or the left stick right", "the left stick left or right")
        :gsub("the left stick (%l+) and the left stick (%l+) together", "the left stick %1 and %2")
    -- the hint named a key of the mod, but the mod's controller buttons are off: say once how to turn them on
    local G = RE4Access.game
    if named_mod_key and not C.pad_off_hint and not (G and G.in_fight and select(2, pcall(G.in_fight)) == true) then
        C.pad_off_hint = true
        text = text .. " To do this with the controller, first press both sticks in and hold them for 2 seconds."
    end
    return text
end
local KEYBOARD_WATCH = { 0x57, 0x41, 0x53, 0x44, 0x46, 0x45, 0x4B, 0x4C, 0x20, 0x09, 0x0D, 0x1B, 0x70 }
function C.watch_keyboard()
    if C.last_input ~= "pad" then return end
    for _, vk in ipairs(KEYBOARD_WATCH) do if reframework:is_key_down(vk) then C.last_input = "keyboard" return end end
    for _, a in ipairs(C.ACTIONS) do if reframework:is_key_down(current_key(a)) then C.last_input = "keyboard" return end end
end

-- start: the other modules are loaded before this one
pcall(load_keys)
pcall(load_pad)
log.info("[RE4Access] controls loaded, controller " .. (C.pad.on and "on" or "off") .. ", mod button " .. C.pad.modifier)

RE4Access.controls = C
return C
