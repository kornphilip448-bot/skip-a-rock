--!strict
-- Server entry point. The server decides every result (distance, catches, coins) so
-- exploiters can't just tell it "I caught a Galaxy Whale".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)

local Data = require(script.Data)
local Monetization = require(script.Monetization)
local MapBuilder = require(script.MapBuilder)

-- Remotes ------------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local function remoteEvent(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local function remoteFunction(name: string): RemoteFunction
	local r = Instance.new("RemoteFunction")
	r.Name = name
	r.Parent = remotes
	return r
end
local StateRemote = remoteEvent("State")
local NotifyRemote = remoteEvent("Notify")
local TrainRemote = remoteEvent("Train")
local PromptPassRemote = remoteEvent("PromptPass")
local BeginThrowRemote = remoteFunction("BeginThrow")
local FinishThrowRemote = remoteFunction("FinishThrow")
local BuyRockRemote = remoteFunction("BuyRock")
local RebirthRemote = remoteFunction("Rebirth")
local RedeemRemote = remoteFunction("Redeem")
local SellRemote = remoteFunction("SellExtras")
local ClaimPlaytimeRemote = remoteFunction("ClaimPlaytime")
remotes.Parent = ReplicatedStorage

local map = MapBuilder.build()

local function notify(player: Player, text: string, kind: string?)
	NotifyRemote:FireClient(player, text, kind or "info")
end

-- Multipliers -----------------------------------------------------------------------
local function goldenTideActive(): boolean
	local ends = ReplicatedStorage:GetAttribute("GoldenTideEnds")
	return type(ends) == "number" and workspace:GetServerTimeNow() < ends
end

-- coinMult, powerMult, luckMult, aquariumSlots
-- Playtime gift state (per session, resets on rejoin)
type Session = { startedClock: number, startedServer: number, claimed: { [number]: boolean }, boostMult: number, boostEndsClock: number }
local sessions: { [Player]: Session } = {}

local function playtimeLuck(player: Player): number
	local session = sessions[player]
	if session and os.clock() < session.boostEndsClock then
		return session.boostMult
	end
	return 1
end

local function multipliers(player: Player): (number, number, number, number)
	local data = Data.get(player)
	local rebirth = Formulas.rebirthMult(if data then data.rebirths else 0)
	local coin = rebirth * (if Monetization.has(player, "DoubleCoins") then 2 else 1)
	local power = rebirth * (if Monetization.has(player, "DoublePower") then 2 else 1)
	local luck = (if Monetization.has(player, "LuckyCharm") then Config.LuckyCharmMult else 1)
		* (if goldenTideActive() then Config.GoldenTide.LuckMult else 1)
		* playtimeLuck(player)
	local slots = Config.AquariumSlots + (if Monetization.has(player, "BigAquarium") then Config.AquariumPassSlots else 0)
	return coin, power, luck, slots
end

Data.init(StateRemote, multipliers)
Data.setExtras(function(player: Player)
	local session = sessions[player]
	if not session then
		return nil
	end
	local claimed = {}
	for tier in session.claimed do
		table.insert(claimed, tier)
	end
	local boostLeft = math.max(0, session.boostEndsClock - os.clock())
	return {
		playtimeStart = session.startedServer,
		claimed = claimed,
		boostMult = session.boostMult,
		boostEnds = workspace:GetServerTimeNow() + boostLeft,
	}
end)
Monetization.init(Data.changed)

-- Join / leave ----------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	sessions[player] = {
		startedClock = os.clock(),
		startedServer = workspace:GetServerTimeNow(),
		claimed = {},
		boostMult = 1,
		boostEndsClock = 0,
	}
	Monetization.load(player)
	local data = Data.load(player)

	-- Offline earnings from the aquarium
	local away = math.clamp(os.time() - data.lastOnline, 0, Config.OfflineMaxHours * 3600)
	local coinMult, _, _, slots = multipliers(player)
	local income = Formulas.aquariumIncome(data.creatures, slots) * coinMult
	if away > 60 and income > 0 then
		local earned = math.floor(income * away * Config.OfflineRate)
		data.coins += earned
		task.delay(3, notify, player, `Welcome back! Your aquarium earned {Formulas.format(earned)} coins while you were away 🐠`, "reward")
	end
	data.lastOnline = os.time()
	Data.changed(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerRemoving:Connect(function(player)
	Data.release(player)
end)

-- Throwing ---------------------------------------------------------------------------
type Pending = { id: number, charge: number, started: number, power: number, rock: number }
local pending: { [Player]: Pending } = {}
local lastThrow: { [Player]: number } = {}
local nextThrowId = 0
local rng = Random.new()

local function nearThrowSpot(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local spot = Config.ThrowOrigin
	local flat = Vector3.new(root.Position.X - spot.X, 0, root.Position.Z - spot.Z)
	return flat.Magnitude <= Config.ThrowRange
end

BeginThrowRemote.OnServerInvoke = function(player: Player, charge: any): any
	local data = Data.get(player)
	if not data then
		return { ok = false, message = "Still loading..." }
	end
	if type(charge) ~= "number" or charge ~= charge then
		return { ok = false, message = "Bad throw" }
	end
	local now = os.clock()
	if now - (lastThrow[player] or 0) < Config.Throw.Cooldown then
		return { ok = false, message = "Catch your breath!" }
	end
	if not nearThrowSpot(player) then
		return { ok = false, message = "Walk to the end of the dock to throw! 🪨" }
	end
	lastThrow[player] = now
	nextThrowId += 1
	pending[player] = {
		id = nextThrowId,
		charge = math.clamp(charge, 0, 1),
		started = now,
		power = data.power,
		rock = data.rock,
	}
	return { ok = true, throwId = nextThrowId, power = data.power, rock = data.rock }
end

local function addCreature(player: Player, owned: Formulas.Owned)
	local data = Data.get(player)
	if not data then
		return
	end
	table.insert(data.creatures, owned)
	data.index[owned.i] = true
	-- Inventory full: drop the lowest earner (never one in the aquarium)
	if #data.creatures > Config.InventoryCap then
		local worst, worstIncome = nil, math.huge
		for i, c in data.creatures do
			local income = Formulas.creatureIncome(c)
			if income < worstIncome then
				worst, worstIncome = i, income
			end
		end
		if worst then
			table.remove(data.creatures, worst)
		end
	end
end

local leaderboardDirty: { [number]: number } = {}

FinishThrowRemote.OnServerInvoke = function(player: Player, throwId: any, taps: any): any
	local data = Data.get(player)
	local throw = pending[player]
	pending[player] = nil
	if not data or not throw or throw.id ~= throwId or type(taps) ~= "table" then
		return nil
	end

	-- Count landed taps, stopping at the first bad entry or the rock's skip limit.
	local rock = Config.Rocks[throw.rock]
	local perfects, goods = 0, 0
	for i = 1, math.min(#taps, rock.maxSkips) do
		local tap = taps[i]
		if tap == "Perfect" then
			perfects += 1
		elseif tap == "Good" then
			goods += 1
		else
			break
		end
	end
	-- A throw can't take less time than its skips need. Trim impossible claims.
	local elapsed = os.clock() - throw.started
	while perfects + goods > 0 and elapsed < Formulas.minThrowDuration(perfects + goods) - 0.15 do
		if goods > 0 then
			goods -= 1
		else
			perfects -= 1
		end
	end

	local distance = Formulas.distance(throw.power, throw.rock, throw.charge, perfects, goods)
	local zoneIndex = Formulas.zoneIndex(distance)
	local zone = Config.Zones[zoneIndex]
	local _, _, luckMult = multipliers(player)
	local luck = luckMult * (1 + Formulas.zoneDepth(distance))

	local rarity = Formulas.rollRarity(luck, rng:NextNumber())
	local creature = Formulas.creatureFor(zone.id, rarity) or Formulas.creatureFor(zone.id, "Common")
	if not creature then
		return nil
	end
	local rolls = {}
	for i = 1, #Config.Mutations do
		rolls[i] = rng:NextNumber()
	end
	local mutation = Formulas.rollMutation(luck, rolls)
	local isNew = not data.index[creature.id]
	addCreature(player, { i = creature.id, m = mutation })

	data.throws += 1
	local newBest = distance > data.bestDistance
	if newBest then
		data.bestDistance = distance
		leaderboardDirty[player.UserId] = distance
	end
	Data.changed(player)

	return {
		distance = distance,
		zone = zoneIndex,
		creature = creature.id,
		mutation = mutation,
		rarity = rarity,
		isNew = isNew,
		newBest = newBest,
		perfects = perfects,
		goods = goods,
	}
end

-- Training ------------------------------------------------------------------------------
local lastTrain: { [Player]: number } = {}
local warnedPad: { [Player]: number } = {}

local function currentPad(player: Player, power: number): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return 1
	end
	local pads = map:FindFirstChild("Pads")
	if not pads then
		return 1
	end
	for _, pad in pads:GetChildren() do
		local index = pad:GetAttribute("PadIndex")
		if type(index) == "number" and pad:IsA("BasePart") then
			local flat = Vector3.new(root.Position.X - pad.Position.X, 0, root.Position.Z - pad.Position.Z)
			if flat.Magnitude <= Config.PadRadius + 1 then
				local info = Config.Pads[index]
				if power >= info.requires then
					return index
				end
				if (warnedPad[player] or 0) ~= index then
					warnedPad[player] = index
					notify(player, `{info.name} needs {Formulas.format(info.requires)} Power!`, "error")
				end
				return 1
			end
		end
	end
	return 1
end

local function train(player: Player)
	local data = Data.get(player)
	if not data then
		return
	end
	local now = os.clock()
	if now - (lastTrain[player] or 0) < 1 / Config.TrainMaxPerSecond then
		return
	end
	lastTrain[player] = now
	local _, powerMult = multipliers(player)
	local pad = Config.Pads[currentPad(player, data.power)]
	data.power += Config.TrainPerClick * pad.mult * powerMult
	Data.changed(player)
end

TrainRemote.OnServerEvent:Connect(train)

task.spawn(function()
	while true do
		task.wait(Config.AutoTrainInterval)
		for _, player in Players:GetPlayers() do
			if Monetization.has(player, "AutoTrain") then
				train(player)
			end
		end
	end
end)

-- Shop, rebirth, codes, selling ---------------------------------------------------------------
BuyRockRemote.OnServerInvoke = function(player: Player)
	local data = Data.get(player)
	if not data then
		return false, "Still loading..."
	end
	local nextRock = Config.Rocks[data.rock + 1]
	if not nextRock then
		return false, "You own the best rock!"
	end
	if data.coins < nextRock.price then
		return false, `Need {Formulas.format(nextRock.price)} coins`
	end
	data.coins -= nextRock.price
	data.rock += 1
	Data.changed(player)
	return true, `You got the {nextRock.name}! 🪨`
end

RebirthRemote.OnServerInvoke = function(player: Player)
	local data = Data.get(player)
	if not data then
		return false, "Still loading..."
	end
	local cost = Formulas.rebirthCost(data.rebirths)
	if data.coins < cost then
		return false, `Need {Formulas.format(cost)} coins to rebirth`
	end
	data.rebirths += 1
	data.coins = 0
	data.power = Config.StartingPower
	data.rock = 1
	Data.changed(player)
	return true, `REBIRTH {data.rebirths}! You now get x{Formulas.rebirthMult(data.rebirths)} power and coins 🌟`
end

RedeemRemote.OnServerInvoke = function(player: Player, code: any)
	local data = Data.get(player)
	if not data or type(code) ~= "string" then
		return false, "Invalid code"
	end
	local upper = string.upper((string.gsub(code, "%s", "")))
	local reward = Config.Codes[upper]
	if not reward then
		return false, "That code doesn't exist"
	end
	if data.codes[upper] then
		return false, "Already redeemed!"
	end
	data.codes[upper] = true
	data.coins += reward.coins or 0
	data.power += reward.power or 0
	Data.changed(player)
	return true, "Code redeemed! 🎁"
end

SellRemote.OnServerInvoke = function(player: Player)
	local data = Data.get(player)
	if not data then
		return false, "Still loading..."
	end
	local coinMult, _, _, slots = multipliers(player)
	local keep = {}
	for _, i in Formulas.bestSlots(data.creatures, slots) do
		keep[i] = true
	end
	local kept, earned, sold = {}, 0, 0
	for i, c in data.creatures do
		if keep[i] then
			table.insert(kept, c)
		else
			earned += Formulas.creatureIncome(c) * Config.SellValueSeconds * coinMult
			sold += 1
		end
	end
	if sold == 0 then
		return false, "Nothing to sell: every creature is in your aquarium"
	end
	data.creatures = kept
	data.coins += math.floor(earned)
	Data.changed(player)
	return true, `Sold {sold} creatures for {Formulas.format(math.floor(earned))} coins`
end

ClaimPlaytimeRemote.OnServerInvoke = function(player: Player, tier: any)
	local data = Data.get(player)
	local session = sessions[player]
	if not data or not session or type(tier) ~= "number" then
		return false, "Still loading..."
	end
	local reward = Config.PlaytimeRewards[tier]
	if not reward then
		return false, "That gift doesn't exist"
	end
	if session.claimed[tier] then
		return false, "Already claimed!"
	end
	-- 2 seconds of slack for the client's clock
	if os.clock() - session.startedClock < reward.minutes * 60 - 2 then
		return false, "Not ready yet: keep playing! ⏳"
	end

	local coinMult, _, _, slots = multipliers(player)
	local income = Formulas.aquariumIncome(data.creatures, slots) * coinMult
	local amount, label = Formulas.playtimeReward(tier, income, data.power)
	if reward.kind == "coins" then
		data.coins += amount
	elseif reward.kind == "power" then
		data.power += amount
	elseif reward.kind == "luck" then
		-- A new boost replaces a weaker one and restarts the timer
		session.boostMult = math.max(amount, if os.clock() < session.boostEndsClock then session.boostMult else 1)
		session.boostEndsClock = os.clock() + (reward.duration or 0)
	elseif reward.kind == "creature" then
		local zone = Config.Zones[Formulas.zoneIndex(data.bestDistance)]
		local creature = Formulas.creatureFor(zone.id, reward.rarity or "Legendary")
		if not creature then
			return false, "Couldn't find a creature, try again"
		end
		addCreature(player, { i = creature.id, m = reward.mutation })
		label = `{creature.emoji} {reward.mutation or ""} {creature.name}`
	end
	session.claimed[tier] = true
	Data.changed(player)
	return true, `🎁 Gift claimed: {label}!`
end

PromptPassRemote.OnServerEvent:Connect(function(player: Player, passName: any)
	if type(passName) == "string" then
		Monetization.prompt(player, passName)
	end
end)

-- Aquarium income: every second -------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			local data = Data.get(player)
			if data then
				local coinMult, _, _, slots = multipliers(player)
				local income = Formulas.aquariumIncome(data.creatures, slots) * coinMult
				if income > 0 then
					data.coins += income
					Data.changed(player)
				end
			end
		end
	end
end)

-- Golden Tide event ---------------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(Config.GoldenTide.EverySeconds)
		local ends = workspace:GetServerTimeNow() + Config.GoldenTide.DurationSeconds
		ReplicatedStorage:SetAttribute("GoldenTideEnds", ends)
		for _, player in Players:GetPlayers() do
			notify(player, `🌟 GOLDEN TIDE! x{Config.GoldenTide.LuckMult} luck for {Config.GoldenTide.DurationSeconds} seconds!`, "event")
			Data.changed(player)
		end
		task.wait(Config.GoldenTide.DurationSeconds)
		for _, player in Players:GetPlayers() do
			Data.changed(player)
		end
	end
end)

-- Global leaderboard --------------------------------------------------------------------------
local boardStore: OrderedDataStore? = nil
pcall(function()
	boardStore = DataStoreService:GetOrderedDataStore(Config.LeaderboardStoreName)
end)
local nameCache: { [number]: string } = {}

local function refreshLeaderboard()
	local store = boardStore
	if not store then
		return
	end
	for userId, best in leaderboardDirty do
		pcall(function()
			store:SetAsync(tostring(userId), math.floor(best))
		end)
	end
	table.clear(leaderboardDirty)
	local ok, pages = pcall(function()
		return store:GetSortedAsync(false, Config.LeaderboardSize)
	end)
	if not ok then
		return
	end
	local lines = {}
	for rank, entry in (pages :: DataStorePages):GetCurrentPage() do
		local userId = tonumber(entry.key) or 0
		local name = nameCache[userId]
		if not name then
			local gotName, value = pcall(function()
				return Players:GetNameFromUserIdAsync(userId)
			end)
			name = if gotName then value else "Player"
			nameCache[userId] = name
		end
		table.insert(lines, `{rank}. {name}  —  {Formulas.format(entry.value)}m`)
	end
	local board = map:FindFirstChild("Leaderboard")
	local list = board and board:FindFirstChild("List", true) :: TextLabel?
	if list then
		list.Text = if #lines > 0 then table.concat(lines, "\n") else "No skips yet. Be the first!"
	end
end

task.spawn(function()
	while true do
		refreshLeaderboard()
		task.wait(Config.LeaderboardRefresh)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	pending[player] = nil
	sessions[player] = nil
	lastThrow[player] = nil
	lastTrain[player] = nil
	warnedPad[player] = nil
end)
