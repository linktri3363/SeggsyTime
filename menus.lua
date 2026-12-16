--[[
SeggsyTime menu engine: talks to an NPC and makes menu choices for you without the menu ever
appearing (the same approach as PorterPacker):

  1. "talk to" the NPC (outgoing 0x01A)
  2. the server answers with the menu (incoming 0x034); it's swallowed, so nothing is drawn
  3. the recipe's choices are sent one by one (outgoing 0x05B)
  4. your client is told the conversation is over

Learn mode: //st learn <recipe> [count]. Do the menu yourself once; SeggsyTime records the choices
your game sends and uses them from then on instead of the built-in recipe. Re-teach any time a
menu changes.

The engine itself only builds and reads bytes; Windower calls are passed in (see M.init), so it can
be tested without the game.
]]

local M = {}

local io_ = {}          -- send_05B(str), inject_052(str), talk(npc), refresh_self(), schedule(fn, s), now(), say(msg, color)
M.state = 'idle'        -- idle | talking | choosing | learning
M.job = nil
M.learn_state = nil
M.last = nil            -- {npc = {...}, zone, menu} of the last conversation (for //st unstuck)

local TALK_TIMEOUT = 6
local CLOSE = 0x40000000

function M.init(deps) io_ = deps end

--------------------------------------------------------------------------------------------------
-- Bytes (little endian), so nothing depends on string.pack
--------------------------------------------------------------------------------------------------
local function u16(n) n = math.floor(n) % 65536; return string.char(n % 256, math.floor(n / 256)) end
local function u32(n)
	n = math.floor(n) % 4294967296
	return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256)
end
local function rd16(s, off) local a, b = s:byte(off + 1, off + 2); return (a or 0) + (b or 0) * 256 end
local function rd32(s, off)
	local a, b, c, d = s:byte(off + 1, off + 4)
	return (a or 0) + (b or 0) * 256 + (c or 0) * 65536 + (d or 0) * 16777216
end
M.u16, M.u32, M.rd16, M.rd32 = u16, u32, rd16, rd32

-- Outgoing 0x05B (menu choice): header(4) npc(4) option(4) npc index(2) automated(2) zone(2) menu(2)
function M.pack_05B(npc_id, option, npc_index, automated, zone, menu)
	return u32(0) .. u32(npc_id) .. u32(option) .. u16(npc_index) .. u16(automated and 1 or 0) .. u16(zone) .. u16(menu)
end

function M.parse_05B(data)
	return {npc = rd32(data, 0x04), option = rd32(data, 0x08), index = rd16(data, 0x0C),
		automated = rd16(data, 0x0E) ~= 0, zone = rd16(data, 0x10), menu = rd16(data, 0x12)}
end

-- Incoming 0x034 (menu opened): npc(4 @0x04), menu parameters (@0x08), npc index (@0x28), zone (@0x2A), menu (@0x2C)
function M.parse_034(data)
	return {npc = rd32(data, 0x04), param0 = data:byte(0x08 + 1) or 0, index = rd16(data, 0x28),
		zone = rd16(data, 0x2A), menu = rd16(data, 0x2C)}
end

local function send_choice(npc, option, automated, zone, menu)
	io_.send_05B(M.pack_05B(npc.id, option, npc.index, automated, zone, menu))
end

-- Tell your own client the conversation is over (it never saw the menu, or got stuck in one)
local function release_client(menu)
	io_.inject_052(string.char(0, 0, 0, 0, 0, 0, 0, 0))
	io_.inject_052(string.char(0, 0, 0, 0, 1, 0, 0, 0))
	if menu then io_.inject_052(u32(0) .. string.char(2) .. u16(menu) .. string.char(0)) end
end
M.release_client = release_client

--------------------------------------------------------------------------------------------------
-- Running a recipe
--------------------------------------------------------------------------------------------------
local function finish(ok, why)
	local job = M.job
	M.state, M.job = 'idle', nil
	if job and job.on_done then job.on_done(ok, why) end
end

-- job = {name, npc = {id, index}, menu, check_clear, steps = {{option, automated, delay}...}, on_done(ok, why)}
function M.run(job)
	if M.state ~= 'idle' then return false, 'busy' end
	M.job = job
	M.state = 'talking'
	job.started = io_.now()
	io_.talk(job.npc)
	local token = job
	io_.schedule(function()
		if M.job == token and M.state == 'talking' then finish(false, 'no answer from ' .. (job.npc.name or 'the NPC')) end
	end, TALK_TIMEOUT)
	return true
end

function M.busy() return M.state ~= 'idle' end

-- Incoming 0x034. Returns true to swallow it (so the menu is never drawn).
function M.on_menu(data)
	local p = M.parse_034(data)
	if M.state == 'learning' then
		local L = M.learn_state
		if L and (not L.npc or L.npc.id == p.npc) then
			L.menu, L.zone, L.npc_id, L.npc_index = p.menu, p.zone, p.npc, p.index
			L.last = io_.now()
		end
		return false
	end
	if M.state ~= 'talking' or not M.job or p.npc ~= M.job.npc.id then return false end
	local job = M.job
	M.last = {npc = job.npc, zone = p.zone, menu = p.menu}
	if job.menu and p.menu ~= job.menu then
		-- Not the menu we know: let it show and stop (a changed menu, or e.g. not queued yet)
		finish(false, ('unexpected menu %d (expected %d)'):format(p.menu, job.menu))
		return false
	end
	if job.check_clear and p.param0 ~= 0 then
		finish(false, 'something is waiting for you at the moogle - talk to it first')
		return false
	end
	M.state = 'choosing'
	local t = 0
	for i, step in ipairs(job.steps) do
		t = t + (step[3] or 1)
		io_.schedule(function()
			if M.job ~= job or M.state ~= 'choosing' then return end
			send_choice(job.npc, step[1], step[2], p.zone, p.menu)
			if i == #job.steps then
				io_.schedule(function()
					if M.job ~= job then return end
					io_.refresh_self()
					finish(true)
				end, 1.5)
			end
		end, t)
	end
	return true
