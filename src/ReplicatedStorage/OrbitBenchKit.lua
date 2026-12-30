-- OrbitBenchKit: what the 3D experiments (OrbitBenches) are written against.
--   J: small helpers with the web version's number and list rules (lists count from 0 and carry their length in "n").
--   K: builds each model from native parts. Changes to position, rotation, scale and colour show up on Kit.update(root).
local Picture = require(script.Parent:WaitForChild("OrbitPicture"))

local J = {}

function J.t(v)
	return not (v == nil or v == false or v == 0 or v == "" or v ~= v)
end

function J.str(v)
	if type(v) == "number" then
		if v ~= v then
			return "NaN"
		elseif v == math.huge then
			return "Infinity"
		elseif v == -math.huge then
			return "-Infinity"
		elseif v == math.floor(v) and math.abs(v) < 1e21 then
			return (string.gsub(string.format("%.0f", v), "^%-0$", "0"))
		end
		return tostring(v)
	elseif v == nil then
		return "undefined"
	elseif type(v) == "table" then
		return J.join(v)
	end
	return tostring(v)
end

function J.add(a, b)
	if type(a) == "string" or type(b) == "string" then
		return J.str(a) .. J.str(b)
	end
	return a + b
end

function J.num(s)
	return tonumber(s) or 0 / 0
end

