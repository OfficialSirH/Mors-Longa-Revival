#version 2
#include "script/include/player.lua"
#include "script/player_locomotion.lua"

-- (2026-11-28) DEV PROTOTYPE, not part of the release (dev/ is left out).
-- An NPC animated the way the game animates players: the game's own character prefab and its own animation library
-- (data/script/player_locomotion.lua, which playerbody.lua runs for every player in client.postUpdate). That library
-- asks the engine about "player <index>" (position, velocity, pitch, held tool, hand poses); this script answers those
-- questions for a fake player id with the NPC's values, so walking, strafing, turning, looking up / down, holding a
-- rifle with both hands and the recoil kick all come from the player code itself.
--
-- Server half: the NPC's state (walks back and forth over 8 m, always faces and aims at the nearest player, fires
--   harmless bursts: recoil only, no bullets, no damage). Kept in `shared`, which every client reads.
-- Client half: each game spawns its own copy of the character and the rifle (local entities, like player models) and
--   animates it every frame. Nothing per bone crosses the network.
-- Not in the prototype: damage, death / ragdoll, shooting, pathfinding.
-- Outfit: the script parameter "character" names the character prefab (anim_npc_alashyan.xml = the game's skeleton
--   dressed in the Alashyan Forces ragdoll outfit, built by make_outfit.py; spawn anim_npc_alashyan_test.xml).

NPC_ID = 9001                                   -- fake player id the library is told about
CHARACTER = GetStringParam("character", "player/player_sven_lagom.xml") -- default: the game's player character
EYE_HEIGHT = 1.7
WALK_SPEED = 2.2                                -- m/s (a player walks ~ 4-7)
PATROL = 8                                      -- m between the two turning points

-- The built-in rifle's third-person placement (data/prefab/tool/rifle.xml): tool relative to the eye ("tp_action"),
-- hands relative to the tool body ("tp_action_rh" / "tp_action_lh"), and the run pose for the left hand.
TOOL_IN_EYE = Transform(Vec(0.2, -0.4, -0.15), QuatEuler(0, 0, 5))
HAND_R = Transform(Vec(0.0, 0.05, -0.1), QuatEuler(0, 90, 0))
KICK_BACK, KICK_UP = 0.12, 6   -- rifle recoil kick (m back along the barrel, deg up) at full recoil
HAND_L = Transform(Vec(-0.05, 0.075, -0.35), QuatEuler(-45, 30, -30))

------------------------------------------------------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------------------------------------------------------

function server.init()
	local origin = Transform(Vec(0, 0, 0))
	for _, l in ipairs(FindLocations("animnpc_origin", true)) do
		if not HasTag(l, "animnpc_used") then
			origin = GetLocationTransform(l)
			SetTag(l, "animnpc_used")
		end
	end
	local fwd = TransformToParentVec(origin, Vec(0, 0, -1))
	fwd[2] = 0
	fwd = VecLength(fwd) > 0.01 and VecNormalize(fwd) or Vec(0, 0, -1)
	npcA = VecCopy(origin.pos)
	npcB = VecAdd(origin.pos, VecScale(Vec(fwd[3], 0, -fwd[1]), PATROL)) -- sideways: a strafe while aiming
	npcPos = VecCopy(npcA)
	npcGoal = 2
	npcWait = 1
	npcYaw, npcPitch = 0, 0
	burstLeft, burstGap, recoil = 0, 2, 0
	shared.npc = { pos = VecCopy(npcPos), vel = Vec(0, 0, 0), yaw = 0, pitch = 0, recoil = 0 }
end

local function nearestPlayer(pos)
	local best, bestD = nil, 60
	for p in Players() do
		if GetPlayerHealth(p) > 0 then
			local d = VecLength(VecSub(GetPlayerTransform(p).pos, pos))
			if d < bestD then best, bestD = p, d end
		end
	end
	return best
end

local function groundY(pos)
	QueryRequire("physical static")
	local hit, dist = QueryRaycast(VecAdd(pos, Vec(0, 1.5, 0)), Vec(0, -1, 0), 4)
	if hit then return pos[2] + 1.5 - dist end
	return pos[2]
