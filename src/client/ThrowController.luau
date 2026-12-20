--!strict
-- Hold THROW to charge, release to throw. Each time the rock touches the water a ring
-- closes in: tap as it hits the circle. PERFECT and GOOD taps keep it skipping farther.
-- The client only draws this; the server works out the real distance and the catch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)
local Ui = require(script.Parent.Ui)
local Hud = require(script.Parent.Hud)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local BeginThrow = Remotes:WaitForChild("BeginThrow") :: RemoteFunction
local FinishThrow = Remotes:WaitForChild("FinishThrow") :: RemoteFunction
local TrainRemote = Remotes:WaitForChild("Train") :: RemoteEvent

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local ThrowController = {}

type Phase = "Idle" | "Charging" | "Flying" | "Result"
local phase: Phase = "Idle"
local chargeStarted = 0

local throwButton: TextButton
local chargeBar: Frame
local chargeFill: Frame
local ringHolder: Frame
local movingRing: Frame
local judgeLabel: TextLabel
local distanceLabel: TextLabel
local resultFrame: Frame

-- Flight state
local flight: {
	throwId: number,
	power: number,
	rock: number,
	charge: number,
	started: number,
	touchTimes: { number }, -- when each water touch happens (seconds since start)
	touchZ: { number },
	results: { string },
	nextTouch: number,
	final: boolean, -- hit max skips: the next touch just sinks, no tap needed
	done: boolean,
	part: BasePart?,
}? = nil

