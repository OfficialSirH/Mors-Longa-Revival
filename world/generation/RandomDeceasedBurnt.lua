#version 2
DL_LABEL = "RandomDeceasedBurnt"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../lib/DeleteLog.lua"
#include "script/include/player.lua"
#include "SpawnSlot.lua"
SLOT_NAME = "burnt" -- (2026-11-27) this spawner's name for the slot's turns (SpawnSlot.lua)
-- (v2) server: spawns random corpses.
function server.init()
	differentdeceased = 3
	if GetBool('level.RND.deceased')then
		DebugWatch('RND deceased',"DUPLICATED!")
	else
		SetBool('level.RND.deceased',true)
	end
end
function server.tick()
	if SegmentLoading(SLOT_NAME) then return end -- (2026-11-14) a segment's parts are still spawning (GenerateRoad QueueDecor; SpawnSlot.lua)
	if DebugOff("burnt") then return end -- (DEBUG crash bisect)
	local Locations = FindLocations("RandomDeceasedBurnt",true)

	for i=1,#Locations do
		if not SpawnSlotFree(SLOT_NAME) then return end -- (2026-11-14) one spawn per frame (SpawnSlot.lua)
		local Location = Locations[i]

		local chance = 55
		if math.random(0,100) <= chance then
			local locTrans = MarkerTransform(Location)
			local LocRnd = 900
			local RotRnd = 180
			RandomizedPosition = Vec(locTrans.pos[1] + math.random(-LocRnd, LocRnd)/100, locTrans.pos[2] , locTrans.pos[3] + math.random(-LocRnd, LocRnd)/100)
			local rotX,rotY,rotZ = GetQuatEuler(locTrans.rot)
			RandomizedRotation = QuatEuler(rotX, rotY + math.random(-RotRnd, RotRnd), rotZ)

			SpawnRandomDeceased()
		end
		Delete(Location)
	end
end

function SpawnRandomDeceased()
	local whichone = math.random(1,differentdeceased)
	Spawn("MOD/prefabs/spawnables/deceased/DeceasedBurnt" .. whichone ..".xml", Transform(RandomizedPosition, RandomizedRotation))
	SetFloat("level.debug.spawned.burnt", GetTime()) TakeSpawnSlot(SLOT_NAME) -- (2026-11-14) readout; SpawnSlot.lua
	--Spawn("MOD/prefabs/Vehicle1.xml", Transform(locTrans.pos))
end