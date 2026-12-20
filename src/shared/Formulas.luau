--!strict
-- Pure game math shared by the server (which decides results) and the client (which shows them).
-- No Roblox services here, so it can be tested outside Studio.

local Config = require(script.Parent.Config)

local Formulas = {}

-- Seconds between water touch `skip` and the next one (skip is 1-based).
function Formulas.skipInterval(skip: number): number
	local t = Config.Throw
	return math.max(t.MinInterval, t.FirstInterval * t.IntervalDecay ^ (skip - 1))
end

-- Seconds after release that water touch `touch` happens (touch is 1-based).
function Formulas.touchTime(touch: number): number
	local total = Config.Throw.FlightTime
	for i = 1, touch - 1 do
		total += Formulas.skipInterval(i)
	end
	return total
end

-- Shortest time a throw with `skips` landed taps can honestly take: the last landed tap
-- can come at most one GOOD window before its touch.
function Formulas.minThrowDuration(skips: number): number
	if skips <= 0 then
		return 0
	end
	return Formulas.touchTime(skips) - Config.Throw.GoodWindow
end

-- Charge meter value (0..1) at `elapsed` seconds of holding: sweeps up then down.
function Formulas.chargeAt(elapsed: number): number
	local period = Config.Throw.ChargePeriod
	local phase = (elapsed % period) / period
	return 1 - math.abs(phase * 2 - 1)
end

-- How a tap `offset` seconds away from the touch is judged.
function Formulas.judgeTap(offset: number): "Perfect" | "Good" | "Miss"
	local a = math.abs(offset)
	if a <= Config.Throw.PerfectWindow then
		return "Perfect"
	elseif a <= Config.Throw.GoodWindow then
		return "Good"
	end
	return "Miss"
end

function Formulas.rebirthMult(rebirths: number): number
	return 1 + rebirths * Config.Rebirth.BonusPerRebirth
end

function Formulas.rebirthCost(rebirths: number): number
	return Config.Rebirth.BaseCost * Config.Rebirth.CostGrowth ^ rebirths
end

-- Distance in meters. `perfects` and `goods` are the landed taps, `charge` 0..1.
function Formulas.distance(power: number, rockIndex: number, charge: number, perfects: number, goods: number): number
	local rock = Config.Rocks[rockIndex] or Config.Rocks[1]
	local c = math.clamp(charge, 0, 1)
	local base = power * rock.mult * (0.5 + 0.5 * c)
	local bonus = 1 + perfects * Config.Throw.PerfectBonus + goods * Config.Throw.GoodBonus
	return math.floor(base * bonus * 10 + 0.5) / 10
end

-- Index into Config.Zones for a distance.
function Formulas.zoneIndex(distance: number): number
	local index = 1
	for i, zone in Config.Zones do
		if distance >= zone.start then
			index = i
		end
	end
	return index
end

-- 0..1: how far through its zone a distance is (log scale). Deeper in a zone = luckier.
function Formulas.zoneDepth(distance: number): number
	local i = Formulas.zoneIndex(distance)
	local zone = Config.Zones[i]
	local nextZone = Config.Zones[i + 1]
	local lo = math.max(zone.start, 1)
	local hi = if nextZone then nextZone.start else lo * 25
	if distance <= lo then
		return 0
	end
	return math.clamp(math.log(distance / lo) / math.log(hi / lo), 0, 1)
end

-- Where on the water (studs along +Z from the dock) a distance is drawn. Log scale so
-- every zone fits on one map.
function Formulas.visualZ(distance: number): number
	return 110 * math.log10(1 + math.max(distance, 0) / 5)
end

-- Weighted rarity roll. `luck` >= 1 boosts every rarity above Common. `r` is 0..1.
function Formulas.rollRarity(luck: number, r: number): string
	local weights = {}
	local total = 0
	for i, name in Config.RarityOrder do
		local w = Config.Rarities[name].weight
		if i > 1 then
			w *= luck
		end
		weights[i] = w
		total += w
	end
	local pick = r * total
	for i, name in Config.RarityOrder do
		pick -= weights[i]
		if pick <= 0 then
			return name
		end
	end
	return Config.RarityOrder[1]
