--!strict
-- Builds the whole world from Config when the server starts: island, dock, water zones,
-- buoys, training pads and the leaderboard. No manual building in Studio needed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)

local MapBuilder = {}

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function label(parent: BasePart, text: string, color: Color3, size: Vector2?, offset: Vector3?)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset((size or Vector2.new(260, 70)).X, (size or Vector2.new(260, 70)).Y)
	gui.StudsOffset = offset or Vector3.new(0, 5, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 600
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = text
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = t
	t.Parent = gui
	gui.Parent = parent
end

local function buildLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.5
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 160, 180)
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.25
	atmosphere.Haze = 1
	atmosphere.Color = Color3.fromRGB(200, 230, 255)
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.4
	bloom.Threshold = 1.5
	bloom.Parent = Lighting
end

function MapBuilder.build(): Folder
	local map = Instance.new("Folder")
	map.Name = "Map"

	buildLighting()

	-- Island (behind the dock, -Z)
	local sand = part({
		Name = "Island",
		Size = Vector3.new(180, 4, 130),
		Position = Vector3.new(0, 2, -70),
		Color = Color3.fromRGB(240, 215, 150),
		Material = Enum.Material.Sand,
	})
	sand.Parent = map
	local grass = part({
		Name = "Grass",
		Size = Vector3.new(150, 1, 90),
		Position = Vector3.new(0, 4.5, -85),
		Color = Color3.fromRGB(110, 200, 90),
		Material = Enum.Material.Grass,
	})
	grass.Parent = map

	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.Position = Vector3.new(0, 5.5, -60)
	spawn.Color = Color3.fromRGB(255, 220, 120)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = map

	-- Dock from the beach out over the water. The throw spot is at its end.
	local dock = part({
		Name = "Dock",
		Size = Vector3.new(14, 1.5, 34),
		Position = Vector3.new(0, 3.9, -11),
		Color = Color3.fromRGB(150, 100, 60),
		Material = Enum.Material.WoodPlanks,
	})
	dock.Parent = map
	for _, x in { -6, 6 } do
		for _, z in { -24, -12, 0, 5 } do
			part({
				Name = "Post",
				Size = Vector3.new(1.5, 8, 1.5),
				Position = Vector3.new(x, 1, z),
				Color = Color3.fromRGB(110, 70, 40),
				Material = Enum.Material.Wood,
			}).Parent = map
		end
	end
	local throwSpot = part({
		Name = "ThrowSpot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 9, 9),
		CFrame = CFrame.new(0, 4.8, 2) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 230, 90),
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	throwSpot.Parent = map
	label(throwSpot, "🪨 THROW HERE", Color3.fromRGB(255, 240, 120), Vector2.new(300, 70), Vector3.new(0, 6, 0))

	-- Water: one strip per zone, laid out on the log scale used by Formulas.visualZ.
	local waterFolder = Instance.new("Folder")
	waterFolder.Name = "Water"
	waterFolder.Parent = map
	for i, zone in Config.Zones do
		local startZ = if i == 1 then -10 else Formulas.visualZ(zone.start)
		local nextZone = Config.Zones[i + 1]
		local endZ = if nextZone then Formulas.visualZ(nextZone.start) else Config.WaterLength
		local water = part({
			Name = zone.id,
			Size = Vector3.new(400, 2, endZ - startZ),
			Position = Vector3.new(0, 0, (startZ + endZ) / 2),
			Color = zone.color,
			Material = Enum.Material.Glass,
			Transparency = 0.15,
			CanCollide = false,
		})
		water:SetAttribute("ZoneIndex", i)
		water.Parent = waterFolder

		-- Buoy + sign where each zone begins
		if i > 1 then
			for _, x in { -30, 30 } do
				local buoy = part({
					Name = "Buoy",
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(5, 5, 5),
					Position = Vector3.new(x, 2, startZ),
					Color = zone.color:Lerp(Color3.new(1, 1, 1), 0.4),
					Material = Enum.Material.Neon,
					CanCollide = false,
				})
				buoy.Parent = map
			end
			local sign = part({
				Name = "ZoneSign",
				Size = Vector3.new(1, 1, 1),
				Position = Vector3.new(0, 4, startZ),
				Transparency = 1,
				CanCollide = false,
			})
			sign.Parent = map
			label(
				sign,
				`{zone.name}\n{Formulas.format(zone.start)}m`,
				zone.color:Lerp(Color3.new(1, 1, 1), 0.5),
				Vector2.new(320, 110),
				Vector3.new(0, 10, 0)
			)
		end
	end

	-- Ocean floor beneath everything so nothing falls forever
	part({
		Name = "SeaFloor",
		Size = Vector3.new(2048, 2, 2048),
		Position = Vector3.new(0, -30, 300),
		Color = Color3.fromRGB(30, 50, 90),
		Material = Enum.Material.Sand,
		Transparency = 0.2,
	}).Parent = map
	-- Invisible walls around the island and dock so players stay on land
	for _, wall in {
		{ size = Vector3.new(14, 60, 2), pos = Vector3.new(0, 30, 7.5) }, -- end of the dock
		{ size = Vector3.new(2, 60, 13), pos = Vector3.new(-7.5, 30, 0) }, -- dock sides (over water)
		{ size = Vector3.new(2, 60, 13), pos = Vector3.new(7.5, 30, 0) },
		{ size = Vector3.new(83, 60, 2), pos = Vector3.new(-48.5, 30, -5) }, -- beach edge, left of the dock
		{ size = Vector3.new(83, 60, 2), pos = Vector3.new(48.5, 30, -5) }, -- beach edge, right of the dock
		{ size = Vector3.new(2, 60, 132), pos = Vector3.new(-91, 30, -70) }, -- island sides
		{ size = Vector3.new(2, 60, 132), pos = Vector3.new(91, 30, -70) },
		{ size = Vector3.new(184, 60, 2), pos = Vector3.new(0, 30, -136) }, -- back
	} do
		part({ Name = "Barrier", Size = wall.size, Position = wall.pos, Transparency = 1, CanQuery = false }).Parent = map
	end

	-- Training pads in a row on the grass
	local pads = Instance.new("Folder")
	pads.Name = "Pads"
	pads.Parent = map
	local count = #Config.Pads
	for i, pad in Config.Pads do
		local x = (i - (count + 1) / 2) * 20
		local p = part({
			Name = pad.name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, Config.PadRadius * 2, Config.PadRadius * 2),
			CFrame = CFrame.new(x, 5.3, -105) * CFrame.Angles(0, 0, math.rad(90)),
			Color = pad.color,
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		p:SetAttribute("PadIndex", i)
		p.Parent = pads
		local requirement = if pad.requires > 0 then `\nNeeds {Formulas.format(pad.requires)} Power` else ""
		label(p, `{pad.name}\nx{pad.mult} Power{requirement}`, Color3.new(1, 1, 1), Vector2.new(240, 100), Vector3.new(0, 6, 0))
	end

	-- Leaderboard board facing the spawn
	local board = part({
		Name = "Leaderboard",
		Size = Vector3.new(22, 26, 1),
		Position = Vector3.new(-50, 18, -60),
		Orientation = Vector3.new(0, 90, 0),
		Color = Color3.fromRGB(30, 40, 70),
		Material = Enum.Material.SmoothPlastic,
	})
	board.Parent = map
	local surface = Instance.new("SurfaceGui")
	surface.Name = "Board"
	surface.Face = Enum.NormalId.Front
	surface.CanvasSize = Vector2.new(440, 520)
	surface.LightInfluence = 0
	surface.Parent = board
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, 60)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 220, 90)
	title.Text = "🏆 Longest Skips"
	title.Parent = surface
	local list = Instance.new("TextLabel")
	list.Name = "List"
	list.Position = UDim2.fromOffset(20, 70)
	list.Size = UDim2.new(1, -40, 1, -80)
	list.BackgroundTransparency = 1
	list.Font = Enum.Font.GothamBold
	list.TextSize = 26
	list.TextXAlignment = Enum.TextXAlignment.Left
	list.TextYAlignment = Enum.TextYAlignment.Top
	list.TextColor3 = Color3.new(1, 1, 1)
	list.Text = "Loading..."
	list.Parent = surface

	-- A few palm trees for looks
	for _, pos in { Vector3.new(-70, 5, -50), Vector3.new(70, 5, -55), Vector3.new(60, 5, -120), Vector3.new(-65, 5, -120) } do
		part({
			Name = "Trunk",
			Size = Vector3.new(2, 16, 2),
			Position = pos + Vector3.new(0, 8, 0),
			Color = Color3.fromRGB(140, 100, 60),
			Material = Enum.Material.Wood,
		}).Parent = map
		part({
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(10, 6, 10),
			Position = pos + Vector3.new(0, 17, 0),
			Color = Color3.fromRGB(60, 170, 70),
			Material = Enum.Material.Grass,
		}).Parent = map
	end

	map.Parent = workspace
	return map
end

return MapBuilder
