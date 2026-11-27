-- (2026-11-14, performance) One spawn per frame across the generation spawners (RandomBuilding, RandomEnemy,
-- RandomLoot, RandomVehicle, RandomRoadSign, RandomDeceasedBurnt). When a segment's pieces are all in, every
-- spawner used to handle all of its markers in the same frame (debug readout: vehicle, road sign, decor, loot
-- within 0.1 s). A spawner checks SpawnSlotFree() before each marker and stops for this frame when another spawn
-- happened; TakeSpawnSlot() after spawning. level.frame is GenerateRoad's frame counter (server.tick); without it
-- (levels without road generation) the slot is always free.
-- (2026-11-17) level.spawn.gap (option "Segment Loading Pace", GenerateRoad.lua SpawnGap): the slot is free again
-- only that many frames after the last spawn (1 = the next frame, as before).
-- (2026-11-27, user: "Fix both") Turns: with a name, a spawner says it is waiting (level.spawn.want.<name> = this
-- frame) and gets the free slot only if no other spawner that waited this or the previous frame was served longer
-- ago (level.spawn.served.<name>). Before, the script order decided: during fast travel the slot is free only in
-- short gaps (level.segment.loading), RandomVehicle runs first and took them all; from minute 1 to 8 of a 20 km run
-- no roadblock, building, loot, enemy or sign spawned, then everything at once when the travel stopped (STATUS).
SPAWNERS = { "vehicles", "buildings", "burnt", "loot", "signs", "enemies" }

-- level.spawn.want.<name>: the frame a spawner was last refused (0 = not waiting). Set on a refusal, cleared when it
-- gets the slot, kept fresh by SegmentLoading() while it waits out a segment. A wait counts only while the spawner
-- still has markers of its own (SPAWNER_TAGS): in-game 2026-11-27 a spawner refused once whose markers then went
-- (rolled, or swept by the cleanup) stayed "waiting" for good and blocked every spawner served after it (8 km run:
-- almost nothing spawned until the travel stopped). A wait older than WANT_STALE frames never counts.
WANT_STALE = 300
SPAWNER_TAGS = {
	vehicles = { "RandomVehicle" }, buildings = { "RandomRoadblock", "RandomBuilding" }, burnt = { "RandomDeceasedBurnt" },
	loot = { "RandomLoot" }, signs = { "RandomRoadSign" }, enemies = { "RandomRagdoll" },
}

function HasMarkers(name)
	for _, tag in ipairs(SPAWNER_TAGS[name] or {}) do
		if #FindLocations(tag, true) > 0 then return true end
	end
	return false
end

function SpawnSlotFree(name)
	local frame = GetInt("level.frame")
	if frame == 0 then return true end
	local gap = math.max(1, GetInt("level.spawn.gap"))
	local free = frame - GetInt("level.spawn.slot") >= gap
	if free and name then
		local mine = GetInt("level.spawn.served." .. name)
		for _, other in ipairs(SPAWNERS) do
			local w = GetInt("level.spawn.want." .. other)
			if other ~= name and w > 0 and w >= frame - WANT_STALE and GetInt("level.spawn.served." .. other) < mine then
				if HasMarkers(other) then
					free = false
					break
				end
				SetInt("level.spawn.want." .. other, 0) -- nothing left to wait for
			end
		end
	end
	if name then SetInt("level.spawn.want." .. name, free and 0 or frame) end
	return free
end

--- The spawners' "a segment is still spawning" check: true = wait. A spawner that is waiting for its turn stays
--- waiting meanwhile (its refusal frame is kept fresh), as long as it still has markers.
function SegmentLoading(name)
	if not GetBool("level.segment.loading") then return false end
	if name and GetInt("level.spawn.want." .. name) > 0 then
		SetInt("level.spawn.want." .. name, HasMarkers(name) and GetInt("level.frame") or 0)
	end
	return true
end

function TakeSpawnSlot(name)
	local frame = GetInt("level.frame")
	SetInt("level.spawn.slot", frame)
	if name then SetInt("level.spawn.served." .. name, frame) end
end

-- (2026-11-27) Spawn markers (locations) stay where they were spawned: a world shift moves bodies and triggers, but
-- no location, also not one inside a body (measured: a location in a static / dynamic body kept its x while the
-- body was moved 200 m; there is no SetLocationTransform). A marker still waiting at a shift then sits 200 m ahead
-- of its segment, on the spot where the next segment of the same layout puts its own marker (stacked roadblocks,
-- user screenshot 2026-11-27). GenerateRoad's shift adds its distance to the tag ml_shift of every waiting marker;
-- the spawners read MarkerTransform() instead of GetLocationTransform(). The shift is along -x.
MARKER_TAGS = { "RandomRoadblock", "RandomBuilding", "RandomDeceasedBurnt", "RandomRagdoll", "RandomLoot",
	"RandomRoadSign", "RandomVehicle", "RandomVehicleEnemy", "RandomLore", "RandomSupplyDrop", "RandomBoss" }

function ShiftMarkers(dist)
	local n = 0
	for _, tag in ipairs(MARKER_TAGS) do
		for _, l in ipairs(FindLocations(tag, true)) do
			if l > 0 then
				SetTag(l, "ml_shift", tostring((tonumber(GetTagValue(l, "ml_shift")) or 0) + dist))
				n = n + 1
			end
		end
	end
	return n
end

function MarkerTransform(loc)
	local t = GetLocationTransform(loc)
	local s = tonumber(GetTagValue(loc, "ml_shift"))
	if s then t.pos = Vec(t.pos[1] - s, t.pos[2], t.pos[3]) end
	return t
end

-- (2026-11-26, DEBUG crash bisect; off unless set) level.debug.off = comma list of spawner categories to switch
-- off: vehicles, loot, signs, burnt, events, enemies, buildings, roadblocks, decor. Settable from outside (the
-- debug menu's savegame.mod.procedural.disable.* keys are per mod).
function DebugOff(name)
	local list = GetString("level.debug.off")
	return list ~= "" and string.find("," .. list .. ",", "," .. name .. ",", 1, true) ~= nil
end
