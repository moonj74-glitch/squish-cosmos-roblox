-- OrbitPicture: draws lesson pictures from plain shapes (frames and text), so no image assets are needed.
-- Picture format: see tools/record-pictures.js. The same painter draws the little screens on the 3D experiments.
local Picture = {}

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

-- "#rgb", "#rrggbb", "rgb(r,g,b)" and "rgba(r,g,b,a)" -> Color3, opacity
local colorCache = {}
function Picture.color(s)
	local hit = colorCache[s]
	if not hit then
		local a = 1
		local r, g, b = string.match(s, "^#(%x%x)(%x%x)(%x%x)$")
		if r then
			r, g, b = tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
		elseif string.match(s, "^#%x%x%x$") then
			r, g, b = tonumber(string.sub(s, 2, 2), 16) * 17, tonumber(string.sub(s, 3, 3), 16) * 17, tonumber(string.sub(s, 4, 4), 16) * 17
		else
			local alpha
			r, g, b, alpha = string.match(s, "^rgba?%(%s*([%d.]+)%s*,%s*([%d.]+)%s*,%s*([%d.]+)%s*,?%s*([%d.]*)%s*%)$")
			r, g, b = tonumber(r) or 255, tonumber(g) or 255, tonumber(b) or 255
			a = tonumber(alpha) or 1
		end
		hit = { Color3.fromRGB(math.floor(r + 0.5), math.floor(g + 0.5), math.floor(b + 0.5)), a }
		colorCache[s] = hit
	end
	return hit[1], hit[2]
end

local Painter = {}
Painter.__index = Painter

-- parent: a GuiObject or SurfaceGui with the same proportions as W x H
function Picture.painter(parent, W, H)
	return setmetatable({ parent = parent, W = W, H = H, order = 0, pools = { rect = {}, disc = {}, outline = {}, text = {} }, used = { rect = 0, disc = 0, outline = 0, text = 0 } }, Painter)
end

function Painter:begin(W, H)
	self.W, self.H, self.order = W or self.W, H or self.H, 0
	for k in pairs(self.used) do
		self.used[k] = 0
	end
end

-- Hides whatever the last picture used and this one did not.
function Painter:finish()
	for k, pool in pairs(self.pools) do
		for i = self.used[k] + 1, #pool do
			if not pool[i].Visible then
				break
			end
			pool[i].Visible = false
		end
	end
end