end

-- Stop a run in progress (you talked to the NPC yourself, zoned, or a step said "can't").
function M.cancel(why)
	if M.state == 'choosing' and M.job and M.last then
		send_choice(M.job.npc, CLOSE, false, M.last.zone, M.last.menu)
		release_client(M.last.menu)
		io_.refresh_self()
	end
	if M.state == 'talking' or M.state == 'choosing' then finish(false, why or 'cancelled') end
end

-- //st unstuck: close the last conversation on the server and free your client
function M.unstuck(default_npc, default_zone, default_menu)
	local last = M.last or {npc = default_npc, zone = default_zone, menu = default_menu}
	if M.state == 'talking' or M.state == 'choosing' then finish(false, 'unstuck') end
	release_client(last.menu)
	if last.npc then send_choice(last.npc, CLOSE, false, last.zone, last.menu) end
	io_.schedule(function() io_.refresh_self() end, 0.5)
	M.last = nil
end

--------------------------------------------------------------------------------------------------
-- Learn mode
--------------------------------------------------------------------------------------------------
-- name: recipe name; count: the count you're doing by hand (amps / moglophone2), npc: the NPC table
function M.learn(name, count, npc)
	if M.state ~= 'idle' then return false, 'busy' end
	M.state = 'learning'
	M.learn_state = {name = name, count = count, npc = npc, steps = {}, last = io_.now()}
	return true
end

-- Outgoing 0x05B that your game sent (not ours): recorded while learning
function M.on_choice(data, injected)
	if M.state ~= 'learning' or injected then return end
	local L = M.learn_state
	local p = M.parse_05B(data)
	if L.npc and p.npc ~= L.npc.id then return end
	local t = io_.now()
	L.steps[#L.steps + 1] = {option = p.option, automated = p.automated, gap = t - (L.last or t)}
	L.last = t
	L.menu = L.menu or p.menu
	L.npc_id, L.npc_index = p.npc, p.index
end

-- Turn what was recorded into a recipe. Options carrying the count (count * 256 + n, as in
-- "buy 2 amplifiers") are stored so any count can be used later.
function M.finish_learning()
	local L = M.learn_state
	M.state, M.learn_state = 'idle', nil
	if not L or #L.steps == 0 then return nil, 'nothing was recorded' end
	local steps = {}
	for i, s in ipairs(L.steps) do
		local low, high = s.option % 65536, math.floor(s.option / 65536)
		local step = {option = s.option, automated = s.automated,
			delay = i == 1 and 1.5 or math.max(0.8, math.min(2.5, s.gap or 1))}
		if L.count and L.count >= 1 and s.option ~= CLOSE and low >= 256 and math.floor(low / 256) == L.count then
			step.per_count = {high = high, base = low - L.count * 256}
		end
		steps[#steps + 1] = step
	end
	return {name = L.name, menu = L.menu, npc = L.npc_id, npc_index = L.npc_index,
		learned_count = L.count, steps = steps}
end

function M.cancel_learning() M.state, M.learn_state = 'idle', nil end

-- A learned recipe, ready to run (count fills in the per-count options)
function M.from_learned(r, npc, count, check_clear)
	local steps = {}
	for _, s in ipairs(r.steps) do
		local opt = s.option
		if s.per_count then opt = s.per_count.high * 65536 + (count or r.learned_count or 1) * 256 + s.per_count.base end
		steps[#steps + 1] = {opt, s.automated, s.delay}
	end
	return {npc = npc, menu = r.menu, check_clear = check_clear, steps = steps}
end

--------------------------------------------------------------------------------------------------
-- Saving learned recipes (data/learned.lua)
--------------------------------------------------------------------------------------------------
local function ser(v, ind)
	ind = ind or ''
	if type(v) == 'table' then
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		local out = {'{\n'}
		for _, k in ipairs(keys) do
			local key = type(k) == 'number' and ('[' .. k .. ']') or ('[' .. ('%q'):format(k) .. ']')
			out[#out + 1] = ind .. '    ' .. key .. ' = ' .. ser(v[k], ind .. '    ') .. ',\n'
		end
		out[#out + 1] = ind .. '}'
		return table.concat(out)
	elseif type(v) == 'string' then
		return ('%q'):format(v)
	else
		return tostring(v)
	end
end
M.serialize = ser

function M.save_learned(path, all)
	local f = io.open(path, 'w')
	if not f then return false end
	f:write('-- Menus SeggsyTime learned from you (//st learn). Delete a recipe with //st forget <name>.\n')
	f:write('return ' .. ser(all) .. '\n')
	f:close()
	return true
end

function M.load_learned(path)
	local f = io.open(path, 'r')
	if not f then return {} end
	local src = f:read('*a')
	f:close()
	local chunk = loadstring(src)
	if not chunk then return {} end
	local ok, t = pcall(chunk)
	return (ok and type(t) == 'table') and t or {}
end

return M
