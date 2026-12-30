-- OrbitCore: server-only session logic for Squish Cosmos (Roblox), all eight orbits.
-- Pure Luau with no Roblox services, so the Studio self-test can drive it with synthetic players.
-- Answers, correct flags, feedback and explanations stay here; clients only get prompts and choice texts.
-- Session only: no DataStore, no persistence. Leaving the experience clears the player's state.
-- "pic" fields are picture numbers; OrbitServer swaps them for the picture itself.

local Core = {}
Core.__index = Core

Core.RATE_LIMIT = 60 -- requests allowed per player per window
Core.RATE_WINDOW = 10 -- seconds
Core.REWARD_QUESTION = 10 -- stardust per question answered right on the first try
Core.REWARD_TASK = 5 -- stardust per lab task finished without a wrong pick
Core.REWARD_LESSON = 25 -- stardust for finishing a station the first time
Core.REWARD_GOAL = 5 -- stardust per 3D experiment goal, first time only
Core.PET_NAME = "Squishling"
local NUMBER_HINT = "Check which quantity you divide by."

local SLOW = "Slow down a little, then try again."

local function fail(msg)
	return { ok = false, error = msg }
end

local function isIndex(x, n)
	return type(x) == "number" and x == math.floor(x) and x >= 1 and x <= n
end

local function join(...)
	local parts = {}
	for i = 1, select("#", ...) do
		local s = select(i, ...)
		if s and s ~= "" then
			table.insert(parts, s)
		end
	end
	return table.concat(parts, " ")
end

-- benches: { defs = goal rules by lesson id, J = helper library } (optional; the tests can leave it out)
function Core.new(curriculum, opts)
	opts = opts or {}
	local self = setmetatable({}, Core)
	self.now = opts.now or os.clock
	self.random = opts.random or math.random
	self.benches = opts.benches
	self.players = {}
	self.lessons = {}
	self.order = {}
	self.orbits = {}
	for o, info in ipairs(curriculum.orbits) do
		self.orbits[o] = { name = info.name, ids = {} }
	end
	for _, l in ipairs(curriculum.lessons) do
		local byId = {}
		for i, q in ipairs(l.questions) do
			byId[q.id] = i
		end
		self.lessons[l.id] = { data = l, tasks = l.tasks, questions = l.questions, byId = byId }
		table.insert(self.order, l.id)
		table.insert(self.orbits[l.o].ids, l.id)
	end
	return self
end

local function shuffle(self, n)
	local order = {}
	for i = 1, n do
		order[i] = i
	end
	for i = n, 2, -1 do
		local j = self.random(i)
		order[i], order[j] = order[j], order[i]
	end
	return order
end

local function allow(self, p)
	local t = self.now()
	if t - p.windowStart >= Core.RATE_WINDOW then
		p.windowStart = t
		p.hits = 0
	end
	p.hits += 1
	return p.hits <= Core.RATE_LIMIT
end

