#version 2
#include "script/include/player.lua"
#include "script/player_locomotion.lua"

-- (2026-11-28) DEV TEST: the animated NPC with its model on the SERVER (anim_npc.lua spawns one copy per client).
-- Question: does the game's player animation code run in server code, and do the animated bone bodies reach the
-- joined client smoothly? If so, the mod's bullets hit the model itself and holes / lost parts replicate on their own.
-- Same walk / aim / recoil as anim_npc.lua. Readout: level.debug.animsrv (server), level.debug.animsrv_cl (each client).

NPC_ID = 9002
CHARACTER = GetStringParam("character", "MOD/dev/anim_npc/anim_npc_alashyan.xml")
EYE_HEIGHT = 1.7
WALK_SPEED = 2.2
PATROL = 8
TOOL_IN_EYE = Transform(Vec(0.2, -0.4, -0.15), QuatEuler(0, 0, 5))
HAND_R = Transform(Vec(0.0, 0.05, -0.1), QuatEuler(0, 90, 0))
KICK_BACK, KICK_UP = 0.12, 6
HAND_L = Transform(Vec(-0.05, 0.075, -0.35), QuatEuler(-45, 30, -30))

local real = {}
local function shim(name, fn)
	real[name] = _G[name]
	_G[name] = function(p, ...)
		if p == NPC_ID then return fn(...) end
		return real[name](p, ...)
	end
end
local realGetPlayerParam = GetPlayerParam
function GetPlayerParam(name, p, ...)
	if p == NPC_ID then
		if name == "CollisionMask" then return 255 end
		return false
	end
	return realGetPlayerParam(name, p, ...)
end

local n = nil   -- server NPC state
local inNpc = false
local function rejectSelf()
	if inNpc and n and n.bodies then
		for _, b in ipairs(n.bodies) do QueryRejectBody(b) end
	end
end
for _, name in ipairs({ "QueryRaycast", "QueryClosestPoint" }) do
	local fn = _G[name]
	_G[name] = function(...) rejectSelf() return fn(...) end
end

local function npcTransform(withPitch)
	return Transform(VecCopy(n.pos), QuatEuler(withPitch and n.pitch or 0, n.yaw, 0))
end
local function toolTransform()
	local eye = Transform(VecAdd(n.pos, Vec(0, EYE_HEIGHT, 0)), QuatEuler(n.pitch, n.yaw, 0))
	local t = TransformToParentTransform(eye, TOOL_IN_EYE)
	if n.recoil > 0 then
		local w = math.pow(n.recoil, 6)
		t = TransformToParentTransform(t, Transform(Vec(0, 0.02 * w, KICK_BACK * w), QuatEuler(KICK_UP * w, 0, 0)))
	end
	return t
end

shim("GetPlayerTransform", function() return npcTransform(false) end)
shim("GetPlayerTransformWithPitch", function() return npcTransform(true) end)
shim("GetPlayerUp", function() return Vec(0, 1, 0) end)
shim("GetPlayerVelocity", function() return VecCopy(n.vel) end)
shim("GetPlayerVehicle", function() return 0 end)
shim("GetPlayerRig", function() return 0 end)
shim("GetPlayerRigWorldTransform", function() return nil end)
shim("GetPlayerGrabBody", function() return 0 end)
shim("GetPlayerGrabPoint", function() return Vec(0, 0, 0) end)
shim("GetPlayerCrouch", function() return 0 end)
shim("IsPlayerJumping", function() return false end)
shim("GetPlayerToolRecoil", function() return n.recoil end)
shim("GetToolBody", function() return n.rifle or 0 end)
shim("GetToolHandPoseWorldTransform", function()
	local t = toolTransform()
	return TransformToParentTransform(t, HAND_R), TransformToParentTransform(t, HAND_L)
end)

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
	rejectSelf()
	local hit, dist = QueryRaycast(VecAdd(pos, Vec(0, 1.5, 0)), Vec(0, -1, 0), 4)
	if hit then return pos[2] + 1.5 - dist end
	return pos[2]
end

