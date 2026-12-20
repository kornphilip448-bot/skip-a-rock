--!strict
-- Every number that controls the game lives here. Tweak these to rebalance.

local Config = {}

Config.GameName = "Skip a Rock for Sea Creatures"
Config.DataStoreName = "SkipARock_v1"
Config.LeaderboardStoreName = "SkipARock_BestDistance_v1"

-- Where the player throws from (end of the dock) and which way the water goes (+Z).
Config.ThrowOrigin = Vector3.new(0, 7, 5)
Config.ThrowRange = 28 -- studs: how close to the dock end you must stand to throw
Config.WaterLength = 820 -- studs of water in front of the dock

Config.StartingPower = 10
Config.StartingCoins = 0

-- Throw timing ---------------------------------------------------------------
Config.Throw = {
	FlightTime = 0.6, -- seconds from release to the first water touch
	FirstInterval = 0.85, -- seconds between the 1st and 2nd touch
	IntervalDecay = 0.94, -- each skip comes a bit faster than the last
	MinInterval = 0.38,
	PerfectWindow = 0.09, -- seconds either side of the touch for a PERFECT
	GoodWindow = 0.2, -- seconds either side of the touch for a GOOD
	PerfectBonus = 0.3, -- each PERFECT adds 30% of base distance
	GoodBonus = 0.15, -- each GOOD adds 15%
	ChargePeriod = 1.2, -- seconds for the charge meter to sweep 0 -> 1 -> 0
	Cooldown = 1.0, -- seconds between throws
}

-- Zones: distance in meters where each zone begins. Farther = rarer creatures.
export type Zone = {
	id: string,
	name: string,
	start: number,
	color: Color3,
}

Config.Zones = {
	{ id = "pond", name = "Pond", start = 0, color = Color3.fromRGB(86, 196, 180) },
	{ id = "lake", name = "Lake", start = 100, color = Color3.fromRGB(64, 160, 220) },
	{ id = "sea", name = "Sea", start = 2_500, color = Color3.fromRGB(38, 116, 214) },
	{ id = "deep", name = "Deep Ocean", start = 50_000, color = Color3.fromRGB(26, 64, 160) },
	{ id = "abyss", name = "The Abyss", start = 1_000_000, color = Color3.fromRGB(40, 22, 90) },
	{ id = "space", name = "Space Ocean", start = 25_000_000, color = Color3.fromRGB(120, 40, 170) },
} :: { Zone }

-- Rocks: bought in order. mult multiplies distance, maxSkips caps how many skips you can chain.
export type Rock = {
	id: string,
	name: string,
	price: number,
	mult: number,
	maxSkips: number,
	color: Color3,
	material: Enum.Material,
}

Config.Rocks = {
	{ id = "pebble", name = "Pebble", price = 0, mult = 1, maxSkips = 5, color = Color3.fromRGB(150, 150, 150), material = Enum.Material.Slate },
	{ id = "flat", name = "Flat Stone", price = 750, mult = 2, maxSkips = 7, color = Color3.fromRGB(120, 110, 100), material = Enum.Material.Slate },
	{ id = "crystal", name = "Crystal", price = 25_000, mult = 5, maxSkips = 10, color = Color3.fromRGB(120, 220, 255), material = Enum.Material.Glass },
	{ id = "lava", name = "Lava Rock", price = 800_000, mult = 12, maxSkips = 13, color = Color3.fromRGB(255, 90, 30), material = Enum.Material.Neon },
	{ id = "meteor", name = "Meteor", price = 30_000_000, mult = 30, maxSkips = 16, color = Color3.fromRGB(190, 120, 255), material = Enum.Material.Neon },
} :: { Rock }

-- Training pads: stand on one and press TRAIN. Higher pads need more power to use.
export type Pad = {
	name: string,
	mult: number,
	requires: number,
	color: Color3,
}

Config.Pads = {
	{ name = "Beach Gym", mult = 1, requires = 0, color = Color3.fromRGB(255, 210, 120) },
	{ name = "Lake Gym", mult = 3, requires = 500, color = Color3.fromRGB(64, 160, 220) },
	{ name = "Sea Gym", mult = 10, requires = 5_000, color = Color3.fromRGB(38, 116, 214) },
	{ name = "Deep Gym", mult = 30, requires = 50_000, color = Color3.fromRGB(26, 64, 160) },
	{ name = "Abyss Gym", mult = 100, requires = 500_000, color = Color3.fromRGB(90, 50, 170) },
	{ name = "Cosmic Gym", mult = 300, requires = 5_000_000, color = Color3.fromRGB(200, 90, 255) },
} :: { Pad }

