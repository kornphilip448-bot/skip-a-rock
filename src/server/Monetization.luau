--!strict
-- Game pass ownership (cached per player) and multipliers that come from passes.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

local Monetization = {}

local owned: { [Player]: { [string]: boolean } } = {}
local onChange: (Player) -> () = function() end

local function check(player: Player, passName: string): boolean
	local id = (Config.GamePasses :: any)[passName] :: number
	if not id or id == 0 then
		return false
	end
	local ok, has = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
	end)
	return ok and has == true
end

function Monetization.init(changed: (Player) -> ())
	onChange = changed
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for name, id in Config.GamePasses :: any do
			if id == passId then
				owned[player] = owned[player] or {}
				owned[player][name] = true
				onChange(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
end

function Monetization.load(player: Player)
	local passes = {}
	for name in Config.GamePasses :: any do
		passes[name] = check(player, name)
	end
	owned[player] = passes
end

function Monetization.has(player: Player, passName: string): boolean
	local passes = owned[player]
	return passes ~= nil and passes[passName] == true
end

function Monetization.prompt(player: Player, passName: string)
	local id = (Config.GamePasses :: any)[passName] :: number
	if id and id ~= 0 then
		MarketplaceService:PromptGamePassPurchase(player, id)
	end
end

return Monetization
