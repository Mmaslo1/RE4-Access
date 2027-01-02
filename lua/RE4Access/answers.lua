-- RE4 Access: "Puzzle answers" on or off (1/2/2027, user: players who want to work the puzzles out by themselves must
-- be able to, "like a sighted player would have"; decided 12/30). ON by default = as before.
-- OFF: the mod says the keys and what there is to SEE: pictures, marks, positions, degrees. Never what is right,
-- never the next move, and Backslash solves nothing. N still leads to the puzzle.
-- Kept in both settings, because they can't be done without it: the crystal ball and the electric locks
-- (seeing them is the whole puzzle). The gongs too: which animals are on the gate is what the gate shows.
-- The pictures were described from screenshots of the game, 1/2/2027.
local A = {}
local FILE = "REAccess_answers.txt"
A.on = (fs.read(FILE) or ""):find("off", 1, true) == nil

function A.toggle()
    A.on = not A.on
    pcall(fs.write, FILE, A.on and "on" or "off")
    RE4Access.speak(A.on and "Puzzle answers on. I tell you how to solve the puzzles, and Backslash can solve some of them for you."
        or "Puzzle answers off. I only say what there is to see and which keys to use. You solve the puzzles yourself. The crystal ball and the electric locks keep their help.", true)
end
A.NOT_NOW = "Puzzle answers are off, so Backslash does not solve this. You can turn them on in the mod menu, Settings."

-- ---- Chapter 8, stone table. side true / false = the game's <IsFace>
A.STONE = {
    [0] = { [true] = "a red helmet in a hexagon", [false] = "a blue suit of armor in a square" },
    [1] = { [true] = "a blue suit of armor in a hexagon", [false] = "a red helmet in a square" },
    [2] = { [true] = "a red shield in a hexagon", [false] = "a blue sword in a square" },
    [3] = { [true] = "a blue sword in a hexagon", [false] = "a red shield in a square" },
}
A.MARK = {   -- beside each place, worn
    [0] = "a red helmet. Its frame is worn away, only a short straight line above and below is left",
    [1] = "red, a square frame with a worn shield in it",
    [2] = "blue, almost worn away. Only a short straight line above and below is left, no picture",
    [3] = "a blue hexagon. The picture in it is worn away",
}
local PLACE = { [0] = "Left", [1] = "Top", [2] = "Right", [3] = "Bottom" }
local function stone(S, i) return S.book[i].name .. ", " .. A.STONE[i][S.book[i].face] end
function A.table_marks()
    return "Worn marks on the wall. Top: " .. A.MARK[1] .. ". Left: " .. A.MARK[0] .. ". Right: " .. A.MARK[2] .. ". Bottom: " .. A.MARK[3] .. "."
end
function A.table_intro()
    return "Stone table. 4 places, top, left, right and bottom, and 4 stones with a picture on both sides. Next to each place is a worn mark on the wall. Choose a place with the arrows. Press F to pick a stone up or put it down. Press Q to turn the stone in your hand over. Press N to hear the marks."
end
function A.table_say(S, moved)
    local here = S.slot[S.cursor]
    local w = ""
    if S.held and not moved then w = "You hold " .. stone(S, S.held) .. ". " end
    if PLACE[S.cursor] then w = w .. PLACE[S.cursor] .. ": " .. (here and stone(S, here) or "empty") .. "." end
    return w
end

-- ---- Chapter 4, symbol buttons. 1 = top, then clockwise
A.SYMBOL = {
    "top: two small rings with horns, one high on the right, one low on the left",
    "top right: a wide bow with its ends bent down, and below it a split flame",
    "right: two small rings with horns, one on top of the other",
    "bottom right: three small rings with horns, meeting in the middle",
    "bottom: two small rings with horns side by side, the left one upside down",
    "bottom left: three wavy lines, one above the other",
    "left: a wide bow like a flying bird, and below it a small arch between two dots",
    "top left: two curved shapes, each with a dot, one up on the right, one down on the left",
}
function A.symbol(i) return "Symbol " .. (i + 1) .. ", " .. (A.SYMBOL[i + 1] or "") .. "." end
-- the yellow marks painted in that cave (what a sighted player finds on the rock and the planks)
function A.symbol_marks(list)
    local w = {}
    for _, a in ipairs(list) do w[#w + 1] = (A.SYMBOL[a + 1] or ""):gsub("^[^:]*: ", "") end
    return "Yellow marks are painted in this cave. They show: " .. table.concat(w, "; ") .. "."
end
A.SYMBOL_HOW = "Right and left bracket read the symbols to you, Backslash pushes the one you heard last. Press N to hear the yellow marks painted in this cave."

-- ---- Chapter 2, picture lock on the closet. The six pictures in the order of the ring: pig, crop, cow, baby, bird, cup.
-- Which way the game counts them is worked out from the lock itself; if it does not fit, only numbers are said.
local RING = { [0] = "a pig", "ears of grain", "a cow with horns", "a baby", "a bird", "a cup" }
function A.dial_picture(blocks, idx)
    local ok, w = pcall(function()
        local crop, pig, baby = blocks[1]:get_field("_Correct"), blocks[2]:get_field("_Correct"), blocks[3]:get_field("_Correct")
        local st = (crop - pig) % 6
        if st ~= 1 and st ~= 5 or (baby - crop) % 6 ~= (2 * st) % 6 then return nil end
        return RING[st == 1 and (idx - pig) % 6 or (pig - idx) % 6]
    end)
    return ok and w or nil
end

-- ---- Chapter 7, the four paintings, by the sword the game wants there
A.PAINTING = {
    [119262400] = "A young knight stands to attention, a sword point down between his legs",
    [119260800] = "A knight kneels, and a king makes him a knight with a sword",
    [119278400] = "A battle: a knight kills another knight",
    [119280000] = "The grave of a knight",
}

-- ---- Chapter 9, Ashley's lanterns. 0 = full moon, 1 = star, 2 = crescent moon
A.LANTERN = { [0] = "the lantern with the full moon", "the lantern with the star", "the lantern with the crescent moon" }
A.WALL = { [0] = "a full moon", "a star", "a crescent moon" }

-- ---- sentences elsewhere that name an answer
local SWAP = {
    { "Set the rings to crop, pig, baby%.", "The clue is in the Iluminados document upstairs." },
    { "Make the rings say crop, pig, baby, then press F%.", "Set the right pictures, then press F. The clue is in the Iluminados document upstairs." },
    { "Set crop, pig, baby, then press F%.", "Set the right pictures, then press F." },
    { ": the farmer's crop, the swineherd's pig, the grandam's babe%.", "." },
    { "Press F to read the note, then close it%. The time is 11:04%.", "Press F to read the note, then close it. It tells you the time." },
    { "Set this clock to 11:04", "Set this clock to the time in the note" },
    { "[Ss]et it to 11:04", "set it to the time in the note" },
    { ",? ?[Tt]hen press Backslash%. I push the right symbols for you%.", "." },
    { "%.%.", "." },
}
function A.words(text)
    if A.on or type(text) ~= "string" then return text end
    if not (text:find("crop", 1, true) or text:find("11:04", 1, true) or text:find("right symbols", 1, true)) then return text end
    for _, r in ipairs(SWAP) do text = text:gsub(r[1], r[2]) end
    return text
end

RE4Access.answers = A
return A