Config.TrainPerClick = 1
Config.TrainMaxPerSecond = 7 -- server ignores clicks faster than this
Config.PadRadius = 7 -- studs from a pad's center that count as standing on it

-- Rarities ----------------------------------------------------------------------
export type Rarity = {
	name: string,
	weight: number,
	color: Color3,
}

Config.Rarities = {
	Common = { name = "Common", weight = 70, color = Color3.fromRGB(200, 200, 200) },
	Rare = { name = "Rare", weight = 24, color = Color3.fromRGB(70, 160, 255) },
	Legendary = { name = "Legendary", weight = 5.5, color = Color3.fromRGB(255, 180, 40) },
	Mythic = { name = "Mythic", weight = 0.5, color = Color3.fromRGB(255, 60, 160) },
} :: { [string]: Rarity }

Config.RarityOrder = { "Common", "Rare", "Legendary", "Mythic" }

-- Creatures: income is coins per second while in your aquarium.
export type Creature = {
	id: string,
	name: string,
	zone: string,
	rarity: string,
	income: number,
	emoji: string,
}

Config.Creatures = {
	{ id = "goldfish", name = "Goldfish", zone = "pond", rarity = "Common", income = 1, emoji = "🐟" },
	{ id = "koi", name = "Koi", zone = "pond", rarity = "Rare", income = 3, emoji = "🎏" },
	{ id = "turtle", name = "Turtle", zone = "pond", rarity = "Legendary", income = 10, emoji = "🐢" },
	{ id = "golden_carp", name = "Golden Carp", zone = "pond", rarity = "Mythic", income = 50, emoji = "✨" },

	{ id = "bass", name = "Bass", zone = "lake", rarity = "Common", income = 8, emoji = "🐟" },
	{ id = "pike", name = "Pike", zone = "lake", rarity = "Rare", income = 20, emoji = "🐠" },
	{ id = "otter", name = "Otter", zone = "lake", rarity = "Legendary", income = 60, emoji = "🦦" },
	{ id = "lake_monster", name = "Lake Monster", zone = "lake", rarity = "Mythic", income = 300, emoji = "🦕" },

	{ id = "crab", name = "Crab", zone = "sea", rarity = "Common", income = 60, emoji = "🦀" },
	{ id = "dolphin", name = "Dolphin", zone = "sea", rarity = "Rare", income = 150, emoji = "🐬" },
	{ id = "shark", name = "Shark", zone = "sea", rarity = "Legendary", income = 450, emoji = "🦈" },
	{ id = "sea_dragon", name = "Sea Dragon", zone = "sea", rarity = "Mythic", income = 2_500, emoji = "🐉" },

	{ id = "anglerfish", name = "Anglerfish", zone = "deep", rarity = "Common", income = 500, emoji = "🐡" },
	{ id = "jellyfish", name = "Jellyfish", zone = "deep", rarity = "Rare", income = 1_200, emoji = "🪼" },
	{ id = "giant_squid", name = "Giant Squid", zone = "deep", rarity = "Legendary", income = 4_000, emoji = "🦑" },
	{ id = "kraken", name = "Kraken", zone = "deep", rarity = "Mythic", income = 20_000, emoji = "🐙" },

	{ id = "ghost_eel", name = "Ghost Eel", zone = "abyss", rarity = "Common", income = 4_000, emoji = "👻" },
	{ id = "bone_fish", name = "Bone Fish", zone = "abyss", rarity = "Rare", income = 10_000, emoji = "🦴" },
	{ id = "leviathan", name = "Abyss Leviathan", zone = "abyss", rarity = "Legendary", income = 35_000, emoji = "🐍" },
	{ id = "void_whale", name = "Void Whale", zone = "abyss", rarity = "Mythic", income = 180_000, emoji = "🐋" },

	{ id = "star_fish", name = "Star Fish", zone = "space", rarity = "Common", income = 30_000, emoji = "⭐" },
	{ id = "moon_jelly", name = "Moon Jelly", zone = "space", rarity = "Rare", income = 80_000, emoji = "🌙" },
	{ id = "comet_shark", name = "Comet Shark", zone = "space", rarity = "Legendary", income = 300_000, emoji = "☄️" },
	{ id = "galaxy_whale", name = "Galaxy Whale", zone = "space", rarity = "Mythic", income = 1_500_000, emoji = "🌌" },
} :: { Creature }

