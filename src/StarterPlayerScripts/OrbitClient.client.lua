-- OrbitClient: lesson, lab, question and experiment screens, and this player's own view of the models.
-- The client never sees correct answers; it sends choice indexes and shows the server's feedback.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Picture = require(ReplicatedStorage:WaitForChild("OrbitPicture"))
local Kit = require(ReplicatedStorage:WaitForChild("OrbitBenchKit"))
local benches = require(ReplicatedStorage:WaitForChild("OrbitBenches"))(Kit.K, Kit.J)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("OrbitRemotes")
local requestFn = remotes:WaitForChild("OrbitRequest")
local pushEvent = remotes:WaitForChild("OrbitPush")
local hub = workspace:WaitForChild("OrbitHub")
local stations = hub:WaitForChild("Stations")

local C = {
	panel = Color3.fromRGB(14, 18, 44),
	picture = Color3.fromRGB(11, 8, 34),
	text = Color3.fromRGB(255, 255, 255),
	muted = Color3.fromRGB(205, 214, 245),
	button = Color3.fromRGB(44, 76, 168),
	choice = Color3.fromRGB(32, 42, 96),
	right = Color3.fromRGB(34, 120, 64),
	test = Color3.fromRGB(176, 36, 72),
	good = Color3.fromRGB(150, 240, 170),
	warn = Color3.fromRGB(255, 214, 120),
	gold = Color3.fromRGB(255, 200, 60),
	dim = Color3.fromRGB(60, 60, 78),
}

local textScale = 1 -- toggled by the "Text size" button

local function new(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	if props.Parent then
		o.Parent = props.Parent
	end
	return o
end

local function round(o, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 10), Parent = o })
end

-- Text remembers its normal size, so the "Text size" button can resize it in place.
local function sized(o, size)
	o:SetAttribute("Base", size)
	o.TextSize = math.floor(size * textScale)
	return o
end

local function label(parent, txt, size, color, bold, order)
	return sized(new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = txt,
		TextColor3 = color or C.text,
		Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = order or 0,
		Parent = parent,
	}), size)
end

local function pad(o, x, y)
	new("UIPadding", { PaddingLeft = UDim.new(0, x), PaddingRight = UDim.new(0, x), PaddingTop = UDim.new(0, y), PaddingBottom = UDim.new(0, y), Parent = o })
end

local function button(parent, txt, color, onClick, order, width)
	local b = sized(new("TextButton", {
		Size = width and UDim2.new(0, width, 0, 46) or UDim2.new(1, 0, 0, 46),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = color or C.button,
		Text = txt,
		TextColor3 = C.text,
		TextWrapped = true,
		Font = Enum.Font.GothamBold,
		LayoutOrder = order or 0,
		Parent = parent,
	}), 19)
	round(b, 8)
	pad(b, 10, 8)
	b.Activated:Connect(onClick)
	return b
end

local function column(parent, order, gap)
	local f = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order or 0, Parent = parent })
	new("UIListLayout", { Padding = UDim.new(0, gap or 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
	return f
end

local function row(parent, order, left)
	local f = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order or 0, Parent = parent })
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Wraps = true, HorizontalAlignment = left and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
	return f
end

local function card(parent, order)
	local box = new("Frame", { BackgroundColor3 = C.choice, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = parent })
	round(box, 8)
	pad(box, 10, 8)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = box })
	return box
end

-- Screen layout --------------------------------------------------------------------------------
-- The built-in player list sat on top of our buttons; the same numbers are in our own box.
pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, false)

local gui = new("ScreenGui", { Name = "OrbitUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })

local topRight = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8), Size = UDim2.new(0, 460, 0, 46), BackgroundTransparency = 1, Parent = gui })
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = topRight })

-- On the right, under the buttons: the chat window owns the left side.
local hud = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 62), Size = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.panel, BackgroundTransparency = 0.1, Parent = gui })
round(hud)
pad(hud, 12, 8)
new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = hud })
local hudOrbit = label(hud, "Orbit 1", 18, C.text, true, 1)
local hudStardust = label(hud, "Stardust: 0", 18, C.gold, true, 2)
local hudStations = label(hud, "", 16, C.text, false, 3)
local hudPet = label(hud, "Finish an orbit to meet its Squishling.", 14, C.muted, false, 4)
label(hud, "Progress lasts for this visit only.", 14, C.muted, false, 5)

local panel = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), BackgroundColor3 = C.panel, BackgroundTransparency = 0.04, Visible = false, Parent = gui })
round(panel, 14)
new("UIStroke", { Color = Color3.fromRGB(110, 140, 255), Thickness = 2, Parent = panel })
local scroll = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 8, Parent = panel })
new("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 20), PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 14), Parent = scroll })
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })

