-- OrbitServer: builds the eight orbits from native parts, owns all progress, and answers client requests.
-- Session only: no DataStore, HTTP, marketplace, trading or chat features. Leaving resets progress.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")

local Curriculum = require(ServerStorage:WaitForChild("OrbitCurriculum"))
local Pictures = require(ServerStorage:WaitForChild("OrbitPictures"))
local OrbitCore = require(ServerStorage:WaitForChild("OrbitCore"))
local Kit = require(ReplicatedStorage:WaitForChild("OrbitBenchKit"))
local benchGoals = require(ServerStorage:WaitForChild("OrbitBenchGoals"))(Kit.K, Kit.J)
local core = OrbitCore.new(Curriculum, { benches = { defs = benchGoals, J = Kit.J } })

local STATION_RADIUS = 78
local PROMPT_RANGE = 12
local ORBIT_SPACING = 900 -- each orbit is its own place, too far away to see from the next one
local WHITE = Color3.new(1, 1, 1)

local function rgb(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- Remotes: one request function (client -> server) and one push event (server -> client).
local remotes = Instance.new("Folder")
remotes.Name = "OrbitRemotes"
local requestFn = Instance.new("RemoteFunction")
requestFn.Name = "OrbitRequest"
requestFn.Parent = remotes
local pushEvent = Instance.new("RemoteEvent")
pushEvent.Name = "OrbitPush"
pushEvent.Parent = remotes
remotes.Parent = ReplicatedStorage

-- Lighting: night sky with stars, but enough ambient light to read everything.
Lighting.ClockTime = 0
Lighting.Brightness = 2
Lighting.Ambient = Color3.fromRGB(132, 136, 172)
Lighting.OutdoorAmbient = Color3.fromRGB(150, 154, 196)

local function part(props)
	local p = Instance.new(props.Class or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		if k ~= "Parent" and k ~= "Class" then
			p[k] = v
		end
	end
	p.Parent = props.Parent
	return p
end

local function ball(name, size, color, cf, parent, material)
	return part({ Name = name, Shape = Enum.PartType.Ball, Size = Vector3.new(size, size, size), Color = color, CFrame = cf, Material = material or Enum.Material.SmoothPlastic, CanCollide = false, Parent = parent })
end

local function sign(adornee, text, width, height, offsetY, color)
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromOffset(width, height)
	g.StudsOffset = Vector3.new(0, offsetY, 0)
	g.MaxDistance = width <= 160 and 60 or 260 -- small name tags only show close up, or they pile on top of each other
	g.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = Color3.fromRGB(10, 14, 34)
	t.BackgroundTransparency = 0.2
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.Text = text
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = t
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = t
	t.Parent = g
	g.Parent = adornee
	return g
end

local function vertical(cf)
	return cf * CFrame.Angles(0, 0, math.rad(90)) -- cylinders run along X; turn them upright
end

-- Lab displays: native parts only; client moves its own view of them for each hands-on control.
local DISPLAYS = {}

function DISPLAYS.lightPulse(origin, lab)
	local x0 = -9
	ball("LabSun", 3, Color3.fromRGB(255, 190, 60), origin * CFrame.new(x0, 0, 0), lab, Enum.Material.Neon)
	local targets = { { "Earth", 1, 1, Color3.fromRGB(70, 130, 230) }, { "Mars", 1.5, 0.8, Color3.fromRGB(200, 90, 60) }, { "Jupiter", 5.2, 2, Color3.fromRGB(220, 180, 140) } }
	for i, t in ipairs(targets) do
		local b = ball("Target" .. i, t[3], t[4], origin * CFrame.new(x0 + t[2] * 3, 0, 0), lab)
		sign(b, t[1] .. " (" .. t[2] .. " AU)", 120, 30, i == 2 and 4.4 or 2.2) -- Mars sits higher so its label clears Earth's
	end
end

function DISPLAYS.rocky(origin, lab)
	local planets = { { "Mercury", 1, Color3.fromRGB(150, 140, 130) }, { "Venus", 2.2, Color3.fromRGB(230, 200, 130) }, { "Earth", 2.3, Color3.fromRGB(70, 130, 230) }, { "Mars", 1.3, Color3.fromRGB(200, 90, 60) } }
	for i, p in ipairs(planets) do
		local b = ball(p[1], p[2], p[3], origin * CFrame.new(-9 + (i - 1) * 6, 0, 0), lab)
		sign(b, p[1], 110, 30, p[2] / 2 + 1.6)
		if p[1] == "Venus" then
			local air = ball("VenusAir", 3.2, Color3.fromRGB(240, 220, 150), b.CFrame, lab)
			air.Transparency = 0.6
		end
	end
end

function DISPLAYS.giants(origin, lab)
	local planets = { { "Jupiter", 5.5, Color3.fromRGB(220, 180, 140) }, { "Saturn", 4.6, Color3.fromRGB(230, 210, 150) }, { "Uranus", 3, Color3.fromRGB(150, 220, 230) }, { "Neptune", 2.9, Color3.fromRGB(70, 110, 230) } }
	local x = -11
	for _, p in ipairs(planets) do
		local cf = origin * CFrame.new(x, 0, 0)
		local b = ball(p[1], p[2], p[3], cf, lab)
		sign(b, p[1], 110, 30, p[2] / 2 + 1.6)
		if p[1] == "Saturn" then
			part({ Name = "SaturnRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, 9, 9), CFrame = cf * CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(math.rad(20), 0, 0), Color = Color3.fromRGB(210, 190, 140), Transparency = 0.2, CanCollide = false, Parent = lab })
		elseif p[1] == "Uranus" then
			-- spin axis tipped about 98°, nearly lying on its side
			part({ Name = "UranusAxis", Shape = Enum.PartType.Cylinder, Size = Vector3.new(5, 0.25, 0.25), CFrame = cf * CFrame.Angles(0, 0, math.rad(90 - 98)), Color = Color3.new(1, 1, 1), Material = Enum.Material.Neon, CanCollide = false, Parent = lab })
		end
		x += p[2] + 3
	end
end

function DISPLAYS.orbitDistance(origin, lab)
	ball("LabSun", 3, Color3.fromRGB(255, 190, 60), origin, lab, Enum.Material.Neon)
	ball("LabPlanet", 1.2, Color3.fromRGB(80, 200, 140), origin * CFrame.new(1.4, 0, 0), lab)
end

function DISPLAYS.tilt(origin, lab)
	ball("LabSun", 2.6, Color3.fromRGB(255, 190, 60), origin, lab, Enum.Material.Neon)
	local earthCf = origin * CFrame.new(7, 0, 0)
	ball("LabEarth", 2, Color3.fromRGB(70, 130, 230), earthCf, lab)
	part({ Name = "LabAxis", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, 0.2, 0.2), CFrame = earthCf * CFrame.Angles(0, 0, math.rad(90 + 23.5)), Color = Color3.new(1, 1, 1), Material = Enum.Material.Neon, CanCollide = false, Parent = lab })
end

function DISPLAYS.moonPhase(origin, lab)
	local s = ball("LabSun", 2.6, Color3.fromRGB(255, 190, 60), origin * CFrame.new(-9, 0, 0), lab, Enum.Material.Neon)
	sign(s, "Sun", 80, 26, 2.2)
	local e = ball("LabEarth", 2.2, Color3.fromRGB(70, 130, 230), origin * CFrame.new(3, 0, 0), lab)
	sign(e, "Earth", 80, 26, 2.2)
	local moonCf = origin * CFrame.new(3, 0, -4.5)
	ball("LabMoonDark", 1.2, Color3.fromRGB(45, 45, 55), moonCf, lab)
	-- a slightly shifted bright twin shows the sunlit half facing the Sun
	ball("LabMoonLit", 1.2, Color3.fromRGB(235, 235, 225), moonCf * CFrame.new(-0.08, 0, 0), lab)
end

function DISPLAYS.small(origin, lab)
	local rocks = { { -10, 0.8, 1 }, { -8, 1.3, -0.5 }, { -6.2, 0.6, 0.8 }, { -4.8, 1, -1 } }
	for i, r in ipairs(rocks) do
		local b = ball("Asteroid" .. i, r[2], Color3.fromRGB(120, 110, 100), origin * CFrame.new(r[1], r[3], 0), lab, Enum.Material.Slate)
		if i == 2 then
			sign(b, "Asteroids", 110, 30, 1.8)
		end
	end
	local pluto = ball("Pluto", 1.4, Color3.fromRGB(210, 180, 160), origin * CFrame.new(0, 0, 0), lab)
	sign(pluto, "Dwarf planet Pluto", 160, 30, 1.8)
	local head = ball("CometHead", 1.2, Color3.fromRGB(200, 230, 255), origin * CFrame.new(7, 0, 0), lab, Enum.Material.Neon)
	sign(head, "Comet", 90, 30, 1.8)
	-- The hub Sun is toward local +Z from this display, so the tail runs toward -Z.
	part({ Name = "CometTail", Size = Vector3.new(0.6, 0.6, 7), CFrame = origin * CFrame.new(7, 0, -4), Color = Color3.fromRGB(170, 210, 255), Material = Enum.Material.Neon, Transparency = 0.4, CanCollide = false, Parent = lab })
end


-- Two stations have no experiment of their own in the web version, so they get a small scene.
function DISPLAYS.nursery(origin, lab)
	local clouds = { { -4, 1, 6, 255, 127, 191 }, { 3, -1, 7, 138, 92, 255 }, { 0, 3, 5, 255, 158, 210 } }
	for i, c in ipairs(clouds) do
		ball("Cloud" .. i, c[3], Color3.fromRGB(c[4], c[5], c[6]), origin * CFrame.new(c[1], c[2], 0), lab, Enum.Material.Neon).Transparency = 0.75
	end
	for i, q in ipairs({ { -4, 1 }, { 2.5, -1.5 }, { 4.5, 0 }, { 0, 3.4 } }) do
		ball("YoungStar" .. i, 0.9, Color3.fromRGB(255, 236, 190), origin * CFrame.new(q[1], q[2], 0.5), lab, Enum.Material.Neon)
	end
end

function DISPLAYS.masses(origin, lab)
	sign(ball("MassA", 4, Color3.fromRGB(255, 215, 106), origin * CFrame.new(-6, 0, 0), lab), "Mass A", 90, 28, 3)
	sign(ball("MassB", 2.4, Color3.fromRGB(125, 224, 255), origin * CFrame.new(6, 0, 0), lab), "Mass B", 90, 28, 2.4)
	for _, x in ipairs({ -2.4, 3.2 }) do -- equal and opposite pulls: two arrows of the same length
		part({ Name = "Pull", Size = Vector3.new(2, 0.25, 0.25), CFrame = origin * CFrame.new(x, 0, 0), Color = WHITE, Material = Enum.Material.Neon, CanCollide = false, Parent = lab })
	end
end

local DISPLAY_FOR = {
	["o1-sun"] = "lightPulse",
	["o1-rocky"] = "rocky",
	["o1-giants"] = "giants",
	["o1-gravity"] = "orbitDistance",
	["o1-spin"] = "tilt",
	["o1-moon"] = "moonPhase",
	["o1-small"] = "small",
	["o2-birth"] = "nursery",
	["o4-gravity"] = "masses",
}

-- The big shape in the middle of each orbit, built with the same kit as the experiments. Scenery only.
local K, J = Kit.K, Kit.J
local LANDMARKS = {
	[2] = function(g) -- stars of different colours and sizes
		for _, q in ipairs({ { -7, 2, 3.4, 0xff6a4a }, { 1, 5, 1.7, 0x9fb8ff }, { 5, -2, 2.3, 0xffd76a }, { 8, 4, 2.8, 0x9fd0ff }, { -2, -4, 1.4, 0xffb36b } }) do
			K:sph(g, q[3], q[4], q[1], q[2], 0, { basic = true })
			K:glow(g, q[4], q[3] * 5, 0.5, q[1], q[2], 0)
		end
	end,
	[3] = function(g) -- a rainbow and a prism
		for i, c in ipairs({ 0xff5a5a, 0xff9a3c, 0xffe04a, 0x5ad67a, 0x4aa8ff, 0x8a6cff }) do
			K:torus(g, 12 - i * 0.9, 0.42, c, 0, -4, 0, { basic = true, op = 0.85 })
		end
		K:cone(g, 3.4, 6, 0xcfe8ff, 0, -3, 0, { op = 0.7 })
	end,
	[4] = function(g) -- a ringed planet with two moons
		K:sph(g, 6, 0x3fb7a6)
		K:ring(g, 8, 11, 0xbff5e6, 0, 0, 0, { op = 0.7 }).rotation:set(1.25, 0.35, 0)
		K:sph(g, 1.2, 0xe6e0ff, 13, 3, 0)
		K:sph(g, 0.9, 0xffd76a, -14, -2, 2)
	end,
	[5] = function(g) -- a spiral galaxy
		local disk = K:group(g)
		disk.rotation:set(0.95, 0, 0)
		K:glow(disk, 0xfff2c8, 12, 0.8)
		for i = 0, 159 do
			local r = 2 + (i / 159) ^ 0.7 * 14
			local a = (i % 2) * math.pi + r * 0.32 + math.sin(i * 7.3) * 0.25
			K:sph(disk, 0.16 + (i * 7 % 5) * 0.04, i % 3 == 0 and 0x7de0ff or 0xd9c4ff, math.cos(a) * r, math.sin(i * 3.1) * 0.5, math.sin(a) * r, { basic = true })
		end
	end,
	[6] = function(g) -- the mottled first light
		K:sph(g, 8, 0xff8a5c, 0, 0, 0, { basic = true, op = 0.55 })
		for i = 0, 69 do
			local y = 1 - 2 * (i + 0.5) / 70
			local r, a = math.sqrt(1 - y * y) * 8, i * 2.39996
			K:sph(g, 0.6 + (i * 5 % 4) * 0.22, ({ 0xff8a5c, 0xffd76a, 0x5aaeff, 0xff5a3c })[i % 4 + 1], math.cos(a) * r, y * 8, math.sin(a) * r, { basic = true, op = 0.7 })
		end
	end,
	[7] = function(g) -- wire shapes
		for i, c in ipairs({ 0xffd76a, 0x7de0ff, 0xff8fc8 }) do
			local cube = K:group(g)
			cube.rotation:set(0.4 * i, 0.5 * i, 0.2 * i)
			local h = 3 + i * 2
			for a = -1, 1, 2 do
				for b = -1, 1, 2 do
					K:box(cube, h * 2, 0.3, 0.3, c, 0, a * h, b * h, { basic = true })
					K:box(cube, 0.3, h * 2, 0.3, c, a * h, 0, b * h, { basic = true })
					K:box(cube, 0.3, 0.3, h * 2, c, a * h, b * h, 0, { basic = true })
				end
			end
		end
	end,
	[8] = function(g) -- a telescope dish
		K:cyl(g, 1, 1.6, 16, 0x6f8fb0, 0, -8, 0)
		local dish = K:group(g, 0, 2, 0)
		dish.rotation:set(0.7, 0, 0.25)
		for i = 0, 5 do
			K:torus(dish, 2 + i * 1.6, 0.8, 0xcfe8ff, 0, 0, i * i * 0.16).rotation:set(0, 0, i)
		end
		K:cyl(dish, 0.2, 0.2, 8, 0x6f8fb0, 0, 0, 4).rotation:set(math.pi / 2, 0, 0)
		K:glow(dish, 0xff4d6d, 3, 0.9, 0, 0, 8)
	end,
}

-- Orbits ---------------------------------------------------------------------------------------
local hub = Instance.new("Folder")
hub.Name = "OrbitHub"
local stationsFolder = Instance.new("Folder")
stationsFolder.Name = "Stations"
stationsFolder.Parent = hub

local spawns = {} -- the arrival pad of each orbit
local lessonsOf = {}
for _, l in ipairs(Curriculum.lessons) do
	lessonsOf[l.o] = lessonsOf[l.o] or {}
	table.insert(lessonsOf[l.o], l)
end

local function near(player, target)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - target.Position).Magnitude <= PROMPT_RANGE + 4
end

local function addPrompt(target, action, object, onUse)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = target
	prompt.Triggered:Connect(function(player)
		if near(player, target) then
			onUse(player)
		end
	end)
end

-- Swaps picture numbers for the pictures themselves, just before a reply leaves the server.
local function withPictures(res)
	for _, t in ipairs({ res, res.lesson or false, res.next and res.next.task or false }) do
		if t and type(t.pic) == "number" then
			t.pic = Pictures.get(t.pic)
		end
	end
	return res
end

local function buildStation(lesson, index, count, middle, color, folder)
	local a = math.pi + (index - 1) * 2 * math.pi / count
	local center = middle + Vector3.new(math.sin(a) * STATION_RADIUS, 0, math.cos(a) * STATION_RADIUS)
	local face = CFrame.lookAt(center, middle) -- -Z faces the middle of the orbit, +Z points outward
	local toward = face * CFrame.Angles(0, math.pi, 0) -- the same, seen from the middle: +X is to the right
	local out = (center - middle).Unit
	local model = Instance.new("Model")
	model.Name = lesson.id

	part({ Name = "Platform", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 34, 34), CFrame = vertical(CFrame.new(center + Vector3.new(0, 0.1, 0))), Color = color:Lerp(Color3.fromRGB(20, 24, 50), 0.6), Parent = model })
	local beacon = part({ Name = "Beacon", Shape = Enum.PartType.Cylinder, Size = Vector3.new(30, 1.6, 1.6), CFrame = vertical(face * CFrame.new(0, 15, 14)), Color = color, Material = Enum.Material.Neon, Parent = model })
	sign(beacon, "Station " .. lesson.n .. "\n" .. lesson.title, 280, 76, 18, color:Lerp(WHITE, 0.6))
	local lamp = Instance.new("PointLight")
	lamp.Range = 45
	lamp.Brightness = 1.5
	lamp.Color = color:Lerp(WHITE, 0.6)
	lamp.Parent = beacon

	-- path strip from the inner ring to the station
	local from, to = middle + out * 21, center - out * 17
	part({ Name = "Path", Size = Vector3.new(4, 0.2, (to - from).Magnitude), CFrame = CFrame.lookAt((from + to) / 2 + Vector3.new(0, 0.05, 0), to + Vector3.new(0, 0.05, 0)), Color = color, Material = Enum.Material.Neon, Transparency = 0.45, CanCollide = false, Parent = model })

	local hasBench = benchGoals[lesson.id] ~= nil
	local console = part({ Name = "Console", Size = Vector3.new(5, 3, 2), CFrame = toward * CFrame.new(hasBench and -5 or 0, 2.2, 8), Color = Color3.fromRGB(40, 48, 90), Parent = model })
	part({ Name = "Status", Size = Vector3.new(4.4, 0.4, 1.6), CFrame = console.CFrame * CFrame.new(0, 1.7, 0), Color = color, Material = Enum.Material.Neon, Parent = model })
	addPrompt(console, "Start lesson", "Station " .. lesson.n .. ": " .. lesson.title, function(player)
		pushEvent:FireClient(player, "open", withPictures(core:open(player, lesson.id)))
	end)

	local display = DISPLAY_FOR[lesson.id]
	if display then
		local lab = Instance.new("Folder")
		lab.Name = "Lab"
		lab.Parent = model
		DISPLAYS[display](toward * CFrame.new(0, 6, -4), lab)
	end
	if hasBench then
		-- each player's own computer builds the experiment above this marker
		part({ Name = "BenchSpot", Size = Vector3.new(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, CFrame = toward * CFrame.new(0, 9.5, -4), Parent = model })
		local bench = part({ Name = "BenchConsole", Size = Vector3.new(5, 3, 2), CFrame = toward * CFrame.new(5, 2.2, 8), Color = Color3.fromRGB(70, 44, 104), Parent = model })
		part({ Name = "BenchTop", Size = Vector3.new(4.4, 0.4, 1.6), CFrame = bench.CFrame * CFrame.new(0, 1.7, 0), Color = Color3.fromRGB(255, 77, 109), Material = Enum.Material.Neon, Parent = model })
		addPrompt(bench, "Use the experiment", benchGoals[lesson.id].name, function(player)
			pushEvent:FireClient(player, "bench", core:openBench(player, lesson.id))
		end)
	end
	model.Parent = folder
end

for o, info in ipairs(Curriculum.orbits) do
	local middle = Vector3.new(((o - 1) % 4) * ORBIT_SPACING, 0, math.floor((o - 1) / 4) * ORBIT_SPACING)
	local accent = rgb(info.accent)
	local place = Instance.new("Folder")
	place.Name = "Orbit" .. o
	place.Parent = hub

	part({ Name = "Floor", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 260, 260), CFrame = vertical(CFrame.new(middle + Vector3.new(0, -1, 0))), Color = rgb(info.floor), Material = Enum.Material.Slate, Parent = place })
	part({ Name = "InnerRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 40, 40), CFrame = vertical(CFrame.new(middle + Vector3.new(0, 0.05, 0))), Color = rgb(info.path), Parent = place })
	for i = 0, 17 do -- crystals around the edge
		local a = i / 18 * 2 * math.pi + 0.17
		local h = 7 + (i * 5 % 7) * 2
		part({ Name = "Crystal", Size = Vector3.new(3, h, 3), CFrame = CFrame.new(middle + Vector3.new(math.sin(a) * 122, h / 2 - 1, math.cos(a) * 122)) * CFrame.Angles(0.15, i, 0.12), Color = i % 2 == 0 and accent or rgb(info.path), Material = Enum.Material.Neon, Transparency = 0.25, Parent = place })
	end

	local center = CFrame.new(middle + Vector3.new(0, 26, 0))
	local landmark
	if o == 1 then
		landmark = ball("HubSun", 22, Color3.fromRGB(255, 190, 60), center, place, Enum.Material.Neon)
		landmark.CanCollide = true
	else
		landmark = part({ Name = "Landmark", Size = Vector3.new(1, 1, 1), Transparency = 1, CanCollide = false, CFrame = center, Parent = place })
		-- turned to face the arrival pad
		local root = Kit.root(place, center * CFrame.Angles(0, math.pi, 0), 1)
		LANDMARKS[o](root)
		Kit.update(root)
	end
	local light = Instance.new("PointLight")
	light.Range = 60
	light.Brightness = 2
	light.Color = accent:Lerp(WHITE, 0.4)
	light.Parent = landmark
	sign(landmark, "SQUISH COSMOS\nOrbit " .. o .. ": " .. info.name, 360, 76, 19, accent:Lerp(WHITE, 0.4))

	local pad = Instance.new(o == 1 and "SpawnLocation" or "Part")
	pad.Name = "ArrivalPad"
	pad.Anchored = true
	pad.Size = Vector3.new(10, 1, 10)
	pad.Color = Color3.fromRGB(70, 110, 220)
	pad.Material = Enum.Material.SmoothPlastic
	pad.TopSurface = Enum.SurfaceType.Smooth
	pad.CFrame = CFrame.lookAt(middle + Vector3.new(0, 0.5, -34), middle + Vector3.new(0, 0.5, -78))
	if o == 1 then
		pad.Duration = 0
	end
	pad.Parent = place
	spawns[o] = pad

	-- the travel gate, a few steps to the side of the arrival pad
	local gate = part({ Name = "TravelGate", Size = Vector3.new(3, 4, 3), CFrame = CFrame.new(middle + Vector3.new(16, 2, -38)), Color = Color3.fromRGB(60, 52, 120), Parent = place })
	local arch = Kit.root(place, CFrame.new(middle + Vector3.new(16, 9, -38)), 1)
	K:torus(arch, 4, 0.3, 0x2f9c7a)
	K:sph(arch, 1.6, 0x4f9fc0, 0, 0, 0, { op = 0.8 })
	Kit.update(arch)
	sign(gate, "Travel to another orbit", 220, 40, 13, Color3.fromRGB(150, 240, 200))
	addPrompt(gate, "Open the orbit map", "Travel gate", function(player)
		pushEvent:FireClient(player, "map", core:request(player, "close"))
	end)

	for i, lesson in ipairs(lessonsOf[o]) do
		buildStation(lesson, i, #lessonsOf[o], middle, accent:Lerp(rgb(info.path), (i % 2) * 0.35), stationsFolder)
	end
end

hub.Parent = workspace

-- Players ------------------------------------------------------------------------------------
local stats = {}

local function arrive(player)
	local char = player.Character
	if char then
		char:PivotTo(spawns[stats[player].orbit].CFrame * CFrame.new(0, 4, 0))
	end
end

-- One Squishling per finished orbit, in that orbit's colour. The newest one comes along.
local function attachPet(player, orbit)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local old = char:FindFirstChild(OrbitCore.PET_NAME)
	if old then
		if old:GetAttribute("Orbit") == orbit then
			return
		end
		old:Destroy()
	end
	local body = Instance.new("Part")
	body.Name = OrbitCore.PET_NAME
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(1.6, 1.6, 1.6)
	body.Color = rgb(Curriculum.orbits[orbit].accent)
	body:SetAttribute("Orbit", orbit)
	body.Material = Enum.Material.SmoothPlastic
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Massless = true
	body.CFrame = root.CFrame * CFrame.new(2.4, 1.6, 0)
	for _, x in ipairs({ -0.3, 0.3 }) do
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(0.3, 0.3, 0.3)
		eye.Color = Color3.fromRGB(20, 20, 30)
		eye.CanCollide = false
		eye.CanQuery = false
		eye.CanTouch = false
		eye.Massless = true
		eye.CFrame = body.CFrame * CFrame.new(x, 0.2, -0.7)
		local w = Instance.new("WeldConstraint")
		w.Part0 = body
		w.Part1 = eye
		w.Parent = eye
		eye.Parent = body
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = body
	weld.Parent = body
	sign(body, OrbitCore.PET_NAME, 110, 26, 1.8, Color3.fromRGB(255, 190, 230))
	body.Parent = char
end

local function sync(player, progress)
	local s = stats[player]
	if not (s and progress) then
		return
	end
	s.stardust.Value = progress.stardust
	s.stations.Value = progress.completedCount
	if progress.pet then
		attachPet(player, progress.pet)
	end
end

local function onJoin(player)
	if stats[player] then
		return
	end
	core:join(player)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local stardust = Instance.new("IntValue")
	stardust.Name = "Stardust"
	stardust.Parent = folder
	local stations = Instance.new("IntValue")
	stations.Name = "Stations"
	stations.Parent = folder
	folder.Parent = player
	stats[player] = { stardust = stardust, stations = stations, orbit = 1 }
	player:SetAttribute("Orbit", 1)
	player.CharacterAdded:Connect(function(char)
		if not char:WaitForChild("HumanoidRootPart", 10) or not stats[player] then
			return
		end
		if stats[player].orbit ~= 1 then -- the spawn point is in orbit 1; go back to the orbit they were in
			task.wait()
			arrive(player)
		end
		sync(player, core:progress(player))
	end)
end

Players.PlayerAdded:Connect(onJoin)
for _, player in ipairs(Players:GetPlayers()) do
	onJoin(player)
end
Players.PlayerRemoving:Connect(function(player)
	core:leave(player)
	stats[player] = nil
end)

requestFn.OnServerInvoke = function(player, action, a1, a2, a3)
	if type(action) ~= "string" or #action > 24 or not stats[player] then
		return { ok = false, error = "Bad request." }
	end
	if action == "hub" or action == "travel" then
		if action == "travel" and not (type(a1) == "number" and spawns[a1]) then
			return { ok = false, error = "Pick an orbit on the map." }
		end
		local res = core:request(player, "close")
		if res.ok then
			stats[player].orbit = action == "travel" and a1 or stats[player].orbit
			player:SetAttribute("Orbit", stats[player].orbit)
			arrive(player)
		end
		return res
	end
	local okCall, res = pcall(core.request, core, player, action, a1, a2, a3)
	if not okCall then
		warn("OrbitServer request error: " .. tostring(res))
		return { ok = false, error = "Something went wrong. Please try again." }
	end
	sync(player, res.progress)
	return withPictures(res)
end