-- Mutations: rolled on every catch, rarest first. chance is "1 in X" before luck.
export type Mutation = {
	name: string,
	oneIn: number,
	mult: number,
	color: Color3,
}

Config.Mutations = {
	{ name = "Rainbow", oneIn = 250, mult = 10, color = Color3.fromRGB(255, 120, 255) },
	{ name = "Golden", oneIn = 50, mult = 3, color = Color3.fromRGB(255, 205, 50) },
	{ name = "Giant", oneIn = 25, mult = 2, color = Color3.fromRGB(120, 255, 140) },
} :: { Mutation }

-- Aquarium & inventory ------------------------------------------------------------
Config.AquariumSlots = 6
Config.AquariumPassSlots = 6 -- extra slots from the game pass
Config.InventoryCap = 300
Config.SellValueSeconds = 10 -- a sold creature is worth this many seconds of its income
Config.OfflineMaxHours = 8
Config.OfflineRate = 0.5 -- offline earnings are 50% of online income

-- Rebirth: resets coins, power and rocks. Keeps creatures. Each rebirth is a permanent bonus.
Config.Rebirth = {
	BaseCost = 250_000,
	CostGrowth = 4,
	BonusPerRebirth = 0.5, -- +50% power gain and coin income per rebirth
}

-- Golden Tide event: server-wide luck boost.
Config.GoldenTide = {
	EverySeconds = 600,
	DurationSeconds = 120,
	LuckMult = 3,
}

-- Game passes: replace 0 with your real pass IDs from the Creator Dashboard.
Config.GamePasses = {
	DoubleCoins = 0,
	DoublePower = 0,
	AutoTrain = 0,
	LuckyCharm = 0,
	BigAquarium = 0,
}
Config.LuckyCharmMult = 2
Config.AutoTrainInterval = 0.5

-- Codes: players type these in the Codes menu once each.
Config.Codes = {
	RELEASE = { coins = 500 },
	SKIPPY = { power = 50 },
	SPLASH = { coins = 2_500 },
} :: { [string]: { coins: number?, power: number? } }

-- Playtime gifts: one unlocks every 5 minutes of play, each better than the last.
-- They reset every time you join, so longer sessions pay off.
--   coins:    `amount` seconds of your aquarium income (at least `min` coins)
--   power:    `amount` x your current power (at least `min`)
--   luck:     x`amount` luck for `duration` seconds
--   creature: a guaranteed creature of `rarity` (with `mutation`) from the farthest zone you've reached
export type PlaytimeReward = {
	minutes: number,
	kind: "coins" | "power" | "luck" | "creature",
	amount: number?,
	min: number?,
	duration: number?,
	rarity: string?,
	mutation: string?,
}

Config.PlaytimeRewards = {
	{ minutes = 5, kind = "coins", amount = 60, min = 100 },
	{ minutes = 10, kind = "power", amount = 0.1, min = 20 },
	{ minutes = 15, kind = "coins", amount = 180, min = 400 },
	{ minutes = 20, kind = "luck", amount = 2, duration = 300 },
	{ minutes = 25, kind = "coins", amount = 300, min = 1_000 },
	{ minutes = 30, kind = "power", amount = 0.25, min = 100 },
	{ minutes = 35, kind = "coins", amount = 600, min = 2_500 },
	{ minutes = 40, kind = "luck", amount = 3, duration = 600 },
	{ minutes = 45, kind = "coins", amount = 900, min = 6_000 },
	{ minutes = 50, kind = "power", amount = 0.5, min = 300 },
	{ minutes = 55, kind = "coins", amount = 1_500, min = 15_000 },
	{ minutes = 60, kind = "creature", rarity = "Legendary", mutation = "Golden" },
} :: { PlaytimeReward }

Config.LeaderboardSize = 10
Config.LeaderboardRefresh = 90

return Config