-- Next, Continue, TEST and Close always sit in this bar, so they never move while text above them changes.
local footBar = new("Frame", { AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(0, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = panel })
pad(footBar, 16, 10)
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Wraps = true, HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = footBar })
-- Close (order -1) stays at the left end, away from Continue: a double tap must not shut the lesson.
local gap = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 0, 0, 1), LayoutOrder = 0, Parent = footBar })
new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill, Parent = gap })

-- The lesson picture. A CanvasGroup cuts off shapes that reach past the picture's edge.
local pictureBox = new("CanvasGroup", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.picture, BorderSizePixel = 0, Visible = false, Parent = panel })
round(pictureBox, 10)
local painter = Picture.painter(pictureBox, 320, 200)
local picture, pictureRatio, drawnWidth = nil, 1.6, 0
local small = false -- the shorter panel used beside a 3D experiment

local function layout()
	local view = gui.AbsoluteSize
	local short = view.Y < 520
	local w = math.min(view.X * 0.95, small and 760 or picture and 1120 or 780)
	local h = small and math.min(view.Y * (short and 0.52 or 0.42), 380) or math.min(view.Y * (short and 0.84 or 0.7), 640)
	local side = small and short and view.X > view.Y -- phone on its side: experiment on the left, controls on the right
	if side then
		w, h = view.X * 0.48, view.Y
	end
	panel.AnchorPoint = Vector2.new(side and 1 or 0.5, 1)
	panel.Position = side and UDim2.new(1, -12, 1, -10) or UDim2.new(0.5, 0, 1, -10)
	h = math.min(h, view.Y - 72) -- keep clear of the buttons along the top
	panel.Size = UDim2.fromOffset(w, h)
	hud.Visible = not (panel.Visible and (short or view.X < 900))
	ProximityPromptService.Enabled = not panel.Visible -- "press E" labels showed through the panel
	GuiService.TouchControlsEnabled = not panel.Visible -- on phones the jump button sat on top of our buttons
	pictureBox.Visible = picture ~= nil
	local foot = footBar.AbsoluteSize.Y
	local function words(x, y) -- the scrolling text fills what the picture and the button bar leave
		scroll.Position, scroll.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w - x, h - y - foot)
		footBar.Position, footBar.Size = UDim2.fromOffset(x, h), UDim2.fromOffset(w - x, 0)
	end
	if not picture then
		words(0, 0)
		return
	end
	local boxW, boxH
	if w >= 620 then -- picture on the left, words on the right
		local paneW = math.floor(w * 0.5)
		boxW = math.min(paneW - 24, (h - 24) * pictureRatio)
		boxH = boxW / pictureRatio
		pictureBox.Position = UDim2.fromOffset(12 + (paneW - 12) / 2, h / 2)
		words(paneW, 0)
	else -- narrow screen: picture on top
		boxH = math.min(h * 0.42, (w - 24) / pictureRatio)
		boxW = boxH * pictureRatio
		pictureBox.Position = UDim2.fromOffset(w / 2, 12 + boxH / 2)
		words(0, boxH + 16)
	end
	pictureBox.Size = UDim2.fromOffset(boxW, boxH)
	if drawnWidth ~= boxW then -- line widths depend on the size on screen
		drawnWidth = boxW
		Picture.draw(painter, picture)
	end
end

local function setPicture(source)
	if source == picture then
		return
	end
	picture = source
	drawnWidth = 0
	if source then
		local w, h = string.match(source, "^([%d.]+)x([%d.]+)")
		pictureRatio = tonumber(w) / tonumber(h)
	end
	layout()
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
footBar:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

local function clear()
	for _, parent in ipairs({ scroll, footBar }) do
		for _, c in ipairs(parent:GetChildren()) do
			if c:IsA("GuiObject") and c ~= gap then
				c:Destroy()
			end
		end
	end
	scroll.CanvasPosition = Vector2.new(0, 0)
end

-- State ------------------------------------------------------------------------------------------
local lesson -- current lesson payload from the server
local bench -- the experiment being used: { id, model }
local busy = false
local labConn
local progressNow

local function stopLab()
	if labConn then
		labConn:Disconnect()
		labConn = nil
	end
end

local hiddenBeam -- the station's light beam runs through the model, so it is hidden while the experiment is open

local function freeCamera()
	if hiddenBeam then
		hiddenBeam.LocalTransparencyModifier = 0
		hiddenBeam = nil
	end
	local camera = workspace.CurrentCamera
	if camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function closePanel()
	stopLab()
	freeCamera()
	panel.Visible = false
	lesson, bench, small = nil, nil, false
	setPicture(nil)
	layout()
end

local function openPanel(useSmall)
	small = useSmall == true
	panel.Visible = true
	layout()
end

local function call(action, ...)
	if busy then
		return nil
	end
	busy = true
	local ok, res = pcall(requestFn.InvokeServer, requestFn, action, ...)
	busy = false
	if not ok or type(res) ~= "table" then
		return { ok = false, error = "No answer from the server. Please try again." }
	end
	return res
end

local function currentOrbit()
	return player:GetAttribute("Orbit") or 1
end

