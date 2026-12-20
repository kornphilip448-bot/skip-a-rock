--!strict
-- Player data: loading, saving, autosave, leaderstats and pushing state to the client.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)

export type PlayerData = {
	coins: number,
	power: number,
	rebirths: number,
	rock: number, -- index of the best rock owned (rocks are bought in order)
	creatures: { Formulas.Owned },
	index: { [string]: boolean }, -- creatures ever caught, for the collection book
	bestDistance: number,
	throws: number,
	codes: { [string]: boolean },
	lastOnline: number,
}

local Data = {}

local store: DataStore? = nil
local ok, result = pcall(function()
	return DataStoreService:GetDataStore(Config.DataStoreName)
end)
if ok then
	store = result
else
	warn("[Data] DataStore unavailable, progress will not save:", result)
end

local profiles: { [Player]: PlayerData } = {}
local dirty: { [Player]: boolean } = {}
local stateRemote: RemoteEvent
local getExtras: (Player) -> any = function()
	return nil
end
local getMultipliers: (Player) -> (number, number, number, number) = function()
	return 1, 1, 1, Config.AquariumSlots
end

local function defaultData(): PlayerData
	return {
		coins = Config.StartingCoins,
		power = Config.StartingPower,
		rebirths = 0,
		rock = 1,
		creatures = {},
		index = {},
		bestDistance = 0,
		throws = 0,
		codes = {},
		lastOnline = os.time(),
	}
end

-- Fill in any fields missing from older saves.
local function reconcile(saved: any): PlayerData
	local data = defaultData()
	if type(saved) == "table" then
		for key, value in saved do
			if (data :: any)[key] ~= nil and typeof(value) == typeof((data :: any)[key]) then
				(data :: any)[key] = value
			end
		end
	end
	return data
end

local function key(player: Player): string
	return "player_" .. player.UserId
end

local function setupLeaderstats(player: Player, data: PlayerData)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local best = Instance.new("StringValue")
	best.Name = "Best Skip"
	best.Value = Formulas.format(data.bestDistance) .. "m"
	best.Parent = stats
	local coins = Instance.new("StringValue")
	coins.Name = "Coins"
	coins.Value = Formulas.format(data.coins)
	coins.Parent = stats
	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Value = data.rebirths
	rebirths.Parent = stats
	stats.Parent = player
end

local function updateLeaderstats(player: Player, data: PlayerData)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		return
	end
	local best = stats:FindFirstChild("Best Skip") :: StringValue?
	local coins = stats:FindFirstChild("Coins") :: StringValue?
	local rebirths = stats:FindFirstChild("Rebirths") :: IntValue?
	if best then
		best.Value = Formulas.format(data.bestDistance) .. "m"
	end
	if coins then
		coins.Value = Formulas.format(math.floor(data.coins))
	end
	if rebirths then
		rebirths.Value = data.rebirths
	end
end

-- Snapshot sent to the client. The client never changes data, it only draws it.
local function snapshot(player: Player, data: PlayerData)
	local coinMult, powerMult, luckMult, slots = getMultipliers(player)
	return {
		coins = data.coins,
		power = data.power,
		rebirths = data.rebirths,
		rock = data.rock,
		creatures = data.creatures,
		index = data.index,
		bestDistance = data.bestDistance,
		throws = data.throws,
		slots = slots,
		incomePerSecond = Formulas.aquariumIncome(data.creatures, slots) * coinMult,
		coinMult = coinMult,
		powerMult = powerMult,
		luckMult = luckMult,
		rebirthCost = Formulas.rebirthCost(data.rebirths),
		extras = getExtras(player),
	}
end

function Data.setExtras(provider: (Player) -> any)
	getExtras = provider
end

function Data.init(remote: RemoteEvent, multipliers: (Player) -> (number, number, number, number))
	stateRemote = remote
	getMultipliers = multipliers
end

function Data.get(player: Player): PlayerData?
	return profiles[player]
end

-- Call after changing a player's data. Sends it to the client on the next heartbeat.
function Data.changed(player: Player)
	dirty[player] = true
end

function Data.load(player: Player): PlayerData
	local saved = nil
	if store then
		for attempt = 1, 3 do
			local success, value = pcall(function()
				return (store :: DataStore):GetAsync(key(player))
			end)
			if success then
				saved = value
				break
			end
			warn(`[Data] load attempt {attempt} failed for {player.Name}:`, value)
			-- Unpublished place or API access off in Studio: stop retrying and play unsaved.
			local message = tostring(value)
			if string.find(message, "publish") or string.find(message, "API") or string.find(message, "StudioAccess") then
				warn("[Data] Saving is off. Publish the game and enable 'Studio Access to API Services' to save progress.")
				store = nil
				break
			end
			task.wait(attempt)
		end
	end
	local data = reconcile(saved)
	profiles[player] = data
	setupLeaderstats(player, data)
	dirty[player] = true
	return data
end

function Data.save(player: Player)
	local data = profiles[player]
	if not data or not store then
		return
	end
	data.lastOnline = os.time()
	for attempt = 1, 3 do
		local success, err = pcall(function()
			(store :: DataStore):UpdateAsync(key(player), function()
				return data
			end)
		end)
		if success then
			return
		end
		warn(`[Data] save attempt {attempt} failed for {player.Name}:`, err)
		task.wait(attempt)
	end
end

function Data.release(player: Player)
	Data.save(player)
	profiles[player] = nil
	dirty[player] = nil
end

-- Push changed state to clients, throttled to the heartbeat.
RunService.Heartbeat:Connect(function()
	for player in dirty do
		local data = profiles[player]
		if data and player.Parent then
			updateLeaderstats(player, data)
			if stateRemote then
				stateRemote:FireClient(player, snapshot(player, data))
			end
		end
		dirty[player] = nil
	end
end)

-- Autosave every 60 seconds.
task.spawn(function()
	while true do
		task.wait(60)
		for _, player in Players:GetPlayers() do
			task.spawn(Data.save, player)
		end
	end
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		task.spawn(Data.save, player)
	end
	task.wait(if RunService:IsStudio() then 1 else 5)
end)

return Data
