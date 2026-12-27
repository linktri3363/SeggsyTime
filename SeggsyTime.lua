--[[
SeggsyTime: Odyssey automation for Windower 4.

  - Rabao: picks up your moglophone, Moglophone IIs and amplifiers from the Odyssey moogle for you
    (when you stand still next to it), without the menu ever opening
  - Veridical Conflux: queue for Sheol A / B / C / Gaol and enter, by command or button
  - Sheol Gaol: uses a Moogle Amplifier for you in boss chambers when you don't have its effect
  - Sheol A/B/C: weapon swap through GearSwap to the damage type your target is weakest to
  - Sheol A/B/C: targeting (press a key / button, or fully automatic on each kill)
  - "Seggs with everyone!" mode: outside Odyssey too, targets the nearest mob with the same name
  - Learn mode: if Square Enix changes a menu, show SeggsyTime once and it uses the new one

Copyright (c) 2026 Linktri. MIT License (see LICENSE). Odyssey resistance data from SheolHelper
(c) 2022 Marian Arlt, BSD 3-Clause (licenses/SheolHelper-LICENSE.txt). Inspired by OdyPro by
Staticvoid, whose community-established facts (NPC, menu and item numbers) it uses; no OdyPro code.
]]

_addon.name = 'SeggsyTime'
_addon.author = 'Linktri'
_addon.version = '1.1.0'
_addon.commands = {'seggsytime', 'st', 'seggsy'}

local config = require('config')
local packets = require('packets')
local res = require('resources')
local F = require('facts')
local menus = require('menus')
local T = require('targeting')
local A = require('aws')

A.load(dofile(windower.addon_path .. 'data/resistances.lua'), dofile(windower.addon_path .. 'data/types.lua'))

--------------------------------------------------------------------------------------------------
-- Settings
--------------------------------------------------------------------------------------------------
local JOBS = {'WAR', 'MNK', 'WHM', 'BLM', 'RDM', 'THF', 'PLD', 'DRK', 'BST', 'BRD', 'RNG', 'SAM', 'NIN',
	'DRG', 'SMN', 'BLU', 'COR', 'PUP', 'DNC', 'SCH', 'GEO', 'RUN'}

local defaults = {
	auto = {moglophone = true, moglophone2 = true, amps = true, amp_use = true},
	amp_min_segments = F.AMPLIFIERS_MIN_SEGMENTS,
	get_amps = true,               -- after buying, //get "Moogle Amplifier" all (needs Itemizer)
	aws = {on = false, threshold = 0.25, tp_limit = 1000, command = 'gs c set weapons %s', skip_jobs = 'PLD,RUN'},
	weapons = {},                  -- per job: "slashing:Naegling,piercing:Gungnir,blunt:Maxentius"
	target = {mode = 'press', order = 1, distance = 15, height = 3, face = true, quiet = false,
		keywords = 'nostos', ignore = 'apollyon slime,apollyon ghost'},
	mog_ready_at = 0,              -- os.time() when the next moglophone can be picked up
	sound = true,
	ui = {pos = {x = 300, y = 200}, show_help = true, show_button = true, button = {x = -9999, y = -9999}},
}
for _, j in ipairs(JOBS) do defaults.weapons[j] = '' end

local settings = config.load(defaults)

local LEARNED_PATH = windower.addon_path .. 'data/learned.lua'
local learned = menus.load_learned(LEARNED_PATH)

local function say(msg, color) windower.add_to_chat(color or 207, '[SeggsyTime] ' .. msg) end
local function now() return os.clock() end
local function save() settings:save() end

local SOUNDS = {done = windower.addon_path .. 'data/done.wav', alert = windower.addon_path .. 'data/alert.wav'}
local function sound(name)
	if settings.sound and SOUNDS[name] then pcall(windower.play_sound, SOUNDS[name]) end
end

