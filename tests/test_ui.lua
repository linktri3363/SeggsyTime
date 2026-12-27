dofile('tests/harness.lua')
os.remove('../linkui_buttons.txt')
-- another addon's button row already on screen
local f = io.open('../linkui_buttons.txt', 'w'); f:write('Hub 1083 935 46 20\nEB2 1133 935 46 20\n'); f:close()
dofile('SeggsyTime.lua')
fire('load')
local ui = require('ui')

local b = ui.button.win:get('b')
check(ui.button:is_shown() and b and b.box._shown, 'ST button shown on load')
local bx, by = ui.button.win:center('b')
check(ST.settings.ui.button.x == 1183 and ST.settings.ui.button.y == 935, 'joined the end of your button row', ST.settings.ui.button.x .. ',' .. ST.settings.ui.button.y)
check(b.label._text:find('ST'), 'labelled ST')

-- click the button: window opens
local function click(x, y) fire('mouse', 1, x, y, 0, false); fire('mouse', 2, x, y, 0, false) end
local function rclick(x, y) fire('mouse', 4, x, y, 0, false); fire('mouse', 5, x, y, 0, false) end
click(bx, by)
check(ui.is_open(), 'ST button opens the window')
local w = ui.widget('auto_mog')
check(w.box._shown and w.label._text:find('On'), 'Moglophone toggle shows On')

-- toggle the automatic moglophone off
local x, y = unpack(ui.rect('auto_mog'))
click(x, y)
check(ST.settings.auto.moglophone == false and ui.widget('auto_mog').label._text:find('Off'), 'toggle turns it off')
click(x, y)
check(ST.settings.auto.moglophone == true, 'and on again')

-- targeting mode cycles both ways
x, y = unpack(ui.rect('tmode'))
click(x, y); check(ST.settings.target.mode == 'auto', 'press -> auto')
click(x, y); check(ST.settings.target.mode == 'everyone' and ui.widget('tmode').label._text:find('Seggs with everyone!', 1, true), 'auto -> Seggs with everyone!')
rclick(x, y); check(ST.settings.target.mode == 'auto', 'right-click: back to auto')
rclick(x, y); rclick(x, y); check(ST.settings.target.mode == 'off', 'right-click goes back: auto -> press -> off')
x, y = unpack(ui.rect('torder'))
click(x, y); check(ST.settings.target.order == 2 and ui.widget('torder').label._text:find('Others > Agon > NM', 1, true), 'order cycles with its label')

-- hover help
x, y = unpack(ui.rect('unstuck'))
fire('mouse', 0, x, y, 0, false)
check(ui.widget('help').label._text:find('Stuck in a moogle'), 'hover shows help')

-- buttons call actions (not next to the conflux: says so)
CHAT = {}
x, y = unpack(ui.rect('q1')); click(x, y)
check(chat_has('Stand next to the Veridical Conflux'), 'Sheol A button runs the queue action')

-- status line
ST.S.segments = 123456
ui.render()
check(ui.widget('status').label._text:find('123,456', 1, true), 'status shows segments with commas')

-- Btn: turns the One-Touch Button off and on
x, y = unpack(ui.rect('otbtn')); click(x, y)
check(ST.settings.ui.show_button == false and not ui.button:is_shown(), 'Btn hides the ST button')
click(x, y)
check(ST.settings.ui.show_button == true and ui.button:is_shown(), 'Btn shows it again')

-- ? hides help, X closes
x, y = unpack(ui.rect('helpbtn')); click(x, y)
check(ST.settings.ui.show_help == false and not ui.widget('help').label._shown, '? hides the help line')
x, y = unpack(ui.rect('close')); click(x, y)
check(not ui.is_open(), 'X closes')
fire('addon command')
check(ui.is_open(), '//st opens it')
fire('addon command', 'ui')
check(not ui.is_open(), '//st ui closes it')

-- drag the ST button: it snaps next to EB2 and saves
fire('mouse', 1, bx, by, 0, false); fire('mouse', 0, 1250, 700, 0, false); fire('mouse', 2, 1250, 700, 0, false)
check(ST.settings.ui.button.x ~= 1183 and not ui.is_open(), 'drag moves it without opening the window')
check(ui.button:is_shown(), 'still shown')
-- every widget inside the window width
local W = 380
for _, wd in ipairs(ui.button.win.list) do end
fire('addon command')
local ok = true
for _, id in ipairs({'auto_mog', 'do_auto_mog', 'q1', 'q4', 'enter', 'tmode', 'targetnow', 'unstuck', 'help', 'close'}) do
	local wd = ui.widget(id); if wd.x < 0 or wd.x + wd.w > W then ok = false; print('   outside: ' .. id) end
end
check(ok, 'layout fits the window')
-- every line of every box fits its width (help shown for every hover tip too)
local lu = require('linkui')
local function fits(where)
	local bad = {}
	for _, wd in ipairs(ui.button.win.list) do end
	for _, id in ipairs({'title', 'status', 'h_moogle', 'h_conflux', 'h_inside', 'lbl_auto_mog', 'lbl_auto_mog2', 'lbl_auto_amps',
		'lbl_ampuse', 'lbl_aws', 'lbl_tmode', 'lbl_torder', 'help', 'tmode', 'torder', 'targetnow', 'unstuck'}) do
		local wd = ui.widget(id)
		if wd and wd.label then
			local limit = lu.chars(wd.w, 10)
			for line in (wd.label._text .. '\n'):gmatch('(.-)\n') do
				if lu.visible_len(line) > limit then bad[#bad + 1] = where .. ' ' .. id .. ' (' .. lu.visible_len(line) .. '>' .. limit .. '): ' .. line end
			end
		end
	end
	return bad
end
ST.S.segments = 99123456
ST.settings.target.mode = 'everyone'
GAME.bags.inventory = {max = 80, count = 1, {id = 6608, count = 1275}}
ST.S.msg = 'Moglophone II pickup failed: unexpected menu 2002 (learn it with //st learn)'
local x0, y0 = unpack(ui.rect('auto_mog')); fire('mouse', 0, 0, 0, 0, false)
ui.render()
local bad = fits('idle')
for _, id in ipairs({'auto_mog', 'auto_mog2', 'auto_amps', 'do_auto_mog', 'q1', 'enter', 'ampuse', 'aws', 'tmode', 'torder', 'targetnow', 'unstuck', 'otbtn'}) do
	local x, y = unpack(ui.rect(id)); fire('mouse', 0, x, y, 0, false)
	for _, b in ipairs(fits('hover ' .. id)) do bad[#bad + 1] = b end
end
for _, b in ipairs(bad) do print('   ' .. b) end
check(#bad == 0, 'all text fits inside the window', #bad)
local st = ui.widget('status').label._text
check(st:find('Amps \\cs%(%d+,%d+,%d+%)1,275') and not st:find('Amps[^\n]*/3'), 'amplifiers: plain count with commas')
fire('logout')
check(not ui.is_open() and not ui.button:is_shown(), 'logout hides window and button')
done()
os.remove('../linkui_buttons.txt')