end

-- Mutation roll (or nil). `rolls` gives one 0..1 number per mutation, rarest first.
function Formulas.rollMutation(luck: number, rolls: { number }): string?
	for i, m in Config.Mutations do
		local chance = math.sqrt(luck) / m.oneIn
		if (rolls[i] or 1) < chance then
			return m.name
		end
	end
	return nil
end

local creatureById: { [string]: Config.Creature } = {}
for _, c in Config.Creatures do
	creatureById[c.id] = c
end

function Formulas.creature(id: string): Config.Creature?
	return creatureById[id]
end

-- The creature of `rarity` that lives in zone `zoneId`.
function Formulas.creatureFor(zoneId: string, rarity: string): Config.Creature?
	for _, c in Config.Creatures do
		if c.zone == zoneId and c.rarity == rarity then
			return c
		end
	end
	return nil
end

function Formulas.mutationMult(name: string?): number
	if not name then
		return 1
	end
	for _, m in Config.Mutations do
		if m.name == name then
			return m.mult
		end
	end
	return 1
end

export type Owned = { i: string, m: string? }

-- Coins per second for one creature (before rebirth / pass multipliers).
function Formulas.creatureIncome(owned: Owned): number
	local c = creatureById[owned.i]
	if not c then
		return 0
	end
	return c.income * Formulas.mutationMult(owned.m)
end

-- Positions (in the owned list) of the best `slots` creatures, highest income first.
function Formulas.bestSlots(owned: { Owned }, slots: number): { number }
	local order = {}
	for i = 1, #owned do
		order[i] = i
	end
	table.sort(order, function(a, b)
		return Formulas.creatureIncome(owned[a]) > Formulas.creatureIncome(owned[b])
	end)
	local best = {}
	for i = 1, math.min(slots, #order) do
		best[i] = order[i]
	end
	return best
end

-- Base coins per second from the aquarium (before multipliers).
function Formulas.aquariumIncome(owned: { Owned }, slots: number): number
	local total = 0
	for _, i in Formulas.bestSlots(owned, slots) do
		total += Formulas.creatureIncome(owned[i])
	end
	return total
end

-- What playtime gift `tier` gives right now. Shared so the menu shows the exact amount.
-- Returns (amount, label): coins/power amount, or the luck multiplier.
function Formulas.playtimeReward(tier: number, incomePerSecond: number, power: number): (number, string)
	local r = Config.PlaytimeRewards[tier]
	if not r then
		return 0, "?"
	end
	if r.kind == "coins" then
		local amount = math.floor(math.max(r.min or 0, incomePerSecond * (r.amount or 0)))
		return amount, `🪙 {Formulas.format(amount)} Coins`
	elseif r.kind == "power" then
		local amount = math.floor(math.max(r.min or 0, power * (r.amount or 0)))
		return amount, `💪 +{Formulas.format(amount)} Power`
	elseif r.kind == "luck" then
		return r.amount or 1, `🍀 x{r.amount} Luck for {math.floor((r.duration or 0) / 60)} min`
	end
	return 1, `🐠 {r.mutation or ""} {r.rarity} Creature`
end

-- 1234567 -> "1.23M"
local suffixes = { "", "K", "M", "B", "T", "Qa", "Qi" }
function Formulas.format(n: number): string
	if n < 1000 then
		if n == math.floor(n) then
			return tostring(n)
		end
		return string.format("%.1f", n)
	end
	local tier = math.min(math.floor(math.log10(n) / 3), #suffixes - 1)
	local scaled = n / 1000 ^ tier
	local text = if scaled >= 100 then string.format("%.0f", scaled) else (string.format("%.2f", scaled):gsub("%.?0+$", ""))
	return text .. suffixes[tier + 1]
end

return Formulas
