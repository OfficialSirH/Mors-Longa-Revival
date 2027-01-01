-- Mock-engine test (2027-01-01): how many enemies road segment M7 gives. It runs the real choice of markers
-- (EnemySpawnsProcessor.lua) and the real spawner (RandomEnemy.lua) on the markers of the segment file, as they are now
-- and with the five "Pur" markers tagged `type=um` as they were before. Tag names are case-sensitive in Teardown.
-- From the repo root with Lua 5.1:   lua5.1 tools/porting/tests/test_spawnmarkers.lua
dofile("tools/porting/tests/mockengine.lua")
local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end print("ok  " .. msg) end
local SEGMENT = "prefabs/spawnables/roadsegments/chunks/RoadSegmentM7_8.xml"
local ROUNDS = 500

-- every enemy marker of the segment: { [tag] = value }; an instance without tags has those of its prefab
local function read(path) local f = assert(io.open(path)) local text = f:read("*a") f:close() return text end
local PUR = {} -- which of the markers are instances of EnemyPurSpawn.xml, the ones that changed
local function markers(old)
	local list = {}
	local function add(tags, pur)
		if not tags or not tags:find("RandomRagdoll", 1, true) then return end
		local m = {}
		for tag in tags:gmatch("%S+") do
			local name, value = tag:match("^([^=]+)=(.*)$")
			m[name or tag] = value or ""
		end
		if pur and old then m.type, m.Type = m.Type, nil end
		list[#list + 1] = m
		PUR[#list] = pur
	end
	for element in read(SEGMENT):gmatch("<(%a+ [^>]*)>") do
		local tags, file = element:match('tags="([^"]*)"'), element:match('file="MOD/(prefabs/spawns/enemies/[^"]*)"')
		if not tags and file then tags = read(file):match('<location tags="([^"]*)"') end
		add(tags, file ~= nil and file:find("EnemyPurSpawn", 1, true) ~= nil)
	end
	return list
end

local function rounds(old)
	local env = MockEngine.load("world/generation/RandomEnemy.lua", { preload = { "world/generation/EnemySpawnsProcessor.lua" } })
	local places = {}
	env.def("SpawnSlotFree", function() return true end)
	env.def("TakeSpawnSlot", function() end)
	env.def("SegmentLoading", function() return false end)
	env.def("DebugOff", function() return false end)
	env.def("MarkerTransform", function() return env.Transform(env.Vec(), env.Quat()) end)
	env.def("GetQuatEuler", function() return 0, 0, 0 end)
	env.def("GetEntityType", function() return "location" end)
	env.def("HasTag", function(h, tag) return type(h) == "table" and h[tag] ~= nil end)
	env.def("GetTagValue", function(h, tag) return type(h) == "table" and h[tag] or "" end)
	env.def("Delete", function(h) for i, p in ipairs(places) do if p == h then table.remove(places, i) break end end end)
	env.def("FindLocations", function() return places end)
	env.print = function() end
	env.server.init()
	local made, least, most = 0, 99, 0
	env.def("Spawn", function(xml) if tostring(xml):find("/um/", 1, true) then made = made + 1 end return {} end)
	for _ = 1, ROUNDS do
		local before = made
		places = markers(old)
		local all = {}
		for i, m in ipairs(places) do all[i] = m end
		env.ProcessEnemySpawns(all, math.random(4, 6)) -- what GenerateRoad.lua asks for at a UM base
		for _ = 1, 10 do env.server.tick(1 / 60) end
		assert(#places == 0, "markers left over")
		least, most = math.min(least, made - before), math.max(most, made - before)
	end
	return made / ROUNDS, least, most
end

local now = markers()
local pur, wrong = 0, 0
for i, m in ipairs(now) do
	if PUR[i] then pur = pur + 1 end
	if m.Type == nil then wrong = wrong + 1 end
end
print(string.format("RoadSegmentM7: %d enemy markers, %d of them from EnemyPurSpawn.xml", #now, pur))
check(pur == 6 and wrong == 0, "every marker has its `Type`")
math.randomseed(7)
local a, aleast, amost = rounds(true)
local b, bleast, bmost = rounds(false)
print(string.format("enemies a visit, %d visits: before %.2f (%d to %d), now %.2f (%d to %d)", ROUNDS, a, aleast, amost, b, bleast, bmost))
check(bleast >= 4 and aleast < 4 and b > a, "every chosen marker gives an enemy now; some gave none before")
