-- Windower mocked out for SeggsyTime tests. Run from the repo root: python3 tests/run.py tests/<file>.lua
package.path = './?.lua;' .. package.path

_addon = {}
-- clock + scheduler
CLOCK, TIME = 1000, 1800000000
os.clock = function() return CLOCK end
os.time = function() return TIME end
SCHED = {}
coroutine.schedule = function(fn, s) SCHED[#SCHED + 1] = {at = CLOCK + (s or 0), fn = fn} end
function advance(s)
	local target = CLOCK + s
	while true do
		local best, bi
		for i, e in ipairs(SCHED) do if e.at <= target and (not best or e.at < best.at) then best, bi = e, i end end
		if not best then break end
		table.remove(SCHED, bi)
		if best.at > CLOCK then TIME = TIME + (best.at - CLOCK); CLOCK = best.at end
		best.fn()
	end
	TIME = TIME + (target - CLOCK); CLOCK = target
end

-- texts / images (LinkUI)
local function obj(kind, t)
	local o = {kind = kind, _text = '', _shown = false, _pos = {0, 0}}
	if type(t) == 'table' and t.pos then o._pos = {t.pos.x, t.pos.y} end
	function o:text(s) if s then self._text = s end return self._text end
	function o:pos(x, y) if x then self._pos = {x, y} end return self._pos[1], self._pos[2] end
	function o:show() self._shown = true end
	function o:hide() self._shown = false end
	function o:size(w, h) self._size = {w, h} end
	function o:color(r, g, b) self._color = {r, g, b} end
	function o:alpha(a) self._alpha = a end
	function o:destroy() self._shown = false end
	function o:extents() local p = self._text:gsub('\\cs%b()', ''):gsub('\\cr', ''); return #p * 7, 16 end
	return o
end
package.preload['texts'] = function() return {new = function(s, t) local o = obj('text', t); if type(s) == 'string' then o._text = s end return o end} end
package.preload['images'] = function() return {new = function(t) return obj('image', t) end} end

-- config
SAVES = 0
package.preload['config'] = function()
	local function copy(t) if type(t) ~= 'table' then return t end local r = {} for k, v in pairs(t) do r[k] = copy(v) end return r end
	return {load = function(d) local s = copy(d); s.save = function() SAVES = SAVES + 1 end; return s end}
end

-- packets
SENT = {}       -- every injected outgoing packet: {id, fields}
package.preload['packets'] = function()
	return {
		new = function(dir, id, fields) local p = {_dir = dir, _id = id}; for k, v in pairs(fields or {}) do p[k] = v end; return p end,
		inject = function(p) SENT[#SENT + 1] = p end,
		parse = function(dir, data) return PARSE and PARSE(dir, data) or {} end,
	}
end

-- resources
package.preload['resources'] = function()
	return {
		monster_abilities = {[2001] = {en = 'Invincible'}, [2002] = {en = 'Perfect Dodge'}, [2003] = {en = 'Tail Swipe'}},
		items = {[100] = {en = 'Naegling', skill = 3}, [101] = {en = 'Gungnir', skill = 8}, [102] = {en = 'Maxentius', skill = 11}},
	}
end

-- windower
OUT05B, IN052, CHAT, COMMANDS, EVENTS, TURNS, SOUNDS = {}, {}, {}, {}, {}, {}, {}
GAME = {
	zone = 247, logged_in = true, kis = {}, buffs = {}, bags = {inventory = {max = 80, count = 40}},
	me = {id = 1, index = 10, x = 0, y = 0, z = 0, name = 'Linktri'},
	player = {id = 1, index = 10, name = 'Linktri', main_job = 'WAR', status = 0, vitals = {hp = 1000, tp = 0}, buffs = {}},
	mobs = {}, target = nil, main = {bag = 0, slot = 1, id = 100},
}
local function mob_list() local t = {}; for _, m in pairs(GAME.mobs) do t[m.index] = m end; return t end
windower = {
	addon_path = './',
	register_event = function(...) local a = {...}; local f = a[#a]; for i = 1, #a - 1 do EVENTS[a[i]] = EVENTS[a[i]] or {}; table.insert(EVENTS[a[i]], f) end end,
	add_to_chat = function(c, m) CHAT[#CHAT + 1] = m end,
	send_command = function(c) COMMANDS[#COMMANDS + 1] = c end,
	play_sound = function(p) SOUNDS[#SOUNDS + 1] = p end,
	get_windower_settings = function() return {ui_x_res = 1920, ui_y_res = 1080} end,
	packets = {
		inject_outgoing = function(id, s) if id == 0x05B then OUT05B[#OUT05B + 1] = s end end,
		inject_incoming = function(id, s) if id == 0x052 then IN052[#IN052 + 1] = s end end,
	},
	ffxi = {
		get_info = function() return {logged_in = GAME.logged_in, zone = GAME.zone} end,
		get_player = function() GAME.player.buffs = GAME.buffs; return GAME.player end,
		get_party = function() return GAME.party or {} end,
		get_key_items = function() return GAME.kis end,
		get_items = function(bag, slot)
			if bag == nil then return {equipment = {main = GAME.main.slot, main_bag = GAME.main.bag}} end
			if slot then return {id = GAME.main.id} end
			return GAME.bags[bag]
		end,
		get_mob_by_target = function(t) if t == 'me' then return GAME.me elseif t == 't' then return GAME.target end end,
		get_mob_by_id = function(id) for _, m in pairs(GAME.mobs) do if m.id == id then return m end end end,
		get_mob_by_index = function(i) for _, m in pairs(GAME.mobs) do if m.index == i then return m end end end,
		get_mob_by_name = function(n) for _, m in pairs(GAME.mobs) do if m.name == n then return m end end end,
		get_mob_array = function() return mob_list() end,
		turn = function(a) TURNS[#TURNS + 1] = a end,
	},
}
function fire(ev, ...) local r; for _, f in ipairs(EVENTS[ev] or {}) do local x = f(...); if x ~= nil then r = x end end; return r end
function chat_has(s) for _, m in ipairs(CHAT) do if m:find(s, 1, true) then return true end end return false end

-- helpers to build packets the way the server would
local M = nil
function bytes_034(npc, index, zone, menu, param0)
	local menus = require('menus')
	local s = menus.u32(0) .. menus.u32(npc) .. string.char(param0 or 0) .. string.rep('\0', 0x28 - 0x09)
	s = s .. menus.u16(index) .. menus.u16(zone) .. menus.u16(menu)
	return s .. string.rep('\0', 4)
end

local fails = 0
function check(c, what, x) if not c then fails = fails + 1; print('FAIL: ' .. what .. (x ~= nil and ('  [' .. tostring(x) .. ']') or '')) else print('ok   ' .. what) end end
function done() print(fails == 0 and 'ALL PASS' or (fails .. ' FAILED')) end
