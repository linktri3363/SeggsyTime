--[[
SeggsyTime window (LinkUI) and its One-Touch Button ("ST").
Everything here calls into ST (set up by SeggsyTime.lua): settings, live state and actions.
]]

local ui = require('linkui')

local UI = {}
local C = ui.palette({on = {255, 52, 96, 64}, off = {255, 46, 50, 60}, header = {255, 38, 48, 66}})
local GOLD, DIM, WHITE, GREEN, RED = ui.GOLD, ui.DIM, ui.WHITE, ui.GREEN, ui.RED

local W, PAD, GAP, ROW_H = 380, 8, 4, 20
local open_ = false
local built = false
local tips = {}       -- widget id -> hover help

local function S() return ST.settings end

local win
win = ui.window{
	pos = function() return S().ui.pos end,
	save = function() ST.save() end,
	width = W,
	height = function() return UI.height or 300 end,
	font = function() return 'Consolas', 10 end,
	render = function() UI.render() end,
}

local function add(id, x, y, w, h, opts) return win:add(id, x, y, w, h, opts) end

--------------------------------------------------------------------------------------------------
-- One-Touch Button
--------------------------------------------------------------------------------------------------
local otb = ui.launcher{
	name = 'ST', label = 'ST', default_x = 660,
	pos = function() return S().ui.button end,
	set_pos = function(p) S().ui.button = p end,
	enabled = function() return S().ui.show_button ~= false end,
	on_click = function() UI.toggle() end,
	save = function() ST.save() end,
}
function UI.button_refresh() otb:refresh() end
function UI.button_reset() otb:reset() end
function UI.set_button(on)
	S().ui.show_button = on
	ST.save()
	otb:refresh()
	ST.say('ST button ' .. (on and 'on (click it to open this window; drag to move it).' or 'off. //st still opens the window.'))
	if open_ then UI.render() end
end
UI.button = otb

--------------------------------------------------------------------------------------------------
-- Layout
--------------------------------------------------------------------------------------------------
local TOGGLES = {
	{id = 'auto_mog',  label = 'Moglophone',    key = 'moglophone',  act = 'mog',  act_label = 'Get now',
	 tip = 'Picks up your moglophone when the 20-hour wait is over and you stand next to the moogle.'},
	{id = 'auto_mog2', label = 'Moglophone II', key = 'moglophone2', act = 'mog2', act_label = 'Get now',
	 tip = 'Gets Moglophone IIs (3,000 segments each) up to 3 when you stand next to the moogle.'},
	{id = 'auto_amps', label = 'Amplifiers',    key = 'amps',        act = 'amps', act_label = 'Buy now',
	 tip = 'Buys Moogle Amplifiers up to 3 when you have over 13,500 segments and a free inventory slot.'},
}

