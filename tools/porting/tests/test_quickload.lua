-- Mock test for quick loads (lib/Settings.lua RestoreAfterQuickload) and the npc guns' sound files. Run from the repo
-- root with Lua 5.1:   lua5.1 tools/porting/tests/test_quickload.lua
-- A quick load gives a script its globals back as plain data: every table loses its metatable and, with it, the fields of
-- Settings / config. handleCommand("quickload") of each half that uses them has to make them again.
dofile("tools/porting/tests/mockengine.lua")

local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end print("ok  " .. msg) end
local function plain(v, seen)
	if type(v) ~= "table" then return v end
	seen = seen or {}
	if seen[v] then return seen[v] end
	local c = {} seen[v] = c
	for k, x in next, v do c[k] = plain(x, seen) end
	return c
end

local halves = {
	{ "game/LootOutline.lua", "client" }, { "game/ParkingSpot.lua", "server" }, { "game/ParkingSpot.lua", "client" },
	{ "game/ToolManager.lua", "server" }, { "player/inventory.lua", "server" }, { "player/inventory.lua", "client" },
	{ "player/HealthSystem/AdvancedHealthScript.lua", "client" }, { "ui/MainMenu/ingame_settings.lua", "client" },
	{ "vehicles/Fuel.lua", "server" }, { "vehicles/Fuel.lua", "client" }, { "vehicles/ShootFromCar.lua", "server" },
	{ "vehicles/ShootFromCar.lua", "client" }, { "vehicles/aircraft/AS350/script/Heli.lua", "server" },
	{ "vehicles/aircraft/AS350/script/Heli.lua", "client" }, { "weapons/Grenades.lua", "client" },
	{ "weapons/PlaceTool/PlaceTool.lua", "client" }, { "weapons/PlaceTool/HordePlaceTool.lua", "client" },
	{ "weapons/guns/Airstrike.lua", "server" }, { "weapons/guns/Airstrike.lua", "client" },
	{ "weapons/guns/RPG.lua", "client" }, { "weapons/guns/TT33.lua", "client" },
	{ "world/generation/GenerateRoad.lua", "server" }, { "world/generation/GenerateRoad.lua", "client" },
	{ "world/generation/RandomBuilding.lua", "server" }, { "world/generation/RandomVehicleEnemy.lua", "server" },
}
for _, h in ipairs(halves) do
	local env = MockEngine.load(h[1], { preload = MockEngine.includes(h[1]) })
	env.Init_Settings()
	env.Settings = plain(env.Settings)
	assert(env.Settings.keybinds.inventory.toggle_inv.values.k1 == nil, "the mock kept the metatable")
	env[h[2]].handleCommand("quicksave")
	assert(env.Settings.keybinds.inventory.toggle_inv.values.k1 == nil, "restored without a quick load")
	env[h[2]].handleCommand("quickload")
	check(env.Settings.keybinds.inventory.toggle_inv.values.k1 ~= nil, h[1] .. " " .. h[2] .. ": Settings are back")
end

for _, h in ipairs({ { "game/Gamerule.lua", "server" }, { "ui/ConfigMenu.lua", "server" },
	{ "world/daynight/script/daynight_main.lua", "server" }, { "npcs/GoreNPCs/scripts/goreai_main.lua", "server" },
	{ "npcs/GoreNPCs/scripts/goreai_main.lua", "client" } }) do
	local env = MockEngine.load(h[1], { preload = MockEngine.includes(h[1]) })
	env.def("HasKey", function() return false end) -- every key unset: the defaults
	env.init_config()
	env.config = plain(env.config)
	local npc = { id = 7, navigation = {} }
	if env.NPCs then env.NPCs[7] = npc end
	env[h[2]].handleCommand("quickload")
	check(env.config.daynight.runTime == true and env.config.goreai.isEnabled == true, h[1] .. " " .. h[2] .. ": config is back")
	if env.NPCs and h[2] == "server" then
		check(npc.navigation.timeout == 6 and env.FeetData.speed == 1, "npcs' navigation and FeetData are back")
	end
end

local main = "npcs/GoreNPCs/scripts/goreai_main.lua"
local env = MockEngine.load(main, { preload = MockEngine.includes(main) })
for _, list in ipairs({ env.GOREAI_GUN_SHOT, env.GOREAI_GUN_DIST }) do
	for gun, path in pairs(list) do
		local f = io.open((path:gsub("^MOD/", "")), "rb")
		check(f, gun .. ": " .. path .. " is there")
		f:close()
	end
end
print("all ok")