function J.len(a)
	return type(a) == "string" and (utf8.len(a) or #a) or a.n
end

function J.forEach(a, f)
	for i = 0, a.n - 1 do
		f(a[i], i)
	end
end

function J.map(a, f)
	local r = { n = a.n }
	for i = 0, a.n - 1 do
		r[i] = f(a[i], i)
	end
	return r
end

function J.push(a, v)
	a[a.n] = v
	a.n += 1
	return a.n
end

function J.pop(a)
	if a.n == 0 then
		return nil
	end
	a.n -= 1
	local v = a[a.n]
	a[a.n] = nil
	return v
end

function J.filter(a, f)
	local r = { n = 0 }
	for i = 0, a.n - 1 do
		if J.t(f(a[i], i)) then
			J.push(r, a[i])
		end
	end
	return r
end

function J.every(a, f)
	for i = 0, a.n - 1 do
		if not J.t(f(a[i], i)) then
			return false
		end
	end
	return true
end

function J.findIndex(a, f)
	for i = 0, a.n - 1 do
		if J.t(f(a[i], i)) then
			return i
		end
	end
	return -1
end

function J.includes(a, v)
	if type(a) == "string" then
		return string.find(a, v, 1, true) ~= nil
	end
	for i = 0, a.n - 1 do
		if a[i] == v then
			return true
		end
	end
	return false
end

function J.join(a, sep)
	local r = {}
	for i = 0, a.n - 1 do
		r[i + 1] = a[i] == nil and "" or J.str(a[i])
	end
	return table.concat(r, sep or ",")
end

function J.concat(a, b)
	local r = { n = 0 }
	J.forEach(a, function(v)
		J.push(r, v)
	end)
	J.forEach(b, function(v)
		J.push(r, v)
	end)
	return r
end

function J.assign(a, ...)
	for i = 1, select("#", ...) do
		for k, v in pairs((select(i, ...)) or {}) do
			a[k] = v
		end
	end
	return a
end

-- Rounds halves away from zero, as the web version does; "%.f" alone would round an exact half to even.
function J.toFixed(v, d)
	d = d or 0
	local a = math.abs(v)
	local whole, frac = string.match(string.format("%.40f", a), "^(%d+)%.(%d+)$")
	local s
	if string.match(string.sub(frac, d + 1), "^50*$") then
		local digits = whole .. string.sub(frac, 1, d)
		digits = string.format("%0" .. #digits .. ".0f", tonumber(digits) + 1)
		s = d == 0 and digits or string.sub(digits, 1, #digits - d) .. "." .. string.sub(digits, #digits - d + 1)
	else
		s = string.format("%." .. d .. "f", a)
	end
	return (v < 0 and tonumber(s) ~= 0) and "-" .. s or s
end

function J.toLocaleString(v)
	local s = J.toFixed(v, 3)
	s = string.gsub(string.gsub(s, "0+$", ""), "%.$", "")
	local sign, whole, rest = string.match(s, "^(%-?)(%d+)(.*)$")
	whole = string.gsub(string.reverse(whole), "(%d%d%d)", "%1,")
	return sign .. (string.gsub(string.reverse(whole), "^,", "")) .. rest
end

function J.toExponential(v, d)
	local m, sign, e = string.match(string.format("%." .. d .. "e", v), "^(.-)e([%+%-])0*(%d+)$")
	return m .. "e" .. sign .. e
end

function J.replace(s, from, to)
	local i, j = string.find(s, from, 1, true)
	return i and string.sub(s, 1, i - 1) .. to .. string.sub(s, j + 1) or s
end

function J.round(v)
	return math.floor(v + 0.5)
end

function J.cbrt(v)
	return v < 0 and -((-v) ^ (1 / 3)) or v ^ (1 / 3)
end

function J.hypot(...)
	local sum = 0
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		sum += v * v
	end
	return math.sqrt(sum)
end

function J.isInteger(v)
	return type(v) == "number" and v == math.floor(v)
end

function J.log2(v)
	return math.log(v, 2)
end

J.pow, J.random = math.pow, math.random
for _, name in ipairs({ "sin", "cos", "atan2", "abs", "sqrt", "exp", "floor", "min", "max" }) do
	J[name] = math[name]
end

-- The model kit -----------------------------------------------------------------------------------
local K = { PI = math.pi, TAU = math.pi * 2, T = { BackSide = 1, DoubleSide = 2 } }

function K.lerp(a, b, t)
	return a + (b - a) * t
end

function K.clamp(v, a, b)
	return math.max(a, math.min(b, v))
end
-- the models call kit members both as K.name(...) and K:name(...); only the drawing ones below take self

local Vec = {}
Vec.__index = Vec
local function vec(x, y, z)
	return setmetatable({ x = x, y = y, z = z }, Vec)
end
function Vec:set(x, y, z)
	self.x, self.y, self.z = x, y, z
end
function Vec:setScalar(s)
	self.x, self.y, self.z = s, s, s
end

local Hue = {}
Hue.__index = Hue
local function hue(n)
	return setmetatable({ hex = n }, Hue)
end
function Hue:setHex(n)
	self.hex = n
end
local function color3(n)
	return Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

local Node = {}
Node.__index = Node

local function node(parent, x, y, z)
	local o = setmetatable({ position = vec(x or 0, y or 0, z or 0), rotation = vec(0, 0, 0), scale = vec(1, 1, 1), visible = true, children = { n = 0 }, parent = parent, root = parent and parent.root }, Node)
	if parent then
		J.push(parent.children, o)
	end
	return o
end

local function transform(o)
	if o.fixed then
		return o.fixed, o.fixedScale
	end
	local cf, s = transform(o.parent)
	local p, r, k = o.position, o.rotation, o.scale
	return cf * CFrame.new(p.x * s.X, p.y * s.Y, p.z * s.Z) * CFrame.Angles(r.x, r.y, r.z), Vector3.new(s.X * k.x, s.Y * k.y, s.Z * k.z)
end

-- Positions are measured in the whole model's own units (the web version's "world" is only ever used to come straight back).
function Node:getWorldPosition(out)
	local p = transform(self).Position
	out:set(p.X, p.Y, p.Z)
end
function Node:worldToLocal(v)
	local cf, s = transform(self)
	local p = cf:PointToObjectSpace(Vector3.new(v.x, v.y, v.z))
	v:set(p.X / s.X, p.Y / s.Y, p.Z / s.Z)
end

local function newPart(root, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Shape = shape
	p.Parent = root.folder
	return p
end

local MIN = 0.05 -- the smallest side a part may have
local function side(v)
	return math.max(MIN, math.abs(v))
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder part lies along X; the models' cylinders stand along Y

-- Each mesh node lists its parts and a function that places them for the node's transform.
local function mesh(p, x, y, z, color, o, count, shape, placeParts)
	local n = node(p, x, y, z)
	o = o or {}
	n.material = { color = hue(color), emissive = hue(o.em or 0), emissiveIntensity = o.ei or 0, opacity = o.op or 1, transparent = o.op ~= nil }
	n.basic = o.basic
	n.parts = {}
	for i = 1, count do
		n.parts[i] = newPart(n.root, shape)
	end
	n.place = placeParts
	return n
end

local function setPart(p, cf, size)
	if p.CFrame ~= cf then
		p.CFrame = cf
	end
	if p.Size ~= size then
		p.Size = size
	end
end

function K:group(p, x, y, z)
	return node(p, x, y, z)
end

function K:sph(p, r, c, x, y, z, o)
	return mesh(p, x, y, z, c, o, 1, Enum.PartType.Ball, function(n, cf, s)
		local part = n.parts[1]
		local size = Vector3.new(side(2 * r * s.X), side(2 * r * s.Y), side(2 * r * s.Z))
		if not n.oval and (math.abs(size.X - size.Y) > 0.02 or math.abs(size.X - size.Z) > 0.02) then
			n.oval = Instance.new("SpecialMesh") -- ball parts stay round; the mesh stretches them
			n.oval.MeshType = Enum.MeshType.Sphere
			part.Shape = Enum.PartType.Block
			n.oval.Parent = part
		end
		setPart(part, cf, size)
	end)
end

function K:box(p, w, h, d, c, x, y, z, o)
	return mesh(p, x, y, z, c, o, 1, Enum.PartType.Block, function(n, cf, s)
		setPart(n.parts[1], cf, Vector3.new(side(w * s.X), side(h * s.Y), side(d * s.Z)))
	end)
end

local function stack(p, rt, rb, h, c, x, y, z, o, count)
	return mesh(p, x, y, z, c, o, count, Enum.PartType.Cylinder, function(n, cf, s)
		for i, part in ipairs(n.parts) do
			local t = (i - 0.5) / count
			local r = rb + (rt - rb) * t
			setPart(part, cf * CFrame.new(0, (t - 0.5) * h * s.Y, 0) * UPRIGHT, Vector3.new(side(h * s.Y / count), side(2 * r * s.X), side(2 * r * s.Z)))
		end
	end)
end

function K:cyl(p, rt, rb, h, c, x, y, z, o)
	return stack(p, rt, rb, h, c, x, y, z, o, math.abs(rt - rb) > 0.03 and 4 or 1)
end

function K:cone(p, r, h, c, x, y, z, o)
	return stack(p, 0, r, h, c, x, y, z, o, 7)
end

-- Joins points with straight pieces. Points are in the node's own units.
local function joints(n, cf, s, pts, thick, flat)
	local count = #pts - 1
	for i, part in ipairs(n.parts) do
		local off = i > count
		if i <= count then
			local a, b = pts[i] * s, pts[i + 1] * s
			local d = b - a
			local len = d.Magnitude
			if len < 1e-4 then
				off = true
			else
				local up = math.abs(d.Z / len) > 0.99 and Vector3.yAxis or Vector3.zAxis
				local at = cf * CFrame.lookAt((a + b) / 2, b, up)
				setPart(part, at, flat and Vector3.new(side(flat), MIN, len * 1.12) or Vector3.new(thick, thick, len + thick * 0.4))
			end
		end
		if n.off[i] ~= off then
			n.off[i] = off
			n.look = nil
		end
	end
end

local function circle(r, count)
	local pts = {}
	for i = 0, count do
		local a = i / count * math.pi * 2
		pts[i + 1] = Vector3.new(math.cos(a) * r, math.sin(a) * r, 0)
	end
	return pts
end

function K:torus(p, r, t, c, x, y, z, o)
	local count = r < 0.35 and 16 or 28
	local pts = circle(r, count)
	local n = mesh(p, x, y, z, c, o, count, Enum.PartType.Block, function(n, cf, s)
		joints(n, cf, s, pts, math.max(0.06, 2 * t * math.min(math.abs(s.X), math.abs(s.Y))))
	end)
	n.off = {}
	return n
end

function K:ring(p, ri, ro, c, x, y, z, o)
	local pts = circle((ri + ro) / 2, 28)
	o = J.assign({ basic = true }, o)
	local n = mesh(p, x, y, z, c, o, 28, Enum.PartType.Block, function(n, cf, s)
		joints(n, cf, s, pts, 0, (ro - ri) * math.abs(s.X))
	end)
	n.off = {}
	return n
end

local LINE_PARTS = 48
local function linePoints(pts)
	local out, total = {}, pts.n
	local step = math.max(1, (total - 1) / LINE_PARTS)
	local i = 0
	while i < total - 1 do
		local q = pts[math.floor(i + 0.5)]
		table.insert(out, Vector3.new(q[0], q[1], q[2]))
		i += step
	end
	if total > 0 then
		local q = pts[total - 1]
		table.insert(out, Vector3.new(q[0], q[1], q[2]))
	end
	return out
end

function K:line(p, pts, c, op)
	local n = mesh(p, 0, 0, 0, c, { basic = true, op = op }, 0, nil, function(n, cf, s)
		while #n.parts < #n.pts - 1 do
			table.insert(n.parts, newPart(n.root, Enum.PartType.Block))
			n.look = nil
		end
		joints(n, cf, s, n.pts, 0.09)
	end)
	n.off = {}
	n.pts = linePoints(pts)
	return n
end

function K:setLine(l, pts)
	l.pts = linePoints(pts)
end

-- A soft light: see-through balls inside each other. Its scale is its width, as in the web version.
function K:glow(p, c, s, op, x, y, z)
	local n = mesh(p, x, y, z, c, { basic = true, op = op }, 3, Enum.PartType.Ball, function(n, cf, k)
		for i, part in ipairs(n.parts) do
			local d = side(k.X * ({ 0.26, 0.42, 0.62 })[i])
			setPart(part, cf, Vector3.new(d, d, d))
		end
	end)
	n.fade = { 0.45, 0.2, 0.1 }
	n.scale:setScalar(s)
	return n
end

local function screenPart(n, w, h, x, y, z)
	local part = newPart(n.root, Enum.PartType.Block)
	part.Transparency = 1
	n.gui.Parent = part
	n.position:set(x or 0, y or 0, z or 0)
	n.placeGui = function(cf, s)
		setPart(part, cf, Vector3.new(side(w * s.X), side(h * s.Y), MIN))
	end
end

function K:label(p, text, x, y, z, h, border)
	h = h or 0.32
	local n = node(p)
	local unit = n.root.fixedScale.X
	local width = math.max(1.5, J.len(text) * 0.55 + 0.8) * h * unit
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromScale(width, h * unit)
	g.LightInfluence = 0
	g.MaxDistance = 120
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = Color3.fromRGB(20, 14, 48)
	t.BackgroundTransparency = 0.15
	t.BorderSizePixel = 0
	t.TextColor3 = border and (Picture.color(border)) or Color3.fromRGB(255, 255, 255)
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.Text = text
	t.Parent = g
	n.gui, n.empty = g, text == ""
	screenPart(n, 0.05, 0.05, x, y, z)
	return n
end

-- A small canvas with the drawing calls the models use ------------------------------------------------
local Ctx = {}
local ctxMeta = { __index = Ctx }

local function newCtx(gui, W, H)
	return setmetatable({ W = W, H = H, painter = Picture.painter(gui, W, H), m = { 1, 0, 0, 1, 0, 0 }, stack = {}, paths = {}, fillStyle = "#ffffff", strokeStyle = "#ffffff", lineWidth = 1, globalAlpha = 1, font = "700 20px" }, ctxMeta)
end

local function at(c, x, y)
	local m = c.m
	return { m[1] * x + m[3] * y + m[5], m[2] * x + m[4] * y + m[6] }
end

function Ctx:save()
	table.insert(self.stack, { self.m, self.clipPath, self.fillStyle, self.strokeStyle, self.lineWidth, self.globalAlpha, self.font })
end
function Ctx:restore()
	local s = table.remove(self.stack)
	if s then
		self.m, self.clipPath, self.fillStyle, self.strokeStyle, self.lineWidth, self.globalAlpha, self.font = unpack(s, 1, 7)
	end
end
function Ctx:translate(x, y)
	local q = at(self, x, y)
	local m = self.m
	self.m = { m[1], m[2], m[3], m[4], q[1], q[2] }
end
function Ctx:rotate(a)
	local m, c, s = self.m, math.cos(a), math.sin(a)
	self.m = { m[1] * c + m[3] * s, m[2] * c + m[4] * s, m[3] * c - m[1] * s, m[4] * c - m[2] * s, m[5], m[6] }
end
function Ctx:beginPath()
	self.paths = {}
	self.disc = nil
end
function Ctx:moveTo(x, y)
	table.insert(self.paths, { at(self, x, y) })
end
function Ctx:lineTo(x, y)
	if #self.paths == 0 then
		self:moveTo(x, y)
	else
		table.insert(self.paths[#self.paths], at(self, x, y))
	end
end
function Ctx:quadraticCurveTo(cx, cy, x, y)
	local path = self.paths[#self.paths]
	local a, b, c = path[#path], at(self, cx, cy), at(self, x, y)
	for i = 1, 20 do
		local t = i / 20
		local u = 1 - t
		table.insert(path, { u * u * a[1] + 2 * u * t * b[1] + t * t * c[1], u * u * a[2] + 2 * u * t * b[2] + t * t * c[2] })
	end
end
function Ctx:ellipse(cx, cy, rx, ry, rot, a0, a1)
	local whole = a1 - a0 >= K.TAU - 1e-6
	if rx == ry and whole and #self.paths == 0 then
		local q = at(self, cx, cy)
		self.disc = { q[1], q[2], rx }
	end
	local steps = math.max(6, math.ceil((a1 - a0) / K.TAU * 40))
	for i = 0, steps do
		local a = a0 + (a1 - a0) * i / steps
		local x, y = math.cos(a) * rx, math.sin(a) * ry
		local px, py = cx + x * math.cos(rot) - y * math.sin(rot), cy + x * math.sin(rot) + y * math.cos(rot)
		if i == 0 and whole then
			self:moveTo(px, py)
		else
			self:lineTo(px, py)
		end
	end
end
function Ctx:arc(x, y, r, a0, a1)
	self:ellipse(x, y, r, r, 0, a0, a1)
end
function Ctx:fill()
	local color, a = Picture.color(self.fillStyle)
	if self.disc then
		self.painter:disc(self.disc[1], self.disc[2], self.disc[3], color, a * self.globalAlpha)
	else
		self.painter:fill(self.paths, color, a * self.globalAlpha)
	end
end
function Ctx:stroke()
	local color, a = Picture.color(self.strokeStyle)
	for _, path in ipairs(self.paths) do
		local from = path[1]
		for i = 2, #path do
			local q = path[i]
			-- skip points closer than 5 pixels, except the last
			if i == #path or math.abs(q[1] - from[1]) + math.abs(q[2] - from[2]) >= 5 then
				self.painter:line(from[1], from[2], q[1], q[2], self.lineWidth, color, a * self.globalAlpha)
				from = q
			end
		end
	end
end
function Ctx:clip()
	self.clipPath = self.paths[1]
end
function Ctx:clearRect() -- only ever called to clear the whole screen, which draw() has just done
end
function Ctx:fillRect(x, y, w, h)
	local color, a = Picture.color(self.fillStyle)
	self.painter:rect(x + w / 2, y + h / 2, w, h, 0, 0, color, a * self.globalAlpha)
end
function Ctx:strokeRect(x, y, w, h)
	local color, a = Picture.color(self.strokeStyle)
	for _, e in ipairs({ { x, y, x + w, y }, { x, y + h, x + w, y + h }, { x, y, x, y + h }, { x + w, y, x + w, y + h } }) do
		self.painter:line(e[1], e[2], e[3], e[4], self.lineWidth, color, a * self.globalAlpha)
	end
end
function Ctx:fillText(text, x, y)
	local color, a = Picture.color(self.fillStyle)
	local size = tonumber(string.match(self.font, "([%d.]+)px")) or 20
	local q = at(self, x, y)
	local angle = math.atan2(self.m[2], self.m[1])
	local w = utf8.len(text) * size * 0.58
	-- the box starts at the given point and its text sits on the baseline there
	local ox, oy = w / 2, -size * 0.36
	self.painter:text(q[1] + ox * math.cos(angle) - oy * math.sin(angle), q[2] + ox * math.sin(angle) + oy * math.cos(angle), w, size * 1.15, text, color, a * self.globalAlpha, true, math.deg(angle))
end
local CELL = 12 -- the sky map sets one pixel per 12 x 12 cell (tools/benches-to-luau.js)
function Ctx:createImageData(w, h)
	return { width = w, height = h, data = {} }
end
function Ctx:putImageData(img)
	for y = 0, img.height - 1, CELL do
		for x = 0, img.width - 1, CELL do
			local i = (y * img.width + x) * 4
			local cx, cy = x + CELL / 2, y + CELL / 2
			local inside = true
			if self.clipPath then
				inside = false
				local a = self.clipPath[#self.clipPath]
				for _, b in ipairs(self.clipPath) do
					if (a[2] > cy) ~= (b[2] > cy) and cx < a[1] + (cy - a[2]) / (b[2] - a[2]) * (b[1] - a[1]) then
						inside = not inside
					end
					a = b
				end
			end
			if inside and img.data[i] then
				self.painter:rect(cx, cy, CELL, CELL, 0, 0, Color3.fromRGB(math.clamp(img.data[i], 0, 255), math.clamp(img.data[i + 1], 0, 255), math.clamp(img.data[i + 2], 0, 255)), 1)
			end
		end
	end
end

-- A flat screen (spectra, charts, sky maps): draw(fn(ctx, w, h)) repaints it.
function K:screen(p, w, h, x, y, z, px)
	local W = px or 512
	local H = J.round(W * h / w)
	local n = node(p)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Back -- the web's +z side
	g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	g.CanvasSize = Vector2.new(W, H)
	g.LightInfluence = 0
	g.ClipsDescendants = true
	n.gui = g
	screenPart(n, w, h, x, y, z)
	local ctx = newCtx(g, W, H)
	return {
		m = n,
		W = W,
		H = H,
		draw = function(_, fn)
			ctx.m, ctx.stack, ctx.clipPath, ctx.globalAlpha = { 1, 0, 0, 1, 0, 0 }, {}, nil, 1
			ctx.painter:begin()
			fn(ctx, W, H)
			ctx.painter:finish()
		end,
	}
end

local function rgb(r, g, b)
	return r * 65536 + g * 256 + b
end

-- a colour for a temperature in kelvin
function K:tcol(kelvin)
	local t = math.clamp(kelvin, 1000, 40000) / 100
	local r, g, b
	if t <= 66 then
		r = 255
		g = 99.47 * math.log(t) - 161.12
		b = t <= 19 and 0 or 138.52 * math.log(t - 10) - 305.04
	else
		r = 329.7 * (t - 60) ^ -0.1332
		g = 288.12 * (t - 60) ^ -0.0755
		b = 255
	end
	local function c(v)
		return J.round(math.clamp(v, 0, 255))
	end
	return rgb(c(r), c(g), c(b))
end

-- a colour for a wavelength in nm (grey outside the visible band)
function K:wcol(nm)
	local r, g, b = 0, 0, 0
	if nm < 380 or nm > 750 then
		return 0x8888aa
	elseif nm < 440 then
		r, b = (440 - nm) / 60, 1
	elseif nm < 490 then
		g, b = (nm - 440) / 50, 1
	elseif nm < 510 then
		g, b = 1, (510 - nm) / 20
	elseif nm < 580 then
		r, g = (nm - 510) / 70, 1
	elseif nm < 645 then
		r, g = 1, (645 - nm) / 65
	else
		r = 1
	end
	local f = nm < 420 and 0.3 + 0.7 * (nm - 380) / 40 or nm > 700 and 0.3 + 0.7 * (750 - nm) / 50 or 1
	local function c(v)
		return J.round(255 * (v * f) ^ 0.8)
	end
	return rgb(c(r), c(g), c(b))
end

function K:hex(n)
	return string.format("#%06x", n)
end

-- Roots ---------------------------------------------------------------------------------------------
local Kit = { J = J, K = K }

-- A model's root: folder holds its parts, cf is its centre, unit is studs per model unit.
function Kit.root(folder, cf, unit)
	local r = node(nil)
	r.root, r.folder, r.fixed, r.fixedScale = r, folder, cf, Vector3.new(unit, unit, unit)
	return r
end

local function show(o, cf, s, visible)
	if o.parent then
		local p, r, k = o.position, o.rotation, o.scale
		cf = cf * CFrame.new(p.x * s.X, p.y * s.Y, p.z * s.Z) * CFrame.Angles(r.x, r.y, r.z)
		s = Vector3.new(s.X * k.x, s.Y * k.y, s.Z * k.z)
	end
	visible = visible and J.t(o.visible) and s.X ~= 0
	if o.gui then
		local on = visible and not o.empty
		if o.gui.Enabled ~= on then
			o.gui.Enabled = on
		end
		if on then
			o.placeGui(cf, s)
		end
	elseif o.parts then
		local m = o.material
		local alpha = visible and math.clamp(m.opacity, 0, 1) or 0
		if m.side == K.T.BackSide then
			alpha *= 0.2 -- the web shows only the far inside of these domes
		end
		if visible then
			o:place(cf, s)
		end
		local lit = m.emissiveIntensity
		local look = m.color.hex .. "|" .. m.emissive.hex .. "|" .. lit .. "|" .. alpha
		if o.look ~= look then
			o.look = look
			local glows = o.basic or (lit >= 0.5 and m.emissive.hex ~= 0)
			local c = color3(m.color.hex)
			if m.emissive.hex ~= 0 then
				c = c:Lerp(color3(m.emissive.hex), math.clamp(lit * 0.6, 0, 0.7))
			end
			for i, part in ipairs(o.parts) do
				local t = 1 - alpha * (o.fade and o.fade[i] or 1)
				if o.off and o.off[i] then
					t = 1
				end
				part.Transparency = t
				part.Color = c
				part.Material = glows and Enum.Material.Neon or Enum.Material.SmoothPlastic
			end
		end
	end
	for i = 0, o.children.n - 1 do
		show(o.children[i], cf, s, visible)
	end
end

function Kit.update(root)
	show(root, root.fixed, root.fixedScale, true)
end

return Kit
