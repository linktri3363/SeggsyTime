--[[
SeggsyTime weapon swap: in Sheol A/B/C, looks up your target's slashing / piercing / blunt
resistance and asks GearSwap for the weapon set you chose for the best damage type.

Rules:
  - only when the best type beats your current weapon's type by at least `threshold` (default 0.25)
  - ties keep your current weapon (or prefer slashing > piercing > blunt)
  - never on the jobs you list (default PLD, RUN: tanking)
  - swapping your main weapon resets TP, so above `tp_limit` (default 1000) it waits for your
    weapon skill (up to 15 seconds) instead of throwing the TP away
]]

local A = {}

A.TYPES = {'slashing', 'piercing', 'blunt'}

-- data: {resistances = table, types = table} (data/resistances.lua, data/types.lua)
function A.load(resistances, types)
	A.res, A.types, A.family_type = resistances, {}, {}
	for fam, list in pairs(types) do
		if fam ~= '_extra' then
			A.types[fam] = list[1]
			for i = 2, #list do A.family_type[list[i]] = fam end
		end
	end
	for fam, names in pairs(types._extra or {}) do
		for _, n in ipairs(names) do A.family_type[n] = fam end
	end
end

-- "Nostos Crab" -> "Crab", "Agon Fighter" -> "Fighter", NMs keep their names
function A.family(name)
	if not name then return nil end
	if name:find('^Nostos ') or name:find('^Agon ') then return (name:gsub('^%a+%s', '')) end
	return name
end

-- {slashing = x, piercing = y, blunt = z} for a mob name, or nil when unknown
function A.values(name)
	local fam = A.family(name)
	local r = A.res and A.res[fam]
	local t = fam and A.family_type[fam]
	if not r or not t then return nil end
	local resisted = (A.types[t] or ''):lower()   -- the type this family takes a 0.5 penalty on
	local v = {}
	for i, w in ipairs(A.TYPES) do
		v[w] = r[i] - ((w == resisted) and 0.5 or 0)
	end
	return v
end

-- The type to switch to, or nil to stay. current: your weapon's type (or nil if unknown)
function A.decide(values, current, threshold)
	if not values then return nil end
	threshold = threshold or 0.25
	local best, bv
	for _, w in ipairs(A.TYPES) do
		local x = values[w]
		if not bv or x > bv + 1e-9 or (math.abs(x - bv) < 1e-9 and w == current) then best, bv = w, x end
	end
	if not best or best == current then return nil end
	if current and values[current] and bv - values[current] < threshold - 1e-9 then return nil end
	return best
end

return A
