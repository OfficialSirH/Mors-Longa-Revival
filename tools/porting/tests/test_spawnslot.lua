-- Mock test: world/generation/SpawnSlot.lua (2026-11-27). Run from the repo root with Lua 5.1:
--   lua5.1 tools/porting/tests/test_spawnslot.lua
-- Turns: during fast travel the slot is free only in short gaps between segments (level.segment.loading); the
-- spawners run in script order every frame. Before, the first script (RandomVehicle) took every gap: from minute 1
-- to 8 of a 20 km run nothing else spawned (docs/STATUS.md). Now the spawner that waited longest goes first.
-- Also MarkerTransform (spawn markers do not move with the world shift).

local REG = {}
function GetInt(k) return REG[k] or 0 end
function SetInt(k, v) REG[k] = v end
function GetBool(k) return REG[k] == true end
function SetBool(k, v) REG[k] = v end
function GetString(k) return REG[k] or "" end
function Vec(x, y, z) return { x or 0, y or 0, z or 0 } end
function Transform(p) return { pos = p, rot = { 0, 0, 0, 1 } } end
local LOC = {}
function GetLocationTransform(h) return Transform(Vec(LOC[h].x, 1, 2)) end
function GetTagValue(h, tag) local v = LOC[h].tags[tag] return type(v) == "string" and v or "" end
-- markers per tag (counts); FindLocations returns that many dummy handles
PENDING = {}
function FindLocations(tag) local out = {} for i = 1, math.min(PENDING[tag] or 0, 3) do out[i] = i end return out end
assert(loadstring((io.open("world/generation/SpawnSlot.lua", "rb"):read("*a"):gsub("\r", ""))))()

local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end print("ok  " .. msg) end

-- six spawners in script order, each with plenty of markers; one spawn per marker
local order = { "vehicles", "buildings", "burnt", "loot", "signs", "enemies" }
local function run(frames, gapEvery, named)
	REG = { ["level.frame"] = 0 }
	for _, n in ipairs(order) do for _, tag in ipairs(SPAWNER_TAGS[n]) do PENDING[tag] = 1e9 end end
	local spawned = {}
	for _, n in ipairs(order) do spawned[n] = 0 end
	for f = 1, frames do
		REG["level.frame"] = f
		REG["level.segment.loading"] = (f % gapEvery) ~= 0   -- free one frame in gapEvery
		for _, n in ipairs(order) do
			local name = named and n or nil
			if not SegmentLoading(name) and SpawnSlotFree(name) then
				TakeSpawnSlot(name)
				spawned[n] = spawned[n] + 1
			end
		end
	end
	return spawned
end

local before = run(6000, 20, false)   -- unnamed calls: the old first-come behaviour
check(before.vehicles == 300 and before.loot == 0, "old behaviour: the first script takes every gap (vehicles "
	.. before.vehicles .. ", loot " .. before.loot .. ")")

local now = run(6000, 20, true)
local min, max = math.huge, 0
for _, n in ipairs(order) do min = math.min(min, now[n]) max = math.max(max, now[n]) end
check(min >= 49 and max <= 51, "turns: every spawner gets an equal share of the gaps (" .. min .. "-" .. max .. " each of 300)")

-- (in-game 2026-11-27) a spawner refused once whose markers then go away must not stay "waiting": the first
-- version kept it waiting through the loading frames and it blocked everyone served after it
do
	REG = { ["level.frame"] = 0 }
	PENDING = { RandomVehicle = 1e9, RandomRagdoll = 1 }   -- vehicles: plenty; enemies: one marker
	local spawned = { vehicles = 0, enemies = 0 }
	for f = 1, 2000 do
		REG["level.frame"] = f
		REG["level.segment.loading"] = (f % 20) ~= 0
		for _, n in ipairs({ "vehicles", "enemies" }) do
			local tag = SPAWNER_TAGS[n][1]
			if PENDING[tag] > 0 and not SegmentLoading(n) and SpawnSlotFree(n) then
				TakeSpawnSlot(n)
				spawned[n] = spawned[n] + 1
				PENDING[tag] = PENDING[tag] - 1
			elseif f == 40 and n == "enemies" then
				PENDING[tag] = 0   -- its marker went another way (swept) while it waited
			end
		end
	end
	check(spawned.vehicles >= 95, "a waiter whose markers went away does not block the others (vehicles " .. spawned.vehicles .. " of 100 gaps)")
end

-- a spawner with nothing to spawn does not hold the others back
PENDING = {}
REG = { ["level.frame"] = 10 }
check(SpawnSlotFree("vehicles"), "free slot, nobody waiting: granted")
TakeSpawnSlot("vehicles")
REG["level.frame"] = 11
check(SpawnSlotFree("loot"), "next frame: loot (never served) gets it")
TakeSpawnSlot("loot")
REG["level.frame"] = 12
REG["level.spawn.want.signs"] = 12 - WANT_STALE - 1     -- signs waited once, long ago, then its markers went away
REG["level.spawn.served.signs"] = 0
check(SpawnSlotFree("vehicles"), "a stale wait (older than WANT_STALE frames) does not block")

-- markers: the world shift's offset is subtracted along x
LOC[1] = { x = 150, tags = { ml_shift = "400" } }
LOC[2] = { x = 150, tags = {} }
check(MarkerTransform(1).pos[1] == -250 and MarkerTransform(1).pos[2] == 1, "MarkerTransform: x minus ml_shift")
check(MarkerTransform(2).pos[1] == 150, "MarkerTransform: no tag, the location's own place")

print("all spawnslot tests passed")
