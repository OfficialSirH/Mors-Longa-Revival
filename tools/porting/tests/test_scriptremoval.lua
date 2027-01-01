-- Mock-engine test (2027-01-01): finished spawned scripts ask for their removal, and the shelved MGL (v2). From the repo
-- root with Lua 5.1:   lua5.1 tools/porting/tests/test_scriptremoval.lua
dofile("tools/porting/tests/mockengine.lua")
local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end print("ok  " .. msg) end
local function load(path)
	local env = MockEngine.load(path, { preload = { "lib/ScriptSelfDelete.lua" } })
	env.def("GetScriptId", function() return 900 end)
	env.def("IsHandleValid", function(h) return h ~= nil and h ~= 0 end)
	env.def("IsShapeBroken", function() return false end)
	env.def("IsBodyBroken", function() return false end)
	return env
end
local function queued(env) return env.R["level.script_remover.queue.count"] == 1 and env.R["level.script_remover.queue.1"] == 900 end
local function ticks(env, n) for i = 1, n do env.server.tick(1/60) end end

-- burning debris: 34 to 84 ticks, one explosion, a second of rest, asks once
local env = load("world/Debri.lua")
env.def("FindBody", function() return 5 end)
env.server.init() env.B = 40
ticks(env, 41)
check(env.calls.Explosion == 1 and not queued(env), "debris: explodes, still there in that tick")
ticks(env, 200)
check(env.calls.Explosion == 1 and queued(env) and not env.calls.Delete, "debris: queued once, never deletes itself, the slag stays")

-- crew stand-in
for _, path in ipairs({ "npcs/GoreRagdolls2/scripts/fakegore.lua", "vehicles/aircraft/AS350/Gore Ragdolls 2/scripts/fakegore.lua" }) do
	env = load(path)
	local torso = true
	env.def("FindShape", function() return 7 end)
	env.def("FindShapes", function() return torso and { 7, 8 } or {} end)
	env.def("IsHandleValid", function(h) return torso and h ~= 0 end)
	env.def("GetTagValue", function() return "AhmedSitting" end)
	env.server.init()
	ticks(env, 300)
	check(not queued(env), path .. ": stays while its body is there")
	torso = false
	ticks(env, 100)
	check(queued(env), path .. ": goes after the body was cleared away")
	env = load(path)
	env.def("FindShape", function() return 7 end)
	env.def("FindShapes", function() return { 7, 8 } end)
	env.def("GetTagValue", function() return "AhmedSitting" end)
	env.server.init()
	env.def("IsShapeBroken", function() return true end)
	ticks(env, 100)
	check(env.calls.Spawn == 1 and queued(env), path .. ": goes after it became a ragdoll")
end

-- rocket: body cleared away in flight
env = load("weapons/guns/grenade.lua")
env.def("FindShape", function() return 20 end)
env.def("GetShapeBody", function() return 21 end)
env.def("HasKey", function() return false end)
local there = true
env.def("IsHandleValid", function() return there end)
env.server.init()
ticks(env, 5)
there = false
ticks(env, 500)
check(not queued(env), "rocket: 10 s for its sound and burst")
ticks(env, 200)
check(queued(env), "rocket: then it goes")

-- MGL grenade
env = load("weapons/guns/MGLgrenade.lua")
env.def("FindShape", function() return 20 end)
env.def("GetShapeBody", function() return 21 end)
local touch = false
env.def("QueryClosestPoint", function() return touch end)
env.def("QueryRaycast", function() return false, 0 end)
env.def("GetPlayerEyeTransform", function() return env.Transform({50,1.7,0}) end)
env.server.init()
ticks(env, 30)
check(not env.calls.Explosion, "40 mm: flies")
touch = true
ticks(env, 2)
check(env.calls.Explosion == 1 and env.sent[1].fn == "client.mglSpall" and #env.sent == 1, "40 mm: one explosion, one call for the clients' shrapnel")
env.def("QueryRaycast", function() return true, 0.01 end)
local pieces = #env.spall
ticks(env, 1)
check(pieces >= 38 and pieces <= 114 and env.calls.MakeHole == pieces and #env.spall == 0, "40 mm: every piece makes its hole")
check(next(env.violations) == nil and not env.calls.DrawSprite, "40 mm: nothing of the client's on the server")
ticks(env, 700)
check(queued(env), "40 mm: the script goes")
env.side = "client"
env.def("QueryRaycast", function() return false, 0 end)
env.client.init()
env.client.mglSpall(0, 1, 0, 40)
env.client.tick(1/60)
check(env.calls.DrawSprite == 120 and next(env.violations) == nil, "40 mm: a client draws the shrapnel and changes nothing")
-- harm: a piece at the chest of player 2
env.side = "server"
env.PLAYERS[2] = { pos = {50,0,0}, health = 1 } env.ORDER = { 1, 2 }
env.PLAYERS[1].pos = {-50,0,0}
local hurt
env.def("SetPlayerHealth", function(h, p) hurt = { h, p } end)
env.def("GetPlayerEyeTransform", function(p) return env.Transform({env.PLAYERS[p].pos[1], 1.7, 0}) end)
env.HurtPlayers({ pos = {50,0.85,0.01}, vel = {0,0,12}, damage = { 0.1 } }, {50,0.85,0.21})
check(hurt and hurt[2] == 2 and hurt[1] < 1 and hurt[1] > 0.5, "40 mm: shrapnel hurts the player it meets")

-- MGL: six shots, then empty
env = MockEngine.load("weapons/guns/MGL.lua", { preload = MockEngine.includes("weapons/guns/MGL.lua") })
env.server.init()
check(env.calls.RegisterTool == 1, "MGL: registered on the server")
env.side = "client"
env.def("GetPlayerTool", function() return "gun-mgl" end)
env.def("GetPlayerCanUseTool", function() return true end)
env.def("IsHandleValid", function() return false end)
env.def("InputPressed", function(k) return k == "usetool" end)
env.def("InputDown", function() return false end)
env.def("QueryRaycast", function() return false, 0 end)
env.def("IsToolEnabled", function() return true end)
env.R["inventory.curprimary"] = 1
env.R["inventory.guns.1.item"] = "gun-mgl_MGL_mag0_Internal_6_6_40mm"
env.client.init()
for i = 1, 400 do env.T = i / 60 env.client.tick(1/60) end
local shots = 0
for _, m in ipairs(env.sent) do if m.fn == "server.gunSpawnCasing" then shots = shots + 1 end end
check(shots == 6 and env.R["inventory.guns.1.item"] == "gun-mgl_MGL_mag0_Internal_0_6_40mm", "MGL: six shots, counted in the inventory")
check(next(env.violations) == nil, "MGL: nothing of the server's on the client")
print("all script removal tests passed")
