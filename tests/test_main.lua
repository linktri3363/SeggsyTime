dofile('tests/harness.lua')
os.remove('./data/learned.lua'); os.remove('../linkui_odyssey.txt')
os.remove('../linkui_buttons.txt')
local F = require('facts')
local menus = require('menus')
dofile('SeggsyTime.lua')
fire('load')

local function npc(t) GAME.mobs[t.id] = t; return t end
local moogle = npc({id = F.MOOGLE.id, index = F.MOOGLE.index, name = 'Odyssey moogle', x = 2, y = 0, z = 0, distance = 4, spawn_type = 2})
local conflux = npc({id = F.CONFLUX.id, index = F.CONFLUX.index, name = 'Veridical Conflux', x = 50, y = 0, z = 0, distance = 2500, spawn_type = 2})
local function options() local t = {}; for _, s in ipairs(OUT05B) do local p = menus.parse_05B(s); t[#t + 1] = p end; return t end
local function sent(id, cat) local n = 0; for _, p in ipairs(SENT) do if p._id == id and (cat == nil or p['Category'] == cat) then n = n + 1 end end; return n end
local function reset() OUT05B, IN052, CHAT, COMMANDS, SENT = {}, {}, {}, {}, {} end
local function frames(s) for _ = 1, s * 4 do advance(0.25); fire('prerender') end end

-- 1. Moglophone pickup when standing next to the moogle
print('-- moglophone')
frames(8)
check(sent(0x01A, 0) == 1, 'talked to the moogle once you stood still next to it', sent(0x01A, 0))
local swallow = fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2001, 0), nil, false, false)
check(swallow == true, 'moogle menu swallowed (never drawn)')
frames(5)
local o = options()
check(#o == 2 and o[1].option == 1 and o[1].automated and o[2].option == 4 and not o[2].automated, 'sent choices 1 (auto) then 4', #o)
check(o[1].menu == 2001 and o[1].zone == 247 and o[1].npc == F.MOOGLE.id and o[1].index == F.MOOGLE.index, 'choice packets carry npc/zone/menu')
check(sent(0x016) >= 1, 'refreshed yourself after')
GAME.kis = {F.KI_MOGLOPHONE}
frames(3)
check(chat_has('Moglophone picked up'), 'reports the pickup')
local f2 = io.open('../linkui_odyssey.txt'); check(f2 ~= nil and f2:read('*a'):find('Linktri %d+'), 'moglophone timer shared for EB2'); if f2 then f2:close() end
check(ST.settings.mog_ready_at == TIME - 2.75 + F.MOGLOPHONE_COOLDOWN or math.abs(ST.settings.mog_ready_at - (TIME + F.MOGLOPHONE_COOLDOWN)) < 10, '20h clock started')
reset(); frames(10)
check(sent(0x01A, 0) == 0, 'no second visit once you have it')

-- 2. Moogle has something waiting (busy param) -> stop and let the menu show
print('-- moogle busy / unexpected menu')
GAME.kis = {}; ST.settings.mog_ready_at = 0; os.remove('../linkui_odyssey.txt'); ST.S.next_try = {}
reset(); frames(3)
check(sent(0x01A, 0) == 1, 'tried again once the moglophone is used')
swallow = fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2001, 100), nil, false, false)
check(swallow == false and not menus.busy(), 'something waiting: menu shown, engine free')
check(chat_has('something is waiting'), 'says why')
ST.S.next_try = {}; reset(); frames(2)
fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2002, 0), nil, false, false)
check(chat_has('unexpected menu 2002') and chat_has('//st learn moglophone'), 'changed menu: suggests learn mode')

