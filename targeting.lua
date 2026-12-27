--[[
SeggsyTime targeting: picks the next mob in Sheol A/B/C.

Groups: NMs of the current Sheol, Agon mobs, and everything else you farm (names matching your
keywords, e.g. "nostos"; no keywords = any monster except pets). The order of the groups is
yours to choose (6 orders). Inside a group: NMs and Agon -> the closest; others -> high HP and
close, with a bonus for the same name as your last target (so a party splits a pull cleanly).
Skipped: mobs that just used Invincible / Perfect Dodge (for 30 seconds), names on your ignore
list, anything out of range or too far above/below you.
]]

local T = {}

T.ORDERS = {
	{'nm', 'agon', 'other', label = 'NM > Agon > Others'},
	{'other', 'agon', 'nm', label = 'Others > Agon > NM'},
	{'agon', 'nm', 'other', label = 'Agon > NM > Others'},
	{'agon', 'other', 'nm', label = 'Agon > Others > NM'},
	{'other', 'nm', 'agon', label = 'Others > NM > Agon'},
	{'nm', 'other', 'agon', label = 'NM > Others > Agon'},
}

T.MODES = {'off', 'press', 'auto', 'everyone'}
T.MODE_LABELS = {off = 'Off', press = 'Press', auto = 'Auto', everyone = 'Seggs with everyone!'}

local function any_in(name, list)
	for _, k in ipairs(list or {}) do
		if k ~= '' and name:find(k, 1, true) then return true end
	end
	return false
end

local function yalms(m) return math.sqrt(m.distance or 0) end

-- mobs: array of Windower mob tables; me: your mob; o: {nms, keywords, ignore, distance, height,
-- order, immune = function(id) -> bool, last_name, exclude_id}
-- Returns the mob (or nil) and a reason when nothing was found.
function T.pick(mobs, me, o)
	local best = {}
	local in_range, too_high = false, false
	local last = o.last_name and o.last_name:lower()
	for _, m in pairs(mobs) do
		if m and m.valid_target and (m.hpp or 0) > 0 and m.spawn_type == 16 and m.id ~= o.exclude_id
		and yalms(m) <= (o.distance or 15) then
			in_range = true
			if math.abs((m.z or 0) - (me.z or 0)) > (o.height or 3) then
				too_high = true
			else
				local name = (m.name or ''):lower()
				if not any_in(name, o.ignore) and not (o.immune and o.immune(m.id)) then
					local group
					if any_in(name, o.nms) then group = 'nm'
					elseif name:find('agon', 1, true) then group = 'agon'
					elseif #(o.keywords or {}) > 0 then
						if any_in(name, o.keywords) then group = 'other' end
					elseif not name:find("'s ", 1, true) then   -- any monster, but not NM pets
						group = 'other'
					end
					if group then
						local score
						if group == 'other' then
							score = (m.hpp or 0) - yalms(m) * 0.25 + ((last and name == last) and 10 or 0)
						else
							score = -yalms(m)
						end
						if not best[group] or score > best[group].score then best[group] = {mob = m, score = score} end
					end
				end
			end
		end
	end
	local order = T.ORDERS[o.order or 1] or T.ORDERS[1]
	for _, g in ipairs(order) do
		if best[g] then return best[g].mob end
	end
	if too_high and not in_range then return nil, 'targets in range are too far above or below you' end
	if too_high then return nil, 'nothing to target (some mobs in range are too far above or below you)' end
	return nil, 'nothing to target within ' .. (o.distance or 15) .. ' yalms'
end

-- "Seggs with everyone!": the nearest monster with exactly this name (nil = any monster).
-- o: {name, ignore, distance, height, immune, exclude_id, friends = {[player id] = true}}
-- Mobs claimed by someone outside your party/alliance are skipped.
function T.pick_same(mobs, me, o)
	local want = o.name and o.name:lower()
	local best, too_high, claimed = nil, false, false
	for _, m in pairs(mobs) do
		if m and m.valid_target and (m.hpp or 0) > 0 and m.spawn_type == 16 and m.id ~= o.exclude_id
		and yalms(m) <= (o.distance or 15) then
			local name = (m.name or ''):lower()
			if (not want or name == want) and not any_in(name, o.ignore) and not (o.immune and o.immune(m.id)) then
				local claim = m.claim_id or 0
				if claim ~= 0 and not (o.friends and o.friends[claim]) then claimed = true
				elseif math.abs((m.z or 0) - (me.z or 0)) > (o.height or 3) then too_high = true
				elseif not best or m.distance < best.distance then best = m end
			end
		end
	end
	if best then return best end
	local why = ('no other %s within %s yalms'):format(o.name or 'monster', tostring(o.distance or 15))
	if claimed then why = why .. ' (some are claimed by other players)'
	elseif too_high then why = why .. ' (some are too far above or below you: //st target height <yalms>)' end
	return nil, why
end

-- Angle to face a mob (radians, for windower.ffxi.turn)
function T.facing(me, m)
	return -math.atan2((m.y or 0) - (me.y or 0), (m.x or 0) - (me.x or 0))
end

return T