local function build()
	if built then return end
	built = true
	local y = 0
	add('bg', 0, 0, W, 10, {color = C.window, label = false})
	add('title', 0, y, W, 22, {color = C.bar, text = GOLD .. 'SeggsyTime' .. DIM .. '  Odyssey helper'})
	add('otbtn', W - 86, y + 2, 30, 18, {text = 'Btn', center = true, on_click = function() UI.set_button(S().ui.show_button == false) end})
	tips.otbtn = 'Turn the gold ST One-Touch Button on or off.'
	add('helpbtn', W - 52, y + 2, 22, 18, {text = '?', text_dy = 1, on_click = function()
		S().ui.show_help = not S().ui.show_help; ST.save(); UI.render() end})
	add('close', W - 26, y + 2, 22, 18, {text = 'X', text_dy = 1, on_click = function() UI.close() end})
	y = y + 22 + GAP

	add('status', PAD, y, W - 2 * PAD, 50, {color = C.slot, text = ''})
	y = y + 50 + GAP

	add('h_moogle', PAD, y, W - 2 * PAD, ROW_H, {color = C.header, text = GOLD .. 'Rabao moogle' .. DIM .. '  auto when you stand by it'})
	y = y + ROW_H + 2
	for _, t in ipairs(TOGGLES) do
		add('lbl_' .. t.id, PAD, y, 150, ROW_H, {color = C.entry, text = t.label})
		add(t.id, PAD + 154, y, 60, ROW_H, {center = true, on_click = function()
			S().auto[t.key] = not S().auto[t.key]; ST.save(); UI.render() end})
		add('do_' .. t.id, PAD + 218, y, W - 2 * PAD - 218, ROW_H, {text = t.act_label, center = true, on_click = function() ST.act[t.act]() end})
		tips[t.id], tips['lbl_' .. t.id] = t.tip, t.tip
		tips['do_' .. t.id] = 'Do it now (stand next to the moogle).'
		y = y + ROW_H + 2
	end
	y = y + GAP

	add('h_conflux', PAD, y, W - 2 * PAD, ROW_H, {color = C.header, text = GOLD .. 'Veridical Conflux' .. DIM .. '  queue, then enter'})
	y = y + ROW_H + 2
	local labels = {'Sheol A', 'Sheol B', 'Sheol C', 'Gaol', 'Enter'}
	local bw = math.floor((W - 2 * PAD - 4 * 4) / 5)
	for i, l in ipairs(labels) do
		local id = i <= 4 and ('q' .. i) or 'enter'
		add(id, PAD + (i - 1) * (bw + 4), y, bw, ROW_H, {text = l, center = true, color = i == 5 and C.go or nil,
			on_click = function() if i <= 4 then ST.act.queue(i) else ST.act.enter() end end})
		tips[id] = i <= 4 and ('Queue for ' .. l .. ' (stand next to the Veridical Conflux).') or 'Go in once your queue is ready.'
	end
	y = y + ROW_H + GAP + 2

	add('h_inside', PAD, y, W - 2 * PAD, ROW_H, {color = C.header, text = GOLD .. 'Inside Odyssey'})
	y = y + ROW_H + 2
	local rows = {
		{id = 'ampuse', label = 'Amplifier in Gaol', tip = 'Uses a Moogle Amplifier in a Gaol boss chamber when you don\'t have its effect.'},
		{id = 'aws', label = 'Weapon swap', tip = 'Switches your GearSwap weapon mode to your target\'s weakest damage type. Set modes: //st weapon slashing <mode>'},
		{id = 'tmode', label = 'Targeting', tip = 'Press: by key. Auto: next one when yours dies (Sheol). Seggs with everyone!: Auto in any zone, nearest mob with the same name.'},
		{id = 'torder', label = 'Target order', tip = 'Which group comes first: NMs, Agon mobs, or the rest (your keywords).'},
	}
	for _, r in ipairs(rows) do
		add('lbl_' .. r.id, PAD, y, 150, ROW_H, {color = C.entry, text = r.label})
		add(r.id, PAD + 154, y, W - 2 * PAD - 154, ROW_H, {center = true, on_click = function() UI.click(r.id, 1) end,
			on_right = function() UI.click(r.id, -1) end})
		tips[r.id], tips['lbl_' .. r.id] = r.tip, r.tip
		y = y + ROW_H + 2
	end
	add('targetnow', PAD, y, 180, ROW_H, {text = 'Target next', center = true, on_click = function() ST.act.target() end})
	tips.targetnow = 'Target the best next mob now. Bind it to a key: //bind f9 st target'
	add('unstuck', W - PAD - 180, y, 180, ROW_H, {text = 'Unstuck', center = true, on_click = function() ST.act.unstuck() end})
	tips.unstuck = 'Stuck in a moogle or conflux menu? This closes it and frees you.'
	y = y + ROW_H + GAP + 2

	UI.help_y = y
	add('help', PAD, y, W - 2 * PAD, 50, {color = C.help, text = '', visible = function() return S().ui.show_help end})
	UI.body_h = y
end

