--[[
SeggsyTime: known facts about Odyssey (Rabao, the Odyssey moogle, the Veridical Conflux, Sheol).
Numbers are facts about the game (NPC and menu IDs, menu option values, item / key item / buff IDs),
as established by the FFXI addon community and used by the OdyPro and SheolHelper addons.
If Square Enix changes a menu, teach SeggsyTime the new one with //st learn (see menus.lua):
learned menus replace the built-in recipes below.
]]

local F = {}

F.RABAO = 247
F.ODYSSEY_ZONES = {[279] = true, [298] = true}   -- Walk of Echoes [P1] / [P2]

-- NPCs
F.MOOGLE  = {id = 17789079, index = 151, menu = 2001, name = 'Odyssey moogle'}
F.CONFLUX = {id = 17789076, index = 148, name = 'Veridical Conflux', menu_queue = 172, menu_enter = 176}

-- Key items, items, buffs
F.KI_MOGLOPHONE = 3212
F.KI_MOGLOPHONE_II = {3234, 3235, 3236}
F.ITEM_AMPLIFIER = 6608
F.ITEM_AMPLIFIER_NAME = 'Moogle Amplifier'
F.BUFF_AMPLIFIED = 629

-- Costs / timers
F.MOGLOPHONE_COOLDOWN = 20 * 3600    -- a new moglophone every 20 hours
F.MOGLOPHONE_II_COST = 3000          -- segments each
F.AMPLIFIERS_MIN_SEGMENTS = 13500    -- the moogle sells amplifiers once you have more than this
F.MAX_AMPLIFIERS = 3

-- Menu option values. The 32-bit option field: low 16 bits = the choice, high 16 bits = extra data.
F.CLOSE = 0x40000000                 -- "done" / close the conversation

-- The moogle's opening menu says whether you have unfinished business (a reward waiting):
-- first menu parameter byte 0 = clear; 100 / 108 = something to collect first.
F.MOOGLE_BUSY_PARAMS = {[100] = true, [108] = true}

-- Recipes: what to choose in each menu. steps = {option, automated, seconds before sending}.
F.RECIPES = {}

F.RECIPES.moglophone = function()
	return {npc = F.MOOGLE, menu = F.MOOGLE.menu, check_clear = true, steps = {
		{1, true, 1.0},
		{4, false, 2.0},
	}}
end

-- n = how many Moglophone IIs to get (1-3)
F.RECIPES.moglophone2 = function(n)
	return {npc = F.MOOGLE, menu = F.MOOGLE.menu, check_clear = true, steps = {
		{11, true, 1.0},
		{n * 256 + 12, true, 2.0},
		{n * 256 + 11, true, 1.5},
		{F.CLOSE, false, 2.0},
	}}
end

-- n = how many amplifiers to buy (1-3). The item ID rides in the high 16 bits.
F.RECIPES.amps = function(n)
	local item = F.ITEM_AMPLIFIER * 65536
	return {npc = F.MOOGLE, menu = F.MOOGLE.menu, check_clear = true, steps = {
		{11, true, 2.0},
		{item + n * 256 + 13, true, 1.0},
		{item + n * 256 + 11, true, 1.0},
		{F.CLOSE, false, 2.0},
	}}
end

-- z = 1 Sheol A, 2 Sheol B, 3 Sheol C, 4 Sheol Gaol
F.RECIPES.queue = function(z)
	return {npc = F.CONFLUX, menu = F.CONFLUX.menu_queue, steps = {
		{z, true, 1.5},
		{z, false, 0.5},
	}}
end

F.RECIPES.enter = function()
	return {npc = F.CONFLUX, menu = F.CONFLUX.menu_enter, steps = {
		{1, true, 1.5},
		{2, false, 3.0},
	}}
end

F.ZONE_NAMES = {'Sheol A', 'Sheol B', 'Sheol C', 'Sheol Gaol'}

-- Sheol instances, from bits 12-23 of a monster's ID
F.INSTANCES = {[1019] = 1, [1020] = 1, [1021] = 2, [1022] = 2, [1023] = 3, [1024] = 3}

-- NPCs that mean you're standing in the Odyssey lobby (no amplifier use there)
F.LOBBY_NPCS = {'Porter Moogle', 'Pilgrim Moogle', 'Veridical Conflux'}

-- Monster abilities that make a mob untouchable for a while: skip it
F.IMMUNE_ABILITIES = {['Invincible'] = true, ['Perfect Dodge'] = true}
F.IMMUNE_SECONDS = 30

-- Notorious monsters by Sheol (name fragments, lower case)
F.NMS = {
	[1] = {'aegypius', 'ailuros', 'brachys', 'cynara', 'damysus', 'dione', 'eurytus', 'gloios', 'harpe',
	       'kusarikku', 'leucippe', 'megaera', 'physis', 'ptelea', 'salmandra', 'tipuli'},
	[2] = {'akidu', 'allergorhai', 'apollinaris', 'azdaha', 'bendigeidfran', 'bes', 'chelamma', 'chnubis',
	       'malefis', 'lokberry', 'fornax', 'gandji', 'gravehaunter', 'ishum', 'kuk', 'langmeidong',
	       'man-kheper-re', 'maude', 'nerites', 'ptesan', 'shara', 'simir', 'spyrysyon', 'tabitjet',
	       'taniwha', 'tripix', 'zacatzontli'},
	[3] = {'asena', 'steward', 'dabbat', 'lotanu', 'bygul', 'kurmajara', 'wayra tata'},
}

-- Weapon skill (res.items[].skill) -> physical damage type
F.WEAPON_TYPES = {
	[1] = 'blunt',    -- Hand-to-Hand
	[2] = 'piercing', -- Dagger
	[3] = 'slashing', -- Sword
	[4] = 'slashing', -- Great Sword
	[5] = 'slashing', -- Axe
	[6] = 'slashing', -- Great Axe
	[7] = 'slashing', -- Scythe
	[8] = 'piercing', -- Polearm
	[9] = 'slashing', -- Katana
	[10] = 'slashing', -- Great Katana
	[11] = 'blunt',   -- Club
	[12] = 'blunt',   -- Staff
}

return F
