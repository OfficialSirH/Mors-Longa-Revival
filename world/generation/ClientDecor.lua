-- (2026-11-26, performance; user: "try out the client side decor") Roadside decor made by each player's own game.
-- Included by GenerateRoad.lua (both halves; the client half runs it).
--
-- Why: the decor (DecorParts.lua, ~3300 bush / rock pieces per road segment) was 90 % of the level's shapes (7700 of
-- 8555 measured at the start of a run) and purely visual (collide=false). As server entities every piece was sent
-- to every client and rebuilt there, scanned by RemoveRoad and moved by every world shift. Now the server only
-- publishes which segment's decor goes where (shared.decor, one entry per segment, written when the segment file
-- has spawned, as the decor followed the ground before) and each game spawns its own copy as client-side entities.
-- Measured (MCP bridge, 2026-11-26): a joined client's own static shapes sit in the world body and move with the
-- server's world-body move, so the world shift carries them along with no code here.
--
-- Per game:
--   * one decor chunk (~200 shapes) per frame, at the segment's transform relative to the world body;
--   * thinned with THIS player's "Foliage Density" option (ManageVegDeleting's rule; v1 used the host's);
--   * bushes inside a building's "vegRemove" trigger are deleted (BuildingGrassRemover.lua keeps the triggers now);
--   * a chunk is deleted once its far end is more than DECOR_DELETE_DIST behind the rearmost player (RemoveRoad's
--     rule for shapes, which does not see client-side entities).
-- The server prunes shared.decor entries far behind, so a late joiner only builds the decor still in play.

DECOR_DELETE_DIST = 250      -- RemoveRoad's deletionDist
DECOR_KEEP_DIST = 600        -- server: shared.decor entries this far behind the rearmost player are dropped
DECOR_CHECK_INTERVAL = 0.25  -- client: seconds between cleanup / trigger checks

-- ---- server --------------------------------------------------------------------------------------------------------

DecorSeq = 0

--- server: publish one segment's decor at transform t (world coordinates now)
function PublishDecor(segment, t)
	if not (DECOR_PARTS and DECOR_PARTS[segment]) then return end
	if DebugOff and DebugOff("decor") then return end -- (DEBUG crash bisect, SpawnSlot.lua)
	local wb = GetBodyTransform(GetWorldBody())
	local lt = TransformToLocalTransform(wb, t)
	DecorSeq = DecorSeq + 1
	local rear = DecorRearmostX()
	local list = {}
	for _, e in ipairs(shared.decor or {}) do
		if not rear or wb.pos[1] + e.x >= rear - DECOR_KEEP_DIST then list[#list + 1] = e end
	end
	list[#list + 1] = { id = DecorSeq, seg = segment, x = lt.pos[1], y = lt.pos[2], z = lt.pos[3],
		qx = lt.rot[1], qy = lt.rot[2], qz = lt.rot[3], qw = lt.rot[4] }
	shared.decor = list
	SetFloat("level.debug.spawned.decor", GetTime()) -- debug menu "spawn activity" readout
end

function DecorRearmostX()
	local x = nil
	for p in Players() do
		local px = GetPlayerTransform(p).pos[1]
		if x == nil or px < x then x = px end
	end
	return x
end

-- ---- client --------------------------------------------------------------------------------------------------------

CDDone = {}      -- shared.decor ids already queued
CDQueue = {}     -- { entry, xml } chunks waiting
CDChunks = {}    -- spawned chunks: { shapes = {...}, minX, maxX } (x relative to the world body)
CDTriggers = {}  -- vegRemove triggers already applied to the chunks spawned before them
CDNextCheck = 0

local function wbX() return GetBodyTransform(GetWorldBody()).pos[1] end

local function removeInTrigger(trigger, chunk)
	local kept = {}
	for _, s in ipairs(chunk.shapes) do
		if IsHandleValid(s) then
			if IsShapeInTrigger(trigger, s) then Delete(s) else kept[#kept + 1] = s end
		end
	end
	chunk.shapes = kept
end

local function spawnChunk(q)
	local e = q.e
	local wb = GetBodyTransform(GetWorldBody())
	local t = TransformToParentTransform(wb, Transform(Vec(e.x, e.y, e.z), Quat(e.qx, e.qy, e.qz, e.qw)))
	local rear = DecorRearmostX()
	if rear and t.pos[1] < rear - DECOR_DELETE_DIST - 400 then return end -- long behind (late join): skip
	local density = Settings and Settings.performance and Settings.performance.visual.foliage_percentage.value or 0.2
	local chunk = { shapes = {}, minX = math.huge, maxX = -math.huge }
	for _, h in ipairs(Spawn(q.xml, t, true) or {}) do
		if GetEntityType(h) == "shape" then
			-- this player's foliage setting thins it as before (GenerateRoad ManageVegDeleting)
			if HasTag(h, "veg") and math.random() < density / 2 then
				Delete(h)
			else
				chunk.shapes[#chunk.shapes + 1] = h
				local mn, mx = GetShapeBounds(h)
				if mn[1] - wb.pos[1] < chunk.minX then chunk.minX = mn[1] - wb.pos[1] end
				if mx[1] - wb.pos[1] > chunk.maxX then chunk.maxX = mx[1] - wb.pos[1] end
			end
		end
	end
	for tr in pairs(CDTriggers) do
		if IsHandleValid(tr) then removeInTrigger(tr, chunk) else CDTriggers[tr] = nil end
	end
	if #chunk.shapes > 0 then CDChunks[#CDChunks + 1] = chunk end
end

function ClientDecorTick()
	-- new segments' decor
	for _, e in ipairs(shared.decor or {}) do
		if not CDDone[e.id] then
			CDDone[e.id] = true
			for _, xml in ipairs((DECOR_PARTS or {})[e.seg] or {}) do CDQueue[#CDQueue + 1] = { e = e, xml = xml } end
		end
	end
	-- one chunk per frame
	if CDQueue[1] then spawnChunk(table.remove(CDQueue, 1)) end

	local now = GetTime()
	if now < CDNextCheck then return end
	CDNextCheck = now + DECOR_CHECK_INTERVAL
	local x0 = wbX()
	-- buildings that appeared since: their vegRemove trigger clears this game's decor inside
	for _, t in ipairs(FindTriggers("vegRemove", true)) do
		if not CDTriggers[t] then
			CDTriggers[t] = true
			local mn, mx = GetTriggerBounds(t)
			for _, c in ipairs(CDChunks) do
				if c.maxX + x0 >= mn[1] and c.minX + x0 <= mx[1] then removeInTrigger(t, c) end
			end
		end
	end
	-- chunks far behind the rearmost player go (two per check at most)
	local rear = DecorRearmostX()
	if not rear then return end
	local removed = 0
	for i = #CDChunks, 1, -1 do
		local c = CDChunks[i]
		if c.maxX + x0 < rear - DECOR_DELETE_DIST then
			for _, s in ipairs(c.shapes) do if IsHandleValid(s) then Delete(s) end end
			table.remove(CDChunks, i)
			removed = removed + 1
			if removed >= 2 then break end
		end
	end
end