local function updateProgress(progress)
	if type(progress) ~= "table" then
		return
	end
	progressNow = progress
	local o = progress.orbits[currentOrbit()]
	hudOrbit.Text = "Orbit " .. currentOrbit() .. ": " .. o.name
	hudStardust.Text = "Stardust: " .. progress.stardust
	hudStations.Text = "This orbit: " .. o.done .. " of " .. o.total .. "  |  All: " .. progress.completedCount .. " of " .. progress.total
	if progress.pet then
		hudPet.Text = "Your Squishling from " .. progress.orbits[progress.pet].name .. " is with you!"
	end
	for _, id in ipairs(progress.completed) do
		local model = stations:FindFirstChild(id)
		local status = model and model:FindFirstChild("Status")
		if status then
			status.Color = C.gold -- local-only change: this player's completed stations glow gold
		end
	end
end

-- Lab models of orbit 1: this client's own view, so players at the same station don't disturb each other.
local function animateLab(spec, idx)
	local model = lesson and stations:FindFirstChild(lesson.id)
	local lab = model and model:FindFirstChild("Lab")
	local sun = lab and lab:FindFirstChild("LabSun")
	if not sun then
		return
	end
	local value = spec.numbers[idx]
	if spec.kind == "lightPulse" then
		local target = lab:FindFirstChild("Target" .. idx)
		if not target then
			return
		end
		local pulse = new("Part", { Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), Anchored = true, CanCollide = false, CanQuery = false, Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 250, 200), CFrame = sun.CFrame, Parent = workspace })
		-- constant pulse speed, so travel time is proportional to distance in AU
		local tween = TweenService:Create(pulse, TweenInfo.new(0.8 * value, Enum.EasingStyle.Linear), { CFrame = target.CFrame })
		tween.Completed:Connect(function()
			pulse:Destroy()
		end)
		tween:Play()
	elseif spec.kind == "orbitDistance" then
		local planet = lab:FindFirstChild("LabPlanet")
		if not planet then
			return
		end
		stopLab()
		local angle = 0
		local distance = value / 60 -- the web dial's start position is 60
		labConn = RunService.RenderStepped:Connect(function(dt)
			angle += dt * 1.2 / distance ^ 1.5 -- angular speed from Kepler's third law (circular orbit)
			planet.CFrame = sun.CFrame * CFrame.new(math.cos(angle) * distance * 5, 0, math.sin(angle) * distance * 5)
		end)
	elseif spec.kind == "tilt" then
		local earth, axis = lab:FindFirstChild("LabEarth"), lab:FindFirstChild("LabAxis")
		if not (earth and axis) then
			return
		end
		stopLab()
		local angle = 0
		local tilt = CFrame.Angles(0, 0, math.rad(value)) -- axis keeps the same direction all year
		labConn = RunService.RenderStepped:Connect(function(dt)
			angle += dt * 0.6
			local pos = (sun.CFrame * CFrame.new(math.cos(angle) * 7, 0, math.sin(angle) * 7)).Position
			earth.CFrame = CFrame.new(pos) * tilt
			axis.CFrame = CFrame.new(pos) * tilt * CFrame.Angles(0, 0, math.rad(90))
		end)
	elseif spec.kind == "moonPhase" then
		local earth, dark, lit = lab:FindFirstChild("LabEarth"), lab:FindFirstChild("LabMoonDark"), lab:FindFirstChild("LabMoonLit")
		if not (earth and dark and lit) then
			return
		end
		local toSun = (sun.Position - earth.Position).Unit
		local dir = (CFrame.fromAxisAngle(Vector3.yAxis, math.rad(value)) * toSun)
		local moonPos = earth.Position + dir * 4.5
		local sunDir = (sun.Position - moonPos).Unit
		local info = TweenInfo.new(1.2, Enum.EasingStyle.Sine)
		TweenService:Create(dark, info, { CFrame = CFrame.new(moonPos) }):Play()
		TweenService:Create(lit, info, { CFrame = CFrame.new(moonPos + sunDir * 0.08) }):Play()
	end
end

-- Screens ----------------------------------------------------------------------------------------
local showNext, showLesson

local function header(title, sub)
	label(scroll, title, 24, C.text, true, 1)
	if sub then
		label(scroll, sub, 16, C.muted, false, 2)
	end
end

local function feedbackLabel()
	return label(scroll, "", 18, C.warn, false, 50)
end

-- Shows the server's words and picture, and brings them into view.
local function setFeedback(fbLabel, res)
	if not res.ok then
		fbLabel.TextColor3 = C.warn
		fbLabel.Text = res.error or "Try again."
	else
		if res.pic then
			setPicture(res.pic)
		end
		local parts = {}
		for _, key in ipairs({ "readout", "feedback", "wrap" }) do
			if res[key] and res[key] ~= "" then
				table.insert(parts, res[key])
			end
		end
		fbLabel.Text = table.concat(parts, "\n")
		fbLabel.TextColor3 = res.correct == false and C.warn or C.good
	end
	task.defer(function()
		RunService.Heartbeat:Wait()
		if fbLabel.Parent then
			local bottom = fbLabel.AbsolutePosition.Y + fbLabel.AbsoluteSize.Y - scroll.AbsolutePosition.Y - scroll.AbsoluteWindowSize.Y
			if bottom > 0 then
				scroll.CanvasPosition += Vector2.new(0, bottom + 14)
			end
		end
	end)
