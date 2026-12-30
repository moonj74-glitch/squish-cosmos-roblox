-- Test-only: plays every lesson with synthetic players and checks every 3D experiment when the place runs in Studio.
-- Prints "OrbitCoreTests: N passed, M failed" to the Output window. Does nothing outside Studio.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Curriculum = require(ServerStorage:WaitForChild("OrbitCurriculum"))
local Pictures = require(ServerStorage:WaitForChild("OrbitPictures"))
local Core = require(ServerStorage:WaitForChild("OrbitCore"))
local Kit = require(ReplicatedStorage:WaitForChild("OrbitBenchKit"))
local J, K = Kit.J, Kit.K
local benchModels = require(ReplicatedStorage:WaitForChild("OrbitBenches"))(K, J)
local benchGoals = require(ServerStorage:WaitForChild("OrbitBenchGoals"))(K, J)
local benchWords = require(ServerStorage:WaitForChild("OrbitBenchCheck"))

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		if failed <= 40 then
			warn("OrbitCoreTests FAIL: " .. name)
		end
	end
end

local clock = 0
local function newCore()
	clock = 0
	-- random(n) == 1 keeps shuffles deterministic for the tests
	return Core.new(Curriculum, {
		now = function()
			return clock
		end,
		random = function()
			return 1
		end,
		benches = { defs = benchGoals, J = J },
	})
end

local function req(core, pid, ...)
	clock += 0.3 -- stay under the rate limit while walking whole lessons
	return core:request(pid, ...)
end

local function pick(core, pid, right)
	local A = core.players[pid].active
	local t = A.L.tasks[A.task]
	for i, k in ipairs(A.ts.choiceOrder) do
		if (t.choices[k].ok == true) == right then
			return i
		end
	end
end

local function pickAnswer(core, pid, right)
	local A = core.players[pid].active
	local Q = A.L.questions[A.quiz[A.q]]
	for i, k in ipairs(A.qs.order) do
		if (A.qs.options[k] == Q.a) == right then
			return i, Q.id
		end
	end
end

-- Dial settings for state k (first dial changes slowest)
local function settingsFor(t, k)
	local out = {}
	k -= 1
	for i = #t.controls, 1, -1 do
		local n = #t.controls[i].values
		out[i] = k % n + 1
		k = math.floor(k / n)
	end
	return out
end

local FORBIDDEN = { a = true, w = true, ex = true, fb = true, to = true, ok = true, order = true, orderFb = true, result = true, reflect = true, lo = true, hi = true, shown = true, patterns = true, states = true, key = true, right = true, hint = true }
local function leaksAnswers(view)
	for k, v in pairs(view) do
		if FORBIDDEN[k] or (type(v) == "table" and leaksAnswers(v)) then
			return true
		end
	end
	return false
end

local badPictures = 0
local function hasPicture(id)
	if type(id) ~= "number" or not Pictures.get(id) then
		badPictures += 1
	end
end

local seenQuestions, seenTasks = {}, 0

