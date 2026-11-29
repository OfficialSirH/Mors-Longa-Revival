-- (2026-11-17, performance, user request "NPC holds once per frame") server.update runs once per 1/60 s physics step,
-- so below 60 FPS it runs 2-3 times in one frame, and update_npcs (AI thinking, navigation, the robot movement code,
-- head / jaw / gun / melee holds) ran in full each time. Measured with Teardown's profiler: ~2.7 ms of goreai_main and
-- ~2.7 ms of physics per step with 12 NPCs; FPS 42.7 -> 29.2 with 10 more NPCs.
-- Now the first step of a frame runs everything and records every Constrain* call; the frame's other steps re-apply
-- those recorded holds (Constrain* only acts on the step it is called in, so the npcs keep their support on every
-- step) without running the Lua again. The time of the skipped steps is added to the next full run (GoreFrameDt,
-- and GetTimeStep() returns it inside update_npcs), so timers, stun, step animation and walking keep their pace.
-- ConstrainPosition / ConstrainOrientation calls whose first point / rotation was the body's own current transform
-- are replayed with the body's transform at that step. Off switch for A/B tests: level.goreai.no_step_replay.
-- The game's own robot script (data/script/robot.lua) runs everything every step but moves the heavy parts to native
-- helpers (Robot*CPP); ours is a retuned Lua port, so those helpers are not drop-in (different constants).

StepReplayReal = StepReplayReal or {}
StepReplayList = nil          -- the list the current npc's Constrain* calls are recorded into (nil: not recording)
StepReplayCount = 0           -- entries recorded into StepReplayList in this run
StepReplayTr = {}             -- body -> its transform, read once per npc run (bodies do not move while Lua runs)
GoreUpdateFrame = -1          -- frame (ConfigMemoGen) of the last full run
GorePendingDt = 0             -- time of steps replayed since the last full run
GoreFrameDt = 1 / 60          -- the time a full run covers
GoreNavInterval = false       -- (thinking) true once every 0.25 s of game time, on a full run

-- (2026-11-29, performance) recording allocated ~5 tables per Constrain* call (the args table, the entry, and the
-- body transform for the refresh check: ~180 calls per run with 10 npcs). Now each npc keeps its entries and their
-- args tables from run to run (npc.replay, filled in place), the args are copied without a vararg table, and the
-- body transform for the refresh check is read once per body per npc run. Same entries, same replay.
local function sameVec(t, a, n)
	local d = 0
	for k = 1, n do d = d + math.abs(t[k] - a[k]) end
	return d < 1e-5
end

local NAMES = { "ConstrainVelocity", "ConstrainAngularVelocity", "ConstrainPosition", "ConstrainOrientation" }

if not StepReplayInstalled then
	StepReplayInstalled = true
	for _, name in ipairs(NAMES) do
		local real = _G[name]
		StepReplayReal[name] = real
		local isPos, isRot = name == "ConstrainPosition", name == "ConstrainOrientation"
		_G[name] = function(...)
			local rec = StepReplayList
			if rec then
				local i = StepReplayCount + 1
				StepReplayCount = i
				local e = rec[i]
				if not e then
					e = { args = {} }
					rec[i] = e
				end
				local a = e.args
				local a1, a2, a3, a4, a5, a6, a7 = ...
				a[1], a[2], a[3], a[4], a[5], a[6], a[7] = a1, a2, a3, a4, a5, a6, a7
				e.name, e.n, e.refresh = name, select("#", ...), false
				-- the first point / rotation is the body's own current transform: refresh it when replaying
				if (isPos or isRot) and a1 and a3 then
					local t = StepReplayTr[a1]
					if not t then
						t = GetBodyTransform(a1)
						StepReplayTr[a1] = t
					end
					if isPos then e.refresh = sameVec(t.pos, a3, 3) else e.refresh = sameVec(t.rot, a3, 4) end
				end
			end
			return real(...)
		end
	end
end

--- Start recording one npc's holds (into npc.replay, reusing its entries).
function StepReplayNpcBegin(npc)
	local list = npc.replay
	if not list then
		list = {}
		npc.replay = list
	end
	StepReplayList = list
	StepReplayCount = 0
	for b in pairs(StepReplayTr) do StepReplayTr[b] = nil end
end

