-- Mock test (2026-11-26): RandomBuilding.lua's ground check for random building spots (PickBuildingSpot). A building
-- goes to its marker plus a random offset of up to 9 m (v1) only where the ground under it and on a 12 m ring is
-- level with the marker; else another offset, and after 6 tries the marker itself.
-- Run from the repo root with Lua 5.1: lua5.1 tools/porting/tests/test_buildingspot.lua
dofile("tools/porting/tests/mockengine.lua")

local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end print("ok  " .. msg) end

local env = MockEngine.load("world/generation/RandomBuilding.lua")
-- ground model: flat at y 3.7, a 3.6 m drop (floodway) for x < DROP_X; optional deck at y 9 over x in [DECK0, DECK1]
local DROP_X, DECK0, DECK1 = -1e9, nil, nil
local clientShapeAbove = false
local lastFrom
env.def("QueryRequire", function() end)
env.def("HasTag", function(h, t) return false end)
env.def("QueryRaycast", function(from, dir, dist)
	local x, y = from[1], from[2]
	local hits = {}
	if clientShapeAbove and y > 6 then hits[#hits + 1] = { 6, -5 } end           -- the host's own decor (negative)
	if DECK0 and x >= DECK0 and x <= DECK1 and y > 9 then hits[#hits + 1] = { 9, 101 } end
	hits[#hits + 1] = { x < DROP_X and 0.1 or 3.7, 100 }
	table.sort(hits, function(a, b) return a[1] > b[1] end)
	for _, h in ipairs(hits) do
		if h[1] <= y and y - h[1] <= dist then return true, y - h[1], env.Vec(0, 1, 0), h[2] end
	end
	return false, 0
end)
env.VecCopy = function(v) return { v[1], v[2], v[3] } end
local marker = env.Vec(0, 3.8, 0)

-- flat ground: any offset is accepted
math.randomseed(1)
local p = env.PickBuildingSpot(marker, 9)
check(math.abs(p[1]) <= 9 and math.abs(p[3]) <= 9 and (p[1] ~= 0 or p[3] ~= 0), "flat ground: a random offset (v1 behaviour)")

-- a drop 15 m to the -x side: every accepted spot keeps its 12 m ring on the level ground (x - 12 >= -15)
DROP_X = -15
local ok, n = true, 0
for seed = 1, 200 do
	math.randomseed(seed)
	local q = env.PickBuildingSpot(marker, 9)
	if q[1] - 12 < DROP_X then ok = false end
	if q[1] ~= 0 or q[3] ~= 0 then n = n + 1 end
end
check(ok, "drop nearby: no spot whose ring reaches over the drop (200 picks)")
check(n > 150, "drop nearby: still mostly random spots (" .. n .. " of 200)")

-- the marker right at the drop: no offset fits -> the marker itself
DROP_X = -5
math.randomseed(3)
p = env.PickBuildingSpot(marker, 9)
check(p[1] == 0 and p[3] == 0, "no level spot: the marker itself (the designer's spot)")

-- a bridge deck above part of the area counts as not level
DROP_X, DECK0, DECK1 = -1e9, 5, 40
for seed = 1, 100 do
	math.randomseed(seed)
	local q = env.PickBuildingSpot(marker, 9)
	if q[1] + 12 >= DECK0 then ok = false end
end
check(ok, "a deck overhead: no spot whose ring reaches under it")

-- the host's own client-side shapes (negative handles) are looked through
DECK0, DECK1, clientShapeAbove = nil, nil, true
math.randomseed(5)
p = env.PickBuildingSpot(marker, 9)
check(p[1] ~= 0 or p[3] ~= 0, "this game's own client-side shapes do not count as ground")
check(env.BuildingGroundY(0, 0, 3.8) == 3.7, "ground found below them")
print("all building spot tests passed")