-- Finishes the current lab task. With mistakes = true it first makes every kind of wrong move.
local function solveTask(core, pid, id, mistakes)
	local A = core.players[pid].active
	local ti = A.task
	local t, s = A.L.tasks[ti], A.ts
	local name = id .. " task " .. ti
	local r
	seenTasks += 1
	if t.pre then
		check(name .. " asks for a prediction first", not req(core, pid, "labSort", 1, 1, ti).ok)
		r = req(core, pid, "labChoose", 1, ti)
		check(name .. " takes the prediction", r.ok and r.predicted)
	end
	if t.estimate then
		check(name .. " asks for an estimate first", not req(core, pid, "labNumber", "1", ti).ok)
		check(name .. " takes the estimate", req(core, pid, "labEstimate", 1, ti).ok)
	end
	if t.kind == "sort" or t.kind == "match" then
		for display, k in ipairs(s.itemOrder) do
			local right, wrong
			for b, bin in ipairs(t.bins) do
				if bin == t.items[k].to then
					right = b
				elseif not (t.kind == "match" and s.used[b]) then
					wrong = b
				end
			end
			if mistakes and wrong then
				r = req(core, pid, "labSort", display, wrong, ti)
				check(name .. " wrong group gets a hint", r.ok and r.correct == false and #r.feedback > 20)
			end
			r = req(core, pid, "labSort", display, right, ti)
			check(name .. " right group", r.ok and r.correct)
			check(name .. " same card again is refused", not req(core, pid, "labSort", display, right, ti).ok or display == #s.itemOrder)
		end
	elseif t.kind == "order" then
		local seq = {}
		for i, right in ipairs(t.order) do
			seq[i] = table.find(s.itemOrder, right)
		end
		if mistakes then
			local n = #seq
			seq[1], seq[n] = seq[n], seq[1]
			r = req(core, pid, "labOrder", seq, ti)
			check(name .. " wrong order names the spot", r.ok and r.correct == false and r.spot == 1 and #r.feedback > 40)
			seq[1], seq[n] = seq[n], seq[1]
			check(name .. " short list refused", not req(core, pid, "labOrder", { 1 }, ti).ok)
			local twice = table.clone(seq)
			twice[1] = twice[2]
			check(name .. " repeated card refused", not req(core, pid, "labOrder", twice, ti).ok)
		end
		r = req(core, pid, "labOrder", seq, ti)
	elseif t.kind == "keypad" then
		for i, st in ipairs(t.steps) do
			if mistakes then
				check(name .. " words are not a number", not req(core, pid, "labNumber", "lots", ti).ok)
				r = req(core, pid, "labNumber", tostring(st.hi * 3 + 7), ti)
				check(name .. " wrong number gets a hint", r.ok and r.correct == false and #r.feedback > 20)
				for _, q in ipairs(st.patterns) do
					r = req(core, pid, "labNumber", string.format("%.10g", q.hi and (q.lo + q.hi) / 2 or q.lo), ti)
					check(name .. " known slip gets its own hint", r.ok and (r.correct or r.feedback == "Not yet. " .. q.fb or #t.steps[i].patterns > 1))
				end
			end
			if s.step == i then
				r = req(core, pid, "labNumber", " " .. string.format("%.12g", (st.lo + st.hi) / 2), ti)
			end
			check(name .. " step " .. i, r.ok and r.correct)
		end
	else
		if t.choices then
			if mistakes and not t.ungraded then
				r = req(core, pid, "labChoose", pick(core, pid, false), ti)
				check(name .. " wrong choice gets feedback", r.ok and r.correct == false and #r.feedback > 20)
			end
			r = req(core, pid, "labChoose", t.ungraded and 1 or pick(core, pid, true), ti)
			check(name .. " right choice", r.ok and r.correct)
		end
		if t.controls and t.kind ~= "choose" then
			local good = string.find(t.states.need, "1", 1, true)
			local bad = string.find(t.states.need, "0", 1, true)
			for _, k in ipairs(bad and (mistakes or t.kind == "predict") and { bad, good } or { good }) do
				for d, v in ipairs(settingsFor(t, k)) do
					if core.players[pid].active == A and A.ts == s then
						r = req(core, pid, "labControl", d, v, ti)
						check(name .. " dial", r.ok)
						hasPicture(r.pic)
					end
				end
				if t.kind == "build" then
					r = req(core, pid, "labTest", ti)
					check(name .. " build test", r.ok and r.correct == (k == good) and #r.feedback > 8)
				end
			end
		end
	end
	check(name .. " finishes", r and r.ok and r.next ~= nil)
	return r
end

-- Walks one whole lesson; returns the final response.
local function playLesson(core, pid, id, mistakes)
	clock += 0.3
	local r = core:open(pid, id)
	assert(r.ok, "open " .. id)
	hasPicture(r.lesson.pic)
	for n = 2, #r.lesson.slides do
		local q = req(core, pid, "slide", n)
		assert(q.ok, "slide")
		hasPicture(q.pic)
	end
	r = req(core, pid, "startLab")
	assert(r.ok, "startLab")
	while core.players[pid].active and core.players[pid].active.stage == "lab" do
		check("task view hides answers " .. id, not leaksAnswers(r.next.task))
		hasPicture(r.next.task.pic)
		r = solveTask(core, pid, id, mistakes)
		if not (r and r.next) then
			return nil
		end
	end
	while core.players[pid].active do
		check("question view hides answers " .. id, not leaksAnswers(r.next.question))
		local i, qid
		if mistakes then
			i, qid = pickAnswer(core, pid, false)
			r = req(core, pid, "answer", i, qid)
			check(qid .. " wrong answer gets a hint", r.ok and r.correct == false and #r.feedback > 20 and not r.next)
		end
		i, qid = pickAnswer(core, pid, true)
		seenQuestions[qid] = true
		r = req(core, pid, "answer", i, qid)
		check(qid .. " right answer", r.ok and r.correct)
	end
	return r
end

local function countKeys(t)
	local n = 0
	for _ in pairs(t) do
		n += 1
	end
	return n
end

-- 1. Inventory
do
	local core = newCore()
	local slides, tasks, questions = 0, 0, 0
	for _, id in ipairs(core.order) do
		local L = core.lessons[id]
		slides += #L.data.slides
		tasks += #L.tasks
		questions += #L.questions
		check(id .. " test-out questions exist", #L.data.testout.A > 0 and #L.data.testout.B > 0)
		for _, set in pairs(L.data.testout) do
			for _, q in ipairs(set) do
				check(id .. " test-out " .. q, L.byId[q] ~= nil)
			end
		end
	end
	check("8 orbits", #core.orbits == 8)
	check("55 lessons", #core.order == 55)
	check("474 slides", slides == 474)
	check("185 lab tasks", tasks == 185)
	check("409 questions (244 bank + 165 checks)", questions == 409)
	check("954 pictures", Pictures.count == 954)
end

-- 2. Every lesson: perfect play, rewards, one Squishling per orbit; then again with every kind of mistake
do
	local core = newCore()
	core:join("A")
	core:join("M")
	local expect, pets = 0, 0
	for _, id in ipairs(core.order) do
		local L = core.lessons[id]
		local r = playLesson(core, "A", id, false)
		expect += Core.REWARD_LESSON + #L.tasks * Core.REWARD_TASK + #L.questions * Core.REWARD_QUESTION
		check(id .. " completes", r and r.next.kind == "complete")
		check(id .. " first-try stardust", core:progress("A").stardust == expect)
		if r and r.next.summary.newPet then
			pets += 1
			check(id .. " Squishling is this orbit's", core:progress("A").pet == L.data.o)
		end
		r = playLesson(core, "M", id, true)
		check(id .. " completes after mistakes", r and r.next.kind == "complete")
		task.wait()
	end
	check("all 55 complete", core:progress("A").completedCount == 55 and core:progress("M").completedCount == 55)
	check("eight Squishlings", pets == 8)
	check("mistakes earn less", core:progress("M").stardust < expect)
	check("every question reached", countKeys(seenQuestions) == 409)
	check("every task played twice", seenTasks == 370)
	check("every slide and task has a picture", badPictures == 0)
	local before = core:progress("A").stardust
	local r = playLesson(core, "A", "o1-sun", false)
	check("replay gives no new stardust", r.next.summary.gained == 0 and r.next.summary.replay and core:progress("A").stardust == before)
	check("replay is not counted twice", core:progress("A").completedCount == 55 and r.next.summary.newPet == false)
end

-- 3. Invalid input, fake IDs, out-of-order
do
	local core = newCore()
	core:join("A")
	check("fake lesson id", not core:open("A", "o9-fake").ok)
	check("non-string lesson id", not core:open("A", { "o1-sun" }).ok)
	check("unknown player", not core:open("ghost", "o1-sun").ok)
	check("request without lesson", not req(core, "A", "answer", 1, "1-0").ok)
	check("client cannot open", not req(core, "A", "open", "o1-sun").ok)
	check("client cannot open an experiment", not req(core, "A", "openBench", "o2-shine").ok)
	check("dial without experiment", not req(core, "A", "benchDial", 0).ok)
	check("non-string action", not req(core, "A", 42).ok)
	core:open("A", "o1-sun")
	for _, bad in ipairs({ 5, 0, 1.5, 0 / 0, math.huge, "2" }) do
		check("slide " .. tostring(bad), not req(core, "A", "slide", bad).ok)
	end
	check("lab before slides", not req(core, "A", "startLab").ok)
	check("answer during slides", not req(core, "A", "answer", 1, "1-0").ok)
	check("choose during slides", not req(core, "A", "labChoose", 1, 1).ok)
	for n = 2, #core.lessons["o1-sun"].data.slides do
		req(core, "A", "slide", n)
	end
	check("start lab after slides", req(core, "A", "startLab").ok)
	check("start lab twice", not req(core, "A", "startLab").ok)
	check("test-out after the lab starts", not req(core, "A", "testOut").ok)
	check("choice out of range", not req(core, "A", "labChoose", 9, 1).ok)
	check("stale task index", not req(core, "A", "labChoose", 1, 2).ok)
	check("sort on choice task", not req(core, "A", "labSort", 1, 1, 1).ok)
	check("number on choice task", not req(core, "A", "labNumber", "5", 1).ok)
	check("order on choice task", not req(core, "A", "labOrder", { 1, 2 }, 1).ok)
	check("dial before prediction", not req(core, "A", "labControl", 1, 3, 1).ok)
	check("dial out of range", not req(core, "A", "labControl", 1, 99, 1).ok)
	check("answer during lab", not req(core, "A", "answer", 1, "1-0").ok)
end

-- 4. Test-out: two right answers clear a station; one wrong answer goes back to the slides
do
	local core = newCore()
	core:join("A")
	core:open("A", "o4-gravity")
	local r = req(core, "A", "testOut")
	check("test-out starts", r.ok and r.next.kind == "question" and r.next.question.total == 2)
	local i, qid = pickAnswer(core, "A", false)
	r = req(core, "A", "answer", i, qid)
	check("test-out wrong answer ends it", r.ok and r.testEnded and r.correct == false)
	check("test-out gives no answer away", not string.find(r.feedback, core.lessons["o4-gravity"].questions[core.lessons["o4-gravity"].byId[qid]].a, 1, true))
	check("slides go on after it", req(core, "A", "slide", 2).ok)
	core:open("A", "o4-gravity")
	req(core, "A", "testOut")
	for _ = 1, 2 do
		i, qid = pickAnswer(core, "A", true)
		r = req(core, "A", "answer", i, qid)
	end
	check("test-out completes the station", r.next.kind == "complete" and core:progress("A").completedCount == 1 and r.next.summary.test)
	core:open("A", "o4-gravity")
	check("no test-out when complete", not req(core, "A", "testOut").ok)
end

-- 5. Two players, rate limit, cleanup and fresh rejoin
do
	local core = newCore()
	core:join("A")
	core:join("B")
	core:open("A", "o1-sun")
	check("B has no lesson from A", core.players["B"].active == nil)
	check("B cannot act on A's lesson", not req(core, "B", "slide", 2).ok)
	playLesson(core, "A", "o1-rocky", false)
	check("B stardust untouched", core:progress("B").stardust == 0 and core:progress("B").completedCount == 0)
	check("duplicate join keeps state", core:join("A").completedCount == 1)
	local limited = false
	for _ = 1, Core.RATE_LIMIT + 1 do
		limited = limited or not core:request("B", "state").ok
	end
	check("rate limit trips", limited)
	clock += Core.RATE_WINDOW
	check("rate limit resets", core:request("B", "state").ok)
	core:leave("A")
	check("leave clears state", core.players["A"] == nil and not core:request("A", "state").ok)
	core:join("A")
	check("fresh session on rejoin", core:progress("A").stardust == 0 and core:progress("A").completedCount == 0)
end

-- 6. Number and text rules shared with the web version
do
	for _, c in ipairs({ { 2.5, 0, "3" }, { 0.125, 2, "0.13" }, { 1.005, 2, "1.00" }, { -2.5, 0, "-3" }, { 99.95, 1, "100.0" }, { 9.5, 0, "10" }, { 0, 1, "0.0" } }) do
		check("toFixed " .. c[1], J.toFixed(c[1], c[2]) == c[3])
	end
	for _, c in ipairs({ { 1234567.891, "1,234,567.891" }, { 384400, "384,400" }, { 0.5, "0.5" }, { 100, "100" }, { -4000, "-4,000" } }) do
		check("toLocaleString " .. c[1], J.toLocaleString(c[1]) == c[2])
	end
	check("toExponential", J.toExponential(9e13, 1) == "9.0e+13" and J.toExponential(12345, 1) == "1.2e+4")
	check("str", J.str(0.1) == "0.1" and J.str(-0.0) == "0" and J.str(1e15) == "1000000000000000" and J.str({ n = 2, [0] = 1, 2 }) == "1,2")
end

-- 7. Every 3D experiment: its words in every dial position match the web version, it builds, and its goals can be won
do
	local function hash(s)
		local h = 7
		for i = 1, #s do
			h = (h * 31 + string.byte(s, i)) % 2147483648
		end
		return h
	end
	local function fresh(D)
		local Bn = { st = { n = J.len(D.ctrls) }, data = {}, msg = "", goal = 0 }
		for i = 0, Bn.st.n - 1 do
			Bn.st[i] = D.ctrls[i].v and D.ctrls[i].start or 0
		end
		if D.init then
			D:init(Bn)
		end
		return Bn
	end
	local total, positions = 0, 0
	for id, expected in pairs(benchWords) do
		total += 1
		local G, D = benchGoals[id], benchModels[id]
		local folder = Instance.new("Folder")
		local root = Kit.root(folder, CFrame.new(), 4)
		local ok, err = pcall(function()
			local R = D:build(K, root, fresh(D)) or {}
			local at = 0
			local function visit(Bn)
				local goals = {}
				for i = 0, J.len(G.goals) - 1 do
					local g = G.goals[i]
					goals[i + 1] = J.t(g:ok(Bn.st, Bn)) and "yes" or "no " .. (g.hint and J.str(g:hint(Bn.st, Bn)) or "")
				end
				local lines = { "", "" }
				for i = 0, J.len(D.ctrls) - 1 do
					local c = D.ctrls[i]
					table.insert(lines, c.label and J.str(c:label(Bn)) or c.n)
				end
				local v = D:view(Bn.st, R, Bn)
				lines[1], lines[2] = J.str(v[0]), v[1] and J.str(v[1]) or ""
				table.insert(lines, Bn.msg)
				table.move(goals, 1, #goals, #lines + 1, lines)
				at += 1
				positions += 1
				local text = table.concat(lines, "\n")
				check(id .. " position " .. at .. ": " .. string.sub(text, 1, 260), hash(text) == expected[at])
			end
			local acts = false
			for i = 0, J.len(D.ctrls) - 1 do
				acts = acts or not D.ctrls[i].v
			end
			if acts then
				local Bn = fresh(D)
				for k = 0, 59 do
					local i = (k * k + math.floor(k / 4)) % J.len(D.ctrls)
					local c = D.ctrls[i]
					Bn.msg = ""
					if c.v then
						Bn.st[i] = (Bn.st[i] + 1) % J.len(c.v)
					else
						c:act(Bn)
					end
					visit(Bn)
				end
			else
				local function walk(i, st)
					if i == J.len(D.ctrls) then
						local Bn = fresh(D)
						Bn.st = table.clone(st)
						visit(Bn)
						return
					end
					for v = 0, J.len(D.ctrls[i].v) - 1 do
						st[i] = v
						walk(i + 1, st)
					end
				end
				walk(0, { n = J.len(D.ctrls) })
			end
			check(id .. " position count", at == #expected)
			local Bn = fresh(D)
			D:view(Bn.st, R, Bn)
			for t = 0, 3 do
				if D.anim then
					D:anim(R, t * 1.7, Bn)
				end
				Kit.update(root)
			end
		end)
		check(id .. " builds, moves and draws: " .. tostring(err), ok)
		check(id .. " has parts", #folder:GetChildren() > 0)
		folder:Destroy()
		task.wait()
	end
	check("46 experiments", total == 46)
	print("OrbitCoreTests: " .. positions .. " experiment positions compared with the web version")
	-- the goals through the same door a player uses
	local core = newCore()
	core:join("A")
	local r = core:openBench("A", "o2-shine")
	check("experiment opens", r.ok and r.bench.goal == 0 and r.bench.ask ~= nil)
	check("bad dial refused", not req(core, "A", "benchDial", 99).ok and not req(core, "A", "benchDial", "0").ok)
	r = req(core, "A", "benchTest")
	check("wrong setting gets a hint", r.ok and r.correct == false and #r.feedback > 10)
	req(core, "A", "benchDial", 1)
	req(core, "A", "benchDial", 1)
	r = req(core, "A", "benchTest")
	check("goal done pays once", r.ok and r.correct and r.bench.goal == 1 and core:progress("A").stardust == Core.REWARD_GOAL)
	core:openBench("A", "o2-shine")
	check("goal is remembered", core.players["A"].bench.Bn.goal == 1)
	check("no experiment at o4-gravity", not core:openBench("A", "o4-gravity").ok)
end

print(string.format("OrbitCoreTests: %d passed, %d failed", passed, failed))
