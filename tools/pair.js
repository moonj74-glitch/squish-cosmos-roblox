// Builds a throwaway test copy (run/) for Studio's "Server & Clients" test with 2 players. Two robot players use the
// real prompts and the real server: Player1 finishes orbits 1 and 2, Player2 sends forged requests, shares a station,
// respawns and leaves. Each check prints "PAIR ok" or "PAIR FAIL"; a player who joins later prints its fresh state.
const fs = require('fs'), path = require('path');
const B = require('./build.js');
const extra = `
do
	local me = player.Name
	local good, wrong = 0, 0
	local function check(ok, what)
		if ok then good += 1 print("PAIR ok " .. me .. ": " .. what) else wrong += 1 warn("PAIR FAIL " .. me .. ": " .. what) end
	end
	local function ask(...) -- like a careful player: about 3 requests a second, and wait when told to slow down
		while true do
			task.wait(0.3)
			local ok, res = pcall(requestFn.InvokeServer, requestFn, ...)
			if not ok then warn("PAIR FAIL " .. me .. ": call failed " .. tostring(res)) return { ok = false, error = "call" } end
			if res.ok or not string.find(res.error or "", "Slow down") then return res end
			task.wait(2)
		end
	end
	local function raw(...)
		local ok, res = pcall(requestFn.InvokeServer, requestFn, ...)
		return ok and res or { ok = false, error = "rejected before the server" }
	end
	local heard
	pushEvent.OnClientEvent:Connect(function(kind, res) heard = { kind = kind, res = res } end)
	local function root() return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end
	local function use(id, action, far)
		closePanel()
		local st = stations:WaitForChild(id, 10)
		local prompt
		for _, d in ipairs(st:GetDescendants()) do
			if d:IsA("ProximityPrompt") and (d.ActionText == action) then prompt = d end
		end
		if not prompt then warn("PAIR FAIL " .. me .. ": no prompt '" .. action .. "' at " .. id) return nil end
		-- like a person, walk round the console until its own "press E" is the nearest one
		for i, side in ipairs(far and { Vector3.zero } or { Vector3.new(4, 4, 0), Vector3.new(-4, 4, 0), Vector3.new(0, 4, 4), Vector3.new(0, 4, -4) }) do
			local shown = false
			local c = prompt.PromptShown:Connect(function() shown = true end)
			if not far then player.Character:PivotTo(CFrame.new(prompt.Parent.Position + side)) end
			task.wait(0.8)
			heard = nil
			prompt:InputHoldBegin()
			task.wait(0.1)
			prompt:InputHoldEnd()
			local t0 = os.clock()
			while not heard and os.clock() - t0 < 2 do task.wait(0.1) end
			c:Disconnect()
			if heard then return heard.res end
			if not far then print("PAIR note " .. id .. " side " .. i .. ": prompt shown " .. tostring(shown)) end
		end
		return nil
	end
	local function solve(v)
		if v.estimate then ask("labEstimate", 1, v.index) end
		if v.kind == "keypad" then return nil end
		if v.choices then
			for i = 1, #v.choices do
				local r = ask("labChoose", i, v.index)
				if r.next then return r.next end
				if r.correct then break end
			end
		end
		if v.items and v.bins then
			for i = 1, #v.items do
				for b = 1, #v.bins do
					local r = ask("labSort", i, b, v.index)
					if r.next then return r.next end
					if r.correct then break end
				end
			end
		elseif v.items then
			local seq = {}
			for i = 1, #v.items do seq[i] = i end
			for _ = 1, 40 do
				local r = ask("labOrder", seq, v.index)
				if r.next then return r.next end
				if not r.spot then break end
				table.insert(seq, table.remove(seq, r.spot))
			end
		elseif v.controls then
			local n = {}
			for d in ipairs(v.controls) do n[d] = 1 end
			while true do
				for d, k in ipairs(n) do
					local r = ask("labControl", d, k, v.index)
					if r.next then return r.next end
				end
				if v.kind == "build" then
					local r = ask("labTest", v.index)
					if r.next then return r.next end
				end
				local d = 1
				while d <= #n do
					n[d] += 1
					if n[d] <= #v.controls[d].values then break end
					n[d] = 1
					d += 1
				end
				if d > #n then return nil end
			end
		end
		return nil
	end
	local wrongFirst = 0
	local function play(id)
		local res = use(id, "Start lesson")
		if not (res and res.ok and res.lesson) then return nil, "did not open: " .. tostring(res and res.error) end
		local n = 2
		while ask("slide", n).ok do n += 1 end
		local nextUp = ask("startLab").next
		while nextUp do
			if nextUp.kind == "task" then
				nextUp = solve(nextUp.task)
			elseif nextUp.kind == "question" then
				local q, after = nextUp.question, nil
				for i = 1, #q.choices do
					local r = ask("answer", i, q.id)
					if r.correct then after = r.next break end
					wrongFirst += 1
				end
				nextUp = after
			else
				updateProgress(ask("state").progress)
				return nextUp.summary
			end
		end
		return nil, "stopped in the lab or the questions"
	end
	local function mine() return ask("state").progress end
	local function pet() return player.Character and player.Character:FindFirstChild("Squishling") end
	local function respawn()
		local old = player.Character
		old:WaitForChild("Humanoid").Health = 0
		local t0 = os.clock()
		while (player.Character == old or not root()) and os.clock() - t0 < 20 do task.wait(0.2) end
		task.wait(3)
	end
	local lists = {}
	for _, l in ipairs(stations:GetChildren()) do
		local o = tonumber(string.sub(l.Name, 2, 2))
		if o then lists[o] = lists[o] or {} table.insert(lists[o], l.Name) end
	end

	task.spawn(function()
		task.wait(8)
		closePanel()
		local start = mine()
		check(start.stardust == 0 and start.completedCount == 0 and not start.pet and not pet(), "starts fresh with 0 stardust and 0 stations")
		if me == "Player1" then
			for o = 1, 2 do
				if o > 1 then
					check(ask("travel", o).ok, "travels to orbit " .. o)
					task.wait(4)
				end
				lists[o] = {}
				for _, l in ipairs(stations:GetChildren()) do
					if string.sub(l.Name, 1, 3) == "o" .. o .. "-" then table.insert(lists[o], l.Name) end
				end
				for _, id in ipairs(lists[o]) do
					local s, why = play(id)
					check(s ~= nil and s.id == id and s.gained >= 25, id .. (s and (" finished, +" .. s.gained) or (" " .. tostring(why))))
				end
				task.wait(1)
				check(pet() ~= nil and pet():GetAttribute("Orbit") == o, "the Squishling of orbit " .. o .. " came along")
			end
			check(wrongFirst > 20, wrongFirst .. " wrong answers were each followed by a retry")
			local bench = use("o2-shine", "Use the experiment")
			check(bench ~= nil and bench.bench ~= nil and bench.bench.goal == 0, "the 3D experiment opens")
			local before, best = mine().stardust, 0
			for i = 1, 60 do
				ask("benchDial", i % 3)
				local r = ask("benchTest")
				if r.bench and r.bench.goal > best then best = r.bench.goal end
				if r.bench and r.bench.done then break end
			end
			check(best > 0 and mine().stardust == before + 5 * best, best .. " experiment goals paid 5 stardust each")
			local again = play(lists[1][1])
			check(again == nil or again.gained == 0, "a station in another orbit cannot be paid twice")
			ask("travel", 3)
			task.wait(3)
			respawn()
			local pad = hub.Orbit3.ArrivalPad.Position
			check((root().Position - pad).Magnitude < 30, "after a respawn the player is back in orbit 3")
			check(pet() ~= nil, "after a respawn the Squishling is still there")
			check(mine().completedCount == 15, "after a respawn 15 stations are still finished")
		elseif me == "Player2" then
			local bad = { { "answer", 1, "o1-light-1" }, { "slide", 2 }, { "startLab" }, { "testOut" }, { "labChoose", 1, 1 }, { "labSort", 1, 1, 1 }, { "labNumber", "5", 1 },
				{ "benchTest" }, { "benchDial", 0 }, { "open", "o1-light" }, { "openBench", "o2-shine" }, { "join" }, { "leave" }, { "progress" }, { "complete" }, { "__index" },
				{ "travel", 99 }, { "travel", 1.5 }, { "travel", 0 / 0 }, { "travel", "2" }, { "travel", {} }, { "travel" }, { {} }, { 5 }, { string.rep("a", 5000) }, {} }
			local let = 0
			for _, b in ipairs(bad) do
				local r = ask(table.unpack(b, 1, 4))
				if r.ok then let += 1 warn("PAIR FAIL accepted: " .. tostring(b[1]) .. " " .. tostring(b[2])) end
			end
			check(let == 0, #bad .. " forged requests were all refused")
			check(use("o1-sun", "Start lesson", true) == nil, "a station cannot be opened from far away")
			local p = mine()
			check(p.stardust == 0 and p.completedCount == 0, "forged requests earned nothing")
			local id = lists[1][1]
			local res = use(id, "Start lesson")
			check(res and res.ok, "opens the same first station as Player1")
			local text = game:GetService("HttpService"):JSONEncode(res)
			check(not string.find(text, '"ok":true,"t"') and not string.find(text, '"fb"') and not string.find(text, '"w":'), "the lesson arrives without its answers")
			check(not ask("slide", 6).ok, "slides cannot be skipped")
			check(not ask("startLab").ok, "the lab cannot start before the slides are read")
			check(not ask("answer", 1, "x").ok, "questions cannot be answered before the lab")
			local s, why = play(id)
			check(s ~= nil and s.gained >= 25, id .. (s and (" finished, +" .. s.gained) or (" " .. tostring(why))))
			p = mine()
			check(p.completedCount == 1 and p.stardust == s.gained, "only its own work counted: 1 station, " .. p.stardust .. " stardust")
			local other = Players:FindFirstChild("Player1")
			print("PAIR note Player2 sees Player1 with " .. tostring(other and other.leaderstats.Stations.Value) .. " stations")
			local again = play(id)
			check(again ~= nil and again.gained == 0 and mine().stardust == p.stardust, "playing it again pays 0")
			local slow = 0
			for _ = 1, 120 do if not raw("state").ok then slow += 1 end end
			check(slow >= 60, slow .. " of 120 rapid requests were turned away")
			task.wait(12)
			respawn()
			check(mine().completedCount == 1 and not pet(), "after a respawn its 1 station is still finished, no Squishling")
			print("PAIR done " .. me .. ": " .. good .. " ok, " .. wrong .. " failed; leaving now")
			task.wait(2)
			player:Kick("Leaving the test")
			return
		end
		print("PAIR done " .. me .. ": " .. good .. " ok, " .. wrong .. " failed")
	end)
end
`;
let xml = B.buildPlace(B.layout(B.generated(B.readInputs())));
const src = fs.readFileSync(path.join(B.ROOT, 'src/StarterPlayerScripts/OrbitClient.client.lua'), 'utf8');
if (xml.split(src).length !== 2) throw new Error('client not found once');
xml = xml.split(src).join(src + extra);
const out = path.join(B.ROOT, 'run', 'Squish Cosmos - PAIR TEST.rbxlx');
fs.writeFileSync(out, xml);
console.log('wrote', out);
