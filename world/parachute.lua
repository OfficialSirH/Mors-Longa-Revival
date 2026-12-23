#version 2
DL_LABEL = "parachute"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../lib/DeleteLog.lua"
#include "script/include/player.lua"
-- (v2) server: supply-drop parachute drag; removed near the ground.
function server.init()
	chute = FindBody("chute")


end

-- (2026-12-10) the delete moved from server.update to here: a body deleted in server.update after any script
-- constrained it in that physics step leaves the engine a request on freed memory (Teardown-MCP quirks.md,
-- "Constrain* requests wait for the physics step"; the flying robot NPC constrains against the body under it)
function server.tick()
	if chute == 0 or not IsHandleValid(chute) then return end
	-- (v2) removed v1 leftover DebugPrint(height) (printed nil on screen every frame)
	if GetBodyTransform(chute).pos[2] < 7 or IsBodyBroken(chute) then
		Delete(chute)
		chute = 0
	end
end

function server.update(dt)
	if chute == 0 or not IsHandleValid(chute) then return end
	if HasTag(chute, "vehicle") then
		number = 500
	else
		number = 50
	end
		velocity = GetBodyVelocity(chute)
		bodyTrans = GetBodyTransform(chute)
		localVel = TransformToLocalVec(bodyTrans, velocity)
		ver_speed= -localVel[2]
	
	dragforce_ver = ver_speed * number
	ApplyBodyImpulse(chute,VecAdd(GetBodyCenterOfMass(chute),GetBodyTransform(chute).pos),TransformToParentVec(GetBodyTransform(chute), Vec(0,dragforce_ver,0)))
end

		

		



   
   
   