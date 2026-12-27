-- RE4 Access: F sound (0.35.2, 12/23/2026; asked for on the forum: W and Shift cut off
-- NVDA's speech, so "press F" was never heard and Leon ran past the item). OFF by default.
--
-- A short rising ding the moment the game itself offers F (also while a route runs, where
-- "F ready" is not spoken). While it is on, every route to something that needs F also
-- plays the two bell notes 3.5 m before it, not only story routes.

local S = {}
local SET = "REAccess_fsound_set.txt"
S.on = (fs.read(SET) or ""):find("on", 1, true) ~= nil

local was, off_at, played = false, -10, -10
-- called every frame from update_prompt in game.lua; on = the game offers F now
function S.update(on, now)
    if on and not was and S.on and now - off_at > 0.4 and now - played > 0.8 and not RE4Access.game.halted() then
        played = now
        RE4Access.sound("fready")
        log.info("[RE4Access] F sound")
    end
    if was and not on then off_at = now end
    was = on
end

function S.toggle()
    S.on = not S.on
    pcall(fs.write, SET, S.on and "on" or "off")
    if S.on then RE4Access.sound("fready") end
    RE4Access.speak(S.on and "F sound on. Two bell notes: slow down, an F spot is close. A short rising ding: press F now." or "F sound off.", true)
end

RE4Access.fsound = S
return S