--- Stop recording: entries past this run's count are dropped.
function StepReplayNpcEnd(npc)
	local list = StepReplayList
	if list then
		for i = #list, StepReplayCount + 1, -1 do list[i] = nil end
	end
	StepReplayList = nil
	for b in pairs(StepReplayTr) do StepReplayTr[b] = nil end
end

--- (2026-11-29, performance) A body's transform, read once per npc run: physics does not move bodies while Lua runs,
--- and the run's holds read the same few bodies many times (each GetBodyTransform makes 3 new tables). Inside a
--- recorded run (a living npc in update_npcs_full) the same table is returned for the same body: callers must NOT
--- modify it. Outside a run it is a plain GetBodyTransform.
function NpcBodyTr(body)
	if not StepReplayList or not body then return GetBodyTransform(body) end
	local t = StepReplayTr[body]
	if not t then
		t = GetBodyTransform(body)
		StepReplayTr[body] = t
	end
	return t
end

-- physics steps per full npc run (at least): default 1 (one full run per frame); level.goreai.update_every overrides
-- it for tests (2 = every 2nd step at 60 FPS)
function UpdateEvery()
	local n = GetInt("level.goreai.update_every")
	return n > 0 and n or 1
end

function StepReplayOn()
	return not GetBool("level.goreai.no_step_replay")
end

--- Called at the start of update_npcs. Returns true on the frame's first step (run everything), false on its other
--- steps (replay the recorded holds). Keeps GoreFrameDt / GorePendingDt / GoreNavInterval.
function StepReplayBegin(dt, frame)
	-- debug readout: full runs / replayed steps in the last second (level.debug.npc_steps)
	StepCount = StepCount or { full = 0, replay = 0, at = GetTime() }
	if GetTime() - StepCount.at >= 1 then
		-- (2026-11-29) also the Constrain* calls one full run recorded, by kind, over all living npcs
		local holds, living, kinds = 0, 0, {}
		for _, npc in pairs(NPCs or {}) do
			if npc.replay and not npc.dead then
				living = living + 1
				holds = holds + #npc.replay
				for _, e in ipairs(npc.replay) do kinds[e.name] = (kinds[e.name] or 0) + 1 end
			end
		end
		local k = {}
		for name, c in pairs(kinds) do k[#k + 1] = name:gsub("Constrain", "") .. " " .. c end
		SetString("level.debug.npc_steps", StepCount.full .. " full, " .. StepCount.replay .. " replayed; holds per run "
			.. holds .. " for " .. living .. " npcs (" .. table.concat(k, ", ") .. ")")
		StepCount.full, StepCount.replay, StepCount.at = 0, 0, GetTime()
	end
	local full = StepReplayBegin_(dt, frame)
	if full then StepCount.full = StepCount.full + 1 else StepCount.replay = StepCount.replay + 1 end
	return full
end

function StepReplayBegin_(dt, frame)
	if not StepReplayOn() then
		GoreFrameDt = dt
		GoreNavInterval = IsTickInterval(UPDATE, 0.25)
		return true
	end
	-- (2026-11-29) a full run needs a new frame AND at least UpdateEvery() steps since the last one. Tried as a
	-- "half-rate update" (2: full runs every 2nd step at 60 FPS, holds replayed between): no measurable gain (profiler
	-- A/B, 10 npcs, 10 rounds: Script (server) -0.3 +-0.7 ms, CPU total +0.05 +-1.1; replaying the holds costs nothing
	-- measurable either). Default stays 1 (one full run per frame, as before); kept as a test switch.
	GoreStepIndex = (GoreStepIndex or 0) + 1
	if GoreUpdateFrame ~= frame and GoreStepIndex - (GoreLastFullStep or -100) >= UpdateEvery() then
		GoreUpdateFrame = frame
		GoreLastFullStep = GoreStepIndex
		GoreFrameDt = dt + GorePendingDt
		GorePendingDt = 0
		local t = GetTime()
		GoreNavInterval = math.floor(t * 4) ~= math.floor((GoreNavLastTime or t) * 4)
		GoreNavLastTime = t
		return true
	end
	GorePendingDt = GorePendingDt + dt
	return false
end

--- Re-apply an npc's holds recorded on this frame's full run.
function StepReplayApply(list)
	for i = 1, #list do
		local e = list[i]
		local a = e.args
		if e.refresh then
			local t = GetBodyTransform(a[1])
			a[3] = e.name == "ConstrainPosition" and t.pos or t.rot
		end
		StepReplayReal[e.name](unpack(a, 1, e.n))
	end
end