local function split(s)
	local out = {}
	for part in tostring(s or ''):gmatch('[^,]+') do
		part = part:gsub('^%s+', ''):gsub('%s+$', '')
		if part ~= '' then out[#out + 1] = part:lower() end
	end
	return out
end

--------------------------------------------------------------------------------------------------
-- Game state helpers
--------------------------------------------------------------------------------------------------
local BAGS = {'inventory', 'safe', 'safe2', 'storage', 'locker', 'satchel', 'sack', 'case',
	'wardrobe', 'wardrobe2', 'wardrobe3', 'wardrobe4', 'wardrobe5', 'wardrobe6', 'wardrobe7', 'wardrobe8'}

local function has_ki(id)
	for _, k in ipairs(windower.ffxi.get_key_items() or {}) do if k == id then return true end end
	return false
end

local function mog2_count()
	local held = {}
	for _, k in ipairs(windower.ffxi.get_key_items() or {}) do held[k] = true end
	local n = 0
	for _, id in ipairs(F.KI_MOGLOPHONE_II) do if held[id] then n = n + 1 end end
	return n
end

local function count_item(item_id)
	local n = 0
	for _, bag in ipairs(BAGS) do
		local items = windower.ffxi.get_items(bag)
		if items and (items.max or 0) > 0 then
			for _, it in ipairs(items) do
				if type(it) == 'table' and it.id == item_id then n = n + (it.count or 0) end
			end
		end
	end
	return n
end

local function free_slots()
	local inv = windower.ffxi.get_items('inventory')
	return inv and ((inv.max or 0) - (inv.count or 0)) or 0
end

local function has_buff(id)
	local p = windower.ffxi.get_player()
	for _, b in ipairs(p and p.buffs or {}) do if b == id then return true end end
	return false
end

local function yalms_to(id)
	local m = windower.ffxi.get_mob_by_id(id)
	return m and m.distance and math.sqrt(m.distance) or nil
end

local function near(npc) local d = yalms_to(npc.id); return d and d < 6 end

local function in_lobby()
	local me = windower.ffxi.get_mob_by_target('me')
	if not me then return false end
	for _, name in ipairs(F.LOBBY_NPCS) do
		local npc = windower.ffxi.get_mob_by_name(name)
		if not npc then return false end
		local dx, dy, dz = npc.x - me.x, npc.y - me.y, npc.z - me.z
		if math.sqrt(dx * dx + dy * dy + dz * dz) > 35 then return false end
	end
	return true
end

local function zone() local i = windower.ffxi.get_info(); return i and i.zone end

--------------------------------------------------------------------------------------------------
-- Moglophone timer, shared with EnemyBar2's Odyssey panel: addons/linkui_odyssey.txt ("Name ready_at")
--------------------------------------------------------------------------------------------------
local SHARED = windower.addon_path .. '../linkui_odyssey.txt'

local function shared_read()
	local t = {}
	local f = io.open(SHARED, 'r')
	if not f then return t end
	for line in f:lines() do
		local name, at = line:match('^(%S+)%s+(%d+)')
		if name then t[name] = tonumber(at) end
	end
	f:close()
	return t
end

local function my_name() local p = windower.ffxi.get_player(); return p and p.name end

-- When the next moglophone can be picked up (os.time())
local function ready_at()
	local name = my_name()
	local shared = name and shared_read()[name]
	return shared or settings.mog_ready_at or 0
end

local function set_ready_at(at)
	at = math.floor(at)
	settings.mog_ready_at = at
	save()
	local name = my_name()
	if not name then return end
	local t = shared_read()
	t[name] = at
	local f = io.open(SHARED, 'w')
	if not f then return end
	f:write('-- Moglophone timers shared by EnemyBar2 and SeggsyTime (character, os.time() when ready). Safe to delete.\n')
	local names = {}
	for n in pairs(t) do names[#names + 1] = n end
	table.sort(names)
	for _, n in ipairs(names) do f:write(n .. ' ' .. t[n] .. '\n') end
	f:close()
end

--------------------------------------------------------------------------------------------------
-- Live state
--------------------------------------------------------------------------------------------------
local S = {
	segments = nil, seg_asked = -1e9,
	last_pos = nil, still_since = now(), zoned_at = now(),
	manual_until = 0,              -- you're in a menu yourself: hands off
	next_try = {},                 -- per automatic action: earliest next attempt
	had_mog = nil,
	sheol = nil,                   -- 1-3 = Sheol A/B/C, 4 = Gaol (inside Odyssey), nil = unknown/lobby
	mog2_baseline = nil,           -- Moglophone IIs when your last amplifier was confirmed (or zone-in)
	amp = {pending = 0, attempts = 0, next = 0, alert_next = 0},
	engaged_at = -1e9, dead_handled = nil,
	immune = {},                   -- mob id -> until (os.clock)
	last_target_name = nil,
	same_name = nil,               -- "Seggs with everyone!": the kind of mob you're killing
	aws = {pending = nil, warned = {}, last = nil},
	msg = '',
}

local function status_msg(m) S.msg = m; if ST and ST.ui_refresh then ST.ui_refresh() end end

--------------------------------------------------------------------------------------------------
-- Menu engine wiring
--------------------------------------------------------------------------------------------------
menus.init({
	send_05B = function(str) windower.packets.inject_outgoing(0x05B, str) end,
	inject_052 = function(str) windower.packets.inject_incoming(0x052, str) end,
	talk = function(npc)
		packets.inject(packets.new('outgoing', 0x01A, {
			['Target'] = npc.id, ['Target Index'] = npc.index, ['Category'] = 0, ['Param'] = 0, ['_unknown1'] = 0}))
	end,
	refresh_self = function()
		local me = windower.ffxi.get_player()
		if me then packets.inject(packets.new('outgoing', 0x016, {['Target Index'] = me.index})) end
	end,
	schedule = function(fn, s) coroutine.schedule(fn, s) end,
	now = now,
	say = say,
})

local NPC_FOR = {moglophone = F.MOOGLE, moglophone2 = F.MOOGLE, amps = F.MOOGLE, queue = F.CONFLUX, enter = F.CONFLUX}
local RECIPE_ALIASES = {mog = 'moglophone', moglophone = 'moglophone', mog2 = 'moglophone2', moglophone2 = 'moglophone2',
	amp = 'amps', amps = 'amps', amplifier = 'amps', amplifiers = 'amps', queue = 'queue', enter = 'enter'}

-- The recipe to use: one you taught SeggsyTime, else the built-in one
local function recipe(name, count)
	local r = learned[name]
	if r and r.steps and #r.steps > 0 then
		return menus.from_learned(r, NPC_FOR[name], count, NPC_FOR[name] == F.MOOGLE)
	end
	return F.RECIPES[name](count)
end

local function run(name, count, what, on_done)
	if menus.busy() then say('Busy with another menu; try again in a moment.') return false end
	local job = recipe(name, count)
	job.name = name
	job.on_done = function(ok, why)
		if not ok then
			say(what .. ' failed: ' .. tostring(why) .. '.', 167)
			status_msg(what .. ' failed')
			if why and why:find('unexpected menu') then
				say('If the menu changed, teach me the new one: //st learn ' .. name .. (count and (' ' .. count) or ''), 167)
			end
		end
		if on_done then on_done(ok, why) end
	end
	status_msg(what .. '...')
	return menus.run(job)
end

--------------------------------------------------------------------------------------------------
-- Moogle: moglophone, Moglophone II, amplifiers
--------------------------------------------------------------------------------------------------
local function get_moglophone(manual)
	if zone() ~= F.RABAO or not near(F.MOOGLE) then say('Stand next to the Odyssey moogle in Rabao.') return end
	if has_ki(F.KI_MOGLOPHONE) then if manual then say('You already have a moglophone.') end return end
	say('Picking up your moglophone...', 200)
	run('moglophone', nil, 'Moglophone pickup', function(ok)
		coroutine.schedule(function()
			if has_ki(F.KI_MOGLOPHONE) then
				set_ready_at(os.time() + F.MOGLOPHONE_COOLDOWN)
				say('Moglophone picked up.'); status_msg('Moglophone picked up'); sound('done')
			elseif ok then
				status_msg('No moglophone yet')
			end
		end, 2)
	end)
end

local function get_mog2(count, manual)
	if zone() ~= F.RABAO or not near(F.MOOGLE) then say('Stand next to the Odyssey moogle in Rabao.') return end
	local need = tonumber(count) or (3 - mog2_count())
	need = math.max(0, math.min(3 - mog2_count(), need))
	if need <= 0 then if manual then say('You already have 3 Moglophone IIs.') end return end
	if S.segments and S.segments < need * F.MOGLOPHONE_II_COST then
		if manual then say(('Not enough segments: %d Moglophone II(s) cost %d.'):format(need, need * F.MOGLOPHONE_II_COST)) end
		return
	end
	local before = mog2_count()
	say(('Getting %d Moglophone II(s)...'):format(need), 200)
	run('moglophone2', need, 'Moglophone II pickup', function(ok)
		coroutine.schedule(function()
			local after = mog2_count()
			if after > before then
				say(('Moglophone II: %d now.'):format(after)); status_msg('Moglophone II: ' .. after); sound('done')
				S.seg_asked = -1e9   -- segments changed
			end
		end, 2)
	end)
end

local function buy_amps(count, manual)
	if zone() ~= F.RABAO or not near(F.MOOGLE) then say('Stand next to the Odyssey moogle in Rabao.') return end
	local have = count_item(F.ITEM_AMPLIFIER)
	local need = tonumber(count) or (F.MAX_AMPLIFIERS - have)
	need = math.max(0, math.min(F.MAX_AMPLIFIERS - have, need))
	if need <= 0 then if manual then say('You already have 3 amplifiers.') end return end
	if free_slots() < 1 then say('No free inventory slot for amplifiers.', 167) return end
	say(('Buying %d amplifier(s)...'):format(need), 200)
	run('amps', need, 'Amplifier purchase', function(ok)
		coroutine.schedule(function()
			local after = count_item(F.ITEM_AMPLIFIER)
			if after > have then
				say(('Amplifiers: %d now.'):format(after)); status_msg('Amplifiers: ' .. after); sound('done')
				S.seg_asked = -1e9
				if settings.get_amps then windower.send_command('get "' .. F.ITEM_AMPLIFIER_NAME .. '" all') end
			end
		end, 2)
	end)
end

--------------------------------------------------------------------------------------------------
-- Conflux: queue and enter
--------------------------------------------------------------------------------------------------
local function queue(z)
	if not near(F.CONFLUX) then say('Stand next to the Veridical Conflux.') return end
	if z <= 3 and not has_ki(F.KI_MOGLOPHONE) then say('You need a moglophone to enter ' .. F.ZONE_NAMES[z] .. '.') return end
	if z == 4 and mog2_count() < 3 then say(('You have %d Moglophone IIs; Sheol Gaol needs 3.'):format(mog2_count())) return end
	say('Queueing for ' .. F.ZONE_NAMES[z] .. '...', 200)
	run('queue', z, F.ZONE_NAMES[z] .. ' queue', function(ok) if ok then status_msg('Queued: ' .. F.ZONE_NAMES[z]) end end)
end

local function enter()
	if not near(F.CONFLUX) then say('Stand next to the Veridical Conflux.') return end
	say('Entering Odyssey...', 200)
	run('enter', nil, 'Entering', function(ok, why)
		if not ok and why and why:find('unexpected menu') then say('Queue first (//st sheola / sheolb / sheolc / gaol).') end
	end)
end

local function unstuck()
	menus.unstuck(F.MOOGLE, F.RABAO, F.MOOGLE.menu)
	S.manual_until = 0
	say('Freed: the last conversation is closed.')
	status_msg('Unstuck')
end

--------------------------------------------------------------------------------------------------
-- Learn mode
--------------------------------------------------------------------------------------------------
local LEARN_HINT = {
	moglophone = 'talk to the Odyssey moogle and pick up your moglophone',
	moglophone2 = 'talk to the Odyssey moogle and get %d Moglophone II(s)',
	amps = 'talk to the Odyssey moogle and buy %d amplifier(s)',
	queue = 'talk to the Veridical Conflux and queue for %s',
	enter = 'talk to the Veridical Conflux and enter',
}

local function learn(name, count)
	name = RECIPE_ALIASES[name or '']
	if not name then say('Learn which? mog, mog2 <count>, amps <count>, queue <1-4>, enter') return end
	if (name == 'moglophone2' or name == 'amps' or name == 'queue') and not tonumber(count) then
		say('Tell me the count you\'ll do, e.g. //st learn ' .. name .. ' 2') return
	end
	count = tonumber(count)
	local ok, why = menus.learn(name, count, NPC_FOR[name])
	if not ok then say('Can\'t learn now: ' .. tostring(why)) return end
	local hint = LEARN_HINT[name]:format(name == 'queue' and F.ZONE_NAMES[count] or count)
	say('Learning "' .. name .. '": now ' .. hint .. ' yourself. I\'ll record it when the conversation ends (//st learn cancel to stop).')
	status_msg('Learning ' .. name)
end

local function finish_learning()
	local L = menus.learn_state
	local r, why = menus.finish_learning()
	if not r then say('Nothing learned: ' .. tostring(why)) status_msg('Learn: nothing recorded') return end
	-- queue: the zone choice is the count
	if r.name == 'queue' then
		for _, s in ipairs(r.steps) do if s.option == r.learned_count then s.per_count = nil; s.is_choice = true end end
	end
	learned[r.name] = r
	menus.save_learned(LEARNED_PATH, learned)
	say(('Learned "%s": menu %d, %d choice(s). SeggsyTime uses it from now on.'):format(r.name, r.menu or 0, #r.steps))
	status_msg('Learned ' .. r.name)
end

-- queue recipes learned with a zone: swap in the zone asked for
local base_from_learned = menus.from_learned
menus.from_learned = function(r, npc, count, check_clear)
	local job = base_from_learned(r, npc, count, check_clear)
	for i, s in ipairs(r.steps) do if s.is_choice and count then job.steps[i][1] = count end end
	return job
end

--------------------------------------------------------------------------------------------------
-- Targeting
--------------------------------------------------------------------------------------------------
local function set_target(m)
	packets.inject(packets.new('outgoing', 0x01A, {
		['Target'] = m.id, ['Target Index'] = m.index, ['Category'] = 0x0F, ['Param'] = 0,
		['X Offset'] = 0, ['Z Offset'] = 0, ['Y Offset'] = 0}))
	packets.inject(packets.new('outgoing', 0x016, {['Target Index'] = m.index}))
	local me = windower.ffxi.get_mob_by_target('me')
	if settings.target.face and me and math.sqrt(m.distance or 0) <= 15 then
		windower.ffxi.turn(T.facing(me, m))
	end
end

local function in_farm() return F.ODYSSEY_ZONES[zone() or 0] and S.sheol and S.sheol <= 3 end

-- "Seggs with everyone!" does what Auto does in Sheol A/B/C, and same-name targeting everywhere else
local function everyone_here() return settings.target.mode == 'everyone' and not in_farm() end
local function auto_here()
	return settings.target.mode == 'everyone' or (settings.target.mode == 'auto' and in_farm())
end

-- Ids of everyone in your party and alliance (their claims are yours to fight)
local function friends()
	local out = {}
	local p = windower.ffxi.get_player()
	if p then out[p.id] = true end
	for _, member in pairs(windower.ffxi.get_party() or {}) do
		if type(member) == 'table' and member.mob then out[member.mob.id] = true end
	end
	return out
end

local function target_same(manual, exclude_id, name)
	local me = windower.ffxi.get_mob_by_target('me')
	local p = windower.ffxi.get_player()
	if not me or not p or (p.vitals and p.vitals.hp == 0) then return end
	local fallback = false
	if manual then
		-- the same kind as your target; with no target, the last kind you killed, then anything nearby
		local tg = windower.ffxi.get_mob_by_target('t')
		if tg and tg.spawn_type == 16 then name, exclude_id = tg.name, tg.id
		else name, fallback = S.same_name, S.same_name ~= nil end
	end
	local t = now()
	local o = {
		name = name, exclude_id = exclude_id, friends = friends(),
		ignore = split(settings.target.ignore),
		distance = tonumber(settings.target.distance) or 15,
		height = tonumber(settings.target.height) or 3,
		immune = function(id) return (S.immune[id] or 0) > t end,
	}
	local mobs = windower.ffxi.get_mob_array() or {}
	local m, why = T.pick_same(mobs, me, o)
	if not m and fallback then o.name = nil; m, why = T.pick_same(mobs, me, o) end
	if not m then if manual or not settings.target.quiet then say(why, 167) end return end
	S.same_name, S.last_target_name = m.name, m.name
	set_target(m)
	if not settings.target.quiet then say('Target: ' .. m.name) end
end

local function target_next(manual, exclude_id, name)
	if everyone_here() then return target_same(manual, exclude_id, name) end
	local me = windower.ffxi.get_mob_by_target('me')
	local p = windower.ffxi.get_player()
	if not me or not p or (p.vitals and p.vitals.hp == 0) then return end
	local t = now()
	local m, why = T.pick(windower.ffxi.get_mob_array() or {}, me, {
		nms = (S.sheol and F.NMS[S.sheol]) or {},
		keywords = split(settings.target.keywords),
		ignore = split(settings.target.ignore),
		distance = tonumber(settings.target.distance) or 15,
		height = tonumber(settings.target.height) or 3,
		order = tonumber(settings.target.order) or 1,
		immune = function(id) return (S.immune[id] or 0) > t end,
		last_name = S.last_target_name,
		exclude_id = exclude_id,
	})
	if not m then if manual or not settings.target.quiet then say(why, 167) end return end
	S.last_target_name = m.name
	set_target(m)
	if not settings.target.quiet then say('Target: ' .. m.name) end
end

--------------------------------------------------------------------------------------------------
-- Weapon swap
--------------------------------------------------------------------------------------------------
local function weapon_sets(job)
	local out = {}
	for pair in tostring(settings.weapons[job] or ''):gmatch('[^,]+') do
		local k, v = pair:match('^%s*(%a+)%s*:%s*(.-)%s*$')
		if k and v and v ~= '' then out[k:lower()] = v end
	end
	return out
end

local function set_weapon(job, kind, set)
	local sets = weapon_sets(job)
	sets[kind] = (set and set ~= '') and set or nil
	local parts = {}
	for _, k in ipairs(A.TYPES) do if sets[k] then parts[#parts + 1] = k .. ':' .. sets[k] end end
	settings.weapons[job] = table.concat(parts, ',')
	save()
end

local function current_weapon_type()
	local items = windower.ffxi.get_items()
	local eq = items and items.equipment
	if not eq or not eq.main or eq.main == 0 then return nil end
	local it = windower.ffxi.get_items(eq.main_bag, eq.main)
	local r = it and it.id and res.items[it.id]
	return r and r.skill and F.WEAPON_TYPES[r.skill] or nil
end

local function do_swap(job, kind)
	local set = weapon_sets(job)[kind]
	if not set then
		local key = job .. kind
		if not S.aws.warned[key] then
			S.aws.warned[key] = true
			say(('No %s weapon set for %s. Set one: //st weapon %s <your GearSwap weapon mode>'):format(kind, job, kind), 167)
		end
		return
	end
	windower.send_command((settings.aws.command or 'gs c set weapons %s'):format(set))
	S.aws.last = kind
	status_msg('Weapons: ' .. set .. ' (' .. kind .. ')')
end

local function aws_check(index)
	S.aws.pending = nil
	if not settings.aws.on or not in_farm() then return end
	local mob = windower.ffxi.get_mob_by_index(index or 0)
	if not mob or mob.spawn_type ~= 16 then return end
	local p = windower.ffxi.get_player()
	if not p then return end
	for _, j in ipairs(split(settings.aws.skip_jobs)) do if j:upper() == p.main_job then return end end
	local kind = A.decide(A.values(mob.name), current_weapon_type(), tonumber(settings.aws.threshold) or 0.25)
	if not kind then return end
	if (p.vitals and p.vitals.tp or 0) >= (tonumber(settings.aws.tp_limit) or 1000) then
		S.aws.pending = {index = index, kind = kind, job = p.main_job, until_ = now() + 15}
		say(('%s would be better here; swapping after your weapon skill.'):format(kind))
		return
	end
	do_swap(p.main_job, kind)
end

--------------------------------------------------------------------------------------------------
-- The once-a-second loop
--------------------------------------------------------------------------------------------------
local function ready(kind) return now() >= (S.next_try[kind] or 0) end
local function hold(kind, s) S.next_try[kind] = now() + s end

local function rabao_tick()
	if now() - S.seg_asked > 60 then
		S.seg_asked = now()
		packets.inject(packets.new('outgoing', 0x115, {}))   -- ask for your currencies (segments)
	end
	if menus.busy() or now() < S.manual_until or now() - S.still_since < 2 or now() - S.zoned_at < 5 then return end
	if not near(F.MOOGLE) then return end
	if settings.auto.moglophone and not has_ki(F.KI_MOGLOPHONE) and os.time() >= ready_at() and ready('mog') then
		hold('mog', 60); get_moglophone(false); return
	end
	if settings.auto.moglophone2 and ready('mog2') then
		local need = 3 - mog2_count()
		if need > 0 and S.segments and S.segments >= need * F.MOGLOPHONE_II_COST then
			hold('mog2', 60); get_mog2(need, false); return
		end
	end
	if settings.auto.amps and ready('amps') then
		local have = count_item(F.ITEM_AMPLIFIER)
		if have < F.MAX_AMPLIFIERS and S.segments and S.segments > (tonumber(settings.amp_min_segments) or F.AMPLIFIERS_MIN_SEGMENTS)
		and free_slots() >= 1 then
			hold('amps', 60); buy_amps(F.MAX_AMPLIFIERS - have, false); return
		end
	end
end

local function use_amplifier()
	S.amp.attempts = S.amp.attempts + 1
	S.amp.next = now() + 60
	say(('Using a Moogle Amplifier (try %d).'):format(S.amp.attempts))
	status_msg('Using an amplifier')
	if settings.get_amps then windower.send_command('get "' .. F.ITEM_AMPLIFIER_NAME .. '" all') end
	coroutine.schedule(function() windower.send_command('input /item "' .. F.ITEM_AMPLIFIER_NAME .. '" <me>') end, 3)
end

local function odyssey_tick()
	-- Which Sheol: from the instance number in a monster's ID
	if not S.sheol then
		for _, m in pairs(windower.ffxi.get_mob_array() or {}) do
			if m.spawn_type == 16 and m.id then
				S.sheol = F.INSTANCES[math.floor(m.id / 4096) % 4096] or 4
				break
			end
		end
	end
	-- Gaol: a Moglophone II spent = you entered a boss chamber = you want an amplifier's effect
	local mog2 = mog2_count()
	S.mog2_baseline = S.mog2_baseline or mog2
	if has_buff(F.BUFF_AMPLIFIED) then
		S.amp.pending, S.amp.attempts, S.mog2_baseline = 0, 0, mog2
		return
	end
	if mog2 >= S.mog2_baseline or in_lobby() or count_item(F.ITEM_AMPLIFIER) < 1 then S.amp.pending = 0 return end
	S.amp.pending = S.amp.pending + 1
	if S.amp.pending < 5 then return end
	if settings.auto.amp_use then
		if now() >= S.amp.next and S.amp.attempts < 10 then use_amplifier() end
	elseif now() >= S.amp.alert_next then
		S.amp.alert_next = now() + 240
		say('You don\'t have a Moogle Amplifier\'s effect. (//st auto ampuse on to use one for you)', 167)
		sound('alert')
	end
end

local function tick()
	local info = windower.ffxi.get_info()
	if not info or not info.logged_in then return end
	-- standing still?
	local me = windower.ffxi.get_mob_by_target('me')
	if me then
		local pos = {math.floor(me.x * 10), math.floor(me.y * 10)}
		if not S.last_pos or pos[1] ~= S.last_pos[1] or pos[2] ~= S.last_pos[2] then
			S.still_since = now(); S.manual_until = 0
		end
		S.last_pos = pos
	end
	-- a moglophone you picked up yourself starts the 20-hour clock too
	local has_mog = has_ki(F.KI_MOGLOPHONE)
	if has_mog and S.had_mog == false then set_ready_at(os.time() + F.MOGLOPHONE_COOLDOWN) end
	S.had_mog = has_mog
	if info.zone == F.RABAO then rabao_tick()
	elseif F.ODYSSEY_ZONES[info.zone] then odyssey_tick() end
	if ST and ST.ui_refresh then ST.ui_refresh() end
end

local next_tick = 0
windower.register_event('prerender', function()
	local t = now()
	-- targeting: automatic modes, the moment your target dies
	if auto_here() then
		local p = windower.ffxi.get_player()
		if p and p.status == 1 then S.engaged_at = t end
		local tg = windower.ffxi.get_mob_by_target('t')
		-- a respawn comes back with the same id: alive again means its next death counts
		if tg and tg.id == S.dead_handled and (tg.hpp or 0) > 0 then S.dead_handled = nil end
		if tg and tg.hpp == 0 and t - S.engaged_at <= 3 and S.dead_handled ~= tg.id then
			S.dead_handled = tg.id
			S.same_name = tg.name
			coroutine.schedule(function() target_next(false, tg.id, tg.name) end, 0)
		end
	end
	-- weapon swap waiting for your weapon skill
	local pend = S.aws.pending
	if pend then
		local p = windower.ffxi.get_player()
		if t > pend.until_ or not p then S.aws.pending = nil
		elseif (p.vitals.tp or 0) < (tonumber(settings.aws.tp_limit) or 1000) then
			S.aws.pending = nil
			local cur = windower.ffxi.get_mob_by_target('t')
			if cur and cur.index == pend.index then do_swap(pend.job, pend.kind) end
		end
	end
	if t >= next_tick then next_tick = t + 1; tick() end
end)

--------------------------------------------------------------------------------------------------
-- Packets
--------------------------------------------------------------------------------------------------
windower.register_event('incoming chunk', function(id, data, modified, injected, blocked)
	if injected then return end
	if id == 0x034 then
		return menus.on_menu(data)
	elseif id == 0x05C and menus.job and menus.job.name == 'moglophone' then
		-- "You can't get another moglophone for N hours/minutes"
		local who, amount, unit = menus.rd32(data, 0x04), menus.rd32(data, 0x08), menus.rd32(data, 0x0C)
		if who == 2 and ((unit == 0 and amount >= 1 and amount <= 20) or (unit == 1 and amount >= 1 and amount <= 60)) then
			local secs = unit == 0 and amount * 3600 or (amount + 1) * 60
			set_ready_at(os.time() + secs)
			say(('No moglophone yet: %d %s to go.'):format(unit == 0 and amount or amount + 1, unit == 0 and 'hour(s)' or 'minute(s)'))
			menus.cancel('moglophone not ready yet')
		end
	elseif id == 0x052 and menus.state == 'learning' and menus.learn_state and #menus.learn_state.steps > 0
	and not menus.learn_state.finishing then
		-- the conversation ended: save what was recorded, once you've stopped choosing for a moment
		local L = menus.learn_state
		L.finishing = true
		local function settle()
			if menus.learn_state ~= L then return end
			if now() - (L.last or 0) < 4 then coroutine.schedule(settle, 1) return end
			finish_learning()
		end
		coroutine.schedule(settle, 4)
	elseif id == 0x118 then
		local p = packets.parse('incoming', data)
		local segs = p and p['Mog Segments']
		if segs then S.segments = segs end
	end
end)

windower.register_event('outgoing chunk', function(id, data, modified, injected, blocked)
	if injected then return end
	if id == 0x05B then
		local L = menus.state == 'learning' and menus.learn_state
		menus.on_choice(data, injected)
		local c = menus.parse_05B(data)
		if not c.automated then
			S.manual_until = 0
			-- a choice that isn't "automated" ends the conversation: that's the whole menu recorded
			if L and #L.steps > 0 then
				L.finishing = true
				coroutine.schedule(function() if menus.learn_state == L then finish_learning() end end, 1)
			end
		end
	elseif id == 0x01A then
		local p = packets.parse('outgoing', data)
		local target = p and p['Target']
		if target == F.MOOGLE.id or target == F.CONFLUX.id then
			-- you're talking to it yourself: stop anything automatic
			S.manual_until = now() + 60
			if menus.busy() and menus.state ~= 'learning' then menus.cancel('you talked to the NPC yourself') end
		end
	end
end)

windower.register_event('action', function(act)
	if not act or act.category ~= 11 then return end
	local ab = res.monster_abilities[act.param]
	if not ab or not F.IMMUNE_ABILITIES[ab.en] then return end
	local actor = windower.ffxi.get_mob_by_id(act.actor_id)
	if not actor or actor.spawn_type ~= 16 then return end
	S.immune[act.actor_id] = now() + F.IMMUNE_SECONDS
	local tg = windower.ffxi.get_mob_by_target('t')
	local p = windower.ffxi.get_player()
	if tg and tg.id == act.actor_id and auto_here() and (in_farm() or (p and p.status == 1)) then
		say(tg.name .. ' used ' .. ab.en .. ': switching.')
		coroutine.schedule(function() target_next(false, tg.id, tg.name) end, 0)
	end
end)

windower.register_event('target change', function(index)
	if settings.aws.on then aws_check(index) end
end)

windower.register_event('zone change', function(new_id)
	menus.cancel('zoned')
	if menus.state == 'learning' then menus.cancel_learning() end
	S.zoned_at, S.sheol, S.mog2_baseline, S.immune, S.aws.pending = now(), nil, nil, {}, nil
	S.same_name, S.dead_handled = nil, nil
	S.amp = {pending = 0, attempts = 0, next = 0, alert_next = 0}
	S.seg_asked = -1e9
end)

--------------------------------------------------------------------------------------------------
-- Shared with the window (ui.lua)
--------------------------------------------------------------------------------------------------
ST = {
	settings = settings, save = save, S = S, F = F, T = T, say = say,
	learned = function() return learned end,
	act = {
		mog = function() get_moglophone(true) end,
		mog2 = function() get_mog2(nil, true) end,
		amps = function() buy_amps(nil, true) end,
		queue = queue, enter = enter, unstuck = unstuck,
		target = function() target_next(true) end,
	},
	counts = function()
		return {mog = has_ki(F.KI_MOGLOPHONE), mog2 = mog2_count(), amps = count_item(F.ITEM_AMPLIFIER),
			segments = S.segments, ready_at = ready_at()}
	end,
}
local ui = require('ui')

--------------------------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------------------------
local HELP = {
	'SeggsyTime (//st):',
	'  //st                     open or close the window (or click the ST button)',
	'  mog | mog2 [n] | amps [n]   pick up a moglophone / Moglophone IIs / buy amplifiers now',
	'  sheola | sheolb | sheolc | gaol   queue at the Veridical Conflux;  enter   go in',
	'  unstuck                  free yourself if a moogle menu leaves you stuck',
	'  auto mog|mog2|amps|ampuse [on|off]   the automatic pickups / amplifier use in Gaol',
	'  target                   target the best next mob now (bind it: //bind f9 st target)',
	'  target mode everyone     Seggs with everyone! (any zone: nearest mob with the same name)',
	'  target mode off|press|auto|everyone;  target order 1-6;  target distance <yalms>',
	'  target keywords <a,b>;  ignore <name>;  unignore <name>',
	'  aws [on|off];  weapon slashing|piercing|blunt <weapon mode>;  weapons',
	'  learn mog | mog2 <n> | amps <n> | queue <1-4> | enter;  learn cancel;  forget <name>;  recipes',
	'  sound [on|off];  button [on|off|reset];  status',
}

local function onoff(v, cur) if v == 'on' then return true elseif v == 'off' then return false end return not cur end

windower.register_event('addon command', function(cmd, ...)
	local args = {...}
	cmd = (cmd or ''):lower()
	local a1 = (args[1] or ''):lower()
	if cmd == '' or cmd == 'ui' or cmd == 'window' then ui.toggle()
	elseif cmd == 'help' then for _, l in ipairs(HELP) do windower.add_to_chat(207, l) end
	elseif cmd == 'mog' or cmd == 'moglophone' then get_moglophone(true)
	elseif cmd == 'mog2' or cmd == 'moglophone2' then get_mog2(args[1], true)
	elseif cmd == 'amps' or cmd == 'amp' then buy_amps(args[1], true)
	elseif cmd == 'sheola' or cmd == 'a' then queue(1)
	elseif cmd == 'sheolb' or cmd == 'b' then queue(2)
	elseif cmd == 'sheolc' or cmd == 'c' then queue(3)
	elseif cmd == 'gaol' then queue(4)
	elseif cmd == 'enter' then enter()
	elseif cmd == 'unstuck' then unstuck()
	elseif cmd == 'auto' then
		local key = ({mog = 'moglophone', moglophone = 'moglophone', mog2 = 'moglophone2', moglophone2 = 'moglophone2',
			amps = 'amps', amp = 'amps', ampuse = 'amp_use', amp_use = 'amp_use'})[a1]
		if not key then say('auto mog|mog2|amps|ampuse [on|off]') return end
		settings.auto[key] = onoff((args[2] or ''):lower(), settings.auto[key]); save()
		say(('Automatic %s: %s'):format(a1, settings.auto[key] and 'on' or 'off'))
	elseif cmd == 'target' or cmd == 't' then
		if a1 == '' then target_next(true)
		elseif a1 == 'mode' then
			local m = (args[2] or ''):lower()
			if m == 'seggs' then m = 'everyone' end
			if not T.MODE_LABELS[m] then say('target mode off|press|auto|everyone') return end
			settings.target.mode = m; save(); say('Targeting: ' .. T.MODE_LABELS[m])
		elseif a1 == 'order' and tonumber(args[2]) and T.ORDERS[tonumber(args[2])] then
			settings.target.order = tonumber(args[2]); save(); say('Target order: ' .. T.ORDERS[settings.target.order].label)
		elseif a1 == 'distance' and tonumber(args[2]) then
			settings.target.distance = tonumber(args[2]); save(); say('Target distance: ' .. settings.target.distance .. ' yalms')
		elseif a1 == 'height' and tonumber(args[2]) then
			settings.target.height = tonumber(args[2]); save(); say('Target height: ' .. settings.target.height .. ' yalms')
		elseif a1 == 'keywords' then
			settings.target.keywords = table.concat(args, ' ', 2); save()
			say('Target keywords: ' .. (settings.target.keywords ~= '' and settings.target.keywords or '(any monster)'))
		elseif a1 == 'face' or a1 == 'quiet' then
			settings.target[a1] = onoff((args[2] or ''):lower(), settings.target[a1]); save()
			say('Target ' .. a1 .. ': ' .. (settings.target[a1] and 'on' or 'off'))
		else
			say('target [mode off|press|auto|everyone | order 1-6 | distance n | height n | keywords a,b | face on|off | quiet on|off]')
		end
	elseif cmd == 'ignore' or cmd == 'unignore' then
		local name = table.concat(args, ' '):lower()
		if name == '' then say('Ignored: ' .. settings.target.ignore) return end
		local list, out = split(settings.target.ignore), {}
		for _, n in ipairs(list) do if n ~= name then out[#out + 1] = n end end
		if cmd == 'ignore' then out[#out + 1] = name end
		settings.target.ignore = table.concat(out, ','); save()
		say('Ignored: ' .. (settings.target.ignore ~= '' and settings.target.ignore or '(nothing)'))
	elseif cmd == 'aws' then
		if a1 == 'threshold' and tonumber(args[2]) then settings.aws.threshold = tonumber(args[2]); save()
		elseif a1 == 'tp' and tonumber(args[2]) then settings.aws.tp_limit = tonumber(args[2]); save()
		else settings.aws.on = onoff(a1, settings.aws.on); save() end
		say(('Weapon swap: %s (difference %.2f, waits above %d TP)'):format(settings.aws.on and 'on' or 'off',
			tonumber(settings.aws.threshold) or 0.25, tonumber(settings.aws.tp_limit) or 1000))
	elseif cmd == 'weapon' then
		local p = windower.ffxi.get_player()
		local kind = a1
		if not p or (kind ~= 'slashing' and kind ~= 'piercing' and kind ~= 'blunt') then
			say('weapon slashing|piercing|blunt <your GearSwap weapon mode>  (blank clears)') return
		end
		set_weapon(p.main_job, kind, table.concat(args, ' ', 2))
		say(p.main_job .. ' ' .. kind .. ': ' .. (weapon_sets(p.main_job)[kind] or '(none)'))
	elseif cmd == 'weapons' then
		local p = windower.ffxi.get_player()
		local sets = p and weapon_sets(p.main_job) or {}
		say((p and p.main_job or '?') .. ' weapon modes: slashing=' .. (sets.slashing or '-') .. ', piercing=' ..
			(sets.piercing or '-') .. ', blunt=' .. (sets.blunt or '-'))
	elseif cmd == 'learn' then
		if a1 == 'done' then finish_learning()
		elseif a1 == 'cancel' then menus.cancel_learning(); say('Learning cancelled.')
		else learn(a1, args[2]) end
	elseif cmd == 'forget' then
		local name = RECIPE_ALIASES[a1]
		if name and learned[name] then
			learned[name] = nil; menus.save_learned(LEARNED_PATH, learned)
			say('Forgot the learned "' .. name .. '" menu; using the built-in one.')
		else say('Nothing learned for that.') end
	elseif cmd == 'recipes' then
		for _, n in ipairs({'moglophone', 'moglophone2', 'amps', 'queue', 'enter'}) do
			say(n .. ': ' .. (learned[n] and ('learned (menu ' .. (learned[n].menu or '?') .. ')') or 'built-in'))
		end
	elseif cmd == 'sound' then
		settings.sound = onoff(a1, settings.sound); save(); say('Sound: ' .. (settings.sound and 'on' or 'off'))
	elseif cmd == 'button' then
		if a1 == 'reset' then ui.button_reset(); say('ST button moved back to the end of your button row.')
		else ui.set_button(onoff(a1, settings.ui.show_button ~= false)) end
	elseif cmd == 'status' then
		local c = ST.counts()
		local left = ready_at() - os.time()
		say(('Segments: %s | Moglophone: %s | Moglophone II: %d | Amplifiers: %d'):format(
			c.segments and tostring(c.segments) or '?', c.mog and 'yes' or (left > 0 and ('in ' .. math.ceil(left / 60) .. ' min') or 'ready'),
			c.mog2, c.amps))
	else
		say('Unknown command. //st help')
	end
end)

windower.register_event('logout', function() ui.close() end)   -- (the ST button hides itself)

windower.register_event('load', 'login', function()
	if windower.ffxi.get_info().logged_in then
		S.zoned_at = now()
		ui.button_refresh()
	end
end)

windower.register_event('mouse', function(kind, x, y, delta, blocked)
	if blocked then return end
	return ui.mouse(kind, x, y, delta)
end)