--------------------------------------------------------------------------------------------------
-- Clicks with more than two states
--------------------------------------------------------------------------------------------------
function UI.click(id, dir)
	local s = S()
	if id == 'ampuse' then s.auto.amp_use = not s.auto.amp_use
	elseif id == 'aws' then s.aws.on = not s.aws.on
	elseif id == 'tmode' then
		local i = 1
		local MODES = ST.T.MODES
		for k, m in ipairs(MODES) do if m == s.target.mode then i = k end end
		s.target.mode = MODES[(i - 1 + dir) % #MODES + 1]
	elseif id == 'torder' then
		local n = #ST.T.ORDERS
		s.target.order = ((tonumber(s.target.order) or 1) - 1 + dir) % n + 1
	end
	ST.save()
	UI.render()
end

--------------------------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------------------------
local function fmt_int(n)
	local s = tostring(math.floor(n or 0))
	local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
	return (out:gsub('^,', ''))
end

local function onoff(wdg, on)
	win:set_text(wdg, on and (GREEN .. 'On') or (DIM .. 'Off'))
end

function UI.render()
	if not open_ then return end
	local s = S()
	local c = ST.counts()
	local left = (c.ready_at or 0) - os.time()
	local mog = c.mog and (GREEN .. 'yes') or (left > 0 and (DIM .. ('in %dh%02dm'):format(math.floor(left / 3600), math.floor(left % 3600 / 60))) or (GOLD .. 'ready'))
	-- Three short lines so nothing runs past the window: amounts / moglophones / what's happening
	local n = ui.chars(W - 2 * PAD, 10)
	win:set_text('status', WHITE .. 'Segments ' .. GOLD .. (c.segments and fmt_int(c.segments) or '?') ..
		WHITE .. '   Amps ' .. GOLD .. fmt_int(c.amps) ..
		'\n' .. WHITE .. 'Moglophone ' .. mog .. WHITE .. '   II ' .. GOLD .. c.mog2 .. WHITE .. '/3' ..
		'\n' .. DIM .. ui.short(ST.S.msg ~= '' and ST.S.msg or 'Ready.', n) .. '\\cr')
	for _, t in ipairs(TOGGLES) do onoff(t.id, s.auto[t.key]) end
	onoff('ampuse', s.auto.amp_use)
	onoff('aws', s.aws.on)
	local mode = s.target.mode or 'press'
	win:set_text('tmode', (mode == 'off' and DIM or GREEN) .. (ST.T.MODE_LABELS[mode] or mode))
	local o = ST.T.ORDERS[tonumber(s.target.order) or 1] or ST.T.ORDERS[1]
	win:set_text('torder', WHITE .. o.label)
	win:set_text('otbtn', (s.ui.show_button ~= false and GOLD or DIM) .. 'Btn')

	for _, w in ipairs(win.list) do
		if w.on_click then
			local base = w.color
			if w.id == 'enter' then base = C.go end
			win:set_color(w, win.hovered == w.id and C.hover or (base or C.button))
		end
	end
	local tip = tips[win.hovered or '']
	win:set_text('help', ui.wrap(tip and (WHITE .. tip)
		or (DIM .. 'Hover anything for help. Right-click cycles backwards. //st help lists the commands.'),
		ui.chars(W - 2 * PAD, 10), 3))
	local bg = win:get('bg')
	win:resize(bg, W, UI.height)
	win:apply_visibility()
end

function UI.refresh()
	if open_ then UI.render() end
end
ST.ui_refresh = function() if open_ then UI.render() end end

--------------------------------------------------------------------------------------------------
-- Open / close / mouse
--------------------------------------------------------------------------------------------------
function UI.open()
	build()
	open_ = true
	UI.height = UI.body_h + (S().ui.show_help and 54 or 4)
	win:open()
	UI.render()
end

function UI.close()
	open_ = false
	win:close()
end

function UI.toggle() if open_ then UI.close() else UI.open() end end
function UI.is_open() return open_ end
function UI.widget(id) return win:get(id) end
function UI.rect(id) local x, y = win:center(id); return x and {x, y} end

function UI.mouse(kind, x, y, delta)
	if otb:mouse(kind, x, y, delta) then return true end
	if not open_ then return false end
	UI.height = UI.body_h + (S().ui.show_help and 54 or 4)
	return win:mouse(kind, x, y, delta)
end

return UI
