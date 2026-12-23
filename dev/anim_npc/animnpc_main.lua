#version 2
#include "script/include/player.lua"
#include "script/player_locomotion.lua"
#include "outfit_parts.lua"

-- (2026-11-28) DEV: animated NPCs (Alashyan Forces soldiers animated like players) with gore-AI-like behaviour, to see
-- them in a real fight and to compare their cost with the physical gore NPCs. One manager script for all of them,
-- spawned by the debug menu (ui/ConfigMenu.lua perf test "anim10"); NPCs are requested with locations tagged
-- animnpc_spawn (one NPC each, then the location is deleted). "delete animated NPCs (dev)" sets level.animnpc.clear.
--
-- Server, per NPC:
--   brain    sight (5x / s), target = nearest visible living player, last seen position; walks (game path planner)
--            to get within 8-30 m, strafes while in range, backs off under 6 m
--   gun      bursts with the mod's NPC gun numbers, bullets fly (300 m/s, raycast per tick) and hurt players through
--            their hitbox triggers like gore NPC bullets (goreai_combat.lua)
--   hitbody  an invisible copy of the character (anim_npc_alashyan_hit.xml) animated with the same player animation
--            code, so the mod's bullets hit the NPC's real shape: holes, and per-part damage through the keys the
--            guns write for gore NPCs (level.goreai.body_damage_player.<body>)
--   wounds   each limb has its own health: a lost limb falls off (a loose copy of its outfit pieces), the NPC bleeds
--            out (health drains) and keeps fighting: one arm left -> pistol in that hand, a leg lost -> lies on the
--            ground and shoots from there; head lost, both arms lost or health 0 -> dies
--   death    the gore NPC's own ragdoll (anim_npc_corpse.xml, no AI) posed like the NPC, lost limbs left out
--   state    shared.animnpc[id] = { pos, vel, yaw, pitch, recoil, weapon, prone, lost, alive } for the clients
-- Client: each game spawns its own visible copy (anim_npc_alashyan.xml) per NPC and animates it every frame from the
--   shared state (the server copy measured choppy on a joined client: 42 of 92 frames without movement). Its shapes
--   are taken out of every query (collision filter 0): on the host the server's rays hit them otherwise (measured).
-- The player animation library asks about "player <id>": every NPC has a fake player id (FAKE0 + id) and the Get*
-- functions it calls are answered for those ids (shims below).

VISUAL = "MOD/dev/anim_npc/anim_npc_alashyan.xml"
HITBODY = "MOD/dev/anim_npc/anim_npc_alashyan_hit.xml"
CORPSE = "MOD/dev/anim_npc/anim_npc_corpse.xml"
FAKE0 = 9100
EYE_HEIGHT = 1.7
SIGHT_RANGE = 80
BULLET_SPEED = 300
KICK_BACK, KICK_UP = 0.12, 6
MAX_CORPSES, MAX_LIMBS = 12, 40

-- Limbs: outfit pieces (OUTFIT_PARTS keys), health, bleeding (health per second once lost), stump bone, and the
-- corpse ragdoll's body tag per piece (prefabs/assets/ragdoll components)
LIMBS = {
	head  = { pieces = { "head", "helmet" }, hp = 35, bleed = 0, stump = "neck" },
	-- bleed: about 30-40 s from a limb loss to death with nothing else hitting (first try 2.5 / 3: ~15 s, too quick)
	arm_l = { pieces = { "uarm_l", "larm_l" }, hp = 45, bleed = 1.2, stump = "arm_upper_l" },
	arm_r = { pieces = { "uarm_r", "larm_r" }, hp = 45, bleed = 1.2, stump = "arm_upper_r" },
	leg_l = { pieces = { "leg_l", "foot_l" }, hp = 55, bleed = 1.5, stump = "leg_upper_l" },
	leg_r = { pieces = { "leg_r", "foot_r" }, hp = 55, bleed = 1.5, stump = "leg_upper_r" },
}
LIMB_OF_BONE = {
	head = "head", neck = "head",
	shoulder_l = "arm_l", arm_upper_l = "arm_l", arm_lower_l = "arm_l", hand_l = "arm_l",
	shoulder_r = "arm_r", arm_upper_r = "arm_r", arm_lower_r = "arm_r", hand_r = "arm_r",
	leg_upper_l = "leg_l", leg_lower_l = "leg_l", foot_l = "leg_l", toes_l = "leg_l",
	leg_upper_r = "leg_r", leg_lower_r = "leg_r", foot_r = "leg_r", toes_r = "leg_r",
}
CORPSE_TAG = { head = "Head", helmet = "Head", uarm_l = "LARM", larm_l = "LLARM", uarm_r = "RARM", larm_r = "RRARM",
	leg_l = "LLEG", foot_l = "LLLEG", leg_r = "RLEG", foot_r = "RRLEG" }

-- Guns: the game's own tool prefabs and third-person poses (data/prefab/tool/*.xml tp_action / tp_action_rh / _lh /
-- muzzle), numbers from the mod's NPC gun barrels (prefabs: gun=ak damage=7 firerate=0.2 magsize=30;
-- gun=makarov damage=11 firerate=0.3 magsize=7). damage = gore NPC "pdamage" (player health 1.0 = 100).
-- pistol_l: the pistol in the left hand (right arm lost), the right-hand pose mirrored.
WEAPONS = {
	rifle = {
		prefab = "tool/rifle.xml",
		inEye = Transform(Vec(0.2, -0.4, -0.15), QuatEuler(0, 0, 5)),
		rh = Transform(Vec(0.0, 0.05, -0.1), QuatEuler(0, 90, 0)),
		lh = Transform(Vec(-0.05, 0.075, -0.35), QuatEuler(-45, 30, -30)),
		muzzle = Vec(-0.025, 0.175, -1.125),
		damage = 7, gap = 0.2, mag = 30, reload = 2.5, burst = { 3, 7 }, pause = { 0.6, 1.6 }, spread = 0.025,
		sound = "MOD/assets/snd/ak.ogg", dist = "MOD/assets/snd/akdist.ogg",
	},
	pistol = {
		prefab = "tool/gun.xml",
		inEye = Transform(Vec(0.35, -0.25, -0.475), QuatEuler(0, 0, 5)),
		rh = Transform(Vec(-0.015, 0.045, -0.067), QuatEuler(0, 90, 0)),
		muzzle = Vec(-0.025, 0.15, -0.475),
		damage = 11, gap = 0.45, mag = 7, reload = 2.0, burst = { 1, 3 }, pause = { 0.5, 1.2 }, spread = 0.045,
		sound = "MOD/assets/snd/makarov.ogg", dist = "MOD/assets/snd/makarovdist.ogg",
	},
}
WEAPONS.pistol_l = {}
for k, v in pairs(WEAPONS.pistol) do WEAPONS.pistol_l[k] = v end
WEAPONS.pistol_l.inEye = Transform(Vec(-0.35, -0.25, -0.475), QuatEuler(0, 0, -5))
WEAPONS.pistol_l.rh = nil
WEAPONS.pistol_l.lh = Transform(Vec(0.015, 0.045, -0.067), QuatEuler(0, -90, 0))