local function progressOf(self, p)
	local done, orbits = {}, {}
	for o, info in ipairs(self.orbits) do
		local n = 0
		for _, id in ipairs(info.ids) do
			if p.completed[id] then
				n += 1
				table.insert(done, id)
			end
		end
		orbits[o] = { name = info.name, done = n, total = #info.ids }
	end
	return { stardust = p.stardust, completed = done, completedCount = p.completedCount, total = #self.order, pet = p.pet, orbits = orbits }
end

local function reply(self, p, res)
	res.ok = true
	res.progress = progressOf(self, p)
	return res
end

function Core:join(pid)
	if not self.players[pid] then
		self.players[pid] = { stardust = 0, completed = {}, completedCount = 0, pet = false, active = nil, goals = {}, bench = nil, windowStart = self.now(), hits = 0 }
	end
	return progressOf(self, self.players[pid])
end

function Core:leave(pid)
	self.players[pid] = nil
end

function Core:progress(pid)
	local p = self.players[pid]
	return p and progressOf(self, p) or nil
end

local function enter(self, pid, lessonId)
	local p = self.players[pid]
	if not p then
		return nil, fail("Not joined.")
	end
	if not allow(self, p) then
		return nil, fail(SLOW)
	end
	local L = type(lessonId) == "string" and self.lessons[lessonId]
	if not L then
		return nil, fail("Unknown station.")
	end
	return p, L
end

-- Opening is only reachable from the server's ProximityPrompt handler, never from a client remote.
function Core:open(pid, lessonId)
	local p, L = enter(self, pid, lessonId)
	if not p then
		return L
	end
	p.bench = nil
	p.active = { L = L, stage = "slides", reached = 1, task = 0, q = 0, earned = 0, firstTryQuestions = 0 }
	local d = L.data
	local slides = {}
	for i, s in ipairs(d.slides) do
		slides[i] = s.cap
	end
	return reply(self, p, {
		lesson = {
			id = d.id,
			o = d.o,
			n = d.n,
			title = d.title,
			objective = d.objective,
			refresher = d.refresher,
			terms = d.terms,
			slides = slides,
			pic = d.slides[1].pic,
			taskCount = #L.tasks,
			questionCount = #L.questions,
			canTestOut = not p.completed[d.id] and d.testout ~= nil,
			replay = p.completed[d.id] == true,
		},
	})
end

-- Lab tasks ------------------------------------------------------------------------------------

-- Position in the state lists for the current dial settings (first dial changes slowest).
local function stateIndex(t, settings)
	local k = 0
	for i, c in ipairs(t.controls) do
		k = k * #c.values + settings[i] - 1
	end
	return k + 1
end

local function stateText(t, list, k)
	local id = t.states[list] and t.states[list][k]
	return id and t.states.texts[id] or ""
end

local function startTask(self, A)
	local t = A.L.tasks[A.task]
	local s = { predicted = false, correct = false, firstTry = true, step = 1, estimated = t.estimate == nil, placed = {}, placedCount = 0, used = {} }
	-- A prediction has to be tested with the dials; a "choose" task may explore them freely.
	s.observed = not (t.controls and t.kind == "predict")
	local v = { index = A.task, total = #A.L.tasks, kind = t.kind, tag = t.tag, prompt = t.prompt, pic = t.pic, need = t.need, pre = t.pre }
	if t.choices then
		s.choiceOrder = shuffle(self, #t.choices)
		v.choices = {}
		for i, k in ipairs(s.choiceOrder) do
			v.choices[i] = t.choices[k].t
		end
	end
	if t.items then
		s.itemOrder = shuffle(self, #t.items)
		v.items = {}
		for i, k in ipairs(s.itemOrder) do
			v.items[i] = t.items[k].t
		end
		v.bins = t.bins
	end
	if t.controls then
		s.settings = {}
		v.controls = {}
		for i, c in ipairs(t.controls) do
			s.settings[i] = c.start
			v.controls[i] = { label = c.label, values = c.values, start = c.start }
		end
		v.model = t.model
	end
	if t.estimate then
		v.estimate = t.estimate.opts
	end
	if t.steps then
		v.steps = {}
		for i, st in ipairs(t.steps) do
			v.steps[i] = { label = st.label, unit = st.unit }
		end
	end
	A.ts = s
	return v
end

local function questionView(A)
	local Q = A.L.questions[A.quiz[A.q]]
	local v = { id = Q.id, index = A.q, total = #A.quiz, prompt = Q.q, choices = {}, test = A.test }
	for i, k in ipairs(A.qs.order) do
		v.choices[i] = A.qs.options[k]
	end
	return v
end

local function startQuestion(self, A)
	local Q = A.L.questions[A.quiz[A.q]]
	local options = { Q.a }
	for _, w in ipairs(Q.w) do
		table.insert(options, w)
	end
	A.qs = { options = options, order = shuffle(self, #options), firstTry = true }
	return questionView(A)
end

local function startQuiz(self, A, quiz, test)
	A.stage = "quiz"
	A.q = 1
	A.test = test or nil
	A.quiz = quiz
	if not quiz then
		A.quiz = {}
		for i = 1, #A.L.questions do
			A.quiz[i] = i
		end
	end
	return { kind = "question", question = startQuestion(self, A) }
end

local function complete(self, p, A, feedback)
	local d = A.L.data
	local first = not p.completed[d.id]
	local gained = 0
	local newPet = false
	if first then
		p.completed[d.id] = true
		p.completedCount += 1
		gained = A.earned + Core.REWARD_LESSON
		p.stardust += gained
		newPet = true
		for _, id in ipairs(self.orbits[d.o].ids) do
			newPet = newPet and p.completed[id] == true
		end
		if newPet then
			p.pet = d.o
		end
	end
	p.active = nil
	return reply(self, p, {
		correct = true,
		feedback = feedback,
		next = {
			kind = "complete",
			summary = {
				id = d.id,
				title = d.title,
				gained = gained,
				replay = not first,
				test = A.test,
				firstTryQuestions = A.firstTryQuestions,
				questionCount = #A.quiz,
				limits = d.limits,
				sources = d.sources,
				newPet = newPet,
				orbitName = self.orbits[d.o].name,
				petName = Core.PET_NAME,
				allDone = p.completedCount == #self.order,
			},
		},
	})
end

-- Finishes the current lab task when both the right choice and any required test are done.
local function maybeFinishTask(self, p, A, res)
	local s, t = A.ts, A.L.tasks[A.task]
	res.correct = true
	if s.correct and s.observed then
		if s.firstTry then
			A.earned += Core.REWARD_TASK
		end
		res.wrap = t.wrap
		res.pic = res.pic or t.after
		A.task += 1
		if A.task > #A.L.tasks then
			res.next = startQuiz(self, A)
		else
			res.next = { kind = "task", task = startTask(self, A) }
		end
	end
	return reply(self, p, res)
end

-- The task's success words; "result" can depend on the dial settings.
local function success(t, s)
	local result = t.result
	if t.states then
		result = stateText(t, "result", stateIndex(t, s.settings))
	end
	local lead = t.right or "Correct!"
	if result and string.sub(result, 1, 6) == "Right." then
		lead = ""
	end
	return join(lead, result)
end

local function checkTask(A, taskIndex)
	if A.stage ~= "lab" then
		return "Finish the slides, then start the lab."
	end
	if taskIndex ~= A.task then
		return "That lab task is no longer active."
	end
	return nil
end

local HANDLERS = {}

function HANDLERS.slide(self, p, A, n)
	if A.stage ~= "slides" then
		return fail("The slides are finished for this visit to the station.")
	end
	local slides = A.L.data.slides
	if not isIndex(n, #slides) or n > A.reached + 1 then
		return fail("Please go through the slides in order.")
	end
	A.reached = math.max(A.reached, n)
	return reply(self, p, { slide = n, pic = slides[n].pic })
end

function HANDLERS.startLab(self, p, A)
	if A.stage ~= "slides" then
		return fail("The lab has already started.")
	end
	if A.reached < #A.L.data.slides then
		return fail("Read every slide first.")
	end
	if #A.L.tasks == 0 then
		return reply(self, p, { next = startQuiz(self, A) })
	end
	A.stage = "lab"
	A.task = 1
	return reply(self, p, { next = { kind = "task", task = startTask(self, A) } })
end

-- Test out: one question from each reviewed set. Both right on the first try clears the station.
function HANDLERS.testOut(self, p, A)
	if A.stage ~= "slides" then
		return fail("The test-out is only offered before the lab.")
	end
	local sets = A.L.data.testout
	if p.completed[A.L.data.id] or not sets then
		return fail("This station is already complete.")
	end
	local quiz = {}
	for _, set in ipairs({ sets.A, sets.B }) do
		table.insert(quiz, A.L.byId[set[self.random(#set)]])
	end
	return reply(self, p, { next = startQuiz(self, A, quiz, true) })
end

function HANDLERS.labChoose(self, p, A, idx, taskIndex)
	local err = checkTask(A, taskIndex)
	if err then
		return fail(err)
	end
	local t = A.L.tasks[A.task]
	local s = A.ts
	if not t.choices then
		return fail("This task has no answers to pick.")
	end
	if s.correct or (t.pre and s.predicted) then
		return fail("You already answered this.")
	end
	if not isIndex(idx, #t.choices) then
		return fail("Pick one of the answers shown.")
	end
	local ch = t.choices[s.choiceOrder[idx]]
	s.predicted = true
	if t.pre then -- a warm-up prediction before the matching starts: every answer is accepted
		return reply(self, p, { correct = true, predicted = true, choice = idx, feedback = join(ch.ok and "Good prediction." or "Prediction recorded.", ch.fb, "Now match each one.") })
	end
	if t.ungraded then
		s.correct = true
		return maybeFinishTask(self, p, A, { choice = idx, feedback = join(ch.reflect, t.result) })
	end
	if not ch.ok then
		s.firstTry = false
		return reply(self, p, { correct = false, choice = idx, feedback = join(ch.fb or "Not quite.", "Try another answer.") })
	end
	s.correct = true
	return maybeFinishTask(self, p, A, { choice = idx, feedback = s.observed and success(t, s) or join("Good prediction! Now test it.", t.need) })
end

function HANDLERS.labControl(self, p, A, dial, value, taskIndex)
	local err = checkTask(A, taskIndex)
	if err then
		return fail(err)
	end
	local t = A.L.tasks[A.task]
	local s = A.ts
	if not t.controls then
		return fail("This task has no control to test.")
	end
	if not isIndex(dial, #t.controls) or not isIndex(value, #t.controls[dial].values) then
		return fail("Pick one of the control settings shown.")
	end
	if t.kind == "predict" and not s.predicted then
		return fail("Make your prediction first, then test it.")
	end
	s.settings[dial] = value
	local k = stateIndex(t, s.settings)
	local res = { dial = dial, value = value }
	if t.kind ~= "predict" then -- exploring: show the picture for these settings
		res.pic = t.states.before[k]
		if t.kind == "choose" then
			res.readout = stateText(t, "read", k)
		end
		return reply(self, p, res)
	end
	res.pic = t.states.after[k]
	res.readout = stateText(t, "read", k)
	if string.sub(t.states.need, k, k) ~= "1" then
		res.feedback = not s.observed and join("Keep testing.", t.need) or nil
		return reply(self, p, res)
	end
	if s.observed then
		return reply(self, p, res)
	end
	s.observed = true
	res.feedback = success(t, s)
	if not s.correct then
		res.feedback = join(res.feedback, "Now pick the answer that matches.")
		res.correct = true
		return reply(self, p, res)
	end
	return maybeFinishTask(self, p, A, res)
end

-- "build" tasks: every dial is set, then the whole plan is tested.
function HANDLERS.labTest(self, p, A, taskIndex)
	local err = checkTask(A, taskIndex)
	if err then
		return fail(err)
	end
	local t = A.L.tasks[A.task]
	local s = A.ts
	if t.kind ~= "build" then
		return fail("This task has nothing to test.")
	end
	local k = stateIndex(t, s.settings)
	local msgs = stateText(t, "msgs", k)
	local pic = t.states.after[k]
	if string.sub(t.states.need, k, k) ~= "1" then
		s.firstTry = false
		return reply(self, p, { correct = false, pic = pic, feedback = join("Not yet.", msgs) })
	end
	s.correct = true
	return maybeFinishTask(self, p, A, { pic = pic, feedback = join(success(t, s), msgs) })
end

-- "sort" (several items per group) and "match" (one item per partner)
function HANDLERS.labSort(self, p, A, itemIdx, binIdx, taskIndex)
	local err = checkTask(A, taskIndex)
	if err then
		return fail(err)
	end
	local t = A.L.tasks[A.task]
	local s = A.ts
	if not t.bins then
		return fail("This task is not a sorting task.")
	end
	if t.pre and not s.predicted then
		return fail("Make your prediction first.")
	end
	if not isIndex(itemIdx, #t.items) or not isIndex(binIdx, #t.bins) then
		return fail("Pick an item and a group shown.")
	end
	local k = s.itemOrder[itemIdx]
	if s.placed[k] then
		return fail("That item is already placed.")
	end
	if t.kind == "match" and s.used[binIdx] then
		return fail("That one is already matched.")
	end
	local item = t.items[k]
	if t.bins[binIdx] ~= item.to then
		s.firstTry = false
		return reply(self, p, { correct = false, item = itemIdx, feedback = join(item.fb or "Not quite.", "Try another one.") })
	end
	s.placed[k] = true
	s.used[binIdx] = true
	s.placedCount += 1
	local res = { correct = true, item = itemIdx, placedBin = binIdx, feedback = "Correct: " .. item.to .. "." }
	if s.placedCount < #t.items then
		return reply(self, p, res)
	end
	s.correct = true
	res.feedback = join(res.feedback, t.result or "All done!")
	return maybeFinishTask(self, p, A, res)
end

function HANDLERS.labOrder(self, p, A, seq, taskIndex)
	local err = checkTask(A, taskIndex)
	if err then
		return fail(err)
	end
	local t = A.L.tasks[A.task]
	local s = A.ts
	if t.kind ~= "order" then
		return fail("This task is not an ordering task.")
	end
	local n = #t.items
	if type(seq) ~= "table" or #seq ~= n then
		return fail("Place every card first.")
	end
	local seen = {}
	for i = 1, n do
		if not isIndex(seq[i], n) or seen[seq[i]] then
			return fail("Place every card once.")
		end
		seen[seq[i]] = true
	end
	for i = 1, n do
		local item, right = s.itemOrder[seq[i]], t.order[i]
		if item ~= right then
			s.firstTry = false
			return reply(self, p, { correct = false, spot = i, feedback = join("Spot " .. i .. " is not right yet.", t.orderFb[item][right]) })
		end
	end
	s.correct = true
	return maybeFinishTask(self, p, A, { feedback = success(t, s) })
end

function HANDLERS.labEstimate(self, p, A, idx, taskIndex)
	local err = checkTask(A, taskIndex)
	if err then
		return fail(err)
	end
	local t = A.L.tasks[A.task]
	local s = A.ts
	if s.estimated then
		return fail("Your estimate is already in.")
	end
	if not isIndex(idx, #t.estimate.opts) then
		return fail("Pick one of the estimates shown.")
	end
	s.estimated = true
	local best = t.estimate.opts[t.estimate.key]
	return reply(self, p, { correct = true, estimated = true, feedback = idx == t.estimate.key and "Good estimate. Now work it out." or ('Closer to "' .. best .. '". Now work it out.') })
end

-- What was typed as a number: commas and spaces are fine, and so is a long minus sign.
local function readNumber(s)
	s = string.gsub(string.gsub(s, "[,%s]", ""), "−", "-")
	if string.match(s, "^%-?%d+%.?%d*$") or string.match(s, "^%-?%.%d+$") then
		return tonumber(s)
	end
	return nil
end

function HANDLERS.labNumber(self, p, A, typed, taskIndex)
	local err = checkTask(A, taskIndex)
	if err then
		return fail(err)
	end
	local t = A.L.tasks[A.task]
	local s = A.ts
	if t.kind ~= "keypad" then
		return fail("This task does not need a number.")
	end
	if not s.estimated then
		return fail("Make your estimate first.")
	end
	if type(typed) ~= "string" or #typed > 40 then
		return fail("Type your answer first.")
	end
	local v = readNumber(typed)
	if not v then
		return fail("That isn't a number. Use digits, a decimal point and, if needed, a minus sign.")
	end
	local st = t.steps[s.step]
	local slack = 1e-9 * math.max(1, math.abs(v)) -- a hair of room for how computers store decimals
	if v < st.lo - slack or v > st.hi + slack then
		s.firstTry = false
		local fb
		for _, q in ipairs(st.patterns) do
			if not fb and v >= q.lo - slack and (q.hi == nil or v <= q.hi + slack) then
				fb = q.fb
			end
		end
		return reply(self, p, { correct = false, feedback = join("Not yet.", fb or t.hint or NUMBER_HINT) })
	end
	local res = { correct = true, step = s.step, shown = st.shown }
	s.step += 1
	if s.step <= #t.steps then
		res.feedback = "Correct: " .. st.shown .. ". Next step."
		return reply(self, p, res)
	end
	s.correct = true
	res.feedback = success(t, s)
	return maybeFinishTask(self, p, A, res)
end

-- Questions ------------------------------------------------------------------------------------

function HANDLERS.answer(self, p, A, idx, questionId)
	if A.stage ~= "quiz" then
		return fail("Finish the lab first, then answer the questions.")
	end
	local Q = A.L.questions[A.quiz[A.q]]
	if questionId ~= Q.id then
		return fail("That question is no longer active.")
	end
	if not isIndex(idx, #A.qs.order) then
		return fail("Pick one of the answers shown.")
	end
	local text = A.qs.options[A.qs.order[idx]]
	if text ~= Q.a then
		if A.test then -- the walk-through starts instead; no answer is given away
			A.stage, A.test, A.quiz = "slides", nil, nil
			return reply(self, p, { correct = false, choice = idx, testEnded = true, feedback = "Not this time. This station is waiting for you: go through the slides and the lab." })
		end
		A.qs.firstTry = false
		local fb = Q.fb and Q.fb[text]
		if not fb then
			local n = Q.slides[1]
			local slide = n and A.L.data.slides[n]
			fb = slide and ("Not quite. Look back at slide " .. n .. ": " .. slide.cap) or "Not quite."
		end
		return reply(self, p, { correct = false, choice = idx, feedback = join(fb, "Try again.") })
	end
	if A.qs.firstTry then
		A.firstTryQuestions += 1
		if not A.test then
			A.earned += Core.REWARD_QUESTION
		end
	end
	local feedback = "Correct! " .. Q.ex
	A.q += 1
	if A.q > #A.quiz then
		return complete(self, p, A, feedback)
	end
	return reply(self, p, { correct = true, feedback = feedback, next = { kind = "question", question = startQuestion(self, A) } })
end

-- 3D experiments: the player's own copy of the dials is mirrored here, and this copy decides the goals. ------------

local function benchView(p)
	local b = p.bench
	local goal = b.D.goals[b.Bn.goal]
	return { id = b.id, goal = b.Bn.goal, total = b.total, ask = goal and goal.ask or nil, done = not goal and (b.D.done or "All goals done.") or nil }
end

-- Like open(): only the server's ProximityPrompt handler can call this.
function Core:openBench(pid, lessonId)
	local p, L = enter(self, pid, lessonId)
	if not p then
		return L
	end
	local D = self.benches and self.benches.defs[lessonId]
	if not D then
		return fail("This station has no experiment.")
	end
	p.active = nil
	local J = self.benches.J
	local Bn = { st = { n = J.len(D.ctrls) }, data = {}, msg = "", goal = p.goals[lessonId] or 0 }
	for i = 0, Bn.st.n - 1 do
		Bn.st[i] = D.ctrls[i].v and D.ctrls[i].start or 0
	end
	if D.init then
		D:init(Bn)
	end
	p.bench = { id = lessonId, D = D, Bn = Bn, total = J.len(D.goals) }
	return reply(self, p, { bench = benchView(p), title = L.data.title })
end

local BENCH = {}

-- Dials count from 0, as in the web version's lists.
function BENCH.benchDial(self, p, b, i)
	if not isIndex(type(i) == "number" and i + 1 or nil, b.Bn.st.n) then
		return fail("Pick one of the dials shown.")
	end
	local c = b.D.ctrls[i]
	b.Bn.msg = ""
	if c.v then
		b.Bn.st[i] = (b.Bn.st[i] + 1) % self.benches.J.len(c.v)
	elseif c.act then
		c:act(b.Bn)
	end
	return reply(self, p, { dial = i })
end

function BENCH.benchTest(self, p, b)
	local G = b.D.goals[b.Bn.goal]
	if not G then
		return reply(self, p, { correct = true, feedback = b.D.done or "All goals done.", bench = benchView(p) })
	end
	if not self.benches.J.t(G:ok(b.Bn.st, b.Bn)) then
		return reply(self, p, { correct = false, feedback = G.hint and G:hint(b.Bn.st, b.Bn) or "Not yet. Change a dial and test again.", bench = benchView(p) })
	end
	b.Bn.goal += 1
	p.goals[b.id] = b.Bn.goal
	p.stardust += Core.REWARD_GOAL
	return reply(self, p, { correct = true, feedback = (G.yes or "Goal done!") .. " +" .. Core.REWARD_GOAL .. " stardust", bench = benchView(p) })
end

-- Client-callable actions: state, close, and every name in HANDLERS and BENCH.
function Core:request(pid, action, a1, a2, a3)
	local p = self.players[pid]
	if not p then
		return fail("Not joined.")
	end
	if not allow(self, p) then
		return fail(SLOW)
	end
	if action == "state" then
		return reply(self, p, {})
	end
	if action == "close" then
		p.active = nil
		p.bench = nil
		return reply(self, p, {})
	end
	if type(action) == "string" and BENCH[action] then
		if not p.bench then
			return fail("Walk to an experiment and open it first.")
		end
		return BENCH[action](self, p, p.bench, a1)
	end
	local handler = type(action) == "string" and HANDLERS[action]
	if not handler then
		return fail("Unknown request.")
	end
	local A = p.active
	if not A then
		return fail("Walk to a station and start its lesson first.")
	end
	return handler(self, p, A, a1, a2, a3)
end

return Core