function server.init()
	local origin = Transform(Vec(0, 0, 0))
	for _, l in ipairs(FindLocations("animsrv_origin", true)) do
		if not HasTag(l, "animsrv_used") then
			origin = GetLocationTransform(l)
			SetTag(l, "animsrv_used")
		end
	end
	local fwd = TransformToParentVec(origin, Vec(0, 0, -1)) fwd[2] = 0
	fwd = VecLength(fwd) > 0.01 and VecNormalize(fwd) or Vec(0, 0, -1)
	n = {
		a = VecCopy(origin.pos), b = VecAdd(origin.pos, VecScale(Vec(fwd[3], 0, -fwd[1]), PATROL)),
		pos = VecCopy(origin.pos), vel = Vec(0, 0, 0), yaw = 0, pitch = 0, goal = 2, wait = 1,
		burstLeft = 0, burstGap = 2, recoil = 0, frames = 0, t = 0,
	}
	local ents = Spawn(CHARACTER, npcTransform(false), false, false)
	n.animator = 0
	n.bodies = {}
	for _, e in ipairs(ents) do
		if GetEntityType(e) == "animator" then n.animator = e end
		if GetEntityType(e) == "body" then n.bodies[#n.bodies + 1] = e SetTag(e, "animsrv_bone") end
	end
	for _, e in ipairs(Spawn("tool/rifle.xml", toolTransform(), true)) do
		if GetEntityType(e) == "body" then n.rifle = e n.bodies[#n.bodies + 1] = e end
	end
	if n.animator ~= 0 then
		n.loco = Locomotion(n.animator, NPC_ID)
		locomotion_init(n.loco)
	end
	SetString("level.debug.animsrv", string.format("animator %d, %d bodies", n.animator, #n.bodies), true)
end

function server.tick(dt)
	if not n then return end
	local vel = Vec(0, 0, 0)
	if n.wait > 0 then
		n.wait = n.wait - dt
	else
		local goal = n.goal == 2 and n.b or n.a
		local to = VecSub(goal, n.pos) to[2] = 0
		if VecLength(to) < 0.1 then
			n.goal, n.wait = 3 - n.goal, 2.5
		else
			vel = VecScale(VecNormalize(to), WALK_SPEED)
			n.pos = VecAdd(n.pos, VecScale(vel, dt))
		end
	end
	n.pos[2] = groundY(n.pos)
	n.vel = vel
	local target = nearestPlayer(n.pos)
	if target then
		local eye = VecAdd(n.pos, Vec(0, EYE_HEIGHT, 0))
		local dir = VecSub(VecAdd(GetPlayerTransform(target).pos, Vec(0, 1.2, 0)), eye)
		local yaw = math.deg(math.atan2(-dir[1], -dir[3]))
		local pitch = math.deg(math.atan2(dir[2], math.sqrt(dir[1] * dir[1] + dir[3] * dir[3])))
		n.yaw = n.yaw + ((yaw - n.yaw + 540) % 360 - 180) * math.min(1, dt * 6)
		n.pitch = n.pitch + (pitch - n.pitch) * math.min(1, dt * 6)
		n.burstGap = n.burstGap - dt
		if n.burstGap <= 0 then
			if n.burstLeft <= 0 then n.burstLeft = math.random(3, 5) end
			n.recoil, n.burstLeft = 1, n.burstLeft - 1
			n.burstGap = n.burstLeft > 0 and 0.12 or (1.5 + math.random() * 1.5)
		end
	end
	n.recoil = math.max(0, n.recoil - dt * 8)
	if not n.loco then return end
	if n.rifle then SetBodyTransform(n.rifle, toolTransform()) end
	local ok, err = pcall(function()
		inNpc = true
		locomotion_frame_tick(n.loco, dt)
		locomotion_tick(n.loco, dt)
		inNpc = false
	end)
	inNpc = false
	n.frames, n.t = n.frames + 1, n.t + dt
	if not ok then
		SetString("level.debug.animsrv", "ERROR " .. tostring(err), true)
	elseif n.t >= 1 then
		local h = GetBoneWorldTransform(n.animator, "hand_r").pos
		SetString("level.debug.animsrv", string.format("ok, %d server ticks/s, hand_r %.2f %.2f %.2f", n.frames, h[1], h[2], h[3]), true)
		n.frames, n.t = 0, 0
	end
end

-- Client: how smoothly the replicated hand body moves here (frame-to-frame steps; a jerky replication shows as many
-- frames with no movement followed by big jumps)
local cl = { t = 0, frames = 0, still = 0, maxStep = 0 }
function client.render(dt)
	if not cl.hand then
		for _, b in ipairs(FindBodies("animsrv_bone", true)) do
			if GetTagValue(b, "bone") == "hand_r" then cl.hand = b end
		end
		return
	end
	local p = GetBodyTransform(cl.hand).pos
	if cl.prev then
		local d = VecLength(VecSub(p, cl.prev))
		if d < 0.0005 then cl.still = cl.still + 1 end
		cl.maxStep = math.max(cl.maxStep, d)
	end
	cl.prev = p
	cl.t, cl.frames = cl.t + dt, cl.frames + 1
	if cl.t >= 1 then
		SetString("level.debug.animsrv_cl", string.format("%d frames, %d without movement, max step %.1f cm", cl.frames, cl.still, cl.maxStep * 100))
		cl.t, cl.frames, cl.still, cl.maxStep = 0, 0, 0, 0
	end
end
