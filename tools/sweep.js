// Builds a throwaway test copy (run/) that walks every orbit by itself: builds all 46 experiments, turns every dial
// through every value with motion running, draws all pictures, and logs clicks. Results print to Studio's output.
const fs = require('fs'), path = require('path');
const B = require('./build.js');
const client = `
do
	local U = game:GetService("UserInputService")
	for _, b in ipairs(topRight:GetChildren()) do
		if b:IsA("TextButton") then b.Activated:Connect(function() print("CLICKLOG activated " .. b.Text) end) end
	end
	U.InputBegan:Connect(function(i, g) if i.UserInputType == Enum.UserInputType.MouseButton1 then print("CLICKLOG down", i.Position, g) end end)
	U.InputEnded:Connect(function(i, g) if i.UserInputType == Enum.UserInputType.MouseButton1 then print("CLICKLOG up", i.Position, g) end end)
	task.spawn(function()
		task.wait(6)
		closePanel()
		local nModels, nViews, bad, slow = 0, 0, 0, 0
		for o = 1, 8 do
			local res = call("travel", o)
			while not res or not res.ok do task.wait(1) res = call("travel", o) end
			task.wait(2.5)
			local want = 0
			for _, s in ipairs(stations:GetChildren()) do
				if string.sub(s.Name, 1, 3) == "o" .. o .. "-" and s:FindFirstChild("BenchSpot") then want += 1 end
			end
			local have = 0
			for id, m in pairs(models) do
				have += 1
				nModels += 1
				if m.D.anim then
					for f = 1, 5 do
						local ok, err = pcall(function() m.D:anim(m.R, clock + f / 7, m.Bn) Kit.update(m.root) end)
						if not ok then bad += 1 warn("SWEEP motion " .. id .. ": " .. tostring(err)) break end
					end
				end
				for i = 0, m.Bn.st.n - 1 do
					local c = m.D.ctrls[i]
					for _ = 1, c.v and Kit.J.len(c.v) or 3 do
						if c.v then m.Bn.st[i] = (m.Bn.st[i] + 1) % Kit.J.len(c.v)
						elseif c.act then
							local ok, err = pcall(c.act, c, m.Bn)
							if not ok then bad += 1 warn("SWEEP act " .. id .. ": " .. tostring(err)) end
						end
						local ok, err = pcall(function()
							m.D:view(m.Bn.st, m.R, m.Bn)
							if m.D.anim then m.D:anim(m.R, clock, m.Bn) end
							local t0 = os.clock()
							Kit.update(m.root)
							if os.clock() - t0 > 0.02 then slow += 1 end
						end)
						nViews += 1
						if not ok then bad += 1 warn("SWEEP view " .. id .. " dial " .. i .. ": " .. tostring(err)) end
					end
				end
				RunService.Heartbeat:Wait()
			end
			if have ~= want then bad += 1 warn("SWEEP orbit " .. o .. ": " .. have .. " of " .. want .. " models built") end
			local n, t0 = 0, os.clock()
			while os.clock() - t0 < 1.5 do RunService.RenderStepped:Wait() n += 1 end
			print("SWEEP orbit " .. o .. ": " .. have .. " of " .. want .. " models, " .. math.floor(n / 1.5) .. " frames a second")
		end
		print("SWEEP done: " .. nModels .. " models, " .. nViews .. " dial positions, " .. bad .. " errors, " .. slow .. " slow updates")
		call("travel", 1)
	end)
end
`;
const server = `
task.spawn(function()
	task.wait(8)
	local Picture = require(game.ReplicatedStorage.OrbitPicture)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(480, 300)
	local painter, bad, most, worst = Picture.painter(frame, 320, 200), 0, 0, 0
	for i = 1, Pictures.count do
		local t0 = os.clock()
		local ok, err = pcall(Picture.draw, painter, Pictures.get(i))
		if os.clock() - t0 > most then most, worst = os.clock() - t0, i end
		if not ok then bad += 1 warn("SWEEP picture " .. i .. ": " .. tostring(err)) end
		if i % 10 == 0 then task.wait() end
	end
	print("SWEEP pictures: " .. Pictures.count .. " drawn, " .. bad .. " errors, slowest " .. math.floor(most * 1000) .. " ms (picture " .. worst .. ")")
end)
`;
let xml = B.buildPlace(B.layout(B.generated(B.readInputs())));
for (const [file, extra] of [['src/StarterPlayerScripts/OrbitClient.client.lua', client], ['src/ServerScriptService/OrbitServer.server.lua', server]]) {
  const src = fs.readFileSync(path.join(B.ROOT, file), 'utf8');
  if (xml.split(src).length !== 2) throw new Error('not found once: ' + file);
  xml = xml.split(src).join(src + extra);
}
const out = path.join(B.ROOT, 'run', 'Squish Cosmos - SWEEP TEST.rbxlx');
fs.writeFileSync(out, xml);
console.log('wrote', out);