------------------------------------------------------------------------------------------------------------------------
-- Shared by both halves: what the player animation library is told about an NPC ("view" = server NPC or client copy)
------------------------------------------------------------------------------------------------------------------------

VIEWS = {}   -- [fake player id] = view table (each half fills its own)

local function rand(a, b) return a + math.random() * (b - a) end

-- Lying on the ground (a leg lost): the whole character is tipped forward 90 degrees (its up axis along the facing
-- direction, front down), feet at pos. The library's "look up / down" spine bend then lifts the chest off the
-- ground, and the gun is held at the eye of the lying body.
local function proneRot(v) return QuatRotateQuat(QuatEuler(0, v.yaw, 0), QuatEuler(-90, 0, 0)) end

function ViewBodyTransform(v, withPitch)
	if v.prone then
		if withPitch then return Transform(VecCopy(v.pos), QuatEuler(v.pitch, v.yaw, 0)) end
		return Transform(VecAdd(v.pos, Vec(0, 0.12, 0)), proneRot(v))
	end
	return Transform(VecCopy(v.pos), QuatEuler(withPitch and v.pitch or 0, v.yaw, 0))
end

function ViewEye(v)
	if v.prone then
		local fwd = TransformToParentVec(Transform(Vec(), QuatEuler(0, v.yaw, 0)), Vec(0, 0, -1))
		return VecAdd(VecAdd(v.pos, VecScale(fwd, 1.45)), Vec(0, 0.5, 0))
	end
	return VecAdd(v.pos, Vec(0, EYE_HEIGHT, 0))
end

function ViewToolTransform(v)
	local w = WEAPONS[v.weapon] or WEAPONS.rifle
	local eye = Transform(ViewEye(v), QuatEuler(v.pitch, v.yaw, 0))
	local t = TransformToParentTransform(eye, w.inEye)
	if v.recoil > 0 then
		local k = math.pow(v.recoil, 6)
		t = TransformToParentTransform(t, Transform(Vec(0, 0.02 * k, KICK_BACK * k), QuatEuler(KICK_UP * k, 0, 0)))
	end
	return t
end

local function shim(name, fn)
	local realFn = _G[name]
	_G[name] = function(p, ...)
		local v = VIEWS[p]
		if v then return fn(v, ...) end
		return realFn(p, ...)
	end
end
local realGetPlayerParam = GetPlayerParam
function GetPlayerParam(name, p, ...)
	if VIEWS[p] then
		if name == "CollisionMask" then return 255 end
		return false
	end
	return realGetPlayerParam(name, p, ...)
end

shim("GetPlayerTransform", function(v) return ViewBodyTransform(v, false) end)
shim("GetPlayerTransformWithPitch", function(v) return ViewBodyTransform(v, true) end)
shim("GetPlayerUp", function(v)
	if v.prone then return TransformToParentVec(Transform(Vec(), proneRot(v)), Vec(0, 1, 0)) end
	return Vec(0, 1, 0)
end)
shim("GetPlayerVelocity", function(v) return VecCopy(v.vel) end)
shim("GetPlayerVehicle", function(v) return 0 end)
shim("GetPlayerRig", function(v) return 0 end)
shim("GetPlayerRigWorldTransform", function(v) return nil end)
shim("GetPlayerGrabBody", function(v) return 0 end)
shim("GetPlayerGrabPoint", function(v) return Vec(0, 0, 0) end)
shim("GetPlayerCrouch", function(v) return v.crouch or 0 end)
shim("IsPlayerJumping", function(v) return false end)
shim("GetPlayerToolRecoil", function(v) return v.recoil end)
shim("GetToolBody", function(v) return v.toolBody or 0 end)
shim("GetToolHandPoseWorldTransform", function(v)
	local w = WEAPONS[v.weapon] or WEAPONS.rifle
	local t = ViewToolTransform(v)
	local rh = w.rh and TransformToParentTransform(t, w.rh) or nil
	local lh = w.lh and TransformToParentTransform(t, w.lh) or nil
	return rh, lh
end)

-- The library's ground / ceiling / wall queries must not hit the NPC's own bodies: while it runs for an NPC, every
-- query first rejects that NPC's bodies (query filters reset after each query).
-- Every NPC's breakable hit bodies are left out too (HITLIST, refreshed each tick in both halves): they are ordinary
-- static bodies, and two NPCs side by side kept stepping onto each other's (measured: both at 208 m height).
local queryReject = nil
HITLIST = {}
local function rejectOwn()
	if queryReject then
		for i = 1, #queryReject do QueryRejectBody(queryReject[i]) end
		for i = 1, #HITLIST do QueryRejectBody(HITLIST[i]) end
	end
end
for _, name in ipairs({ "QueryRaycast", "QueryClosestPoint" }) do
	local fn = _G[name]
	_G[name] = function(...) rejectOwn() return fn(...) end
end

function AnimateView(v, dt)
	queryReject = v.bodies
	locomotion_frame_tick(v.loco, dt)
	locomotion_tick(v.loco, dt)
	queryReject = nil
end