end

local function footer()
	local f = footBar
	button(f, "Close", C.dim, function()
		call("close")
		closePanel()
	end, -1, 96)
	return f
end

local function addContinue(f, onClick)
	button(f, "Continue", C.button, onClick, 2, 160)
end

local function showComplete(s)
	stopLab()
	clear()
	setPicture(nil)
	header("Station complete: " .. s.title, nil)
	if s.replay then
		label(scroll, "Replay finished. Stardust is only awarded the first time.", 19, C.text, false, 3)
	else
		label(scroll, "You earned " .. s.gained .. " stardust!", 22, C.gold, true, 3)
	end
	if s.test then
		label(scroll, "You tested out of this station. You can still come back for the slides and the lab.", 18, C.text, false, 4)
	else
		label(scroll, "Right on the first try: " .. s.firstTryQuestions .. " of " .. s.questionCount .. " questions.", 18, C.text, false, 4)
	end
	if s.newPet then
		label(scroll, "Every station in " .. s.orbitName .. " is complete! Its " .. s.petName .. " has joined you for this visit.", 20, C.gold, true, 5)
	end
	if s.allDone then
		label(scroll, "You have finished all eight orbits!", 20, C.gold, true, 5)
	end
	for _, lim in ipairs(s.limits) do
		label(scroll, "Assumptions and limits: " .. lim, 16, C.muted, false, 6)
	end
	label(scroll, "Sources: " .. table.concat(s.sources, "; "), 14, C.muted, false, 7)
	local f = footBar
	button(f, "Return to hub", C.button, function()
		call("hub")
		closePanel()
	end, 1, 190)
	button(f, "Close", C.dim, closePanel, -1, 96)
end

-- Answer buttons. onPick(i) returns the server's reply; done() says when to stop listening.
local function choiceButtons(parent, choices, onPick)
	local buttons = {}
	for i, text in ipairs(choices) do
		buttons[i] = button(parent, text, C.choice, function()
			local res = onPick(i)
			if not (res and res.ok) then
				return
			end
			if res.correct == false then
				buttons[i].BackgroundColor3 = C.dim
				buttons[i].Text = text .. "  (not this one)"
			else
				buttons[i].BackgroundColor3 = C.right
			end
		end, i)
	end
	return buttons
end

local function showQuestion(q)
	stopLab()
	clear()
	setPicture(nil)
	header((q.test and "Test out: " or "Questions: ") .. lesson.title, "Question " .. q.index .. " of " .. q.total)
	label(scroll, q.prompt, 21, C.text, false, 3)
	local fb = feedbackLabel()
	local done = false
	local foot = footer()
	choiceButtons(column(scroll, 10), q.choices, function(i)
		local res = not done and call("answer", i, q.id)
		if not res then
			return nil
		end
		setFeedback(fb, res)
		updateProgress(res.progress)
		if res.ok and (res.next or res.testEnded) then
			done = true
			addContinue(foot, function()
				if res.testEnded then
					lesson.canTestOut = false
					showLesson(lesson)
				else
					showNext(res.next)
				end
			end)
		end
		return res
	end)
end