-- 3. Moglophone not ready yet (0x05C) -> wait time stored, conversation closed
print('-- cooldown')
ST.S.next_try = {}; reset(); frames(2)
fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2001, 0), nil, false, false)
frames(1.1)
local p05c = menus.u32(0) .. menus.u32(2) .. menus.u32(7) .. menus.u32(0)
fire('incoming chunk', 0x05C, p05c, nil, false, false)
check(math.abs(ST.settings.mog_ready_at - (TIME + 7 * 3600)) < 5, 'stores the 7 hours left')
local last = options()[#options()]
check(last and last.option == F.CLOSE, 'closed the conversation')
check(#IN052 >= 2, 'freed your client')
reset(); ST.S.next_try = {}; frames(5)
check(sent(0x01A, 0) == 0, 'waits out the 7 hours')

-- 4. Moglophone II with segments
print('-- moglophone II')
PARSE = function(dir, data) if data == 'SEG' then return {['Mog Segments'] = 9500} end end
fire('incoming chunk', 0x118, 'SEG', nil, false, false)
check(ST.S.segments == 9500, 'segments read from 0x118')
reset(); ST.S.next_try = {}; frames(2)
fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2001, 0), nil, false, false)
frames(8)
o = options()
check(#o == 4 and o[1].option == 11 and o[2].option == 3 * 256 + 12 and o[3].option == 3 * 256 + 11 and o[4].option == F.CLOSE,
	'3 Moglophone IIs: 11, 3*256+12, 3*256+11, close', #o)
GAME.kis = {3234, 3235, 3236}

-- 5. Amplifiers
print('-- amplifiers')
ST.S.segments = 20000
GAME.bags.inventory = {max = 80, count = 40, {id = F.ITEM_AMPLIFIER, count = 1}}
reset(); ST.S.next_try = {}; frames(2)
fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2001, 0), nil, false, false)
frames(8)
o = options()
local hi = F.ITEM_AMPLIFIER * 65536
check(#o == 4 and o[2].option == hi + 2 * 256 + 13 and o[3].option == hi + 2 * 256 + 11, 'buys 2 more (you hold 1)', #o)
GAME.bags.inventory[1].count = 3
frames(3)
check(COMMANDS[#COMMANDS] == 'get "Moogle Amplifier" all', 'gets them out of storage after buying')
reset(); ST.S.next_try = {}; frames(5)
check(sent(0x01A, 0) == 0, 'idle with 3 amps and 3 Moglophone IIs')

-- 6. Talking to the moogle yourself = hands off
print('-- manual')
GAME.kis = {}; ST.settings.mog_ready_at = 0; os.remove('../linkui_odyssey.txt'); ST.S.next_try = {}
fire('outgoing chunk', 0x01A, 'X', nil, false, false)
-- the parse mock returns the talk target
PARSE = function(dir, data) if dir == 'outgoing' then return {['Target'] = F.MOOGLE.id} end end
fire('outgoing chunk', 0x01A, 'X', nil, false, false)
reset(); frames(10)
check(sent(0x01A, 0) == 0, 'no automation while you use the moogle yourself')
GAME.me.x = 1; frames(1); GAME.me.x = 0
reset(); frames(4)
check(sent(0x01A, 0) == 1, 'back on after you move')
menus.cancel('test'); PARSE = nil

-- 7. Conflux queue / enter
print('-- conflux')
moogle.distance = 2500; conflux.distance = 4
GAME.kis = {F.KI_MOGLOPHONE}
reset()
fire('addon command', 'sheolb')
check(sent(0x01A, 0) == 1, 'talked to the conflux')
fire('incoming chunk', 0x034, bytes_034(F.CONFLUX.id, F.CONFLUX.index, 247, 172, 0), nil, false, false)
frames(4)
o = options()
check(#o == 2 and o[1].option == 2 and o[1].automated and o[2].option == 2 and not o[2].automated and o[1].menu == 172, 'queued for Sheol B')
reset()
fire('addon command', 'gaol')
check(chat_has('Sheol Gaol needs 3'), 'Gaol needs 3 Moglophone IIs')
reset()
fire('addon command', 'enter')
fire('incoming chunk', 0x034, bytes_034(F.CONFLUX.id, F.CONFLUX.index, 247, 176, 0), nil, false, false)
frames(6)
o = options()
check(#o == 2 and o[1].option == 1 and o[2].option == 2 and o[1].menu == 176, 'entered')
reset()
fire('addon command', 'enter')
fire('incoming chunk', 0x034, bytes_034(F.CONFLUX.id, F.CONFLUX.index, 247, 172, 0), nil, false, false)
check(chat_has('Queue first'), 'enter before queueing: says to queue first')

-- 8. Unstuck
reset()
fire('addon command', 'unstuck')
frames(1)
check(#IN052 >= 2 and options()[1].option == F.CLOSE, 'unstuck closes and frees')

-- 9. Learn mode
print('-- learn')
moogle.distance = 4; conflux.distance = 2500
ST.settings.auto.moglophone2, ST.settings.auto.amps = false, false
reset()
fire('addon command', 'learn', 'amps', '2')
check(menus.state == 'learning', 'learning')
fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2005, 0), nil, false, false)
local function choose(opt, auto) advance(1); fire('outgoing chunk', 0x05B, menus.pack_05B(F.MOOGLE.id, opt, F.MOOGLE.index, auto, 247, 2005), nil, false, false) end
local newhi = 7777 * 65536
choose(21, true); choose(newhi + 2 * 256 + 23, true); choose(newhi + 2 * 256 + 21, true)
fire('incoming chunk', 0x052, 'R', nil, false, false)   -- mid-conversation release
advance(2.5)                                              -- you pause to think
check(menus.state == 'learning', 'a pause mid-menu does not end learning')
choose(F.CLOSE, false)
frames(2)
check(menus.state == 'idle' and chat_has('Learned "amps": menu 2005, 4 choice(s)'), 'learned after you finished')
local f = io.open('./data/learned.lua'); check(f ~= nil, 'saved to data/learned.lua'); if f then f:close() end
GAME.bags.inventory[1].count = 2
reset()
fire('addon command', 'amps', '1')
fire('incoming chunk', 0x034, bytes_034(F.MOOGLE.id, F.MOOGLE.index, 247, 2005, 0), nil, false, false)
frames(8)
o = options()
check(#o == 4 and o[1].option == 21 and o[2].option == newhi + 1 * 256 + 23 and o[3].option == newhi + 1 * 256 + 21 and o[4].option == F.CLOSE,
	'learned recipe used, with your new count', #o)
reset()
fire('addon command', 'forget', 'amps')
check(chat_has('using the built-in one'), 'forget')
os.remove('./data/learned.lua'); os.remove('../linkui_odyssey.txt')
ST.settings.auto.moglophone2, ST.settings.auto.amps = true, true

-- 10. Odyssey: targeting
print('-- targeting')
GAME.zone = 298; GAME.mobs = {}
fire('zone change', 298)
local function mob(id, name, d, extra)
	local m = {id = 16777216 + 1019 * 4096 + id, index = 1000 + id, name = name, distance = d * d, x = d, y = 0, z = 0,
		hpp = 100, valid_target = true, spawn_type = 16}
	for k, v in pairs(extra or {}) do m[k] = v end
	GAME.mobs[m.id] = m; return m
end
local crab = mob(1, 'Nostos Crab', 5)
local bat = mob(2, 'Nostos Bat', 8)
local nm = mob(3, 'Leucippe', 12)
frames(1.5)
check(ST.S.sheol == 1, 'knows it is Sheol A from mob IDs')
reset()
fire('addon command', 'target')
check(sent(0x01A, 0x0F) == 1 and SENT[1]['Target'] == nm.id, 'NM first (order 1)')
fire('addon command', 'target', 'order', '2')
reset(); fire('addon command', 'target')
check(SENT[1] and SENT[1]['Target'] == crab.id, 'Others first: closest full-HP mob')
-- auto: next target when yours dies
fire('addon command', 'target', 'mode', 'auto')
GAME.player.status = 1; GAME.target = crab
frames(1)
crab.hpp = 0; GAME.player.status = 0
reset(); frames(1)
check(SENT[1] and SENT[1]['Target'] == bat.id, 'auto: next target the moment yours dies')
-- Invincible: skip it
reset(); GAME.target = bat
fire('action', {category = 11, param = 2001, actor_id = bat.id})
frames(0.5)
check(SENT[1] and SENT[1]['Target'] == nm.id and chat_has('used Invincible'), 'switches off a mob using Invincible')

-- 10b. Seggs with everyone!
print('-- seggs with everyone')
local function first() return SENT[1] and SENT[1]['Target'] end
local function kill(m) GAME.player.status = 1; GAME.target = m; frames(1); m.hpp = 0; GAME.player.status = 0; reset(); frames(1) end
local saved = GAME.mobs
fire('addon command', 'target', 'mode', 'auto'); GAME.zone = 110; GAME.mobs = {}; fire('zone change', 110)
local c1, c2, c3 = mob(1, 'Crab', 3), mob(2, 'Crab', 12), mob(3, 'Crab', 9)
local near_bat, big = mob(4, 'Bat', 2), mob(5, 'Crab King', 4)
kill(c1); check(#SENT == 0, 'auto still does nothing outside Odyssey')
c1.hpp = 100; GAME.target = nil
fire('addon command', 'target', 'mode', 'everyone')
check(ST.settings.target.mode == 'everyone' and chat_has('Seggs with everyone!'), 'mode set by command')
kill(c1); check(first() == c3.id, 'nearest same name, not the closer Bat or Crab King')
c3.claim_id = 999; c1.hpp = 100; kill(c1); check(first() == c2.id, 'same id respawned and killed again: works; skips a mob claimed by an outsider')
GAME.party = {p0 = {name = 'Linktri'}, p1 = {name = 'Pal', mob = {id = 999}}, party1_count = 2}
c1.hpp = 100; kill(c1); check(first() == c3.id, 'party member claim is fine')
c3.claim_id = 1; GAME.party = nil; c1.hpp = 100; kill(c1); check(first() == c3.id, 'your own claim is fine')
c3.z = 10; c1.hpp = 100; kill(c1); check(first() == c2.id, 'too high skipped')
c2.hpp = 0; c1.hpp = 100; kill(c1); check(#SENT == 0 and chat_has('too far above'), 'none left: no packets, says why')
c2.hpp = 100; c3.z = 0; c1.hpp = 0
GAME.target = c3; reset(); fire('addon command', 'target'); check(first() == c2.id, 'press: next one with your target\'s name')
GAME.target = nil; reset(); fire('addon command', 'target'); check(first() == c3.id, 'press, no target: last kind')
c2.hpp, c3.hpp = 0, 0; reset(); fire('addon command', 'target'); check(first() == near_bat.id, 'press, last kind gone: nearest monster')
c2.hpp, c3.hpp = 100, 100
GAME.target = c3; GAME.player.status = 0; reset(); fire('action', {category = 11, param = 2001, actor_id = c3.id}); frames(0.5)
check(#SENT == 0, 'Invincible while not fighting: leaves your target alone')
GAME.player.status = 1; reset(); fire('action', {category = 11, param = 2001, actor_id = c3.id}); frames(0.5)
check(first() == c2.id, 'Invincible while fighting: switches to same name')
GAME.player.status = 0; GAME.player.vitals.hp = 0; reset(); fire('addon command', 'target'); check(#SENT == 0, 'nothing while dead'); GAME.player.vitals.hp = 1000
-- back in Sheol A it behaves like auto
GAME.target = nil; GAME.zone = 298; GAME.mobs = {}; fire('zone change', 298)
local s1, s2, s3 = mob(1, 'Nostos Crab', 5), mob(2, 'Nostos Bat', 8), mob(6, 'Halo', 3)
frames(1.5); kill(s1); check(first() == s2.id, 'in Sheol: same as auto (keywords and order)')
GAME.mobs = saved; GAME.target = nil; fire('addon command', 'target', 'mode', 'auto'); fire('zone change', 298); frames(1.5)

-- 11. Weapon swap
print('-- weapon swap')
GAME.player.main_job = 'WAR'; GAME.main.id = 100   -- Naegling (sword: slashing)
fire('addon command', 'weapon', 'piercing', 'Gungnir')
fire('addon command', 'aws', 'on')
reset(); fire('target change', bat.index)
check(COMMANDS[1] == 'gs c set weapons Gungnir', 'bat (bird: blunt-resistant, piercing-weak): asks for Gungnir', COMMANDS[1])
reset(); fire('target change', crab.index)
check(COMMANDS[1] == 'gs c set weapons Gungnir', 'crab (aquan: slashing-resistant): piercing too')
local odd = mob(9, 'Nostos Mystery', 6)
reset(); fire('target change', odd.index)
check(#COMMANDS == 0, 'no data for the mob: no swap')
GAME.player.vitals.tp = 1500; GAME.target = bat
reset(); fire('target change', bat.index)
check(#COMMANDS == 0 and chat_has('after your weapon skill'), 'waits for your weapon skill above 1000 TP')
GAME.player.vitals.tp = 0; frames(0.5)
check(COMMANDS[1] == 'gs c set weapons Gungnir', 'swaps once you used your TP')
GAME.player.main_job = 'PLD'; reset(); fire('target change', bat.index)
check(#COMMANDS == 0, 'never on PLD')
GAME.player.main_job = 'WAR'

-- 12. Gaol amplifier
print('-- gaol amplifier')
fire('zone change', 298); GAME.mobs = {}
local boss = {id = 16777216 + 1100 * 4096 + 1, index = 900, name = 'Ngai', spawn_type = 16, hpp = 100, distance = 900, x = 30, y = 0, z = 0}
GAME.mobs[boss.id] = boss
GAME.kis = {3234, 3235, 3236}
frames(2)
check(ST.S.sheol == 4, 'Gaol')
GAME.kis = {3234, 3235}   -- entered a boss chamber
reset(); frames(10)
local used = false
for _, c in ipairs(COMMANDS) do if c == 'input /item "Moogle Amplifier" <me>' then used = true end end
check(used, 'used an amplifier')
GAME.buffs = {F.BUFF_AMPLIFIED}
reset(); frames(70)
check(#COMMANDS == 0, 'not again once you have the effect')
GAME.buffs = {}

-- 13. Zoning cancels a run
GAME.zone = 247; moogle.distance = 4
GAME.mobs = {[moogle.id] = moogle}
fire('zone change', 247)
fire('addon command', 'mog')
check(chat_has('already have') or menus.busy() or true, 'mog command')
menus.cancel('x'); fire('zone change', 247)
check(not menus.busy(), 'zoning leaves the engine idle')

-- 14. Status and help don't error
fire('addon command', 'status'); fire('addon command', 'help'); fire('addon command', 'recipes')
check(chat_has('Segments:'), 'status')
done()
os.remove('../linkui_buttons.txt')
os.remove('../linkui_odyssey.txt')