local function sound(id: string, volume: number?)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.Parent = workspace
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay(5, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function splash(position: Vector3, color: Color3)
	local ring = Instance.new("Part")
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Size = Vector3.new(0.2, 2, 2)
	ring.CFrame = CFrame.new(position.X, 1.1, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(0.6), { Size = Vector3.new(0.2, 14, 14), Transparency = 1 }):Play()
	task.delay(0.7, ring.Destroy, ring)
	sound("rbxasset://sounds/impact_water.mp3", 0.5)
end

local function showJudge(text: string, color: Color3)
	judgeLabel.Text = text
	judgeLabel.TextColor3 = color
	judgeLabel.Visible = true
	Ui.pop(judgeLabel)
	task.delay(0.6, function()
		if judgeLabel.Text == text then
			judgeLabel.Visible = false
		end
	end)
end

-- Distance so far, using the same formula as the server.
local function partialDistance(results: { string }): number
	assert(flight)
	local perfects, goods = 0, 0
	for _, r in results do
		if r == "Perfect" then
			perfects += 1
		elseif r == "Good" then
			goods += 1
		end
	end
	return Formulas.distance(flight.power, flight.rock, flight.charge, perfects, goods)
end

local function resetCamera()
	camera.CameraType = Enum.CameraType.Custom
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

local function showResult(result: any)
	for _, child in resultFrame:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local creature = Formulas.creature(result.creature)
	if not creature then
		return
	end
	local rarity = Config.Rarities[result.rarity]
	local zone = Config.Zones[result.zone]
	local mutation = if result.mutation then `{result.mutation} ` else ""
	local tags = {}
	if result.isNew then
		table.insert(tags, "🆕 NEW!")
	end
	if result.newBest then
		table.insert(tags, "🏆 NEW BEST!")
	end
	Ui.label({ Size = UDim2.new(1, 0, 0.32, 0), Text = creature.emoji, Parent = resultFrame })
	Ui.label({
		Size = UDim2.new(1, -20, 0.2, 0),
		Position = UDim2.new(0, 10, 0.32, 0),
		Text = `{mutation}{creature.name}`,
		TextColor3 = rarity.color,
		Parent = resultFrame,
	})
	Ui.label({
		Size = UDim2.new(1, -20, 0.14, 0),
		Position = UDim2.new(0, 10, 0.53, 0),
		Text = `{result.rarity} · {zone.name}`,
		TextColor3 = rarity.color,
		Parent = resultFrame,
	})
	Ui.label({
		Size = UDim2.new(1, -20, 0.13, 0),
		Position = UDim2.new(0, 10, 0.68, 0),
		Text = `{Formulas.format(result.distance)}m · {result.perfects} PERFECT · {result.goods} GOOD`,
		Parent = resultFrame,
	})
	Ui.label({
		Size = UDim2.new(1, -20, 0.13, 0),
		Position = UDim2.new(0, 10, 0.83, 0),
		Text = table.concat(tags, "   "),
		TextColor3 = Ui.Colors.Yellow,
		Parent = resultFrame,
	})
	resultFrame.BackgroundColor3 = rarity.color:Lerp(Color3.new(0, 0, 0), 0.55)
	resultFrame.Visible = true
	Ui.pop(resultFrame)
	if result.rarity == "Legendary" or result.rarity == "Mythic" or result.mutation then
		sound("rbxasset://sounds/electronicpingshort.wav", 1)
	end
end

local function finish()
	local f = flight
	if not f or f.done then
		return
	end
	f.done = true
	ringHolder.Visible = false
	local final = partialDistance(f.results)
	local sinkZ = Formulas.visualZ(final)
	local rockPart = f.part
	if rockPart then
		rockPart.Position = Vector3.new(0, 1, sinkZ)
		splash(rockPart.Position, Color3.new(1, 1, 1))
		TweenService:Create(rockPart, TweenInfo.new(0.8), { Position = Vector3.new(0, -6, sinkZ), Transparency = 1 }):Play()
	end
	phase = "Result"
	Ui.setText(throwButton, "...")

	local ok, result = pcall(FinishThrow.InvokeServer, FinishThrow, f.throwId, f.results)
	if ok and result then
		distanceLabel.Text = `{Formulas.format(result.distance)}m`
		showResult(result)
	else
		Hud.notify("The rock got away... try again!", "error")
	end

	task.wait(2.6)
	resultFrame.Visible = false
	distanceLabel.Visible = false
	if rockPart then
		rockPart:Destroy()
	end
	flight = nil
	resetCamera()
	phase = "Idle"
	Ui.setText(throwButton, "🪨 HOLD TO THROW")
end

-- Called every frame while flying.
local function updateFlight()
	local f = flight
	if not f or f.done then
		return
	end
	local t = os.clock() - f.started
	local k = f.nextTouch

	-- Max skips reached: glide to the last spot and sink.
	if f.final and t >= f.touchTimes[k] then
		task.spawn(finish)
		return
	end
	-- Missed the window for the current touch: the rock sinks.
	if not f.final and t > f.touchTimes[k] + Config.Throw.GoodWindow then
		showJudge("MISS", Ui.Colors.Red)
		task.spawn(finish)
		return
	end

	-- Rock position: arc from the previous touch to the next one.
	local prevTime = if k == 1 then 0 else f.touchTimes[k - 1]
	local prevZ = if k == 1 then Config.ThrowOrigin.Z else f.touchZ[k - 1]
	local alpha = math.clamp((t - prevTime) / (f.touchTimes[k] - prevTime), 0, 1)
	local z = prevZ + (f.touchZ[k] - prevZ) * alpha
	local startY = if k == 1 then Config.ThrowOrigin.Y else 1.2
	local height = if k == 1 then 10 else math.max(2, 7 * Config.Throw.IntervalDecay ^ k)
	local y = startY + (1.2 - startY) * alpha + height * 4 * alpha * (1 - alpha)
	local rockPart = f.part
	if rockPart then
		-- Flat disc spinning around its vertical axis, tilted a little like a real skipping stone
		rockPart.CFrame = CFrame.new(0, y, z) * CFrame.Angles(math.rad(12), t * 14, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	camera.CFrame = CFrame.lookAt(Vector3.new(0, y + 16, z - 32), Vector3.new(0, 1, z + 18))

	-- Timing ring: shrinks onto the target circle at the moment of the touch.
	local untilTouch = f.touchTimes[k] - t
	local window = f.touchTimes[k] - prevTime
	local scale = 1 + 2.2 * math.clamp(untilTouch / window, 0, 1)
	movingRing.Size = UDim2.fromScale(scale, scale)
	local inGood = math.abs(untilTouch) <= Config.Throw.GoodWindow
	local inPerfect = math.abs(untilTouch) <= Config.Throw.PerfectWindow
	local ringStroke = movingRing:FindFirstChildOfClass("UIStroke")
	if ringStroke then
		ringStroke.Color = if inPerfect then Ui.Colors.Yellow elseif inGood then Ui.Colors.Green else Ui.Colors.White
	end

	distanceLabel.Text = `{Formulas.format(partialDistance(f.results))}m`
end

local function onTap()
	local f = flight
	if phase ~= "Flying" or not f or f.done or f.final then
		return
	end
	local t = os.clock() - f.started
	local k = f.nextTouch
	local judgement = Formulas.judgeTap(t - f.touchTimes[k])
	if judgement == "Miss" then
		showJudge("TOO EARLY!", Ui.Colors.Red)
		task.spawn(finish)
		return
	end
	table.insert(f.results, judgement)
	showJudge(if judgement == "Perfect" then "PERFECT!" else "GOOD", if judgement == "Perfect" then Ui.Colors.Yellow else Ui.Colors.Green)
	local zone = Config.Zones[Formulas.zoneIndex(partialDistance(f.results))]
	splash(Vector3.new(0, 1, f.touchZ[k]), if judgement == "Perfect" then Ui.Colors.Yellow else zone.color)

	-- Schedule the next touch farther out.
	local nextIndex = k + 1
	f.touchTimes[nextIndex] = f.touchTimes[k] + Formulas.skipInterval(k)
	f.touchZ[nextIndex] = Formulas.visualZ(partialDistance(f.results))
	f.nextTouch = nextIndex
	if #f.results >= Config.Rocks[f.rock].maxSkips then
		-- Max skips: one last glide, then it sinks.
		f.final = true
		ringHolder.Visible = false
		task.delay(0.5, showJudge, "MAX SKIPS!", Ui.Colors.Pink)
	end
end

local function startThrow(charge: number)
	phase = "Result" -- blocks input while we ask the server
	chargeBar.Visible = false
	local ok, result = pcall(BeginThrow.InvokeServer, BeginThrow, charge)
	local reply: any = result
	if not ok or not reply or not reply.ok then
		Hud.notify(if ok and reply then reply.message else "Couldn't throw, try again", "error")
		phase = "Idle"
		return
	end

	local rock = Config.Rocks[reply.rock]
	local rockPart = Instance.new("Part")
	rockPart.Name = "SkippingRock"
	rockPart.Anchored = true
	rockPart.CanCollide = false
	rockPart.CanQuery = false
	rockPart.Shape = Enum.PartType.Cylinder
	rockPart.Size = Vector3.new(0.6, 2.2, 2.2)
	rockPart.Color = rock.color
	rockPart.Material = rock.material
	rockPart.Position = Config.ThrowOrigin
	rockPart.Parent = workspace
	local trail = Instance.new("Trail")
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.8, 0)
	a0.Parent = rockPart
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.8, 0)
	a1.Parent = rockPart
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.4
	trail.Color = ColorSequence.new(rock.color:Lerp(Color3.new(1, 1, 1), 0.5))
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = rockPart

	flight = {
		throwId = reply.throwId :: number,
		power = reply.power :: number,
		rock = reply.rock :: number,
		charge = charge,
		started = os.clock(),
		touchTimes = { Config.Throw.FlightTime },
		touchZ = { 0 },
		results = {},
		nextTouch = 1,
		final = false,
		done = false,
		part = rockPart,
	}
	local f = flight :: any
	f.touchZ[1] = Formulas.visualZ(partialDistance({}))
	camera.CameraType = Enum.CameraType.Scriptable
	ringHolder.Visible = true
	distanceLabel.Visible = true
	phase = "Flying"
	Ui.setText(throwButton, "👆 TAP!")
	sound("rbxasset://sounds/swoosh.wav", 0.6)