local function showTask(task_)
	clear()
	setPicture(task_.pic)
	header("Lab: " .. lesson.title, "Lab task " .. task_.index .. " of " .. task_.total .. (task_.tag and "  |  " .. task_.tag or ""))
	label(scroll, task_.prompt, 21, C.text, false, 3)
	local fb = feedbackLabel()
	local finished = false
	local foot = footer()

	local function send(action, ...)
		local res = not finished and call(action, ...)
		if not res then
			return nil
		end
		setFeedback(fb, res)
		updateProgress(res.progress)
		if res.ok and res.next then
			finished = true
			addContinue(foot, function()
				showNext(res.next)
			end)
		end
		return res
	end

	local dialsShown = false
	local function showDials(title)
		if dialsShown or not task_.controls then
			return
		end
		dialsShown = true
		local box = column(scroll, 20, 8)
		label(box, title, 19, C.gold, true, 0)
		for d, control in ipairs(task_.controls) do
			local c = card(box, d)
			local now = control.start
			local count = #control.values
			local name = label(c, "", 18, C.text, false, 0)
			local r = row(c, 1, true)
			local buttons = {}
			local function mark()
				name.Text = control.label .. ": " .. control.values[now]
				for i, b in pairs(buttons) do
					b.BackgroundColor3 = i == now and C.right or C.button
				end
			end
			local function set(v)
				if v < 1 or v > count then
					return
				end
				local res = send("labControl", d, v, task_.index)
				if res and res.ok then
					now = v
					mark()
					if task_.model then
						animateLab(task_.model, v)
					end
				end
			end
			if count <= 4 then
				for v, text in ipairs(control.values) do
					buttons[v] = button(r, text, C.button, function()
						set(v)
					end, v, 150)
				end
			else
				button(r, "Less", C.button, function()
					set(now - 1)
				end, 1, 110)
				button(r, "Test this setting", C.right, function()
					set(now)
				end, 2, 190)
				button(r, "More", C.button, function()
					set(now + 1)
				end, 3, 110)
			end
			mark()
		end
		if task_.kind == "build" then
			button(box, "Test the plan", C.test, function()
				send("labTest", task_.index)
			end, 90)
		end
	end

	local function showSort()
		local list = column(scroll, 12)
		local rows = {}
		for i, itemText in ipairs(task_.items) do
			local box = card(list, i)
			local itemLabel = label(box, itemText, 19, C.text, false, 0)
			local bins = row(box, 1, true)
			local placed = false
			rows[i] = {}
			for b, binName in ipairs(task_.bins) do
				rows[i][b] = button(bins, binName, C.button, function()
					local res = not placed and send("labSort", i, b, task_.index)
					if res and res.ok and res.correct then
						placed = true
						itemLabel.Text = itemText .. "  →  " .. binName
						itemLabel.TextColor3 = C.good
						bins.Visible = false
						if task_.kind == "match" then -- each partner is used once
							for _, other in ipairs(rows) do
								other[b].Visible = false
							end
						end
					end
				end, b, 180)
			end
		end
	end

	local function showOrder()
		local list = column(scroll, 12)
		local seq = {}
		local buttons = {}
		label(list, "Tap the cards in order, first to last. Tap a card again to take it back.", 16, C.muted, false, 0)
		local function mark()
			for i, b in ipairs(buttons) do
				local spot = table.find(seq, i)
				b.Text = (spot and spot .. ".  " or "") .. task_.items[i]
				b.BackgroundColor3 = spot and C.right or C.choice
			end
		end
		for i in ipairs(task_.items) do
			buttons[i] = button(list, "", C.choice, function()
				if finished then
					return
				end
				local spot = table.find(seq, i)
				if spot then
					table.remove(seq, spot)
				else
					table.insert(seq, i)
				end
				mark()
			end, i)
		end
		mark()
		button(list, "Check the order", C.test, function()
			send("labOrder", seq, task_.index)
		end, 90)
	end

	local function showNumber()
		local box = card(scroll, 20)
		local step = 1
		local name = label(box, "", 19, C.gold, true, 0)
		local input = sized(new("TextBox", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = C.picture, TextColor3 = C.text, PlaceholderText = "Type a number", PlaceholderColor3 = C.muted, Text = "", ClearTextOnFocus = false, Font = Enum.Font.GothamBold, LayoutOrder = 1, Parent = box }), 22)
		round(input, 8)
		local function mark()
			local s = task_.steps[step]
			name.Text = (#task_.steps > 1 and "Step " .. step .. " of " .. #task_.steps .. ": " or "") .. s.label .. (s.unit and " (" .. s.unit .. ")" or "")
		end
		local function check()
			local res = send("labNumber", input.Text, task_.index)
			if res and res.ok and res.correct then
				input.Text = ""
				if step < #task_.steps then
					step += 1
					mark()
				else
					box.Visible = false
				end
			end
		end
		input.FocusLost:Connect(function(enter)
			if enter then
				check()
			end
		end)
		button(box, "Check", C.test, check, 2)
		mark()
	end

	local kind = task_.kind
	if task_.need and kind ~= "keypad" then
		label(scroll, kind == "predict" and "Make your prediction first. Then test it with the controls." or task_.need, 16, C.muted, false, 4)
	end
	if task_.estimate then
		local box = column(scroll, 10)
		label(box, "First, a quick estimate:", 18, C.gold, true, 0)
		choiceButtons(box, task_.estimate, function(i)
			local res = send("labEstimate", i, task_.index)
			if res and res.ok then
				box.Visible = false
				showNumber()
			end
			return res
		end)
	elseif kind == "keypad" then
		showNumber()
	end
	if task_.choices then
		local picked = false
		choiceButtons(column(scroll, 10), task_.choices, function(i)
			local res = send("labChoose", i, task_.index)
			if res and res.ok and not picked then
				picked = true
				if kind == "predict" then
					showDials("Test it")
				elseif task_.pre then
					showSort()
				end
			end
			return res
		end)
	end
	if kind == "choose" then
		showDials("Explore first")
	elseif kind == "build" then
		showDials("Set every control")
	elseif kind == "order" then
		showOrder()
	elseif (kind == "sort" or kind == "match") and not task_.pre then
		showSort()
	end
end

function showNext(nextData)
	if nextData.kind == "task" then
		stopLab()
		showTask(nextData.task)
	elseif nextData.kind == "question" then
		showQuestion(nextData.question)
	elseif nextData.kind == "complete" then
		showComplete(nextData.summary)
	end
end

function showLesson(data)
	lesson = data
	lesson.pics = lesson.pics or { lesson.pic }
	local slide = 1
	local function draw()
		clear()
		setPicture(lesson.pics[slide])
		local total = #lesson.slides
		local sub = "Orbit " .. lesson.o .. "  |  Station " .. lesson.n .. "  |  Slide " .. slide .. " of " .. total
		if lesson.replay then
			sub ..= "  |  Replay: no new stardust"
		end
		header(lesson.title, sub)
		label(scroll, lesson.slides[slide], 21, C.text, false, 3)
		if slide == 1 then
			label(scroll, "Quick refresher: " .. lesson.refresher, 17, C.muted, false, 4)
			if lesson.terms then
				label(scroll, "Key terms: " .. table.concat(lesson.terms, ", "), 17, C.muted, false, 5)
			end
		end
		local fb = feedbackLabel()
		local function go(action)
			local res = call(action)
			if res and res.ok and res.next then
				showNext(res.next)
			elseif res then
				setFeedback(fb, res)
			end
		end
		if slide == 1 and lesson.canTestOut then
			local box = card(scroll, 60)
			label(box, "Know this already? Answer 2 questions right on the first try to skip this station.", 16, C.muted, false, 0)
			button(row(box, 1, true), "Test out", C.dim, function()
				go("testOut")
			end, 1, 130)
		end
		local f = footBar
		if slide > 1 then
			button(f, "Back", C.dim, function()
				slide -= 1
				draw()
			end, 1, 90)
		end
		if slide < total then
			button(f, "Next", C.button, function()
				local res = call("slide", slide + 1)
				if res and res.ok then
					slide += 1
					lesson.pics[slide] = res.pic
					draw()
				elseif res then
					setFeedback(fb, res)
				end
			end, 2, 120)
		else
			button(f, "Start the lab", C.button, function()
				go("startLab")
			end, 2, 180)
		end
		button(f, "Close", C.dim, function()
			call("close")
			closePanel()
		end, -1, 96)
	end
	openPanel(false)
	draw()
end

local function plainScreen()
	stopLab()
	freeCamera()
	lesson, bench = nil, nil
	clear()
	setPicture(nil)
	openPanel(false)
end

local function showHelp()
	plainScreen()
	header("Welcome to Squish Cosmos", "Eight orbits, 55 stations. Start with Orbit 1, or go anywhere you like.")
	label(scroll, "Move: W A S D or arrow keys, the thumbstick on touch screens, or the left stick on a controller. Jump: Space or the jump button.", 18, C.text, false, 3)
	label(scroll, "Look around: right-click and drag, swipe on touch screens, or the right stick.", 18, C.text, false, 4)
	label(scroll, "Follow a glowing path to a station. At the console press E, tap the prompt, or press X on a controller to start its lesson.", 18, C.text, false, 5)
	label(scroll, "Each station: look through the slides, try the lab, then answer the questions. Wrong answers are fine. You get a hint and can try again.", 18, C.text, false, 6)
	label(scroll, "In Orbits 2 to 8 most stations also have a 3D experiment. Change its dials, press TEST and finish its goals.", 18, C.text, false, 7)
	label(scroll, "Finish every station in an orbit to meet its Squishling. Use the orbit map to travel.", 18, C.gold, false, 8)
	label(scroll, "Progress lasts for this visit only. Leaving the experience resets it.", 18, C.warn, false, 9)
	button(footBar, "Let's go!", C.button, closePanel, 1, 150)
end

local function showMap()
	plainScreen()
	header("Orbit map", "Every orbit is open. Pick one to travel there.")
	local fb = feedbackLabel()
	local list = column(scroll, 10)
	for o, info in ipairs(progressNow and progressNow.orbits or {}) do
		local here = o == currentOrbit()
		button(list, "Orbit " .. o .. ": " .. info.name .. "   " .. info.done .. " of " .. info.total .. " stations" .. (here and "   (you are here)" or ""), here and C.right or C.choice, function()
			local res = call("travel", o)
			if res and res.ok then
				closePanel()
				updateProgress(res.progress)
			elseif res then
				setFeedback(fb, res)
			end
		end, o)
	end
	button(footBar, "Close", C.dim, closePanel, -1, 96)
end

-- 3D experiments ------------------------------------------------------------------------------------
-- Only the current orbit's models exist. Each player's computer builds and moves its own copy.
local models = {} -- lesson id -> { D, Bn, R, root, spot, lines }
local UNIT = 4 -- studs per model unit

local function freshBench(D)
	local Bn = { st = { n = Kit.J.len(D.ctrls) }, data = {}, msg = "", goal = 0 }
	for i = 0, Bn.st.n - 1 do
		Bn.st[i] = D.ctrls[i].v and D.ctrls[i].start or 0
	end
	if D.init then
		D:init(Bn)
	end
	return Bn
end

local function viewBench(m)
	local ok, v = pcall(function()
		return m.D:view(m.Bn.st, m.R, m.Bn)
	end)
	if ok then
		m.lines = v
		Kit.update(m.root)
	else
		warn("Experiment view error in " .. m.id .. ": " .. tostring(v))
	end
end

local function buildModel(station)
	local D, spot = benches[station.Name], station:FindFirstChild("BenchSpot")
	if not (D and spot) then
		return
	end
	local folder = new("Folder", { Name = "Experiment", Parent = station })
	local m = { id = station.Name, D = D, spot = spot, root = Kit.root(folder, spot.CFrame, UNIT) }
	local ok, err = pcall(function()
		m.Bn = freshBench(D)
		m.R = D:build(Kit.K, m.root, m.Bn) or {}
	end)
	if not ok then
		warn("Experiment build error in " .. station.Name .. ": " .. tostring(err))
		folder:Destroy()
		return
	end
	models[station.Name] = m
	viewBench(m)
end

local loadToken = 0
local function loadOrbit()
	loadToken += 1
	local token, o = loadToken, currentOrbit()
	for id, m in pairs(models) do
		m.root.folder:Destroy()
		models[id] = nil
	end
	updateProgress(progressNow)
	for _, station in ipairs(stations:GetChildren()) do
		if string.sub(station.Name, 1, 3) == "o" .. o .. "-" then
			if token ~= loadToken then
				return
			end
			buildModel(station)
			RunService.Heartbeat:Wait() -- one model per frame keeps walking smooth
		end
	end
end

local clock, sinceDraw = 0, 0
RunService.RenderStepped:Connect(function(dt)
	clock += dt
	sinceDraw += dt
	if sinceDraw < 1 / 30 then
		return
	end
	sinceDraw = 0
	local eye = workspace.CurrentCamera.CFrame.Position
	for _, m in pairs(models) do
		if m.D.anim and not m.broken and (m.spot.Position - eye).Magnitude < 75 then
			local ok, err = pcall(function()
				m.D:anim(m.R, clock, m.Bn)
				Kit.update(m.root)
			end)
			if not ok then
				m.broken = true
				warn("Experiment motion error in " .. m.id .. ": " .. tostring(err))
			end
		end
	end
end)

local function showBench(res)
	stopLab()
	lesson = nil
	local m = models[res.bench.id]
	if not m then
		plainScreen()
		header("3D experiment", "The experiment is still loading. Please try again in a moment.")
		footer()
		return
	end
	clear()
	setPicture(nil)
	bench = m
	m.Bn = freshBench(m.D)
	viewBench(m)
	openPanel(true)
	freeCamera()
	hiddenBeam = m.spot.Parent:FindFirstChild("Beacon")
	if hiddenBeam then
		hiddenBeam.LocalTransparencyModifier = 1
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	-- the model sits in the upper part of the screen, above the panel
	local side = panel.AnchorPoint.X == 1
	local eye = m.spot.CFrame * CFrame.new(0, 1, side and 24 or 21)
	local look = m.spot.CFrame * CFrame.new(0, -5.5, 0)
	if side then -- or in the left half, beside the panel
		local halfWidth = 24 * math.tan(math.rad(camera.FieldOfView / 2)) * camera.ViewportSize.X / camera.ViewportSize.Y
		look = m.spot.CFrame * CFrame.new(halfWidth * 0.5, 0, 0)
	end
	camera.CFrame = CFrame.lookAt(eye.Position, look.Position)

	header(m.D.name, nil)
	local goal = label(scroll, "", 18, C.gold, true, 2)
	local dials = row(scroll, 3, true) -- above the readouts, so the dials stay put while the words change
	local line1 = label(scroll, "", 19, C.text, false, 4)
	local line2 = label(scroll, "", 16, C.muted, false, 5)
	local fb = label(scroll, "", 18, C.warn, false, 6)
	local buttons = {}
	local function mark(info)
		if info then
			goal.Text = info.ask and "Goal " .. info.goal + 1 .. " of " .. info.total .. ": " .. info.ask or "All goals done! " .. (info.done or "")
		end
		line1.Text = m.lines and m.lines[0] or ""
		line2.Text = m.lines and m.lines[1] or ""
		for i, b in pairs(buttons) do
			local c = m.D.ctrls[i]
			b.Text = c.v and c.n .. ": " .. Kit.J.str(c.v[m.Bn.st[i]]) or c.label and c:label(m.Bn) or c.n
		end
	end
	for i = 0, m.Bn.st.n - 1 do
		buttons[i] = button(dials, "", C.button, function()
			local r = call("benchDial", i)
			if not (r and r.ok) then
				if r then
					setFeedback(fb, r)
				end
				return
			end
			local c = m.D.ctrls[i]
			m.Bn.msg = ""
			if c.v then
				m.Bn.st[i] = (m.Bn.st[i] + 1) % Kit.J.len(c.v)
			elseif c.act then
				c:act(m.Bn)
			end
			viewBench(m)
			mark()
			fb.Text = m.Bn.msg
			fb.TextColor3 = C.warn
		end, i, side and 158 or 210)
	end
	button(footBar, "TEST", C.test, function()
		local r = call("benchTest")
		if r then
			setFeedback(fb, r)
			updateProgress(r.progress)
			if r.bench then
				m.Bn.goal = r.bench.goal
				mark(r.bench)
			end
		end
	end, 50, 120)
	button(footBar, "Close", C.dim, function()
		call("close")
		closePanel()
	end, -1, 96)
	mark(res.bench)
end

button(topRight, "Text size", C.dim, function()
	textScale = textScale == 1 and 1.3 or 1
	for _, o in ipairs(panel:GetDescendants()) do
		local base = o:GetAttribute("Base")
		if base then
			o.TextSize = math.floor(base * textScale)
		end
	end
end, 1, 110)
button(topRight, "Help", C.dim, function()
	if lesson or bench then
		call("close")
	end
	showHelp()
end, 2, 80)
button(topRight, "Map", C.dim, function()
	if lesson or bench then
		call("close")
	end
	showMap()
end, 3, 80)
button(topRight, "Return to hub", C.button, function()
	local res = call("hub")
	if res and res.ok then
		closePanel()
	end
end, 4, 160)

pushEvent.OnClientEvent:Connect(function(kind, res)
	if type(res) ~= "table" then
		return
	end
	updateProgress(res.progress)
	if not res.ok then
		plainScreen()
		header("Station", res.error or "Please try again.")
		footer()
	elseif kind == "open" then
		stopLab()
		freeCamera()
		bench = nil
		showLesson(res.lesson)
	elseif kind == "bench" then
		showBench(res)
	elseif kind == "map" then
		showMap()
	end
end)

player.CharacterAdded:Connect(function()
	if bench then -- never leave the camera parked at an experiment
		call("close")
		closePanel()
	end
end)

-- Decorative planets circling the Sun of orbit 1 (local only). Speeds follow Kepler's third law; sizes and distances are not to scale.
do
	local sunPart = hub:WaitForChild("Orbit1"):WaitForChild("HubSun")
	local folder = new("Folder", { Name = "HubOrbits", Parent = workspace })
	local planets = {
		{ 15, 0.8, Color3.fromRGB(150, 140, 130) },
		{ 18, 1.4, Color3.fromRGB(230, 200, 130) },
		{ 21, 1.5, Color3.fromRGB(70, 130, 230) },
		{ 24, 1.1, Color3.fromRGB(200, 90, 60) },
		{ 30, 3.2, Color3.fromRGB(220, 180, 140) },
		{ 36, 2.8, Color3.fromRGB(230, 210, 150) },
		{ 41, 2, Color3.fromRGB(150, 220, 230) },
		{ 46, 2, Color3.fromRGB(70, 110, 230) },
	}
	local parts = {}
	for i, p in ipairs(planets) do
		parts[i] = new("Part", { Shape = Enum.PartType.Ball, Size = Vector3.new(p[2], p[2], p[2]), Color = p[3], Anchored = true, CanCollide = false, CanQuery = false, Material = Enum.Material.SmoothPlastic, Parent = folder })
	end
	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		t += dt
		if currentOrbit() ~= 1 then
			return
		end
		local c = sunPart.Position
		for i, p in ipairs(planets) do
			local a = i * 0.9 + t * 0.5 / (p[1] / 15) ^ 1.5
			parts[i].CFrame = CFrame.new(c.X + math.cos(a) * p[1], c.Y, c.Z + math.sin(a) * p[1])
		end
	end)
end

player:GetAttributeChangedSignal("Orbit"):Connect(loadOrbit)
player:GetAttributeChangedSignal("Orbit"):Connect(function() -- arrive looking at the first station
	local folder = hub:FindFirstChild("Orbit" .. currentOrbit())
	local arrival = folder and folder:FindFirstChild("ArrivalPad")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (arrival and root) then
		return
	end
	local started = os.clock()
	while (root.Position - arrival.Position).Magnitude > 40 and os.clock() - started < 3 do
		RunService.Heartbeat:Wait()
	end
	for _ = 1, 3 do -- a finger still sliding off the map button turns the camera for a moment
		local camera = workspace.CurrentCamera
		if camera.CameraType == Enum.CameraType.Custom then
			camera.CFrame = CFrame.lookAt(root.Position - arrival.CFrame.LookVector * 12 + Vector3.new(0, 5, 0), root.Position)
		end
		RunService.Heartbeat:Wait()
	end
end)
local first = call("state")
if first and first.ok then
	updateProgress(first.progress)
end
task.spawn(loadOrbit)
showHelp()