function Painter:take(kind)
	local n = self.used[kind] + 1
	self.used[kind] = n
	self.order += 1
	local o = self.pools[kind][n]
	if not o then
		if kind == "text" then
			o = make("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Font = Enum.Font.GothamMedium }, nil)
		else
			o = make("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5) }, nil)
			if kind ~= "rect" then
				make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, o)
			end
			if kind == "outline" then
				o.BackgroundTransparency = 1
				make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
			end
		end
		o.Parent = self.parent
		self.pools[kind][n] = o
	end
	o.ZIndex = self.order
	o.Visible = true
	return o
end

local function place(self, o, cx, cy, w, h, rot)
	o.Position = UDim2.fromScale(cx / self.W, cy / self.H)
	o.Size = UDim2.fromScale(w / self.W, h / self.H)
	o.Rotation = rot or 0
end

-- cx, cy is the centre; rot is in degrees
function Painter:rect(cx, cy, w, h, rot, radius, color, alpha)
	local round = radius and radius > 0
	local o = self:take(round and "disc" or "rect")
	place(self, o, cx, cy, w, h, rot)
	if round then
		o:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(math.min(0.5, radius / math.max(0.01, math.min(w, h))), 0)
	end
	o.BackgroundColor3 = color
	o.BackgroundTransparency = 1 - alpha
end

function Painter:disc(cx, cy, r, color, alpha)
	self:rect(cx, cy, r * 2, r * 2, 0, r, color, alpha)
end

function Painter:outline(cx, cy, r, color, alpha, width)
	local o = self:take("outline")
	local d = math.max(0.1, r * 2 - width) -- the stroke is drawn outside the frame's edge
	place(self, o, cx, cy, d, d)
	local s = o:FindFirstChildOfClass("UIStroke")
	s.Color = color
	s.Transparency = 1 - alpha
	s.Thickness = math.max(1, width * self:scale())
end

-- Screen pixels per picture unit
function Painter:scale()
	local w = self.parent:IsA("GuiObject") and self.parent.AbsoluteSize.X or self.W
	return (w > 0 and w or self.W) / self.W
end

function Painter:line(x1, y1, x2, y2, width, color, alpha)
	local dx, dy = x2 - x1, y2 - y1
	local len = math.sqrt(dx * dx + dy * dy)
	local o = self:take("rect")
	place(self, o, (x1 + x2) / 2, (y1 + y2) / 2, len + width * 0.6, math.max(width, 1 / self:scale()), math.deg(math.atan2(dy, dx)))
	o.BackgroundColor3 = color
	o.BackgroundTransparency = 1 - alpha
end

function Painter:text(cx, cy, w, h, text, color, alpha, bold, rot, left)
	local o = self:take("text")
	place(self, o, cx, cy, w, h, rot)
	o.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
	o.TextScaled = true
	o.TextXAlignment = left and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
	o.TextColor3 = color
	o.TextTransparency = 1 - alpha
	o.Text = text
end

-- Fills any closed shape (lists of points) with thin rows.
function Painter:fill(paths, color, alpha, rows)
	local lo, hi = math.huge, -math.huge
	for _, path in ipairs(paths) do
		for _, q in ipairs(path) do
			lo, hi = math.min(lo, q[2]), math.max(hi, q[2])
		end
	end
	lo, hi = math.max(0, lo), math.min(self.H, hi)
	if hi <= lo then
		return
	end
	local n = math.clamp(math.ceil((hi - lo) / 3), 1, rows or 90)
	local step = (hi - lo) / n
	for i = 0, n - 1 do
		local y = lo + (i + 0.5) * step
		local xs = {}
		for _, path in ipairs(paths) do
			local a = path[#path]
			for _, b in ipairs(path) do
				if (a[2] > y) ~= (b[2] > y) then
					table.insert(xs, a[1] + (y - a[2]) / (b[2] - a[2]) * (b[1] - a[1]))
				end
				a = b
			end
		end
		table.sort(xs)
		for k = 1, #xs - 1, 2 do
			self:rect((xs[k] + xs[k + 1]) / 2, y, xs[k + 1] - xs[k], step * (alpha < 1 and 1 or 1.12), 0, 0, color, alpha)
		end
	end
end

-- Draws one recorded picture. Returns its width / height.
function Picture.draw(painter, source)
	local lines = string.split(source, "\n")
	local W, H = string.match(lines[1], "^([%d.]+)x([%d.]+)")
	painter:begin(tonumber(W), tonumber(H))
	local n = tonumber
	-- Words that start at the same x are lines of one paragraph: keep their left edges even.
	local starts = {}
	for i = 2, #lines do
		if string.sub(lines[i], 1, 2) == "t|" then
			local x = string.match(lines[i], "^t|([^|]+)")
			starts[x] = (starts[x] or 0) + 1
		end
	end
	for i = 2, #lines do
		local f = string.split(lines[i], "|")
		local kind = f[1]
		if kind == "c" then
			painter:disc(n(f[2]), n(f[3]), n(f[4]), (Picture.color("#" .. f[5])), n(f[6]) / 100)
		elseif kind == "o" then
			painter:outline(n(f[2]), n(f[3]), n(f[4]), (Picture.color("#" .. f[5])), n(f[6]) / 100, n(f[7]))
		elseif kind == "r" then
			local x, y, w, h = n(f[2]), n(f[3]), n(f[4]), n(f[5])
			painter:rect(x + w / 2, y + h / 2, w, h, n(f[6]), n(f[7]), (Picture.color("#" .. f[8])), n(f[9]) / 100)
		elseif kind == "p" then
			local width, color, alpha = n(f[2]), (Picture.color("#" .. f[3])), n(f[4]) / 100
			local px, py
			for _, q in ipairs(string.split(f[5], ";")) do
				local xy = string.split(q, ",")
				local x, y = n(xy[1]), n(xy[2])
				if px then
					painter:line(px, py, x, y, width, color, alpha)
				end
				px, py = x, y
			end
		elseif kind == "s" then
			local y, rh, color, alpha = n(f[2]), n(f[3]), (Picture.color("#" .. f[4])), n(f[5]) / 100
			local row = 0
			for _, spec in ipairs(string.split(f[6], ";")) do
				local times, rest = string.match(spec, "^(%d+)%*(.*)$")
				times = n(times) or 1
				for _, iv in ipairs(string.split(rest or spec, "/")) do
					local ab = string.split(iv, ",")
					local a, b = n(ab[1]), n(ab[2])
					if a and b then
						painter:rect((a + b) / 2, y + (row + times / 2) * rh, b - a, times * rh * (alpha < 1 and 1 or 1.04), 0, 0, color, alpha)
					end
				end
				row += times
			end
		elseif kind == "t" then
			local text = table.concat(f, "|", 10)
			painter:text(n(f[2]) + n(f[4]) / 2, n(f[3]) + n(f[5]) / 2, n(f[4]), n(f[5]), text, (Picture.color("#" .. f[6])), n(f[7]) / 100, f[8] == "1", n(f[9]), starts[f[2]] > 1)
		end
	end
	painter:finish()
	return painter.W / painter.H
end

return Picture
