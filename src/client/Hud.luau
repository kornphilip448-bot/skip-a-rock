--!strict
-- The on-screen HUD: stats, menu buttons, the Shop / Aquarium / Index / Rebirth / Codes
-- windows and pop-up notifications. It only shows state; the server decides everything.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)
local Ui = require(script.Parent.Ui)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Hud = {}

local gui: ScreenGui
local state: any = nil
local statLabels: { [string]: TextLabel } = {}
local windows: { [string]: { frame: Frame, content: ScrollingFrame, refresh: () -> () } } = {}
local toastHolder: Frame
local tideBanner: TextLabel
local lastSignature = ""
local giftButton: TextButton
local giftRows: { { tier: number, status: TextLabel } } = {}
local boostLabel: TextLabel
local lastReady = -1

local KIND_COLORS = {
	info = Ui.Colors.Blue,
	reward = Ui.Colors.Green,
	error = Ui.Colors.Red,
	event = Ui.Colors.Yellow,
}

function Hud.notify(text: string, kind: string?)
	local color = KIND_COLORS[kind or "info"] or Ui.Colors.Blue
	local toast = Ui.new("Frame", {
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = color,
		Parent = toastHolder,
	}, { Ui.corner(12), Ui.stroke(3) })
	Ui.label({
		Size = UDim2.new(1, -20, 1, -10),
		Position = UDim2.fromOffset(10, 5),
		Text = text,
		Parent = toast,
	})
	Ui.pop(toast)
	task.delay(3.5, function()
		TweenService:Create(toast, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		task.wait(0.3)
		toast:Destroy()
	end)
end

local function clear(content: ScrollingFrame)
	for _, child in content:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function row(content: ScrollingFrame, order: number, height: number?): Frame
	return Ui.new("Frame", {
		Size = UDim2.new(1, -10, 0, height or 72),
		BackgroundColor3 = Ui.Colors.PanelLight,
		LayoutOrder = order,
		Parent = content,
	}, { Ui.corner(12), Ui.stroke(2) })
end

local function rowText(parent: Frame, text: string, color: Color3?, width: number?)
	Ui.label({
		Size = UDim2.new(width or 0.62, 0, 1, -14),
		Position = UDim2.fromOffset(12, 7),
		Text = text,
		TextColor3 = color or Ui.Colors.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	})
end

local function invokeAndNotify(remoteName: string, ...: any)
	local remote = Remotes:WaitForChild(remoteName) :: RemoteFunction
	local ok, success, message = pcall(remote.InvokeServer, remote, ...)
	if not ok then
		Hud.notify("Something went wrong, try again", "error")
	elseif message then
		Hud.notify(message, if success then "reward" else "error")
	end
end

-- Windows -----------------------------------------------------------------------------
local function refreshShop()
	local w = windows.Shop
	clear(w.content)
	if not state then
		return
	end
	for i, rock in Config.Rocks do
		local r = row(w.content, i)
		local owned = i <= state.rock
		local status = if owned then "✅ Owned" else `🪙 {Formulas.format(rock.price)}`
		rowText(r, `🪨 {rock.name}   x{rock.mult} distance · {rock.maxSkips} skips\n{status}`, rock.color:Lerp(Color3.new(1, 1, 1), 0.4))
		if i == state.rock + 1 then
			local canAfford = state.coins >= rock.price
			Ui.button({
				Size = UDim2.new(0.3, 0, 1, -16),
				Position = UDim2.new(1, -8, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				Color = if canAfford then Ui.Colors.Green else Ui.Colors.PanelLight:Lerp(Color3.new(0.5, 0.5, 0.5), 0.5),
				Text = "BUY",
				Parent = r,
			}, function()
				invokeAndNotify("BuyRock")
			end)
		end
	end

	local passes = {
		{ key = "DoubleCoins", name = "💰 2x Coins" },
		{ key = "DoublePower", name = "💪 2x Power" },
		{ key = "AutoTrain", name = "🤖 Auto Train" },
		{ key = "LuckyCharm", name = "🍀 Lucky Charm (2x luck)" },
		{ key = "BigAquarium", name = `🐠 +{Config.AquariumPassSlots} Aquarium Slots` },
	}
	local header = row(w.content, 100, 44)
	header.BackgroundTransparency = 1
	rowText(header, "⭐ Game Passes", Ui.Colors.Yellow, 1)
	for i, pass in passes do
		local r = row(w.content, 100 + i, 60)
		rowText(r, pass.name)
		Ui.button({
			Size = UDim2.new(0.3, 0, 1, -14),
			Position = UDim2.new(1, -8, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Color = Ui.Colors.Purple,
			Text = "GET",
			Parent = r,
		}, function()
			if (Config.GamePasses :: any)[pass.key] == 0 then
				Hud.notify("This pass isn't set up yet (add its ID in Config)", "error")
			else
				(Remotes:WaitForChild("PromptPass") :: RemoteEvent):FireServer(pass.key)
			end
		end)
	end
end

local function creatureText(owned: Formulas.Owned): (string, Color3)
	local c = Formulas.creature(owned.i)
	if not c then
		return "?", Ui.Colors.White
	end
	local rarity = Config.Rarities[c.rarity]
	local mutation = if owned.m then `{owned.m} ` else ""
	return `{c.emoji} {mutation}{c.name}  ({c.rarity})\n🪙 {Formulas.format(Formulas.creatureIncome(owned))}/s`, rarity.color
end

local function refreshAquarium()
	local w = windows.Aquarium
	clear(w.content)
	if not state then
		return
	end
	local top = row(w.content, 0, 60)
	rowText(top, `🐠 {#state.creatures} creatures · earning 🪙 {Formulas.format(state.incomePerSecond)}/s`, Ui.Colors.Yellow, 0.6)
	Ui.button({
		Size = UDim2.new(0.36, 0, 1, -14),
		Position = UDim2.new(1, -8, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Ui.Colors.Yellow,
		Text = "SELL EXTRAS",
		Parent = top,
	}, function()
		invokeAndNotify("SellExtras")
	end)
	local best = Formulas.bestSlots(state.creatures, state.slots)
	for order, index in best do
		local text, color = creatureText(state.creatures[index])
		local r = row(w.content, order, 64)
		rowText(r, text, color, 0.9)
	end
	for slot = #best + 1, state.slots do
		local r = row(w.content, slot, 64)
		rowText(r, "Empty slot: go skip a rock! 🪨", Color3.fromRGB(150, 160, 190), 0.9)
	end
	local note = row(w.content, 999, 40)
	note.BackgroundTransparency = 1
	rowText(note, `Your best {state.slots} creatures earn automatically, even offline.`, Color3.fromRGB(170, 180, 210), 1)
end

local function refreshIndex()
	local w = windows.Index
	clear(w.content)
	if not state then
		return
	end
	local found = 0
	for order, c in Config.Creatures do
		local r = row(w.content, order + 1, 56)
		if state.index[c.id] then
			found += 1
			local zone = Config.Zones[1]
			for _, z in Config.Zones do
				if z.id == c.zone then
					zone = z
				end
			end
			rowText(r, `{c.emoji} {c.name} · {c.rarity} · {zone.name}`, Config.Rarities[c.rarity].color, 0.95)
		else
			rowText(r, `❓ ??? · {c.rarity}`, Color3.fromRGB(120, 130, 160), 0.95)
		end
	end
	local top = row(w.content, 0, 48)
	top.BackgroundTransparency = 1
	rowText(top, `📖 Found {found} / {#Config.Creatures}`, Ui.Colors.Yellow, 1)
end

local function refreshRebirth()
	local w = windows.Rebirth
	clear(w.content)
	if not state then
		return
	end
	local nextMult = Formulas.rebirthMult(state.rebirths + 1)
	local info = row(w.content, 1, 150)
	rowText(
		info,
		`🌟 Rebirth {state.rebirths} → {state.rebirths + 1}\nCost: 🪙 {Formulas.format(state.rebirthCost)}\nResets coins, power and rocks.\nKeeps your creatures. Get x{nextMult} power & coins forever!`,
		Ui.Colors.White,
		0.95
	)
	local holder = row(w.content, 2, 70)
	holder.BackgroundTransparency = 1
	Ui.button({
		Size = UDim2.new(0.6, 0, 1, -10),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = if state.coins >= state.rebirthCost then Ui.Colors.Purple else Ui.Colors.PanelLight,
		Text = "REBIRTH",
		Parent = holder,
	}, function()
		invokeAndNotify("Rebirth")
	end)
end

-- Playtime gifts ----------------------------------------------------------------------
local function playtimeElapsed(): number
	local extras = state and state.extras
	if not extras or type(extras.playtimeStart) ~= "number" then
		return 0
	end
	return workspace:GetServerTimeNow() - extras.playtimeStart
end

local function giftClaimed(tier: number): boolean
	local extras = state and state.extras
	if not extras then
		return false
	end
	for _, t in extras.claimed do
		if t == tier then
			return true
		end
	end
	return false
end

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function readyGifts(): number
	local elapsed = playtimeElapsed()
	local count = 0
	for tier, reward in Config.PlaytimeRewards do
		if not giftClaimed(tier) and elapsed >= reward.minutes * 60 then
			count += 1
		end
	end
	return count
end

local function refreshGifts()
	local w = windows.Gifts
	clear(w.content)
	table.clear(giftRows)
	if not state then
		return
	end
	local top = row(w.content, 0, 48)
	top.BackgroundTransparency = 1
	rowText(top, "A new gift every 5 minutes. Each one is better!", Ui.Colors.Yellow, 1)
	local elapsed = playtimeElapsed()
	for tier, reward in Config.PlaytimeRewards do
		local _, label = Formulas.playtimeReward(tier, state.incomePerSecond, state.power)
		local isFinal = tier == #Config.PlaytimeRewards
		local r = row(w.content, tier, 64)
		if isFinal then
			r.BackgroundColor3 = Color3.fromRGB(110, 80, 20)
		end
		rowText(r, `{if isFinal then "👑" else "🎁"} {reward.minutes} min · {label}`, if isFinal then Ui.Colors.Yellow else Ui.Colors.White, 0.64)
		if giftClaimed(tier) then
			Ui.label({
				Size = UDim2.new(0.3, 0, 1, -16),
				Position = UDim2.new(1, -8, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				Text = "✅ Claimed",
				TextColor3 = Ui.Colors.Green,
				Parent = r,
			})
		elseif elapsed >= reward.minutes * 60 then
			Ui.button({
				Size = UDim2.new(0.3, 0, 1, -16),
				Position = UDim2.new(1, -8, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				Color = Ui.Colors.Green,
				Text = "CLAIM!",
				Parent = r,
			}, function()
				invokeAndNotify("ClaimPlaytime", tier)
			end)
		else
			local status = Ui.label({
				Size = UDim2.new(0.3, 0, 1, -16),
				Position = UDim2.new(1, -8, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				Text = `⏳ {clock(reward.minutes * 60 - elapsed)}`,
				TextColor3 = Color3.fromRGB(180, 190, 220),
				Parent = r,
			})
			table.insert(giftRows, { tier = tier, status = status })
		end
	end
end

-- Runs twice a second: countdowns, the menu badge and "gift ready" pop-ups.
local function tickGifts()
	if not state or not state.extras then
		return
	end
	local elapsed = playtimeElapsed()
	for _, entry in giftRows do
		local reward = Config.PlaytimeRewards[entry.tier]
		entry.status.Text = `⏳ {clock(reward.minutes * 60 - elapsed)}`
	end
	local ready = readyGifts()
	if ready ~= lastReady then
		if lastReady >= 0 and ready > lastReady then
			Hud.notify("🎁 A playtime gift is ready! Open Gifts to claim it", "reward")
		end
		lastReady = ready
		Ui.setText(giftButton, if ready > 0 then `🎁 Gifts ({ready})` else "🎁 Gifts")
		giftButton.BackgroundColor3 = if ready > 0 then Ui.Colors.Green else Ui.Colors.Pink
		if windows.Gifts.frame.Visible then
			refreshGifts()
		end
	end
	-- Next gift timer on the button when nothing is waiting
	if ready == 0 then
		for tier, reward in Config.PlaytimeRewards do
			if not giftClaimed(tier) then
				Ui.setText(giftButton, `🎁 {clock(reward.minutes * 60 - elapsed)}`)
				break
			end
		end
	end
	-- Luck boost timer
	local extras = state.extras
	local boostLeft = (extras.boostEnds or 0) - workspace:GetServerTimeNow()
	boostLabel.Visible = boostLeft > 0
	if boostLeft > 0 then
		boostLabel.Text = `🍀 x{extras.boostMult} Luck · {clock(boostLeft)}`
	end
end

local function refreshCodes()
	local w = windows.Codes
	if w.content:FindFirstChild("CodeBox") then
		return
	end
	local box = Ui.new("TextBox", {
		Name = "CodeBox",
		Size = UDim2.new(1, -10, 0, 60),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Font = Ui.Font,
		TextScaled = true,
		PlaceholderText = "Type a code...",
		Text = "",
		TextColor3 = Color3.new(0, 0, 0),
		ClearTextOnFocus = false,
		LayoutOrder = 1,
		Parent = w.content,
	}, { Ui.corner(12), Ui.stroke(3) })
	local holder = row(w.content, 2, 70)
	holder.BackgroundTransparency = 1
	Ui.button({
		Size = UDim2.new(0.5, 0, 1, -10),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Green,
		Text = "REDEEM",
		Parent = holder,
	}, function()
		invokeAndNotify("Redeem", box.Text)
	end)
	local tip = row(w.content, 3, 44)
	tip.BackgroundTransparency = 1
	rowText(tip, "Find codes in our community group! 🎁", Color3.fromRGB(170, 180, 210), 1)
end

local function addWindow(name: string, title: string, color: Color3, refresh: () -> ())
	local frame, content = Ui.window(gui, title, color)
	windows[name] = { frame = frame, content = content, refresh = refresh }
end

local function toggle(name: string)
	for other, w in windows do
		if other ~= name then
			w.frame.Visible = false
		end
	end
	local w = windows[name]
	w.frame.Visible = not w.frame.Visible
	if w.frame.Visible then
		w.refresh()
		Ui.pop(w.frame)
	end
end

-- Build ----------------------------------------------------------------------------------
function Hud.init(screen: ScreenGui)
	gui = screen

	-- Stats (top-left)
	local stats = Ui.new("Frame", {
		Name = "Stats",
		Size = UDim2.fromOffset(260, 150),
		Position = UDim2.fromOffset(12, 12),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { Ui.new("UIListLayout", { Padding = UDim.new(0, 6) }) })
	for i, def in { { "Coins", "🪙", Ui.Colors.Yellow }, { "Power", "💪", Ui.Colors.Red }, { "Rock", "🪨", Ui.Colors.Blue } } do
		local pill = Ui.new("Frame", {
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = def[3] :: Color3,
			LayoutOrder = i,
			Parent = stats,
		}, { Ui.corner(22), Ui.stroke(3) })
		statLabels[def[1] :: string] = Ui.label({
			Size = UDim2.new(1, -20, 1, -8),
			Position = UDim2.fromOffset(12, 4),
			Text = `{def[2]} ...`,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = pill,
		})
	end

	-- Menu buttons (left side)
	local menu = Ui.new("Frame", {
		Name = "Menu",
		Size = UDim2.fromOffset(130, 420),
		Position = UDim2.new(0, 12, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.4),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { Ui.new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })

	addWindow("Shop", "🛒 Shop", Ui.Colors.Green, refreshShop)
	addWindow("Aquarium", "🐠 Aquarium", Ui.Colors.Blue, refreshAquarium)
	addWindow("Index", "📖 Creature Index", Ui.Colors.Yellow, refreshIndex)
	addWindow("Rebirth", "🌟 Rebirth", Ui.Colors.Purple, refreshRebirth)
	addWindow("Codes", "🎁 Codes", Ui.Colors.Pink, refreshCodes)
	addWindow("Gifts", "🎁 Playtime Gifts", Ui.Colors.Green, refreshGifts)

	for i, def in {
		{ "Shop", "🛒 Shop", Ui.Colors.Green },
		{ "Aquarium", "🐠 Tank", Ui.Colors.Blue },
		{ "Index", "📖 Index", Ui.Colors.Yellow },
		{ "Rebirth", "🌟 Rebirth", Ui.Colors.Purple },
		{ "Gifts", "🎁 Gifts", Ui.Colors.Pink },
		{ "Codes", "🔑 Codes", Ui.Colors.Pink },
	} do
		local button = Ui.button({
			Size = UDim2.new(1, 0, 0, 54),
			Color = def[3] :: Color3,
			Text = def[2] :: string,
			LayoutOrder = i,
			Parent = menu,
		}, function()
			toggle(def[1] :: string)
		end)
		if def[1] == "Gifts" then
			giftButton = button
		end
	end

	boostLabel = Ui.label({
		Name = "LuckBoost",
		Size = UDim2.fromOffset(260, 34),
		Position = UDim2.fromOffset(12, 166),
		Text = "",
		TextColor3 = Ui.Colors.Green,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		Parent = gui,
	})

	-- Toasts (top-center)
	toastHolder = Ui.new("Frame", {
		Name = "Toasts",
		Size = UDim2.new(0.5, 0, 0, 300),
		Position = UDim2.new(0.5, 0, 0, 70),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = gui,
	}, {
		Ui.new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		Ui.new("UISizeConstraint", { MaxSize = Vector2.new(560, 300) }),
	})

	-- Golden Tide banner
	tideBanner = Ui.label({
		Name = "GoldenTide",
		Size = UDim2.new(0.5, 0, 0, 50),
		Position = UDim2.new(0.5, 0, 0, 12),
		AnchorPoint = Vector2.new(0.5, 0),
		Text = "",
		TextColor3 = Ui.Colors.Yellow,
		Visible = false,
		Parent = gui,
	})

	task.spawn(function()
		while true do
			local ends = ReplicatedStorage:GetAttribute("GoldenTideEnds")
			local left = if type(ends) == "number" then ends - workspace:GetServerTimeNow() else 0
			tideBanner.Visible = left > 0
			if left > 0 then
				tideBanner.Text = `🌟 GOLDEN TIDE x{Config.GoldenTide.LuckMult} LUCK · {math.ceil(left)}s 🌟`
			end
			tickGifts()
			task.wait(0.5)
		end
	end)
end

function Hud.update(newState: any)
	state = newState
	statLabels.Coins.Text = `🪙 {Formulas.format(math.floor(state.coins))}  (+{Formulas.format(state.incomePerSecond)}/s)`
	statLabels.Power.Text = `💪 {Formulas.format(state.power)} Power`
	statLabels.Rock.Text = `🪨 {Config.Rocks[state.rock].name}`
	-- Only rebuild open windows when something they show changed (not every coin tick),
	-- so buttons don't get replaced while the player is clicking them.
	local nextRock = Config.Rocks[state.rock + 1]
	local signature = table.concat({
		#state.creatures,
		state.rock,
		state.rebirths,
		state.slots,
		tostring(nextRock ~= nil and state.coins >= nextRock.price),
		tostring(state.coins >= state.rebirthCost),
		Formulas.format(state.incomePerSecond),
		if state.extras then #state.extras.claimed else 0,
	}, "|")
	if signature ~= lastSignature then
		lastSignature = signature
		for _, w in windows do
			if w.frame.Visible and w.content:FindFirstChild("CodeBox") == nil then
				w.refresh()
			end
		end
	end
end

function Hud.getState(): any
	return state
end

function Hud.player(): Player
	return Players.LocalPlayer
end

return Hud
