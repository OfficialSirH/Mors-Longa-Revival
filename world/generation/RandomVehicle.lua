#version 2
DL_LABEL = "RandomVehicle"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../lib/DeleteLog.lua"
#include "script/include/player.lua"
#include "SpawnSlot.lua"
#include "SpawnedScripts.lua"
SLOT_NAME = "vehicles" -- (2026-11-27) this spawner's name for the slot's turns (SpawnSlot.lua)
-- (v2) server: spawns random vehicles at generated road locations.
--[[
#include "../../lib/TDSU/tdsu.lua"
]]


local disable_spawning = "savegame.mod.procedural.disable.spawn_vehicles"



function server.init()

	DebugSpawnAll = false --##
	DebugSpawnGoodCondition = false


	differentVehicles={
		["S"]=14,
		["M"]=25,
		["wg"]=46,
		["wb"]=34,
		["f"]=44,
	}
	-- special 3 is not complete u retard

	chanceform = 4
	chanceforwg = 10
	chanceforwb = 18
	chanceforspecial = 20
	chanceforf = 100

	if GetBool('level.RND.vehicle')then
		DebugWatch('RND vehicle',"DUPLICATED!")
	else
		SetBool('level.RND.vehicle',true)
	end

end
function server.tick()
	TickSegmentScripts() -- (2027-01-01) scripts of vehicles that are gone (SpawnedScripts.lua)
	if SegmentLoading(SLOT_NAME) then return end -- (2026-11-14) a segment's parts are still spawning (GenerateRoad QueueDecor; SpawnSlot.lua)
	if DebugOff("vehicles") then return end -- (DEBUG crash bisect)

	if GetBool(disable_spawning) then
		return
	end

	local Locations = FindLocations("RandomVehicle",true)

	local multiplier = GetInt("level.difficultycoef")*5
	for i=1,#Locations do
		if not SpawnSlotFree(SLOT_NAME) then return end -- (2026-11-14) one spawn per frame (SpawnSlot.lua)
		local Location = Locations[i]

		local chance = tonumber(GetTagValue(Location, "Chance"))or 50
		chance=chance*2
		if DebugSpawnAll or (math.random(0,100) <= chance) then
			local Type = GetTagValue(Location, "Type")

			local locTrans = MarkerTransform(Location)
			local posRnd = tonumber(GetTagValue(Location, "Loc"))or 0
			local rotRnd = tonumber(GetTagValue(Location, "Rot"))or 0
			local rotation = tonumber(GetTagValue(Location, "rotation"))or 0
			local rndPos = VecAdd(locTrans.pos,Vec(randomFloat(-posRnd,posRnd), 0, randomFloat(-posRnd,posRnd)))
			local rndRot = QuatRotateQuat(locTrans.rot,QuatEuler(0, rotation + randomFloat(-rotRnd,rotRnd), 0))
			local RandomizedTransform=Transform(rndPos, rndRot)

			if DebugSpawnGoodCondition then
				SpawnRandomVehicle(Type,locTrans)
			else
				SpawnRandomVehicle(Type,RandomizedTransform)
			end

		end
		--RemoveTag(Location, "RandomVehicle")
		Delete(Location)
	end
end

function SpawnRandomVehicle(Type,t)
	if Type == "" then
		local generatetype = math.random(1,100)
		if generatetype <= chanceform then
			Type = "M"
		elseif DebugSpawnGoodCondition or generatetype <= chanceforwg then
			Type = "wg"
		elseif generatetype <= chanceforwb then
			Type = "wb"
		elseif generatetype <= chanceforspecial then
			Type = "S"
		elseif generatetype <= chanceforf then
			Type = "f"
		end
	end
	-- (DEBUG crash bisect 2026-11-27) level.debug.vehicle_types = comma list; every spawn picks one entry at random: a
	-- type (S, M, wg, wb, f; a random prefab of it) or one prefab ("M23"). Empty = the normal choice.
	local whichone
	local allow = GetString("level.debug.vehicle_types")
	if allow ~= "" then
		local list = {}
		for e in string.gmatch(allow, "[^,]+") do list[#list + 1] = e end
		local e = list[math.random(1, #list)]
		whichone = differentVehicles[e] and (e .. math.random(1, differentVehicles[e])) or e
	else
		whichone = Type..math.random(1,differentVehicles[Type])
	end
	while whichone == "S3" do whichone = "S"..math.random(1,differentVehicles["S"]) end -- (2027-01-01) S3 was never made
	local xml = "MOD/prefabs/spawnables/vehicles/Vehicle" .. whichone ..".xml"
	local spawnEntities = Spawn(xml, t)
	RegisterSegmentScripts(spawnEntities, "vehicle")
	SetString("level.debug.what.vehicle", xml)
	SetFloat("level.debug.spawned.vehicle", GetTime()) TakeSpawnSlot(SLOT_NAME) -- (2026-11-14) readout; SpawnSlot.lua

	-- Store spawn xml at vehicle handle number in registry.
	for _, e in ipairs(spawnEntities) do
		if GetEntityType(e) == "vehicle" then
			local entityBakedXMLPath = GetTagValue(e, "path")
			if entityBakedXMLPath~=""then
				if HasFile(entityBakedXMLPath)then
					SetString("level.spawnedVehicles." .. e, entityBakedXMLPath)
				else
					print("Vehicle path tag skill issue detacted in: "..xml)
					SetString("level.spawnedVehicles." .. e, xml)
					SetTag(e, "path", xml)
				end
			else
				--print("Vehicle path tag missing in: "..xml)
				SetString("level.spawnedVehicles." .. e, xml)
				SetTag(e, "path", xml)
			end
			break
		end
	end

	SetSpawnedEntityTags(spawnEntities)
end

function randomFloat(min,max)
	min = tonumber(min) or 0
	max = tonumber(max) or 1
	return math.random()*(max-min)+min
end

function SetSpawnedEntityTags(prefab)
    -- (DEBUG crash bisect 2026-11-27) level.debug.vehicle_nodelete: RemoveRoad's sweep leaves these spawns alone
    if prefab ~= nil and GetBool("level.debug.vehicle_nodelete") then
        for _, e in ipairs(prefab) do
            if GetEntityType(e) == "body" then
                for _, shape in ipairs(GetBodyShapes(e)) do SetTag(shape, "nodelete") end
            end
            SetTag(e, "nodelete")
        end
    end
    if prefab ~= nil then
        for _, e in ipairs(prefab) do

            if GetEntityType(e) == "body" then -- global body

                for _, shape in ipairs(GetBodyShapes(e)) do  -- All shapes of every body.
                    SetTag(shape, "procgen_delete")
                end

                if e ~= GetWorldBody() then
                    SetTag(e, "procgen_delete")
                end

            else

                SetTag(e, "procgen_delete") -- Everything else gets the tag.

            end

        end
    end
end