-- RE4 Access: wall sound (1/2/2027; asked for on the forum by Weston: he wants to walk round the
-- things in his way himself instead of being led). OFF by default.
--
-- A soft wind in the left or right ear: a wall or object on that side, within 1.5 m.
-- A low pulsing hum in the middle: something in front of Leon, within 3 m. Louder = closer.
-- It stops where the way is open. The plugin plays it (REAccess_walls.txt, 10 times a second), on its
-- own channel, so the direction sound can run at the same time.
-- The rays use the filter of Leon's own walking body (R.cast_cfg): they hit what stops him.
-- NOT covered: enemies, drops and ledges going down.

local W = {}
local FILE, SET = "REAccess_walls.txt", "REAccess_wallsound_set.txt"
local LEVELS, VOL = { "off", "quiet", "medium", "loud" }, { quiet = 0.25, medium = 0.5, loud = 1.0 }
W.FRONT, W.SIDE, W.REST = 3.0, 1.5, 4.0   -- meters, meters, seconds it goes on after the last step or turn
W.level = (fs.read(SET) or ""):match("%a+") or "off"
if W.level ~= "off" and not VOL[W.level] then W.level = "off" end

function W.next_level(d)
    local i = 1
    for k, v in ipairs(LEVELS) do if v == W.level then i = k end end
    if d then i = math.max(1, math.min(#LEVELS, i + d)) else i = i % #LEVELS + 1 end
    W.level = LEVELS[i]
    pcall(fs.write, SET, W.level)
    RE4Access.speak(W.level == "off" and "Wall sound off." or "Wall sound " .. W.level
        .. ". Wind in one ear: a wall or object on that side. A pulsing hum in the middle: something is in front of you. Louder means closer. No sound means the way is open.", true)
end

-- distance to the first thing that stops Leon from pos towards heading h (degrees), or nil
function W.probe(pos, h, range)
    local R = RE4Access.route
    local s, c = math.sin(math.rad(h)), math.cos(math.rad(h))
    local function nearest(slope)
        local best
        -- knee height in the middle and 0.2 m to each side (Leon's width), chest in the middle
        for _, r in ipairs({ { 0.55, 0 }, { 0.55, 0.2 }, { 0.55, -0.2 }, { 1.35, 0 } }) do
            local x, y, z = pos.x + c * r[2], pos.y + r[1], pos.z - s * r[2]
            local hit = R.cast(x, y, z, x + s * range, y + slope * range, z + c * range)
            if hit then
                local d = math.sqrt((hit.x - x) ^ 2 + (hit.z - z) ^ 2)
                if not best or d < best then best = d end
            end
        end
        return best
    end
    local d = nearest(0)
    if not d or d < 0.5 then return d end
    -- stairs and slopes going up: the ground already rises before the hit. Look again along the slope.
    local k = d - 0.25
    local g = R.cast(pos.x + s * k, pos.y + 1.0, pos.z + c * k, pos.x + s * k, pos.y - 1.0, pos.z + c * k)
    local up = g and g.y - pos.y or 0
    if up > 0.12 then return nearest(math.min(1.2, up / k)) end
    return d
end
local function gain(d, range)
    if not d or d >= range then return 0 end
    return 0.08 + 0.92 * math.min(1, (range - d) / (range - 0.4)) ^ 1.5
end

local at, last, moved, logged = 0, nil, -100, -100
local function tick(now)
    local G, R, C = RE4Access.game, RE4Access.route, RE4Access.controls
    if not G or not R or G.state_text ~= "In control" or G.is_dead or G.in_boat or C and C.menu_open then return end
    if G.halted() or not G.has_focus() or G.aim_held() or RE4Access.menu and RE4Access.menu.item_picture then return end
    local pos, f = G.player_pos(), G.facing()
    if not pos or not f then return end
    local keys = false
    for _, vk in ipairs({ 0x57, 0x41, 0x53, 0x44 }) do keys = keys or RE4Access.is_down(vk) end
    if keys or not last or math.abs(pos.x - last.x) + math.abs(pos.z - last.z) > 0.03 or math.abs((f - last.f + 540) % 360 - 180) > 1.5 then
        moved = now
        last = { x = pos.x, z = pos.z, f = f }
    end
    if now - moved > W.REST then return end
    if G.on_ladder(pos) then return end
    -- headings grow to the LEFT here (see relative() in game.lua)
    local l, a, r = W.probe(pos, f + 90, W.SIDE), W.probe(pos, f, W.FRONT), W.probe(pos, f - 90, W.SIDE)
    fs.write(FILE, string.format("%.2f %.2f %.2f %.2f WALL\n", gain(l, W.SIDE), gain(a, W.FRONT), gain(r, W.SIDE), VOL[W.level]))
    if now - logged > 10 then
        logged = now
        log.info(string.format("[RE4Access] wall sound: left %s, front %s, right %s", tostring(l), tostring(a), tostring(r)))
    end
end
re.on_frame(function()
    if RE4Access.walls ~= W or W.level == "off" then return end
    local now = os.clock()
    if now - at < 0.1 then return end
    at = now
    local ok, e = pcall(tick, now)
    if not ok and now - (W.err_at or -100) > 30 then W.err_at = now log.info("[RE4Access] wall sound: " .. tostring(e)) end
end)

RE4Access.walls = W
return W