-- Outfit shapes as one list: parts in PART_ORDER, each part's shapes in its XML order. Built the same way from the
-- visible copy (prefab spawn order) and the server's breakable hit shapes (spawned per part), so index i is the same
-- piece with the same voxel grid in both (bullet holes are copied by index, see carving below).
PART_ORDER = { "torso", "vest", "head", "helmet", "uarm_l", "larm_l", "uarm_r", "larm_r", "leg_l", "foot_l", "leg_r", "foot_r" }
function groupOutfit(byPart)
	local list = {}
	for _, part in ipairs(PART_ORDER) do
		for _, sh in ipairs(byPart[part] or {}) do list[#list + 1] = sh end
	end
	return list
end

local function spawnCharacter(file, v)
	local ents = Spawn(file, ViewBodyTransform(v, false), false, false)
	v.animator, v.bodies, v.boneBody, v.entities = 0, {}, {}, ents
	-- outfit shapes per part in spawn order (= the part's XML order); see groupOutfit
	local byPart = {}
	for _, e in ipairs(ents) do
		local t = GetEntityType(e)
		if t == "shape" and HasTag(e, "animpart") then
			local part = GetTagValue(e, "animpart")
			byPart[part] = byPart[part] or {}
			byPart[part][#byPart[part] + 1] = e
		end
		if t == "animator" then v.animator = e end
		if t == "body" then
			v.bodies[#v.bodies + 1] = e
			if HasTag(e, "bone") then v.boneBody[GetTagValue(e, "bone")] = e end
		end
	end
	v.outfit = groupOutfit(byPart)
	if v.animator ~= 0 then
		v.loco = Locomotion(v.animator, v.fake)
		locomotion_init(v.loco)
	end
end

-- The hit copy's prefab shapes do not break: MakeHole removed nothing from them (any radius, tags removed at run time,
-- even moved onto another body), while the same pieces spawned on their own (severed limbs) and the gore ragdoll do.
-- A shape spawned as part of the character prefab (skeleton / animator) stays unbreakable (all measured). So the server
-- spawns a fresh breakable copy of the outfit: one invisible body per bone carrying that bone's parts (OUTFIT_PARTS xml),
-- moved onto its bone after every animation step (followBones). Second try attached the fresh shapes to the bone bodies
-- themselves: they broke, but were drawn despite their invisible tag (user's screenshot, NPCs looked doubled / broken;
-- deleting them fixed it, while an invisible box moved onto an ordinary body stayed hidden: measured).
local function breakableOutfit(v)
	local perBone, byPart = {}, {}
	for _, part in ipairs(PART_ORDER) do
		local def = OUTFIT_PARTS[part]
		perBone[def.bone] = perBone[def.bone] or {}
		table.insert(perBone[def.bone], part)
	end
	v.follow = {}
	for bone, parts in pairs(perBone) do
		local boneBody = v.boneBody[bone]
		if boneBody then
			local xml = '<body dynamic="false" tags="nomerge bodypart animnpc_hit bone=' .. bone .. '">'
			for _, part in ipairs(parts) do
				local def = OUTFIT_PARTS[part]
				local x, y, z = GetQuatEuler(def.t.rot)
				xml = xml .. string.format('<group pos="%.4f %.4f %.4f" rot="%.3f %.3f %.3f">', def.t.pos[1], def.t.pos[2], def.t.pos[3], x, y, z)
					.. string.gsub(def.xml, 'tags="', 'tags="invisible') .. '</group>'
			end
			xml = xml .. '</body>'
			local hb
			for _, e in ipairs(Spawn(xml, GetBodyTransform(boneBody), true)) do
				local t = GetEntityType(e)
				if t == "body" then hb = e end
				-- pieces without a part name (the eyes keep their own tags) are not in the visible copy's list: they go
				if t == "shape" then
					if HasTag(e, "animpart") then
						local part = GetTagValue(e, "animpart")
						byPart[part] = byPart[part] or {}
						table.insert(byPart[part], e)
					else
						Delete(e)
					end
				end
			end
			if hb then
				v.follow[#v.follow + 1] = { body = hb, bone = boneBody }
				v.bodies[#v.bodies + 1] = hb
				v.entities[#v.entities + 1] = hb
			end
		end
	end
	-- the prefab's own outfit shapes go
	for _, sh in ipairs(v.outfit) do if IsHandleValid(sh) then Delete(sh) end end
	v.outfit = groupOutfit(byPart)
end

-- the breakable hit bodies onto their bones (after each animation step)
local function followBones(v)
	for _, f in ipairs(v.follow or {}) do
		if IsHandleValid(f.body) then SetBodyTransform(f.body, GetBodyTransform(f.bone)) end
	end
end

-- delete a character's outfit shapes of these pieces (both halves: server hit copy / client visible copy)
local function deletePieces(v, pieces)
	local set = {}
	for _, p in ipairs(pieces) do set[p] = true end
	for _, b in ipairs(v.bodies) do
		if IsHandleValid(b) then
			for _, s in ipairs(GetBodyShapes(b)) do
				if HasTag(s, "animpart") and set[GetTagValue(s, "animpart")] then Delete(s) end
			end
		end
	end
end

-- Bullet holes. The mod's guns make holes in the server's invisible hit copy (MakeHole is server-only); each game's
-- visible copy is its own local entity. The server keeps, per outfit shape, the set of its solid voxels as positions
-- on the bone (voxel centres in the bone body's frame); when a shape loses voxels it sends the removed positions of
-- that part to every game, which empties the voxels of its own pieces of that part at those spots (SetBrush material 0
-- + DrawShapeBox works from a client script on a client-spawned shape, also one tagged unbreakable: measured).
-- Positions, not grid indices: the same overlapping torso pieces came out with different voxel grids on the host
-- (4x 62 voxels 5x2x7) than on the server and a joined client (5 / 10 / 31 / 62), measured.
local function voxelSet(sh)
	local set, lt = {}, GetShapeLocalTransform(sh)
	local x, y, z, sc = GetShapeSize(sh)
	for k = 0, z - 1 do
		for j = 0, y - 1 do
			for i = 0, x - 1 do
				local _, _, _, _, _, entry = GetShapeMaterialAtIndex(sh, i, j, k)
				if entry and entry ~= 0 then
					local p = TransformToParentPoint(lt, Vec((i + 0.5) * sc, (j + 0.5) * sc, (k + 0.5) * sc))
					set[string.format("%.3f,%.3f,%.3f", p[1], p[2], p[3])] = true
				end
			end
		end
	end
	return set
end

-- empty the voxels of shape sh (on its bone body) at these bone-frame positions
local function carveAt(sh, points)
	local lt = GetShapeLocalTransform(sh)
	local x, y, z, sc = GetShapeSize(sh)
	SetBrush("cube", 1, 0)
	local n = 0
	for _, p in ipairs(points) do
		local lp = TransformToLocalPoint(lt, p)
		local i, j, k = math.floor(lp[1] / sc), math.floor(lp[2] / sc), math.floor(lp[3] / sc)
		if i >= 0 and j >= 0 and k >= 0 and i < x and j < y and k < z then
			DrawShapeBox(sh, i, j, k, i, j, k)
			n = n + 1
		end
	end
	return n
end

local function lostList(s)
	local t = {}
	for limb in string.gmatch(s or "", "[%w_]+") do t[#t + 1] = limb end
	return t
end

------------------------------------------------------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------------------------------------------------------

NPCS = {}      -- [id] = npc
NEXT_ID = 1
BULLETS = {}
CORPSES, SEVERED = {}, {}
-- DEV readout level.animnpc.stats (once a second): NPC states, shots and what bullets hit
STATS = { t = 0, shots = 0, player = 0, world = 0, npc = 0, expired = 0, hits = 0 }

function server.init()
	SetBool("level.animnpc.manager", true, true)
	shared.animnpc = {}
	for name, w in pairs(WEAPONS) do
		w.snd = LoadSound(w.sound)
		w.sndDist = LoadSound(w.dist)
	end
end

local function rejectNpc(n)
	for i = 1, #n.bodies do QueryRejectBody(n.bodies[i]) end
	for i = 1, #HITLIST do QueryRejectBody(HITLIST[i]) end
end

local function groundY(n, pos)
	QueryRequire("physical static")
	rejectNpc(n)
	local hit, dist = QueryRaycast(VecAdd(pos, Vec(0, 1.2, 0)), Vec(0, -1, 0), 4)
	if hit then return pos[2] + 1.2 - dist end
	return pos[2]
end

local function serverSpawn(t)
	local id = NEXT_ID
	NEXT_ID = NEXT_ID + 1
	local fwd = TransformToParentVec(t, Vec(0, 0, -1))
	local n = {
		id = id, fake = FAKE0 + id, pos = VecCopy(t.pos), vel = Vec(0, 0, 0),
		yaw = math.deg(math.atan2(-fwd[1], -fwd[3])), pitch = 0, recoil = 0, crouch = 0, weapon = "rifle",
		prone = false, hp = 100, alive = true, lost = {}, limbDmg = {}, bleed = 0,
		sightTimer = math.random() * 0.2, target = nil, seen = false, lastSeen = nil, lastSeenTime = -100,
		strafeDir = 1, strafeTimer = 0,
		planner = CreatePathPlanner(), path = nil, pathIdx = 1, pathTimer = 0,
		mag = WEAPONS.rifle.mag, burstLeft = 0, shotTimer = rand(0.5, 1.5), reloadTimer = 0,
		dmgTick = id % 3,
	}
	spawnCharacter(HITBODY, n)
	breakableOutfit(n)
	n.toolBody = n.bodies[1] or 0   -- the library only checks for a held tool (non-zero); the server has no visible gun
	for _, b in ipairs(n.bodies) do SetTag(b, "gore_id", "anim" .. id) end
	n.voxels, n.vsets = {}, {}
	for i, sh in ipairs(n.outfit) do
		n.voxels[i] = GetShapeVoxelCount(sh)
		n.vsets[i] = voxelSet(sh)
	end
	n.pos[2] = groundY(n, n.pos)
	VIEWS[n.fake] = n
	NPCS[id] = n
	shared.animnpc[id] = { pos = VecCopy(n.pos), vel = Vec(0, 0, 0), yaw = n.yaw, pitch = 0, recoil = 0, crouch = 0,
		weapon = n.weapon, prone = false, lost = "", alive = true }
end

-- sight: nearest living player this NPC can see (eye to the player's chest, own bodies and vehicles ignored)
local function updateSight(n)
	local eye = ViewEye(n)
	local best, bestD = nil, SIGHT_RANGE
	for p in Players() do
		if GetPlayerHealth(p) > 0 then
			local aim = VecAdd(GetPlayerTransform(p).pos, Vec(0, 1.3, 0))
			local d = VecLength(VecSub(aim, eye))
			if d < bestD then
				rejectNpc(n)
				local veh = GetPlayerVehicle(p)
				if veh ~= 0 then QueryRejectVehicle(veh) end
				local hit = QueryRaycast(eye, VecNormalize(VecSub(aim, eye)), d - 0.5, 0, true)
				if not hit then best, bestD = p, d end
			end
		end
	end
	n.seen = best ~= nil
	if best then
		n.target = best
		n.lastSeen = GetPlayerTransform(best).pos
		n.lastSeenTime = GetTime()
	end
end

local function requestPath(n, goal)
	n.pathTimer = 1.5
	rejectNpc(n)
	PathPlannerQuery(n.planner, n.pos, goal, 120, 2.0)
	n.pathPending = true
end

local function readPath(n)
	if not n.pathPending then return end
	local s = GetPathState(n.planner)
	if s == "busy" or s == "idle" then return end
	n.pathPending = false
	local len = GetPathLength(n.planner)
	local pts = {}
	local d = 0
	while d < len do
		pts[#pts + 1] = GetPathPoint(d, n.planner)
		d = d + 1.0
	end
	if len > 0 then pts[#pts + 1] = GetPathPoint(len, n.planner) end
	n.path, n.pathIdx = pts, 1
end

-- direction to walk along the current path (nil: none / reached)
local function pathDir(n)
	local pts = n.path
	if not pts then return nil end
	while n.pathIdx <= #pts do
		local to = VecSub(pts[n.pathIdx], n.pos) to[2] = 0
		if VecLength(to) > 0.7 then return VecNormalize(to) end
		n.pathIdx = n.pathIdx + 1
	end
	n.path = nil
	return nil
end

local function fire(n)
	local w = WEAPONS[n.weapon]
	local tool = ViewToolTransform(n)
	local muzzle = TransformToParentPoint(tool, w.muzzle)
	local aim = VecAdd(GetPlayerTransform(n.target).pos, Vec(0, rand(0.9, 1.6), 0))
	local dir = VecNormalize(VecSub(aim, muzzle))
	local spread = w.spread * (n.bleed > 0 and 1.5 or 1)
	dir = VecNormalize(VecAdd(dir, Vec(rand(-1, 1) * spread, rand(-1, 1) * spread, rand(-1, 1) * spread)))
	BULLETS[#BULLETS + 1] = { pos = muzzle, dir = dir, life = 1.0, damage = w.damage, owner = n }
	PlaySound(w.snd, muzzle, 1.0)
	for p in Players() do
		local cam = GetPlayerCameraTransform(p).pos
		local d = VecLength(VecSub(cam, muzzle))
		if d > 40 then PlaySound(w.sndDist, cam, math.min(1, d / 120)) end
	end
	ClientCall(0, "client.animnpcShot", n.id, muzzle[1], muzzle[2], muzzle[3], dir[1], dir[2], dir[3])
	n.recoil = 1
	n.mag = n.mag - 1
	STATS.shots = STATS.shots + 1
end

local function updateGun(n, dt)
	local w = WEAPONS[n.weapon]
	if n.reloadTimer > 0 then
		n.reloadTimer = n.reloadTimer - dt
		if n.reloadTimer <= 0 then n.mag = w.mag end
		return
	end
	n.shotTimer = n.shotTimer - dt
	if not (n.seen and n.target) then return end
	-- aim settled on the target?
	local to = VecSub(GetPlayerTransform(n.target).pos, n.pos)
	local want = math.deg(math.atan2(-to[1], -to[3]))
	if math.abs((want - n.yaw + 540) % 360 - 180) > 12 then return end
	if n.shotTimer > 0 then return end
	if n.burstLeft <= 0 then n.burstLeft = math.random(w.burst[1], w.burst[2]) end
	fire(n)
	n.burstLeft = n.burstLeft - 1
	if n.mag <= 0 then
		n.reloadTimer, n.burstLeft = w.reload, 0
	elseif n.burstLeft > 0 then
		n.shotTimer = w.gap
	else
		n.shotTimer = rand(w.pause[1], w.pause[2])
	end
end

local function hitboxesOf(p)
	local list = {}
	for _, t in ipairs(FindTriggers("hitbox", true)) do
		local owner = HasTag(t, "hitbox_player") and tonumber(GetTagValue(t, "hitbox_player")) or 1
		if owner == p then list[#list + 1] = t end
	end
	return list
end

local function segmentHitsBox(a, b, mi, ma)
	-- slab test, segment a -> b against the box mi..ma
	local t0, t1 = 0, 1
	for i = 1, 3 do
		local d = b[i] - a[i]
		if math.abs(d) < 1e-6 then
			if a[i] < mi[i] or a[i] > ma[i] then return false end
		else
			local u0, u1 = (mi[i] - a[i]) / d, (ma[i] - a[i]) / d
			if u0 > u1 then u0, u1 = u1, u0 end
			t0, t1 = math.max(t0, u0), math.min(t1, u1)
			if t0 > t1 then return false end
		end
	end
	return true
end

local function updateBullets(dt)
	local keep = {}
	for _, b in ipairs(BULLETS) do
		local step = BULLET_SPEED * dt
		local nextPos = VecAdd(b.pos, VecScale(b.dir, step))
		local done = false
		-- players first (their hitbox triggers, like gore NPC bullets)
		for p in Players() do
			if not done and GetPlayerHealth(p) > 0 then
				local pp = GetPlayerTransform(p).pos
				if VecLength(VecSub(VecLerp(b.pos, nextPos, 0.5), pp)) < step + 3 then
					local hb = hitboxesOf(p)
					for _, t in ipairs(hb) do
						local mi, ma = GetTriggerBounds(t)
						if not done and segmentHitsBox(b.pos, nextPos, mi, ma) then
							if GetBool("level.healthScriptSpawned") then
								SetTag(t, "QueriedDamage", b.damage)
							else
								SetPlayerHealth(GetPlayerHealth(p) - b.damage / 100, p)
							end
							done = true
							STATS.player = STATS.player + 1
						end
					end
				end
			end
		end
		if not done then
			if b.owner.bodies then rejectNpc(b.owner) end
			local hit, dist, normal, shape = QueryRaycast(b.pos, b.dir, step)
			if hit then
				local hp = VecAdd(b.pos, VecScale(b.dir, dist))
				local body = GetShapeBody(shape)
				if HasTag(body, "animnpc_hit") then
					-- NPC hits NPC: the key a gore NPC bullet would write
					local key = "level.goreai.body_damage_npc." .. body
					SetFloat(key, GetFloat(key) + b.damage * 0.3)
					STATS.npc = STATS.npc + 1
				else
					STATS.world = STATS.world + 1
				end
				MakeHole(hp, 0.08, 0.04, 0.02)
				ClientCall(0, "client.animnpcImpact", hp[1], hp[2], hp[3], normal[1], normal[2], normal[3])
				done = true
			end
		end
		b.life = b.life - dt
		if not done and b.life > 0 then
			b.pos = nextPos
			keep[#keep + 1] = b
		elseif not done then
			STATS.expired = STATS.expired + 1
		end
	end
	BULLETS = keep
end

local function partWorldTransform(n, part)
	local def = OUTFIT_PARTS[part]
	local b = n.boneBody[def.bone]
	return TransformToParentTransform(GetBodyTransform(b), def.t)
end

local function capList(list, max)
	while #list > max do
		for _, e in ipairs(table.remove(list, 1)) do if IsHandleValid(e) then Delete(e) end end
	end
end

-- the held gun falls: a real (server) copy of the gun where the NPC held it, so every player sees the same gun fall
-- (each game's own visible gun is just deleted). First try made each game's local gun dynamic: it stayed hanging in
-- the air where the NPC had been (user's screenshot). The tool prefabs' vox has no mass (measured: GetBodyMass 0, the
-- engine keeps a massless body static even with SetBodyDynamic), so the dropped copy is the same vox plus an
-- invisible metal box that gives it weight and collision (sizes from the vox bounds, measured).
local DROP_XML = {
	rifle = '<body dynamic="true" tags="animnpc_dropped"><vox texture="12 0.75" blendtexture="3 0.25" file="tool/rifle.vox" scale="0.5"/>'
		.. '<voxbox pos="-0.05 -0.05 -0.95" size="1 2 10" material="metal" tags="invisible"/></body>',
	pistol = '<body dynamic="true" tags="animnpc_dropped"><vox texture="12 0.65" blendtexture="3 0.05" file="tool/gun.vox" scale="0.45"/>'
		.. '<voxbox pos="-0.05 -0.05 -0.4" size="1 2 4" material="metal" tags="invisible"/></body>',
}
DROP_XML.pistol_l = DROP_XML.pistol
local function dropGun(n)
	local ents = Spawn(DROP_XML[n.weapon], ViewToolTransform(n), true)
	for _, e in ipairs(ents) do
		if GetEntityType(e) == "body" then
			SetBodyActive(e, true)
			SetBodyVelocity(e, VecAdd(VecScale(n.vel, 0.5), Vec(rand(-0.5, 0.5), 0.5, rand(-0.5, 0.5))))
		end
	end
	SEVERED[#SEVERED + 1] = ents
	capList(SEVERED, MAX_LIMBS)
end

local function setWeapon(n)
	local armL, armR = not n.lost.arm_l, not n.lost.arm_r
	local w = (armL and armR) and "rifle" or (armR and "pistol" or "pistol_l")
	if w ~= n.weapon then
		dropGun(n)
		n.weapon = w
		n.mag, n.reloadTimer, n.burstLeft = WEAPONS[w].mag, 1.5, 0   -- drawing the pistol
	end
end

local function eulerString(q)
	local x, y, z = GetQuatEuler(q)
	return string.format("%.3f %.3f %.3f", x, y, z)
end

-- a limb comes off: hit copy shapes deleted, a loose copy falls, clients told, the NPC bleeds and adapts
local function loseLimb(n, limb)
	if n.lost[limb] then return end
	n.lost[limb] = true
	local def = LIMBS[limb]
	local away = VecNormalize(VecSub(GetBodyTransform(n.boneBody[def.stump]).pos, VecAdd(n.pos, Vec(0, 1.1, 0))))
	-- the limb's pieces (upper + lower arm, thigh + shin with boot) as ONE body in their current pose: two bodies
	-- overlapping where the pieces meet pushed each other around
	local base = partWorldTransform(n, def.pieces[1])
	local xml = '<body dynamic="true" tags="animnpc_severed bodypart">' .. OUTFIT_PARTS[def.pieces[1]].xml
	for i = 2, #def.pieces do
		local rel = TransformToLocalTransform(base, partWorldTransform(n, def.pieces[i]))
		xml = xml .. string.format('<group pos="%.4f %.4f %.4f" rot="%s">', rel.pos[1], rel.pos[2], rel.pos[3], eulerString(rel.rot))
			.. OUTFIT_PARTS[def.pieces[i]].xml .. '</group>'
	end
	xml = xml .. '</body>'
	local severed = Spawn(xml, base, true)
	for _, e in ipairs(severed) do
		if GetEntityType(e) == "body" then
			SetBodyVelocity(e, VecAdd(VecScale(away, rand(1, 3)), Vec(0, rand(0.5, 2), 0)))
		end
	end
	SEVERED[#SEVERED + 1] = severed
	capList(SEVERED, MAX_LIMBS)
	deletePieces(n, def.pieces)
	n.bleed = n.bleed + def.bleed
	if limb == "head" or (n.lost.arm_l and n.lost.arm_r) then
		n.hp = 0
	else
		setWeapon(n)
		if limb == "leg_l" or limb == "leg_r" then n.prone, n.vel, n.path = true, Vec(0, 0, 0), nil end
	end
	local names = {}
	for k in pairs(n.lost) do names[#names + 1] = k end
	shared.animnpc[n.id].lost = table.concat(names, " ")
	local sp = GetBodyTransform(n.boneBody[def.stump]).pos
	ClientCall(0, "client.animnpcBlood", sp[1], sp[2], sp[3], 40)
end

-- damage the mod's guns recorded on this NPC's bodies (same keys as gore NPCs; read every 3rd tick)
local function readDamage(n)
	local total = 0
	for _, b in ipairs(n.bodies) do
		local kp = "level.goreai.body_damage_player." .. b
		local kn = "level.goreai.body_damage_npc." .. b
		local d = GetFloat(kp) * 2 + GetFloat(kn)
		if d > 0 then
			SetFloat(kp, 0)
			SetFloat(kn, 0)
			local limb = LIMB_OF_BONE[GetTagValue(b, "bone")]
			if limb == "head" then d = d * 3 end
			total = total + d
			STATS.hits = STATS.hits + 1
			if limb and not n.lost[limb] then
				n.limbDmg[limb] = (n.limbDmg[limb] or 0) + d
				if n.limbDmg[limb] >= LIMBS[limb].hp then loseLimb(n, limb) end
			end
		end
	end
	if total > 0 then n.hp = n.hp - total end
end

-- the corpse: the gore NPC ragdoll in its own rest pose, placed and turned like the NPC's torso (standing or lying),
-- lost limbs left out. Its joints are hinges with limits (shoulder -120..10, elbow 0..110, hip -90..30, ...): putting
-- each body where the animated pose had it (first try) broke those limits (arms twisted round the rifle) and the
-- solver kept yanking the parts (user's screenshot: the corpse never settled).
local function spawnCorpse(n)
	-- rest pose: the torso body sits at (0, 0.8, 0) in the prefab, unrotated
	local torsoT = partWorldTransform(n, "torso")
	local at = TransformToParentTransform(torsoT, Transform(Vec(0, -0.8, 0)))
	at.pos = VecAdd(at.pos, Vec(0, 0.05, 0))
	local ents = Spawn(CORPSE, at, true)
	local byTag, torso, extras = {}, nil, {}
	for _, e in ipairs(ents) do
		if GetEntityType(e) == "body" then
			if HasTag(e, "animnpc_corpse_extra") then
				extras[#extras + 1] = e
			else
				local found = false
				for _, tag in pairs(CORPSE_TAG) do
					if HasTag(e, tag) then byTag[tag] = e found = true end
				end
				-- the torso is the untagged body without the jaw shape (the jaw is untagged too: taking it lost the vest)
				if not found then
					local jaw = false
					for _, sh in ipairs(GetBodyShapes(e)) do if HasTag(sh, "jaw") then jaw = true end end
					if not jaw then torso = e end
				end
			end
			SetTag(e, "animnpc_corpse")
		end
	end
	for _, e in ipairs(ents) do
		if GetEntityType(e) == "body" then SetBodyVelocity(e, VecScale(n.vel, 0.5)) end
	end
	-- vest / helmet into the torso / head (as goreai_initializer.lua merge_extra_shapes), already in rest pose
	for _, e in ipairs(extras) do
		local into = GetTagValue(e, "animnpc_corpse_extra") == "torso" and torso or byTag.Head
		if into and IsHandleValid(into) then
			local bt = GetBodyTransform(into)
			for _, s in ipairs(GetBodyShapes(e)) do
				SetShapeBody(s, into, TransformToLocalTransform(bt, GetShapeWorldTransform(s)))
			end
			Delete(e)
		end
	end
	-- no collisions between the ragdoll's own parts (world collision stays), as goreai_initializer.lua does: without
	-- it the overlapping parts kept pushing each other and the corpse twitched for good (measured: 11 bodies active,
	-- up to 11 m/s, 30 s after death)
	for _, e in ipairs(ents) do
		if GetEntityType(e) == "body" and IsHandleValid(e) then
			for _, sh in ipairs(GetBodyShapes(e)) do SetShapeCollisionFilter(sh, 4, 255 - 4) end
		end
	end
	-- lost limbs: their ragdoll bodies go
	for limb in pairs(n.lost) do
		for _, piece in ipairs(LIMBS[limb].pieces) do
			local b = byTag[CORPSE_TAG[piece]]
			if b and IsHandleValid(b) then
				for _, s in ipairs(GetBodyShapes(b)) do Delete(s) end
				Delete(b)
			end
		end
	end
	CORPSES[#CORPSES + 1] = ents
	capList(CORPSES, MAX_CORPSES)
end

local function remove(n, corpse)
	n.alive = false
	if corpse then
		spawnCorpse(n)
		dropGun(n)
	end
	ClientCall(0, "client.animnpcDied", n.id, corpse and 1 or 0)
	for _, e in ipairs(n.entities) do if IsHandleValid(e) then Delete(e) end end
	DeletePathPlanner(n.planner)
	VIEWS[n.fake] = nil
	NPCS[n.id] = nil
	shared.animnpc[n.id] = nil
end

-- outfit shapes of the hit copy that lost voxels since the last check: the removed positions go to every game
local function sendHoles(n)
	local byPart = {}
	for i, sh in ipairs(n.outfit) do
		if IsHandleValid(sh) then
			local c = GetShapeVoxelCount(sh)
			if c < (n.voxels[i] or 0) then
				n.voxels[i] = c
				local now = voxelSet(sh)
				local part = GetTagValue(sh, "animpart")
				byPart[part] = byPart[part] or {}
				for key in pairs(n.vsets[i]) do
					if not now[key] then byPart[part][#byPart[part] + 1] = key end
				end
				n.vsets[i] = now
			end
		end
	end
	for part, keys in pairs(byPart) do
		if #keys > 0 then
			ClientCall(0, "client.animnpcCarve", n.id, part, table.concat(keys, ";"))
			STATS.carves = (STATS.carves or 0) + #keys
		end
	end
end

local function updateNpc(n, dt)
	-- sight
	n.sightTimer = n.sightTimer - dt
	if n.sightTimer <= 0 then
		n.sightTimer = 0.2
		updateSight(n)
	end
	-- movement goal (lying: no walking, only turning)
	local move = Vec(0, 0, 0)
	local speed = 0
	local tpos = n.target and GetPlayerTransform(n.target).pos or nil
	local dist = tpos and VecLength(VecSub(tpos, n.pos)) or 999
	if n.prone then
		-- nothing: stays where it fell
	elseif n.seen and tpos then
		if dist < 6 then
			move, speed = VecNormalize(VecSub(n.pos, tpos)), 2.0
		elseif dist > 30 then
			n.pathTimer = n.pathTimer - dt
			if n.pathTimer <= 0 then requestPath(n, tpos) end
			move, speed = pathDir(n) or VecNormalize(VecSub(tpos, n.pos)), 3.0
		else
			n.strafeTimer = n.strafeTimer - dt
			if n.strafeTimer <= 0 then
				n.strafeTimer = rand(1.5, 4)
				n.strafeDir = math.random() < 0.3 and 0 or (math.random() < 0.5 and -1 or 1)
			end
			local to = VecNormalize(VecSub(tpos, n.pos))
			move, speed = Vec(to[3] * n.strafeDir, 0, -to[1] * n.strafeDir), 1.6
		end
	elseif n.lastSeen and GetTime() - n.lastSeenTime < 30 then
		-- go where the target was last seen
		n.pathTimer = n.pathTimer - dt
		if n.pathTimer <= 0 and VecLength(VecSub(n.lastSeen, n.pos)) > 2.5 then requestPath(n, n.lastSeen) end
		local d = pathDir(n)
		if d then move, speed = d, 3.5 end
	end
	if n.bleed > 0 then speed = speed * 0.6 end
	readPath(n)
	move[2] = 0
	if VecLength(move) > 0.01 and speed > 0 then
		move = VecNormalize(move)
		-- don't walk into walls: probe ahead at knee height
		rejectNpc(n)
		QueryRequire("physical")
		local blocked = QueryRaycast(VecAdd(n.pos, Vec(0, 0.6, 0)), move, 0.6, 0.2)
		if blocked then speed = 0 end
	end
	local targetVel = VecScale(move, speed)
	n.vel = VecLerp(n.vel, targetVel, math.min(1, dt * 6))
	n.pos = VecAdd(n.pos, VecScale(n.vel, dt))
	local gy = groundY(n, n.pos)
	n.pos[2] = n.pos[2] + (gy - n.pos[2]) * math.min(1, dt * 15)
	-- face: the target while seen, else the walking direction
	local face = nil
	if n.seen and tpos then
		local dir = VecSub(VecAdd(tpos, Vec(0, 1.3, 0)), ViewEye(n))
		face = dir
		local pitch = math.deg(math.atan2(dir[2], math.sqrt(dir[1] * dir[1] + dir[3] * dir[3])))
		n.pitch = n.pitch + (pitch - n.pitch) * math.min(1, dt * 6)
	elseif VecLength(n.vel) > 0.3 then
		face = n.vel
		n.pitch = n.pitch * (1 - math.min(1, dt * 3))
	end
	if face then
		local yaw = math.deg(math.atan2(-face[1], -face[3]))
		n.yaw = n.yaw + ((yaw - n.yaw + 540) % 360 - 180) * math.min(1, dt * (n.prone and 1.5 or 5))
	end
	-- gun
	updateGun(n, dt)
	n.recoil = math.max(0, n.recoil - dt * 8)
	-- damage, bleeding
	n.dmgTick = (n.dmgTick + 1) % 3
	if n.dmgTick == 0 then
		readDamage(n)
		if n.alive then sendHoles(n) end
	end
	if n.bleed > 0 then n.hp = n.hp - n.bleed * dt end
	if n.hp <= 0 then remove(n, true) return end
	-- the invisible hit copy follows the same animation
	if n.loco then AnimateView(n, dt) end
	followBones(n)
	-- state for the clients
	local s = shared.animnpc[n.id]
	s.pos, s.vel, s.yaw, s.pitch, s.recoil = VecCopy(n.pos), VecCopy(n.vel), n.yaw, n.pitch, n.recoil
	s.weapon, s.prone, s.bleed = n.weapon, n.prone, n.bleed > 0
end

-- DEV readout: per outfit shape "part:voxels:size" of one NPC (level.debug.animnpc_voxdump = its id); the server
-- writes level.animnpc.voxs (hit copy), each game level.animnpc.voxc (its visible copy) to compare hole copying
function outfitDump(v)
	local t = {}
	for i, sh in ipairs(v.outfit) do
		if IsHandleValid(sh) then
			local x, y, z = GetShapeSize(sh)
			t[#t + 1] = string.format("%d%s:%d:%dx%dx%d", i, GetTagValue(sh, "animpart"), GetShapeVoxelCount(sh), x, y, z)
		else
			t[#t + 1] = i .. "gone"
		end
	end
	return table.concat(t, " ")
end

function server.tick(dt)
	HITLIST = FindBodies("animnpc_hit", true)
	local dumpId = GetInt("level.debug.animnpc_voxdump")
	if dumpId > 0 and NPCS[dumpId] then SetString("level.animnpc.voxs", outfitDump(NPCS[dumpId])) end
	if GetBool("level.animnpc.clear") then
		SetBool("level.animnpc.clear", false)
		for _, n in pairs(NPCS) do remove(n, false) end
		for _, list in ipairs(CORPSES) do for _, e in ipairs(list) do if IsHandleValid(e) then Delete(e) end end end
		for _, list in ipairs(SEVERED) do for _, e in ipairs(list) do if IsHandleValid(e) then Delete(e) end end end
		CORPSES, SEVERED = {}, {}
	end
	-- spawn requests
	for _, l in ipairs(FindLocations("animnpc_spawn", true)) do
		serverSpawn(GetLocationTransform(l))
		Delete(l)
	end
	for _, n in pairs(NPCS) do updateNpc(n, dt) end
	updateBullets(dt)
	-- readout
	local S = STATS
	S.t = S.t + dt
	if S.t >= 1 then
		local count, seeing, wounded, prone, hpList = 0, 0, 0, 0, {}
		for _, n in pairs(NPCS) do
			count = count + 1
			if n.seen then seeing = seeing + 1 end
			if n.bleed > 0 then wounded = wounded + 1 end
			if n.prone then prone = prone + 1 end
			hpList[#hpList + 1] = string.format("%d:%.0f%s", n.id, n.hp, next(n.lost) and ("-" .. shared.animnpc[n.id].lost) or "")
		end
		SetString("level.animnpc.stats", string.format("%d NPCs, %d see a player, %d bleeding, %d prone | %d shots: %d hit players, %d world, %d NPCs, %d expired | %d hits taken, %d voxels carved | %d corpses | hp %s",
			count, seeing, wounded, prone, S.shots, S.player, S.world, S.npc, S.expired, S.hits, S.carves or 0, #CORPSES, table.concat(hpList, " ")), true)
		SetInt("level.animnpc.count", count, true)
		STATS = { t = 0, shots = 0, player = 0, world = 0, npc = 0, expired = 0, hits = 0 }
	end
end

------------------------------------------------------------------------------------------------------------------------
-- Client: one visible copy per NPC, animated every frame from the shared state
------------------------------------------------------------------------------------------------------------------------

CL = {}   -- [id] = client copy
TRACERS = {}

-- out of every query: the server's rays (on the host) and this game's own rays must not hit the visible copy
local function noQueries(entities)
	for _, e in ipairs(entities) do
		if GetEntityType(e) == "shape" then SetShapeCollisionFilter(e, 0, 0) end
	end
end

local function spawnGun(c)
	c.gun = {}
	c.toolBody = nil
	for _, e in ipairs(Spawn(WEAPONS[c.weapon].prefab, ViewToolTransform(c), true)) do
		if GetEntityType(e) == "body" then c.toolBody = e end
		c.gun[#c.gun + 1] = e
	end
	noQueries(c.gun)
end

-- this game's visible gun goes (the falling gun is the server's own copy, animnpc dropGun)
local function removeGun(c)
	for _, e in ipairs(c.gun or {}) do if IsHandleValid(e) then Delete(e) end end
	c.gun, c.toolBody = {}, nil
end

local function clientSpawn(id, s)
	local c = { id = id, fake = FAKE0 + id, pos = VecCopy(s.pos), vel = Vec(0, 0, 0), yaw = s.yaw, pitch = s.pitch,
		recoil = 0, crouch = 0, weapon = s.weapon, prone = s.prone, lostDone = {}, dripT = 0 }
	spawnCharacter(VISUAL, c)
	noQueries(c.entities)
	spawnGun(c)
	VIEWS[c.fake] = c
	CL[id] = c
end

local function clientRemove(id, corpse)
	local c = CL[id]
	for _, e in ipairs(c.entities) do if IsHandleValid(e) then Delete(e) end end
	for _, e in ipairs(c.gun or {}) do if IsHandleValid(e) then Delete(e) end end
	VIEWS[c.fake] = nil
	CL[id] = nil
end

local function blood(p, count)
	ParticleReset()
	ParticleColor(0.45, 0.02, 0.02, 0.25, 0.0, 0.0)
	ParticleRadius(0.03, 0.06)
	ParticleGravity(-10)
	ParticleSticky(0.5)
	ParticleCollide(1)
	for i = 1, count do
		SpawnParticle(p, Vec(rand(-1.5, 1.5), rand(0, 2), rand(-1.5, 1.5)), rand(1, 3))
	end
end

function client.postUpdate(dt)
	local all = shared.animnpc or {}
	for id, s in pairs(all) do
		if s.alive and not CL[id] then clientSpawn(id, s) end
	end
	for id, c in pairs(CL) do
		local s = all[id]
		if not s or not s.alive then
			clientRemove(id, false)
		else
			local k = math.min(1, dt * 12)
			c.pos = VecLerp(c.pos, s.pos, k)
			c.vel = VecLerp(c.vel, s.vel, k)
			c.yaw = c.yaw + ((s.yaw - c.yaw + 540) % 360 - 180) * k
			c.pitch = c.pitch + (s.pitch - c.pitch) * k
			c.recoil, c.prone = s.recoil, s.prone
			-- lost limbs: their pieces go from this copy
			for _, limb in ipairs(lostList(s.lost)) do
				if not c.lostDone[limb] and LIMBS[limb] then
					c.lostDone[limb] = true
					deletePieces(c, LIMBS[limb].pieces)
				end
			end
			-- weapon change (arm lost): the rifle drops (server copy), the pistol comes out
			if s.weapon ~= c.weapon then
				removeGun(c)
				c.weapon = s.weapon
				spawnGun(c)
			end
			if c.toolBody then SetBodyTransform(c.toolBody, ViewToolTransform(c)) end
			if c.loco then AnimateView(c, dt) end
			-- bleeding stumps drip
			if s.bleed then
				c.dripT = c.dripT - dt
				if c.dripT <= 0 then
					c.dripT = 0.08
					for limb in pairs(c.lostDone) do
						local b = c.boneBody[LIMBS[limb].stump]
						if b then blood(GetBodyTransform(b).pos, 2) end
					end
				end
			end
		end
	end
end

function client.animnpcDied(id, corpse)
	if CL[id] then clientRemove(id, corpse == 1) end
end

function client.animnpcCarve(id, part, list)
	local c = CL[id]
	if not c then return end
	local points = {}
	for x, y, z in string.gmatch(list, "([-%d.]+),([-%d.]+),([-%d.]+)") do
		points[#points + 1] = Vec(tonumber(x), tonumber(y), tonumber(z))
	end
	for _, sh in ipairs(c.outfit) do
		if IsHandleValid(sh) and GetTagValue(sh, "animpart") == part then carveAt(sh, points) end
	end
end

function client.animnpcBlood(x, y, z, count)
	blood(Vec(x, y, z), count)
end

function client.animnpcShot(id, x, y, z, dx, dy, dz)
	local p = Vec(x, y, z)
	TRACERS[#TRACERS + 1] = { a = p, b = VecAdd(p, VecScale(Vec(dx, dy, dz), 25)), t = 0.06 }
	PointLight(p, 1, 0.7, 0.4, 2)
	ParticleReset()
	ParticleColor(0.6, 0.6, 0.6)
	ParticleRadius(0.05, 0.2)
	ParticleAlpha(0.4, 0)
	SpawnParticle(p, Vec(dx * 2, dy * 2 + 0.5, dz * 2), 0.6)
end

function client.animnpcImpact(x, y, z, nx, ny, nz)
	local p = Vec(x, y, z)
	ParticleReset()
	ParticleColor(0.5, 0.45, 0.4)
	ParticleRadius(0.03, 0.15)
	ParticleAlpha(0.8, 0)
	ParticleGravity(-4)
	for i = 1, 4 do
		SpawnParticle(p, VecAdd(VecScale(Vec(nx, ny, nz), 2), Vec(math.random() - 0.5, math.random(), math.random() - 0.5)), 0.8)
	end
end

function client.tick(dt)
	HITLIST = FindBodies("animnpc_hit", true)
	local dumpId = GetInt("level.debug.animnpc_voxdump")
	if dumpId > 0 and CL[dumpId] then SetString("level.animnpc.voxc", outfitDump(CL[dumpId])) end
	local keep = {}
	for _, t in ipairs(TRACERS) do
		DrawLine(t.a, t.b, 1, 0.85, 0.5, 0.9)
		t.t = t.t - dt
		if t.t > 0 then keep[#keep + 1] = t end
	end
	TRACERS = keep
end