end

function server.tick(dt)
	if not npcPos then return end
	-- walk A <-> B, pause at each end
	local vel = Vec(0, 0, 0)
	if npcWait > 0 then
		npcWait = npcWait - dt
	else
		local goal = npcGoal == 2 and npcB or npcA
		local to = VecSub(goal, npcPos) to[2] = 0
		local d = VecLength(to)
		if d < 0.1 then
			npcGoal = 3 - npcGoal
			npcWait = 2.5
		else
			vel = VecScale(VecNormalize(to), WALK_SPEED)
			npcPos = VecAdd(npcPos, VecScale(vel, dt))
		end
	end
	npcPos[2] = groundY(npcPos)

	-- face and aim at the nearest player (like a player turning the mouse), smoothly
	local target = nearestPlayer(npcPos)
	if target then
		local eye = VecAdd(npcPos, Vec(0, EYE_HEIGHT, 0))
		local aimAt = VecAdd(GetPlayerTransform(target).pos, Vec(0, 1.2, 0))
		local dir = VecSub(aimAt, eye)
		local yaw = math.deg(math.atan2(-dir[1], -dir[3]))
		local pitch = math.deg(math.atan2(dir[2], math.sqrt(dir[1] * dir[1] + dir[3] * dir[3])))
		local dy = (yaw - npcYaw + 540) % 360 - 180
		npcYaw = npcYaw + dy * math.min(1, dt * 6)
		npcPitch = npcPitch + (pitch - npcPitch) * math.min(1, dt * 6)
		-- harmless bursts: 3-5 recoil kicks, then a pause
		burstGap = burstGap - dt
		if burstGap <= 0 and not GetBool("level.debug.animnpc_norecoil") then -- DEV switch: no recoil bursts
			if burstLeft <= 0 then burstLeft = math.random(3, 5) end
			recoil = 1
			burstLeft = burstLeft - 1
			burstGap = burstLeft > 0 and 0.12 or (1.5 + math.random() * 1.5)
		end
	end
	recoil = math.max(0, recoil - dt * 8)

	local s = shared.npc
	s.pos = VecCopy(npcPos)
	s.vel = vel
	s.yaw = npcYaw
	s.pitch = npcPitch
	s.recoil = recoil
end

------------------------------------------------------------------------------------------------------------------------
-- Client: answer the locomotion library's "player" questions for NPC_ID
------------------------------------------------------------------------------------------------------------------------

local real = {}
local function shim(name, fn)
	real[name] = _G[name]
	_G[name] = function(p, ...)
		if p == NPC_ID then return fn(...) end
		return real[name](p, ...)
	end
end
-- GetPlayerParam takes (name, player): the player id is the second argument
local realGetPlayerParam = GetPlayerParam
function GetPlayerParam(name, p, ...)
	if p == NPC_ID then
		if name == "CollisionMask" then return 255 end
		return false
	end
	return realGetPlayerParam(name, p, ...)
end

local cl = nil   -- client state: smoothed transform, entities

-- The library's ground / ceiling / wall queries must not hit the NPC's own model and rifle (it crouched under its own
-- head): while it runs for the NPC, every query first rejects the NPC's bodies (query filters reset after each query).
local inNpc = false
local function rejectSelf()
	if inNpc and cl and cl.bodies then
		for _, b in ipairs(cl.bodies) do QueryRejectBody(b) end
	end
end
for _, name in ipairs({ "QueryRaycast", "QueryClosestPoint" }) do
	local fn = _G[name]
	_G[name] = function(...) rejectSelf() return fn(...) end
end

local function npcTransform(withPitch)
	return Transform(VecCopy(cl.pos), QuatEuler(withPitch and cl.pitch or 0, cl.yaw, 0))
end

