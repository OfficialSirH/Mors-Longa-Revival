#version 2
DL_LABEL = "fakegore"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../../lib/DeleteLog.lua"
#include "../../../lib/ScriptSelfDelete.lua"
#include "script/include/player.lua"
-- (v2) server: vehicle crew ragdoll (neck motor; full ragdoll spawned when a body part breaks).
LAYER_A = 1 -- Default
LAYER_B = 2
LAYER_C = 4
LAYER_D = 8
LAYER_E = 16
LAYER_F = 32
LAYER_G = 64
LAYER_H = 128
LAYER_ALL = 255

function server.init()
	TORSO = FindShape("TORSO")
	Neck = FindJoint("neck")
	if IsHandleValid(TORSO) then
		shapes = FindShapes("")
		for i=1,#shapes do
			SetShapeCollisionFilter(shapes[i], LAYER_H, LAYER_ALL-LAYER_H)
		end
	else
		removeEverything()
		done = true
		return
	end

	bodyparts = FindShapes("bodypart")
	delay = math.random(1,3)
end
function removeEverything()
	local shapes = FindShapes()
	for i=1,#shapes do
		Delete(shapes[i])
	end
	local joints = FindJoints()
	for i=1,#joints do
		Delete(joints[i])
	end
end
function server.tick()
		if done then ScriptSelfDeleteAfter(60) return end -- (2027-01-01) finished scripts stayed for the rest of the run
		
		
	
	
		if not done then
			delay = delay - .01
				if delay < 0 then 
					local neckturn = math.random(-90,90)
					local neckturnrate = math.random(1,5)
					SetJointMotorTarget(Neck, neckturn, neckturnrate)
					delay = math.random(1,7)
				end
			
		
	
		
		
		if not IsHandleValid(TORSO) then
			removeEverything()
			done = true
			return
			
		end
		
		for i=1,#bodyparts do
			if IsShapeBroken(bodyparts[i]) then
				deleteandspawn = true
				break
			end
		end

		if deleteandspawn then
			local cooltrans = GetShapeWorldTransform(TORSO)
			local ragdollname = GetTagValue(TORSO, "ragdollname")
			removeEverything()
			--DebugPrint("Ragdoll name: ".. ragdollname)
			Spawn("MOD/npcs/GoreRagdolls2/Sitters/" .. ragdollname .. ".xml", cooltrans)
			done = true
			--DebugPrint("MOD/npcs/GoreRagdolls2/Sitters/" .. ragdollname .. ".xml")
		end
	end
end	
