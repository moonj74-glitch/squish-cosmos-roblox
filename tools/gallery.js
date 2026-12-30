// Builds a throwaway test copy (run/) where N shows the next 3D experiment, so each one can be looked at.
const fs = require('fs'), path = require('path');
const B = require('./build.js');
const extra = `
do
	local list, at = {}, 0
	for o = 1, 8 do
		for n = 1, 8 do
			for _, s in ipairs(stations:GetChildren()) do
				if string.sub(s.Name, 1, 3) == "o" .. o .. "-" and s:FindFirstChild("BenchSpot") then table.insert(list, { o, s.Name }) end
			end
			break
		end
	end
	local stepping = false
	game:GetService("UserInputService").InputBegan:Connect(function(i)
		if i.KeyCode ~= Enum.KeyCode.N or stepping then return end
		stepping = true
		at = at % #list + 1
		local o, id = list[at][1], list[at][2]
		closePanel()
		if currentOrbit() ~= o then call("travel", o) end
		local t0 = os.clock()
		while not models[id] and os.clock() - t0 < 8 do task.wait(0.1) end
		showBench({ bench = { id = id, goal = 0, total = 3, ask = "Gallery " .. at .. " (" .. id .. ")" } })
		local m = models[id]
		for i2 = 0, m.Bn.st.n - 1 do -- show a setting other than the first one
			if m.D.ctrls[i2].v then m.Bn.st[i2] = 1 % Kit.J.len(m.D.ctrls[i2].v) end
		end
		viewBench(m)
		print("GALLERY " .. at .. " " .. id)
		stepping = false
	end)
end
`;
let xml = B.buildPlace(B.layout(B.generated(B.readInputs())));
const src = fs.readFileSync(path.join(B.ROOT, 'src/StarterPlayerScripts/OrbitClient.client.lua'), 'utf8');
if (xml.split(src).length !== 2) throw new Error('client not found once');
xml = xml.split(src).join(src + extra);
const out = path.join(B.ROOT, 'run', 'Squish Cosmos - GALLERY TEST.rbxlx');
fs.writeFileSync(out, xml);
console.log('wrote', out);