local function toolTransform()
	local eye = Transform(VecAdd(cl.pos, Vec(0, EYE_HEIGHT, 0)), QuatEuler(cl.pitch, cl.yaw, 0))
	local t = TransformToParentTransform(eye, TOOL_IN_EYE)
	-- Recoil kick: back along the barrel and up, weight recoil^6 like the chest twist player_locomotion.lua plays.
	-- (Turning the rifle with the chest's measured twist instead was measured worse: hands up to 23 cm off the grip.)
	-- DEV switch level.debug.animnpc_nokick: rifle stays still.
	if cl.recoil > 0 and not GetBool("level.debug.animnpc_nokick") then
		local w = math.pow(cl.recoil, 6)
		t = TransformToParentTransform(t, Transform(Vec(0, 0.02 * w, KICK_BACK * w), QuatEuler(KICK_UP * w, 0, 0)))
	end
	return t
end

shim("GetPlayerTransform", function() return npcTransform(false) end)
shim("GetPlayerTransformWithPitch", function() return npcTransform(true) end)
shim("GetPlayerUp", function() return Vec(0, 1, 0) end)
shim("GetPlayerVelocity", function() return VecCopy(cl.vel) end)
shim("GetPlayerVehicle", function() return 0 end)
shim("GetPlayerRig", function() return 0 end)
shim("GetPlayerRigWorldTransform", function() return nil end)
shim("GetPlayerGrabBody", function() return 0 end)
shim("GetPlayerGrabPoint", function() return Vec(0, 0, 0) end)
shim("GetPlayerCrouch", function() return 0 end)
shim("IsPlayerJumping", function() return false end)
shim("GetPlayerToolRecoil", function() return cl.recoil end)
shim("GetToolBody", function() return cl.rifle or 0 end)
shim("GetToolHandPoseWorldTransform", function()
	local t = toolTransform()
	return TransformToParentTransform(t, HAND_R), TransformToParentTransform(t, HAND_L)
end)

local function clientSpawn()
	local s = shared.npc
	cl = { pos = VecCopy(s.pos), vel = Vec(0, 0, 0), yaw = s.yaw, pitch = s.pitch, recoil = 0 }
	local ents = Spawn(CHARACTER, npcTransform(false))
	cl.entities = ents
	cl.animator = 0
	for _, e in ipairs(ents) do
		if GetEntityType(e) == "animator" then cl.animator = e end
	end
	-- the game's own rifle tool prefab (a <vox file="vox/tool/rifle.vox"> in an XML string loaded no shapes; measured)
	local rifle = Spawn("tool/rifle.xml", toolTransform(), true)
	for _, e in ipairs(rifle) do
		if GetEntityType(e) == "body" then cl.rifle = e end
		cl.entities[#cl.entities + 1] = e
	end
	cl.bodies = {}
	for _, e in ipairs(cl.entities) do
		if GetEntityType(e) == "body" then cl.bodies[#cl.bodies + 1] = e end
	end
	if cl.animator ~= 0 then
		cl.loco = Locomotion(cl.animator, NPC_ID)
		locomotion_init(cl.loco)
	end
	SetString("level.debug.animnpc", string.format("animator %d, %d entities, rifle %d", cl.animator, #ents, cl.rifle or 0))
	-- jitter readout: the hand and chest bone bodies
	cl.bone = {}
	for _, e in ipairs(cl.entities) do
		if GetEntityType(e) == "body" and HasTag(e, "bone") then cl.bone[GetTagValue(e, "bone")] = e end
	end
	cl.jit = { t = 0, frames = 0, prev = nil }
end

-- DEV readout level.debug.animnpc_jit: per frame, how far each hand moved in the chest's frame (the arm's own motion)
-- and how far each hand is from its grip point on the rifle, both against this frame's and last frame's rifle (bone
-- poses may lag a frame). Split by recoil on / off; per second, plus maxima since spawn ("total").
local function jitterReadout(dt)
	local j, b = cl.jit, cl.bone
	if not (b.hand_r and b.hand_l and b.chest and cl.rifle) then return end
	local chest, rifle = GetBodyTransform(b.chest), GetBodyTransform(cl.rifle)
	local hr, hl = GetBodyTransform(b.hand_r).pos, GetBodyTransform(b.hand_l).pos
	local function gripErr(t)
		local r = VecLength(VecSub(hr, TransformToParentTransform(t, HAND_R).pos))
		local l = VecLength(VecSub(hl, TransformToParentTransform(t, HAND_L).pos))
		if cl.recoil > 0 then j.gripR, j.gripL = math.max(j.gripR or 0, r), math.max(j.gripL or 0, l) end
		return math.max(r, l)
	end
	local cur = { rc = TransformToLocalPoint(chest, hr), lc = TransformToLocalPoint(chest, hl), rifle = rifle }
	local key = cl.recoil > 0 and "on" or "off"
	if GetBool("level.debug.animnpc_jitreset") then -- DEV: restart the totals
		SetBool("level.debug.animnpc_jitreset", false)
		j.total, j.gripR, j.gripL = nil, nil, nil
	end
	j[key] = j[key] or { n = 0, big = 0, maxc = 0, grip = 0, gripPrev = 0 }
	j.total = j.total or {}
	j.total[key] = j.total[key] or { maxc = 0, grip = 0, gripPrev = 0 }
	local a, tot = j[key], j.total[key]
	if j.prev then
		local dc = math.max(VecLength(VecSub(cur.rc, j.prev.rc)), VecLength(VecSub(cur.lc, j.prev.lc)))
		local g, gp = gripErr(rifle), gripErr(j.prev.rifle)
		a.n = a.n + 1
		if dc > 0.015 then a.big = a.big + 1 end
		a.maxc, a.grip, a.gripPrev = math.max(a.maxc, dc), math.max(a.grip, g), math.max(a.gripPrev, gp)
		tot.maxc, tot.grip, tot.gripPrev = math.max(tot.maxc, dc), math.max(tot.grip, g), math.max(tot.gripPrev, gp)
	end
	j.prev = cur
	j.t = j.t + dt
	j.frames = j.frames + 1
	if j.t >= 1 then
		local function f(x) return x and string.format("%d frames, %d jumps >1.5cm, max jump %.1f cm, hand off grip max %.1f / %.1f cm (rifle now / last frame)",
			x.n, x.big, x.maxc * 100, x.grip * 100, x.gripPrev * 100) or "-" end
		local function g(x) return x and string.format("max jump %.1f cm, off grip %.1f / %.1f cm", x.maxc * 100, x.grip * 100, x.gripPrev * 100) or "-" end
		SetString("level.debug.animnpc_jit", string.format("fps %.0f | recoil off: %s | recoil on: %s | TOTAL off: %s | TOTAL on: %s | on grip max R %.1f L %.1f cm",
			j.frames / j.t, f(j.off), f(j.on), g(j.total.off), g(j.total.on), (j.gripR or 0) * 100, (j.gripL or 0) * 100))
		j.t, j.frames, j.on, j.off = 0, 0, nil, nil
	end
end

function client.tick(dt)
	if not shared.npc then return end
	if not cl then clientSpawn() end
	if cl.loco then
		inNpc = true
		locomotion_frame_tick(cl.loco, dt)
		inNpc = false
	end
end

function client.postUpdate(dt)
	if not cl or not cl.loco or not shared.npc then return end
	local s = shared.npc
	-- follow the server's state smoothly (it arrives once per tick)
	local k = math.min(1, dt * 12)
	cl.pos = VecLerp(cl.pos, s.pos, k)
	cl.vel = VecLerp(cl.vel, s.vel, k)
	local dy = (s.yaw - cl.yaw + 540) % 360 - 180
	cl.yaw = cl.yaw + dy * k
	cl.pitch = cl.pitch + (s.pitch - cl.pitch) * k
	cl.recoil = s.recoil
	-- the held rifle first (the hands reach for it), then the player animation code
	if cl.rifle then SetBodyTransform(cl.rifle, toolTransform()) end
	inNpc = true
	locomotion_tick(cl.loco, dt)
	inNpc = false
	jitterReadout(dt)
end
