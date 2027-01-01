-- Scripts that came with something spawned, deleted once all of it is gone. Every script that includes this has its own
-- list (each script is its own Lua instance) and calls TickSegmentScripts() from server.tick.
-- (2027-01-01) moved here from GenerateRoad.lua; RandomVehicle, RandomVehicleEnemy and RandomBuilding use it too: their
-- scripts stayed after the cleanup (the game's own fx.lua on every AVF tank, doors, crew). Scripts that know that they are
-- finished remove themselves earlier (lib/ScriptSelfDelete.lua).
--- (v2 perf 2026-11-07) Scripts that come with a road segment (vehicles, doors, shops, rotating props, ...) kept
--- running after RemoveRoad deleted the segment behind the players (scripts 106 → 219 in 5 km). Remember each
--- segment's scripts and world objects (from Spawn's result); once none of its bodies / shapes / vehicles / triggers
--- is left, delete its scripts. Works however the scripts are nested in the prefab xml.
SegmentGroups = {}
function RegisterSegmentScripts(entities, name)
	local group = { scripts = {}, anchors = {}, name = name }   -- name: crash breadcrumb (lib/DeleteLog.lua), 2026-11-20
	for _, e in ipairs(entities or {}) do
		local t = GetEntityType(e)
		if t == "script" then
			group.scripts[#group.scripts + 1] = e
		elseif t == "body" or t == "shape" or t == "vehicle" or t == "trigger" then
			group.anchors[#group.anchors + 1] = e
		end
	end
	if #group.scripts > 0 and #group.anchors > 0 then SegmentGroups[#SegmentGroups + 1] = group end
end

function TickSegmentScripts()
	if GetTime() < (SegmentGroupsNext or 0) then return end
	SegmentGroupsNext = GetTime() + 1
	for i = #SegmentGroups, 1, -1 do
		local group = SegmentGroups[i]
		local alive = false
		for _, a in ipairs(group.anchors) do
			if IsHandleValid(a) then alive = true break end
		end
		if not alive then
			if DeleteLogNote then -- (2026-11-20) crash breadcrumb: which segment's scripts go now
				DeleteLogNote("SEGSCRIPTS-" .. tostring(group.name or "?") .. "-" .. #group.scripts .. "-" .. tostring(group.scripts[1]))
			end
			for _, s in ipairs(group.scripts) do
				if IsHandleValid(s) then Delete(s) end
			end
			table.remove(SegmentGroups, i)
		end
	end
end