end

local function nearDock(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local spot = Config.ThrowOrigin
	return Vector3.new(root.Position.X - spot.X, 0, root.Position.Z - spot.Z).Magnitude <= Config.ThrowRange
end

local function beginCharge()
	if phase == "Idle" then
		phase = "Charging"
		chargeStarted = os.clock()
		chargeBar.Visible = true
	elseif phase == "Flying" then
		onTap()
	end
end

local function releaseCharge()
	if phase == "Charging" then
		startThrow(Formulas.chargeAt(os.clock() - chargeStarted))
	end
end

function ThrowController.init(gui: ScreenGui)
	-- Bottom-center controls
	local controls = Ui.new("Frame", {
		Name = "Controls",
		Size = UDim2.fromOffset(440, 90),
		Position = UDim2.new(0.5, 0, 1, -24),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	throwButton = Ui.button({
		Name = "Throw",
		Size = UDim2.new(0.62, 0, 1, 0),
		Color = Ui.Colors.Blue,
		Text = "🪨 HOLD TO THROW",
		Parent = controls,
	}, function() end)
	Ui.button({
		Name = "Train",
		Size = UDim2.new(0.34, 0, 1, 0),
		Position = UDim2.fromScale(1, 0),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Red,
		Text = "💪 TRAIN",
		Parent = controls,
	}, function()
		TrainRemote:FireServer()
	end)

	throwButton.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			beginCharge()
		end
	end)
	throwButton.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			releaseCharge()
		end
	end)

	-- Keyboard: hold F to charge, F / Space / click / tap anywhere to skip.
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.F then
			beginCharge()
		elseif phase == "Flying" and not processed then
			if
				input.KeyCode == Enum.KeyCode.Space
				or input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				onTap()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F then
			releaseCharge()
		end
	end)

	-- Charge meter above the button
	chargeBar = Ui.new("Frame", {
		Name = "Charge",
		Size = UDim2.fromOffset(360, 26),
		Position = UDim2.new(0.5, 0, 1, -130),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = Ui.Colors.Panel,
		Visible = false,
		Parent = gui,
	}, { Ui.corner(13), Ui.stroke(3) })
	chargeFill = Ui.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Ui.Colors.Yellow,
		Parent = chargeBar,
	}, {
		Ui.corner(13),
		Ui.new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Ui.Colors.Red),
				ColorSequenceKeypoint.new(0.6, Ui.Colors.Yellow),
				ColorSequenceKeypoint.new(1, Ui.Colors.Green),
			}),
		}),
	})

	-- Timing ring (center of screen)
	ringHolder = Ui.new("Frame", {
		Name = "Ring",
		Size = UDim2.fromOffset(110, 110),
		Position = UDim2.fromScale(0.5, 0.58),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	Ui.new("Frame", {
		Name = "Target",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Blue,
		BackgroundTransparency = 0.6,
		Parent = ringHolder,
	}, { Ui.corner(999), Ui.stroke(5, Ui.Colors.White) })
	movingRing = Ui.new("Frame", {
		Name = "Moving",
		Size = UDim2.fromScale(2, 2),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Parent = ringHolder,
	}, { Ui.corner(999), Ui.stroke(6, Ui.Colors.White) })
	Ui.label({
		Size = UDim2.new(3, 0, 0.35, 0),
		Position = UDim2.new(0.5, 0, 1, 60),
		AnchorPoint = Vector2.new(0.5, 0),
		Text = "TAP when the ring hits the circle!",
		Parent = ringHolder,
	})

	judgeLabel = Ui.label({
		Name = "Judge",
		Size = UDim2.fromOffset(420, 80),
		Position = UDim2.fromScale(0.5, 0.36),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = "",
		Visible = false,
		Parent = gui,
	})
	distanceLabel = Ui.label({
		Name = "Distance",
		Size = UDim2.fromOffset(360, 70),
		Position = UDim2.fromScale(0.5, 0.2),
		AnchorPoint = Vector2.new(0.5, 0),
		Text = "0m",
		TextColor3 = Ui.Colors.White,
		Visible = false,
		Parent = gui,
	})

	resultFrame = Ui.new("Frame", {
		Name = "Result",
		Size = UDim2.fromOffset(380, 300),
		Position = UDim2.fromScale(0.5, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Ui.Colors.Panel,
		Visible = false,
		Parent = gui,
	}, { Ui.corner(20), Ui.stroke(4) })

	RunService.RenderStepped:Connect(function()
		if phase == "Charging" then
			local c = Formulas.chargeAt(os.clock() - chargeStarted)
			chargeFill.Size = UDim2.fromScale(c, 1)
		elseif phase == "Flying" then
			updateFlight()
		elseif phase == "Idle" then
			local text = if nearDock() then "🪨 HOLD TO THROW" else "🪨 GO TO THE DOCK"
			local label = throwButton:FindFirstChild("Text") :: TextLabel?
			if label and label.Text ~= text then
				label.Text = text
			end
		end
	end)

	player.CharacterAdded:Connect(function()
		if phase ~= "Flying" then
			resetCamera()
		end
	end)
end

return ThrowController
