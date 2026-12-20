-- Run with: lune run tests/formulas.test.luau
-- Loads the shared modules outside Studio (using Lune's Roblox types) and checks the math.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local function load(path: string, env: { [string]: any }): any
	local chunk = luau.load(fs.readFile(path), { debugName = path, environment = env })
	return chunk()
end

local baseEnv = { Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum }
local Config = load("src/shared/Config.luau", baseEnv)
local formulasEnv = table.clone(baseEnv)
formulasEnv.script = { Parent = { Config = "Config" } }
formulasEnv.require = function(_)
	return Config
end
local F = load("src/shared/Formulas.luau", formulasEnv)

local failures = 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		print("  ok   " .. name)
	else
		failures += 1
		print("  FAIL " .. name .. (if detail ~= nil then "  -> " .. tostring(detail) else ""))
	end
end

print("Formatting")
check("format 999", F.format(999) == "999", F.format(999))
check("format 1500", F.format(1500) == "1.5K", F.format(1500))
check("format 12000", F.format(12000) == "12K", F.format(12000))
check("format 2.5M", F.format(2_500_000) == "2.5M", F.format(2_500_000))
check("format 123M", F.format(123_000_000) == "123M", F.format(123_000_000))

print("Timing")
check("judge perfect", F.judgeTap(0.05) == "Perfect")
check("judge good", F.judgeTap(-0.15) == "Good")
check("judge miss", F.judgeTap(0.3) == "Miss")
check("intervals shrink", F.skipInterval(5) < F.skipInterval(1))
check("interval floor", F.skipInterval(100) == Config.Throw.MinInterval)
check("charge 0 at start", F.chargeAt(0) == 0)
check("charge 1 at half period", math.abs(F.chargeAt(Config.Throw.ChargePeriod / 2) - 1) < 1e-9)
check("touch 1 at flight time", F.touchTime(1) == Config.Throw.FlightTime)
check("min duration < touch time", F.minThrowDuration(3) < F.touchTime(3))

print("Distance & zones")
check("perfects beat goods", F.distance(10, 1, 1, 3, 0) > F.distance(10, 1, 1, 0, 3))
check("better rock goes farther", F.distance(10, 2, 1, 0, 0) > F.distance(10, 1, 1, 0, 0))
check("zone pond", F.zoneIndex(50) == 1)
check("zone lake", F.zoneIndex(150) == 2)
check("zone space", F.zoneIndex(1e9) == #Config.Zones)
check("visualZ increases", F.visualZ(1000) > F.visualZ(100))
check("map fits water", F.visualZ(Config.Zones[#Config.Zones].start) < Config.WaterLength, F.visualZ(Config.Zones[#Config.Zones].start))
check("zoneDepth in 0..1", F.zoneDepth(500) >= 0 and F.zoneDepth(500) <= 1, F.zoneDepth(500))

print("Rolls")
check("roll r=0 Common", F.rollRarity(1, 0) == "Common")
check("roll r=1 Mythic", F.rollRarity(1, 1) == "Mythic")
check("no mutation on high rolls", F.rollMutation(1, { 1, 1, 1 }) == nil)
check("rainbow on tiny roll", F.rollMutation(1, { 0, 0, 0 }) == "Rainbow")
for _, zone in Config.Zones do
	for _, rarity in Config.RarityOrder do
		check(`creature exists {zone.id}/{rarity}`, F.creatureFor(zone.id, rarity) ~= nil)
	end
end
local counts = {}
math.randomseed(1)
for _ = 1, 100000 do
	local r = F.rollRarity(1, math.random())
	counts[r] = (counts[r] or 0) + 1
end
check("~70% common", math.abs(counts.Common / 100000 - 0.7) < 0.01, counts.Common)
check("mythic is rare", (counts.Mythic or 0) < 1000, counts.Mythic)

print("Aquarium")
local owned = { { i = "goldfish" }, { i = "turtle", m = "Golden" }, { i = "koi" } }
check("income golden turtle", F.creatureIncome(owned[2]) == 30)
check("best 2 slots", F.aquariumIncome(owned, 2) == 33, F.aquariumIncome(owned, 2))
check("best slot order", F.bestSlots(owned, 1)[1] == 2)

print("Playtime gifts")
check("12 gifts", #Config.PlaytimeRewards == 12)
for i = 2, #Config.PlaytimeRewards do
	check(`gift {i} is 5 min after gift {i - 1}`, Config.PlaytimeRewards[i].minutes - Config.PlaytimeRewards[i - 1].minutes == 5)
end
local lastCoins = 0
for i, r in Config.PlaytimeRewards do
	if r.kind == "coins" then
		local new = F.playtimeReward(i, 0, 10)
		check(`coin gift {i} beats the last one (new player)`, new > lastCoins, new)
		local scaled = F.playtimeReward(i, 1000, 10)
		check(`coin gift {i} scales with income`, scaled >= 1000 * r.amount)
		lastCoins = new
	end
end
check("power gift uses floor for new players", F.playtimeReward(2, 0, 10) == 20)
check("power gift scales", F.playtimeReward(2, 0, 10000) == 1000)
local _, finalLabel = F.playtimeReward(12, 0, 10)
check("final gift is a creature", string.find(finalLabel, "Legendary") ~= nil, finalLabel)

print("Progression sanity (all-PERFECT, full charge)")
for i, rock in Config.Rocks do
	local maxFactor = 1 + rock.maxSkips * Config.Throw.PerfectBonus
	local nextZone = Config.Zones[math.min(i + 1, #Config.Zones)]
	local need = nextZone.start / (rock.mult * maxFactor)
	print(string.format("  %-10s reaches %-11s at %s power", rock.name, nextZone.name, F.format(math.ceil(need))))
end

if failures > 0 then
	error(`{failures} check(s) failed`)
end
print("All checks passed")
