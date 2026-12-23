#version 2
DL_LABEL = "BuildingGrassRemover"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../lib/DeleteLog.lua"
#include "script/include/player.lua"
-- (v2) server: removes grass inside buildings.
-- (2026-11-26) The trigger is kept (tagged vegDone) instead of deleted: the roadside decor is now each game's own
-- (world/generation/ClientDecor.lua), and every game clears its own decor inside it, also decor that arrives after
-- the building (v1 deleted the trigger in the same tick, so later decor stayed inside buildings). RemoveRoad deletes
-- the trigger with the building's area. Only server shapes here (handle > 0): the host's own decor is its client's.
-- Also fixed: table.remove inside pairs() skipped the shape after each removed one.
function server.tick()

	local triggers = FindTriggers("vegRemove",true)
	local grasses = nil
	for _,trigger in ipairs(triggers)do
		if not HasTag(trigger, "vegDone") then
			grasses = grasses or FindShapes("veg",true)
			for _,grass in ipairs(grasses)do
				if grass > 0 and IsHandleValid(grass) and IsShapeInTrigger(trigger,grass)then
					Delete(grass)
				end
			end
			SetTag(trigger, "vegDone")
		end
	end

end
