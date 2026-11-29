--todo
--[[

	bugs
		regular npc hoverUpright() makes npc wobble heavily, especially when walking.
		npcs cannot slimb steadily like robots. their legs seem short .

]]

function npc_init_robot(npc)

	npc.config = {}
	npc.hasVision = false
	npc.config.viewDistance = 25
	npc.config.viewFov = 150
	npc.config.canHearPlayer = false
	npc.config.canSeePlayer = false
	npc.config.patrol = false
	npc.config.sensorDist = 5.0
	npc.config.speed = 0
	npc.config.turnSpeed = 4
	npc.config.huntPlayer = false
	npc.config.huntSpeedScale = 1.6
	npc.config.avoidPlayer = false
	npc.config.triggerAlarmWhenSeen = false
	npc.config.visibilityTimer = 0.3 --Time player must be seen to be identified as enemy (ideal condition)
	npc.config.lostVisibilityTimer = 5.0 --Time player is seen after losing visibility
	npc.config.outline = 13
	npc.config.aimTime = 5.0
	npc.config.maxSoundDist = 100.0
	npc.config.aggressive = false
	npc.config.stepSound = "m"
	npc.config.practice = false


	npc.robot = {}
	npc.robot.body = 0
	npc.robot.transform = Transform()
	npc.robot.axes = {}
	npc.robot.bodyCenter = Vec()
	npc.robot.navigationCenter = Vec()
	npc.robot.dir = Vec(0, 0, -1)
	npc.robot.speed = 0
	npc.robot.blocked = 0
	npc.robot.mass = 0
	npc.robot.allBodies = {}
	npc.robot.allShapes = {}
	npc.robot.allJoints = {}
	npc.robot.initialBodyTransforms = {}
	npc.robot.enabled = true
	npc.robot.deleted = false
	npc.robot.speedScale = 2.5
	npc.robot.breakAll = false
	npc.robot.breakAllTimer = 0
	npc.robot.distToPlayer = 100
	npc.robot.dirToPlayer = 0
	npc.robot.roamTrigger = 0
	npc.robot.limitTrigger = 0
	npc.robot.investigateTrigger = 0
	npc.robot.activateTrigger = 0
	npc.robot.stunned = 0
	npc.robot.outlineAlpha = 0
	npc.robot.canSensePlayer = false
	npc.robot.playerPos = Vec()


	npc.hover = {}
	npc.hover.hitBody = 0
	npc.hover.contact = 0.0
	npc.hover.distTarget = 1.4
	npc.hover.distPadding = 0.35
	npc.hover.timeSinceContact = 0.0


	npc.head = {}
	npc.head.body = 0
	npc.head.eye = 0
	npc.head.dir = Vec(0,0,-1)
	npc.head.lookOffset = 0
	npc.head.lookOffsetTimer = 0
	npc.head.canSeePlayer = false
	npc.head.lastSeenPos = Vec(0,0,0)
	npc.head.timeSinceLastSeen = 999
	npc.head.seenTimer = 0
	npc.head.alarmTimer = 0
	npc.head.alarmTime = 2.0
	npc.head.aim = 0	-- 1.0 = perfect aim, 0.0 = will always miss player. This increases when robot sees player based on npc.config.aimTime


	-- configInit(npc)
	robotInit(npc)
	hoverInit(npc)
	headInit(npc)
	sensorInit(npc)
	-- wheelsInit(npc)
	feetInit(npc)
	-- aimsInit(npc)
	-- weaponsInit(npc)
	-- navigationInit(npc)
	-- hearingInit(npc)
	-- stackInit(npc)

end

function npc_robot_update(npc, dt)

	UPRIGHT_STRENGTH 	= 1 * npc.proficiency	-- Spring strength
	UPRIGHT_MAX 		= 1 * npc.proficiency	-- Max spring force
	UPRIGHT_BASE 		= 1 * npc.proficiency	-- Fraction of max spring force to always apply (less springy)

	npc.robot.transform = NpcBodyTr(npc.Torso) -- (2026-11-29) read once per run (goreai_stepreplay.lua)
	-- (2026-11-15, performance, user OK) the ground raycasts of hoverUpdate / feetUpdate run every 2nd physics update
	-- per npc; between them the hover distance follows the torso's movement and the foot candidates are kept. The
	-- forces / constraints still run every update.
	npc.robot.raySkip = not npc.robot.raySkip

	if not IsControllerNPC(npc) then
		if npc.running then
			npc.robot.speed = FeetData.speed
		else
			npc.robot.speed = 0
		end
	end

	robotUpdate(npc, dt)
	-- wheelsUpdate(npc, dt)
	feetUpdate(npc, dt)
	hoverUpdate(npc, dt)
	-- headUpdate(npc, dt)
	-- sensorUpdate(npc, dt)
	-- aimsUpdate(npc, dt)
	-- weaponsUpdate(npc, dt)
	-- hearingUpdate(npc, dt)
	-- stackUpdate(npc, dt)

end


-- (2026-11-29, performance) the torso's axes written out from its rotation into the same three tables every run (was
-- 3 Vec + 3 TransformToParentVec = 6 new tables per npc per run). Same values: a body's rotation is a unit
-- quaternion, for which this is the engine's rotation (checked in game). The tables are reused: a reader that keeps
-- one sees the next run's axes (the recorded holds are re-recorded on that run anyway).
local function setAxis(t, x, y, z)
	t[1], t[2], t[3] = x, y, z
	return t
end
function robotSetAxes(npc)
	npc.robot.transform = NpcBodyTr(npc.robot.body)
	local q = npc.robot.transform.rot
	local x, y, z, w = q[1], q[2], q[3], q[4]
	local axes = npc.robot.axes
	axes[1] = setAxis(axes[1] or {}, 1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y))
	axes[2] = setAxis(axes[2] or {}, 2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x))
	axes[3] = setAxis(axes[3] or {}, 2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y))
end


function robotInit(npc)
	npc.robot.body = npc.Torso
	npc.robot.allBodies = npc.AllBodies
	npc.robot.allShapes = npc.AllShapes
	npc.robot.allJoints = npc.AllJoints
	-- npc.robot.roamTrigger = FindTrigger("roam")
	-- npc.robot.limitTrigger = FindTrigger("limit")
	-- npc.robot.investigateTrigger = FindTrigger("investigate")
	-- npc.robot.activateTrigger = FindTrigger("activate")
	-- if npc.robot.activateTrigger ~= 0 then
	-- 	SetTag(npc.robot.body, "inactive")
	-- end
	-- for i=1, #npc.robot.allBodies do
	-- 	npc.robot.initialBodyTransforms[i] = GetBodyTransform(npc.robot.allBodies[i])
	-- end
	robotSetAxes(npc)
end


-- (2026-11-29, performance) normalized in place (robotSetDirAngle already writes robot.dir in place); a zero vector
-- gives (0, 0, 1) like VecNormalize
local function normalizeInto(t, x, y, z)
	local l = math.sqrt(x * x + y * y + z * z)
	if l == 0 then t[1], t[2], t[3] = 0, 0, 1 else t[1], t[2], t[3] = x / l, y / l, z / l end
	return t
end
function robotTurnTowards(npc, pos)
	local x1, y1, z1 = TdsuVec3(pos)
	local p = npc.robot.transform.pos
	npc.robot.dir = normalizeInto(npc.robot.dir, x1 - p[1], y1 - p[2], z1 - p[3])
end


function robotSetDirAngle(npc, angle)
	npc.robot.dir[1] = math.cos(angle)
	npc.robot.dir[3] = math.sin(angle)
end


function robotGetDirAngle(npc)
	return math.atan2(npc.robot.dir[3], npc.robot.dir[1])
end


function robotUpdate(npc, dt)

	robotSetAxes(npc)

	-- (2026-11-17, performance) removed per-update values nothing reads (each made new Vec / Transform tables, ~12 per
	-- npc per update, garbage the collector has to clear): robot.playerPos (only headUpdate, never called),
	-- robot.blocked, robot.navigationCenter, robot.distToPlayer / dirToPlayer.
	local vel = GetBodyVelocity(npc.robot.body)

	--Evaluate mass every frame since robots can break
	-- (2026-11-15, performance) v1 summed every body's mass on every physics update (155 engine calls per frame with 8
	-- npcs). Mass only changes when voxels are lost or a part is gone, which changes npc.voxels (counted each tick):
	-- recomputed then, and at least once a second.
	if npc.robot.massVoxels ~= npc.voxels or GetTime() >= (npc.robot.massAt or 0) then
		npc.robot.massVoxels = npc.voxels
		npc.robot.massAt = GetTime() + 1
		npc.robot.mass = npc_get_mass(npc)*2 --= Keeps relative velocity constraint consistent.
	end

	-- (2026-11-29) written in place from the axes (was a new table per run)
	local com, p, A1, A2, A3 = GetBodyCenterOfMass(npc.robot.body), npc.robot.transform.pos, npc.robot.axes[1],
		npc.robot.axes[2], npc.robot.axes[3]
	local bc = npc.robot.bodyCenter
	bc[1] = p[1] + A1[1] * com[1] + A2[1] * com[2] + A3[1] * com[3]
	bc[2] = p[2] + A1[2] * com[1] + A2[2] * com[2] + A3[2] * com[3]
	bc[3] = p[3] + A1[3] * com[1] + A2[3] * com[2] + A3[3] * com[3]

	--Handle break all
	npc.robot.breakAllTimer = math.max(0.0, npc.robot.breakAllTimer - dt)
	if not npc.robot.breakAll and npc.robot.breakAllTimer > 0.0 then
		for i=1, #npc.robot.allShapes do
			SetTag(npc.robot.allShapes[i], "breakall")
		end
		npc.robot.breakAll = true
	end
	if npc.robot.breakAll and npc.robot.breakAllTimer <= 0.0 then
		for i=1, #npc.robot.allShapes do
			RemoveTag(npc.robot.allShapes[i], "breakall")
		end
		npc.robot.breakAll = false
	end

	--Sense player if player is close and there is nothing in between
	-- npc.robot.canSensePlayer = false
	-- if npc.robot.distToPlayer < 3.0 then
	-- 	RejectAllBodies(npc.robot.allBodies)
	-- 	if not QueryRaycast(npc.robot.bodyCenter, npc.robot.dirToPlayer, npc.robot.distToPlayer) then
	-- 		npc.robot.canSensePlayer = true
	-- 	end
	-- end

	--Robot body sounds
	if npc.robot.enabled and npc.hover.contact > 0 then
		local vol
		vol = clamp(VecLength(vel) * 0.4, 0.0, 1.0) -- (2026-11-17) same step's velocity, read once
		if vol > 0 then
			PlayLoop(walkLoop, npc.robot.transform.pos, vol)
		end

		vol = clamp(VecLength(GetBodyAngularVelocity(npc.robot.body)) * 0.4, 0.0, 1.0)
		if vol > 0 then
			PlayLoop(turnLoop, npc.robot.transform.pos, vol)
		end
	end
end


------------------------------------------------------------------------



function hoverInit(npc)

	local feet = { -->
		npc.LLLEG,
		npc.RRLEG,
	}

	if #feet > 0 then
		npc.hover.distTarget = 0
		for i=1, #feet do
			local ft = GetBodyTransform(feet[i])
			local fp = TransformToLocalPoint(npc.robot.transform, ft.pos)
			npc.hover.distTarget = math.max(npc.hover.distTarget, -fp[2])
		end
	else
		QueryRequire("physical large")
		RejectAllBodies(npc.robot.allBodies)
		local maxDist = 2.0

		local hit, dist = QueryRaycast(npc.robot.transform.pos, VecScale(npc.robot.axes[2], -1), maxDist)
		if hit then
			npc.hover.distTarget = dist
			npc.hover.distPadding = math.min(0.3, dist*0.5)
		end
	end
end


ROBOT_UP = Vec(0, 1, 0) -- (2026-11-29) read-only constant (engine calls do not modify their arguments)
function hoverFloat(npc)
	if npc.hover.contact > 0 then
		local d = clamp(npc.hover.distTarget - npc.hover.currentDist, -0.2, 0.2)
		local v = d * 10
		local f = npc.hover.contact * math.max(0, d*npc.robot.mass*10.0) + npc.robot.mass*0.2
		ConstrainVelocity(npc.robot.body, npc.hover.hitBody, npc.robot.bodyCenter, ROBOT_UP, v, 0 , f) -- (2026-11-29) constant
	end
end


UPRIGHT_STRENGTH 	= 1	-- Spring strength
UPRIGHT_MAX 		= 1	-- Max spring force
UPRIGHT_BASE 		= 1	-- Fraction of max spring force to always apply (less springy)
function hoverUpright(npc)
	local up = VecCross(npc.robot.axes[2], VecAdd(Vec(0,1,0)))
	npc.axes = {}
	npc.axes[1] = Vec(1,0,0)
	npc.axes[2] = Vec(0,1,0)
	npc.axes[3] = Vec(0,0,1)
	for a = 1, 3, 2 do
		local d = VecDot(up, npc.axes[a])
		local v = math.clamp(d * 25, -2, 2)
		local f = math.clamp(math.abs(d)*UPRIGHT_STRENGTH, -UPRIGHT_MAX, UPRIGHT_MAX)
		f = f + UPRIGHT_MAX * UPRIGHT_BASE
		f = f * npc.robot.mass
		f = f * npc.hover.contact
		-- f = 10000
		f = f * clamp(npc.proficiency, 0.5, 1)
		ConstrainAngularVelocity(npc.robot.body, npc.hover.hitBody, npc.axes[a], v, -f , f)
	end

end


function hoverTurn(npc)

	-- local fwd = VecScale(npc.robot.axes[3], -1)
	-- local c = VecCross(fwd, npc.robot.dir)
	-- local d = VecDot(c, npc.robot.axes[2])
	-- local angVel = clamp(d*10, -npc.config.turnSpeed * npc.robot.speedScale, npc.config.turnSpeed * npc.robot.speedScale) * 1000

	-- local curr = VecDot(npc.robot.axes[2], GetBodyAngularVelocity(npc.robot.body))
	-- angVel = curr + clamp(angVel - curr, -0.2*npc.robot.speedScale, 0.2*npc.robot.speedScale)

	-- local f = npc.robot.mass * npc.hover.contact * 1000
	-- ConstrainAngularVelocity(npc.robot.body, npc.hover.hitBody, npc.robot.axes[2], angVel * 50)

end


function hoverMove(npc, override_speed, direction, forceMult)

	forceMult = forceMult or 1

	local desiredSpeed = npc.robot.speed * npc.robot.speedScale * (npc.proficiency^1.5)

	if override_speed then desiredSpeed = override_speed end

	local axis = 3
	local opposite = 1
	local sign = -1
	if direction == "left" then
		opposite = 3
		axis = 1
	elseif direction == "right" then
		opposite = 3
		axis = 1
		sign = 1
	end

	-- (2026-11-29, performance) the flattened axis normalized into a per-npc table, one per direction (was 2 new tables
	-- per call; a zero vector gives (0, 0, 1) like VecNormalize). It is passed to ConstrainVelocity below and kept by
	-- the step replay until the next run; a run calls hoverMove at most once per direction (walking, strafing).
	-- Outside a recorded run (the controller calls it from tick) a new table, so a recorded hold is never changed.
	local a = npc.robot.axes[axis]
	local fwd
	if StepReplayList then
		npc.hover.fwdT = npc.hover.fwdT or {}
		local key = direction or "fwd"
		fwd = npc.hover.fwdT[key] or {}
		npc.hover.fwdT[key] = fwd
	else
		fwd = {}
	end
	fwd = normalizeInto(fwd, a[1] * sign, 0, a[3] * sign)
	local bv = GetBodyVelocityAtPos(npc.robot.body, npc.robot.bodyCenter)
	local currSpeed = fwd[1] * bv[1] + fwd[2] * bv[2] + fwd[3] * bv[3]
	local speed = currSpeed + clamp(desiredSpeed - currSpeed, -0.05*npc.robot.speedScale, 0.05*npc.robot.speedScale)
	local f = npc.robot.mass*0.2 * npc.hover.contact * forceMult

	if currSpeed < speed then
		ConstrainVelocity(npc.robot.body, npc.hover.hitBody, npc.robot.bodyCenter, fwd, speed, -f , f)
		ConstrainVelocity(npc.robot.body, npc.hover.hitBody, npc.robot.bodyCenter, npc.robot.axes[opposite], 0, -f * npc.proficiency , f * npc.proficiency)
	end

end


BALANCE_RADIUS = 0.5
HOVER_SAMPLES = { Vec(0,0,0) }
function hoverUpdate(npc, dt)

	-- (2026-11-29, performance) same logic without temporary tables (was ~8 new tables per npc per run): the ray
	-- direction / origin in per-npc tables, the normals summed as numbers, the last ray kept in one reused table.
	local A1, A2, A3 = npc.robot.axes[1], npc.robot.axes[2], npc.robot.axes[3]

	--Shoot rays from four locations downwards
	local hit = false
	local dist = 0
	local nx, ny, nz = 0, 0, 0
	local shape = 0
	local samples = HOVER_SAMPLES -- (2026-11-17) constant, was rebuilt every update (only read below)
	-- samples[#samples+1] = Vec(-BALANCE_RADIUS,0,0)
	-- samples[#samples+1] = Vec(BALANCE_RADIUS,0,0)
	-- samples[#samples+1] = Vec(0,0,BALANCE_RADIUS)
	-- samples[#samples+1] = Vec(0,0,-BALANCE_RADIUS)
	local castRadius = 0.1
	local maxDist = npc.hover.distTarget + npc.hover.distPadding
	local L = npc.hover.lastRay
	local P = npc.robot.transform.pos
	if npc.robot.raySkip and L and (L.shape == 0 or IsHandleValid(L.shape)) then
		-- (2026-11-15) no raycast this update: the last measurement, moved with the torso along its up axis since
		-- (the ground is assumed unchanged for one physics step)
		hit, shape = L.hit, L.shape
		nx, ny, nz = L.normal[1], L.normal[2], L.normal[3]
		dist = (L.dist + (P[1] - L.pos[1]) * A2[1] + (P[2] - L.pos[2]) * A2[2] + (P[3] - L.pos[3]) * A2[3]) * #samples
	else
	local dir = npc.hover.rayDir or {}
	npc.hover.rayDir = dir
	dir[1], dir[2], dir[3] = -A2[1], -A2[2], -A2[3]
	local origin = npc.hover.rayOrigin or {}
	npc.hover.rayOrigin = origin
	for i=1, #samples do
		QueryRequire("physical large")
		RejectAllBodies(npc.robot.allBodies)
		RejectAllBodies(NPC_Bodies)
		local sp = samples[i]
		origin[1] = P[1] + A1[1] * sp[1] + A2[1] * sp[2] + A3[1] * sp[3]
		origin[2] = P[2] + A1[2] * sp[1] + A2[2] * sp[2] + A3[2] * sp[3]
		origin[3] = P[3] + A1[3] * sp[1] + A2[3] * sp[2] + A3[3] * sp[3]
		local rhit, rdist, rnormal, rshape = QueryRaycast(origin, dir, maxDist, castRadius)
		if rhit then
			hit = true
			dist = dist + rdist + castRadius
			if rdist == 0 then
				--Raycast origin in geometry, normal unsafe. Assume upright
				rnormal = ROBOT_UP
			end
			if shape == 0 then
				shape = rshape
			else
				local b = GetShapeBody(rshape)
				local bb = GetShapeBody(shape)
				--Prefer new hit if it's static or has more mass than old one
				if not IsBodyDynamic(b) or (IsBodyDynamic(bb) and GetBodyMass(b) > GetBodyMass(bb)) then
					shape = rshape
				end
			end
			nx, ny, nz = nx + rnormal[1], ny + rnormal[2], nz + rnormal[3]
		else
			dist = dist + maxDist
		end
	end
	L = L or { normal = {}, pos = {} }
	npc.hover.lastRay = L
	L.hit, L.shape, L.dist = hit, shape, dist / #samples
	L.normal[1], L.normal[2], L.normal[3] = nx, ny, nz
	L.pos[1], L.pos[2], L.pos[3] = P[1], P[2], P[3]
	end

	--Use average of rays to determine contact and height
	if hit then
		dist = dist / #samples
		-- the normal's y after normalizing (VecNormalize of a zero vector gives (0, 0, 1): y 0)
		local nl = math.sqrt(nx * nx + ny * ny + nz * nz)
		local normalY = nl > 0 and ny / nl or 0
		npc.hover.hitBody = GetShapeBody(shape)
		if IsBodyDynamic(npc.hover.hitBody) and GetBodyMass(npc.hover.hitBody) < 300 then
			--Hack alert! Treat small bodies as static to avoid sliding and glitching around on debris
			npc.hover.hitBody = 0
		end
		npc.hover.currentDist = dist
		npc.hover.contact = clamp(1.0 - (dist - npc.hover.distTarget) / npc.hover.distPadding, 0.0, 1.0)
		npc.hover.contact = npc.hover.contact * math.max(0, normalY)
	else
		npc.hover.hitBody = 0
		npc.hover.currentDist = maxDist
		npc.hover.contact = 0
	end

	--Limit body angular velocity magnitude to 10 rad/s at max contact
	if npc.hover.contact > 0 then
		local maxAngVel = 1
		local angVel = GetBodyAngularVelocity(npc.robot.body)
		local angVelLength = VecLength(angVel)
		if angVelLength > maxAngVel then
			SetBodyAngularVelocity(npc.robot.body, VecScale(maxAngVel / angVelLength))
		end
	end

	if npc.hover.contact > 0 then
		npc.hover.timeSinceContact = 0
	else
		npc.hover.timeSinceContact = npc.hover.timeSinceContact + dt
	end

	if npc.hover.timeSinceContact > 1 then
		npc_add_stun(npc, 0.5)
	end


	hoverFloat(npc)

	if #npc.nav.path <= 0 then
		npc_slow_down(npc, 2)
	else
		hoverMove(npc)
	end


	if config.goreai.turning then
		if npc.running then
			headTurnTowards(npc, npc.ai.navPos)
			robotTurnTowards(npc, npc.ai.navPos)
			npc_turn_towards(npc, npc.ai.navPos)
		else
			headTurnTowards(npc, npc.ai.lookPos)
			robotTurnTowards(npc, npc.ai.lookPos)
			npc_turn_towards(npc, npc.ai.lookPos)
		end
	end

	-- npc_keep_upright(npc)

end

function hoverGetUp(npc)
	local up = VecCross(npc.robot.axes[2], VecAdd(Vec(0,1,0)))
	npc.axes = {}
	npc.axes[1] = Vec(1,0,0)
	npc.axes[2] = Vec(0,1,0)
	npc.axes[3] = Vec(0,0,1)
	for a = 1, 3, 2 do
		local d = VecDot(up, npc.axes[a])
		local v = math.clamp(d * 15, -2, 2)
		local f = math.clamp(math.abs(d)*UPRIGHT_STRENGTH, -UPRIGHT_MAX, UPRIGHT_MAX)
		f = f + UPRIGHT_MAX * UPRIGHT_BASE
		f = f * npc.robot.mass
		ConstrainAngularVelocity(npc.robot.body, npc.hover.hitBody, npc.axes[a], v, -f , f)
	end
end


------------------------------------------------------------------------

function feetInit(npc)

	npc.feet = {}

	local f = { --.
		npc.LLLEG,
		npc.RRLEG,
	}

	for i=1, #f do
		local foot = {}
		foot.body = f[i]
		local t = GetBodyTransform(foot.body)
		local rayOrigin = TransformToParentPoint(t, Vec(0, 0.9, 0))
		local rayDir = TransformToParentVec(t, Vec(0, -1, 0))

		for index, footshape in ipairs(GetBodyShapes(foot.body)) do
			SetShapeCollisionFilter(footshape, 0, 0)
		end

		foot.lastTransform = TransformCopy(t)
		foot.targetTransform = TransformCopy(t)
		foot.candidateTransform = TransformCopy(t)
		foot.worldTransform = TransformCopy(t)
		foot.stepAge = 1
		foot.stepLifeTime = 1
		foot.localRestTransform = TransformToLocalTransform(npc.robot.transform, t)
		foot.localTransform = TransformCopy(foot.localRestTransform)
		foot.rayOrigin = TransformToLocalPoint(npc.robot.transform, rayOrigin)
		foot.rayDir = TransformToLocalVec(npc.robot.transform, rayDir)
		foot.rayDist = npc.hover.distTarget + npc.hover.distPadding
		foot.contact = true
		local mass = GetBodyMass(foot.body)
		foot.linForce = 30 * mass
		foot.angForce = 2 * mass
		local linScale, angScale = 1, 2
		foot.linForce = foot.linForce * linScale
		foot.angForce = foot.angForce * angScale
		npc.feet[i] = foot
	end
end

function feetUpdate(npc, dt)

	-- local vel = GetBodyVelocity(npc.robot.body)
	-- local velLength = VecLength(vel)
	-- local stepLength = clamp(velLength*1.5, 0.34, 1)
	-- local stepTime = math.min(stepLength / velLength * 0.5, 0.5)
	-- local stepHeight = stepLength * 0.3

	local ang = 1
	if #npc.nav.path >= 2 then

		local subY = 0
		local nextPathPoint = AutoVecSubsituteY(npc.nav.path[1], subY)

		-- (2026-11-17, performance) the torso transform robotSetAxes read in this same step (robot.body is the torso)
		local torsoTr = npc.robot.transform
		ang = npc_movement_check_alignment(
			-- AutoVecSubsituteY(GetBodyVelocity(npc.Torso), subY),
			AutoVecSubsituteY(quat_to_dir(torsoTr.rot), subY),
			quat_to_dir(QuatLookAt(torsoTr.pos, nextPathPoint)))

		ang = (ang + 1) / 2
		ang = (ang * 0.5) + 0.5

		-- DebugWatchNPC(npc, "ang", ang)
		-- DebugLine(npc.nav.path[1], Vec(0, 10, 0))

	end


	-- (2026-11-29, performance) the scaled velocity as numbers (was 2 new tables); same values
	local bv			= GetBodyVelocity(npc.robot.body)
	local vm			= FeetData.vel_mult
	local vx, vy, vz	= bv[1] * vm, bv[2] * vm, bv[3] * vm
	local velLength 	= math.sqrt(vx * vx + vy * vy + vz * vz) * FeetData.velLength_mult * clamp(npc.proficiency, 0.5, 1)
	local stepLength 	= clamp(velLength*1.5, FeetData.stepLengthMin * ang, FeetData.stepLengthMax * ang)
	local stepTime 		= math.min(stepLength / velLength * FeetData.stepTimeMult, FeetData.stepTimeMax * ang)
	local stepHeight	= stepLength * FeetData.stepHeightMult * clamp(npc.proficiency, 0.5, 1)


	local inStep = false
	for i=1, #npc.feet do

		local q = npc.feet[i].stepAge/npc.feet[i].stepLifeTime
		if npc.feet[i].stepLifeTime > stepTime then
			npc.feet[i].stepLifeTime = stepTime
		end
		if q < 0.8 then
			inStep = true
		end
	end

	for i=1, #npc.feet do
		local foot = npc.feet[i]

		if not inStep and not (npc.robot.raySkip and foot.candidateTransform) then -- (2026-11-15) every 2nd update
			--Find candidate footstep
			-- (2026-11-29, performance) the predicted torso point and the foot ray written out into per-foot tables
			-- (was ~11 new tables per foot): position + lerp(dir * speed, vel, 0.5) * stepTime * 1.5, the ray's origin
			-- / direction rotated by the torso's axes (the prediction keeps the torso's rotation). Same values.
			local T, A1, A2, A3 = npc.robot.transform, npc.robot.axes[1], npc.robot.axes[2], npc.robot.axes[3]
			local d, sp, k = npc.robot.dir, npc.robot.speed, stepTime * 1.5
			local px = T.pos[1] + (d[1] * sp + (vx - d[1] * sp) * 0.5) * k
			local py = T.pos[2] + (d[2] * sp + (vy - d[2] * sp) * 0.5) * k
			local pz = T.pos[3] + (d[3] * sp + (vz - d[3] * sp) * 0.5) * k
			local ro, rd = foot.rayOrigin, foot.rayDir
			local rayOrigin = foot.rayO or {}
			foot.rayO = rayOrigin
			rayOrigin[1] = px + A1[1] * ro[1] + A2[1] * ro[2] + A3[1] * ro[3]
			rayOrigin[2] = py + A1[2] * ro[1] + A2[2] * ro[2] + A3[2] * ro[3]
			rayOrigin[3] = pz + A1[3] * ro[1] + A2[3] * ro[2] + A3[3] * ro[3]
			local rayDir = foot.rayD or {}
			foot.rayD = rayDir
			rayDir[1] = A1[1] * rd[1] + A2[1] * rd[2] + A3[1] * rd[3]
			rayDir[2] = A1[2] * rd[1] + A2[2] * rd[2] + A3[2] * rd[3]
			rayDir[3] = A1[3] * rd[1] + A2[3] * rd[2] + A3[3] * rd[3]
			QueryRequire("physical large")
			RejectAllBodies(npc.robot.allBodies)
			RejectAllBodies(NPC_Bodies)
			local hit, dist, normal, shape = QueryRaycast(rayOrigin, rayDir, foot.rayDist)
			local targetTransform = TransformToParentTransform(npc.robot.transform, foot.localRestTransform)
			if hit then
				local tp = targetTransform.pos -- a new table of the line above: written in place
				tp[1], tp[2], tp[3] = rayOrigin[1] + rayDir[1] * dist, rayOrigin[2] + rayDir[2] * dist, rayOrigin[3] + rayDir[3] * dist
			end
			foot.candidateTransform = targetTransform
		end

		--Animate foot
		if npc.hover.contact > 0 then
			if foot.stepAge < foot.stepLifeTime then
				foot.stepAge = math.min(foot.stepAge + dt, foot.stepLifeTime)
				local q = foot.stepAge / foot.stepLifeTime
				q = q * q * (3.0 - 2.0 * q) -- smoothstep
				local p = VecLerp(foot.lastTransform.pos, foot.targetTransform.pos, q)
				p[2] = p[2] + math.sin(math.pi * q)*stepHeight
				local r = QuatSlerp(foot.lastTransform.rot, foot.targetTransform.rot, q)
				foot.worldTransform = Transform(p, r)
				-- (2026-11-29, performance) foot.localTransform is no longer computed here: nothing reads it
				if foot.stepAge == foot.stepLifeTime then
					PlaySound(stepSound, p, 0.5, false)
				end
			end
			local footTr = NpcBodyTr(foot.body) -- (2026-11-17) read once for both holds; (2026-11-29) once per run
			ConstrainPosition(foot.body, npc.robot.body, footTr.pos, foot.worldTransform.pos, 8, foot.linForce)
			ConstrainOrientation(foot.body, npc.robot.body, footTr.rot, foot.worldTransform.rot, 16, foot.angForce)

			-- DebugLine(npc.robot.transform.pos, foot.worldTransform.pos, 1,1,0, 1) --##
			-- DebugLine(npc.robot.transform.pos, foot.candidateTransform.pos, 1,0,0, 1) --##
		end

	end

	if not inStep then
		--Find best step candidate
		local bestFoot = 0
		local bestDist = 0
		for i=1, #npc.feet do
			local foot = npc.feet[i]
			local dist = VecDist(foot.targetTransform.pos, foot.candidateTransform.pos) -- (2026-11-29) no temporary
			if dist > stepLength and dist > bestDist then
				bestDist = dist
				bestFoot = i
			end
		end
		--Initiate best footstep
		if bestFoot ~= 0 then
			local foot = npc.feet[bestFoot]
			foot.lastTransform = GetBodyTransform(foot.body) -- (2026-11-29) already a new table: no copy
			foot.targetTransform = TransformCopy(foot.candidateTransform)
			foot.stepAge = 0
			foot.stepLifeTime = stepTime
		end
	end

end


------------------------------------------------------------------------

function headInit(npc)
	npc.head.body = npc.Head
	-- npc.head.eye = FindLight("eye")
	npc.head.joint = npc.headJoint
end

-- (2026-11-29, performance) in place, the head read once per run (was 4 new tables per call, up to 3 calls per run).
-- Only headUpdate reads head.dir, and it is not called at present.
function headTurnTowards(npc, pos)
	local x, y, z = TdsuVec3(pos)
	local hp = NpcBodyTr(npc.head.body).pos
	npc.head.dir = normalizeInto(npc.head.dir, x - hp[1], y - hp[2], z - hp[3])
end

function headUpdate(npc, dt)

	local t = GetBodyTransform(npc.head.body)
	local fwd = TransformToParentVec(t, Vec(0, 0, -1))

	--Check if head can see player
	local et = GetLightTransform(npc.head.eye)
	local pp = VecCopy(npc.robot.playerPos)
	local toPlayer = VecSub(pp, et.pos)
	local distToPlayer = VecLength(toPlayer)
	toPlayer = VecNormalize(toPlayer)

	-- --Determine player visibility
	-- local playerVisible = false
	-- if npc.config.hasVision and npc.config.canSeePlayer then
	-- 	if distToPlayer < npc.config.viewDistance then	--Within view distance
	-- 		local limit = math.cos(npc.config.viewFov * 0.5 * math.pi / 180)
	-- 		if VecDot(toPlayer, fwd) > limit then --In view frustum
	-- 			RejectAllBodies(npc.robot.allBodies)
	-- 			QueryRejectVehicle(GetPlayerVehicle())
	-- 			if not QueryRaycast(et.pos, toPlayer, distToPlayer, 0, true) then --Not blocked
	-- 				playerVisible = true
	-- 			end
	-- 		end
	-- 	end
	-- end

	if npc.config.aggressive then
		playerVisible = true
	end

	--If player is visible it takes some time before registered as seen
	--If player goes out of sight, head can still see for some time second (approximation of motion estimation)
	if playerVisible then
		local distanceScale = clamp(1.0 - distToPlayer/npc.config.viewDistance, 0.5, 1.0)
		local angleScale = clamp(VecDot(toPlayer, fwd), 0.5, 1.0)
		local delta = (dt * distanceScale * angleScale) / (npc.config.visibilityTimer / 0.5)
		npc.head.seenTimer = math.min(1.0, npc.head.seenTimer + delta)
	else
		npc.head.seenTimer = math.max(0.0, npc.head.seenTimer - dt / npc.config.lostVisibilityTimer)
	end
	npc.head.canSeePlayer = (npc.head.seenTimer > 0.5)

	if npc.head.canSeePlayer then
		npc.head.lastSeenPos = pp
		npc.head.timeSinceLastSeen = 0
	else
		npc.head.timeSinceLastSeen = npc.head.timeSinceLastSeen + dt
	end

	if playerVisible and npc.head.canSeePlayer then
		npc.head.aim = math.min(1.0, npc.head.aim + dt / npc.config.aimTime)
	else
		npc.head.aim = math.max(0.0, npc.head.aim - dt / npc.config.aimTime)
	end

	if npc.config.triggerAlarmWhenSeen then
		local red = false
		if GetBool("level.alarm") then
			red = math.mod(GetTime(), 0.5) > 0.25
		else
			if playerVisible and IsPointAffectedByLight(npc.head.eye, pp) then
				red = true
				npc.head.alarmTimer = npc.head.alarmTimer + dt
				PlayLoop(chargeLoop, npc.robot.transform.pos)
				if npc.head.alarmTimer > npc.head.alarmTime and playerVisible then
					SetString("hud.notification", "Detected by npc.robot. Alarm triggered.")
					SetBool("level.alarm", true)
				end
			else
				npc.head.alarmTimer = math.max(0.0, npc.head.alarmTimer - dt)
			end
		end
		if red then
			SetLightColor(npc.head.eye, 1, 0, 0)
		else
			SetLightColor(npc.head.eye, 1, 1, 1)
		end
	end

	--Rotate head to npc.head.dir
	local fwd = TransformToParentVec(t, Vec(0, 0, -1))
	if playerVisible then
		headTurnTowards(npc, npc.ai.aimPos)
	end
	npc.head.dir = VecNormalize(npc.head.dir)
	--end
	local c = VecCross(fwd, npc.head.dir)
	local d = VecDot(c, npc.robot.axes[2])
	local angVel = clamp(d*10, -3, 3)
	local f = 100
	local mi, ma = GetJointLimits(npc.head.joint)
	local ang = GetJointMovement(npc.head.joint)
	if ang < mi+1 and angVel < 0 then
		angVel = 0
	end
	if ang > ma-1 and angVel > 0 then
		angVel = 0
	end

	ConstrainAngularVelocity(npc.head.body, npc.robot.body, npc.robot.axes[2], angVel, -f , f)

	local vol = clamp(math.abs(angVel)*0.3, 0.0, 1.0)
	if vol > 0 then
		PlayLoop(headLoop, npc.robot.transform.pos, vol)
	end
end

-- function truncateToGround(npc, pos)
-- 	rejectAllBodies(npc.robot.allBodies)
-- 	QueryRejectVehicle(GetPlayerVehicle())
-- 	local hit, dist = QueryRaycast(pos, Vec(0, -1, 0), 5, 0.2)
-- 	if hit then pos = VecAdd(pos, Vec(0, -dist, 0)) end
-- 	return pos
-- end


------------------------------------------------------------------------

function sensorInit(npc)
	npc.sensor = {}
	npc.sensor.blocked = 0
	npc.sensor.blockedLeft = 0
	npc.sensor.blockedRight = 0
	npc.sensor.detectFall = 0
end

function sensorGetBlocked(npc, dir, maxDist)
	dir = VecNormalize(VecAdd(dir, rndVec(0.3)))
	local origin = TransformToParentPoint(npc.robot.transform, Vec(0, 0.8, 0))
	QueryRequire("physical large")
	RejectAllBodies(npc.robot.allBodies)
	local hit, dist = QueryRaycast(origin, dir, maxDist)
	return 1.0 - dist/maxDist
end

function sensorDetectFall(npc)
	local dir = Vec(0, -1, 0)
	local lookAheadDist = 0.6 + clamp(VecLength(GetBodyVelocity(npc.robot.body))/6.0, 0.0, 0.6)
	local origin = TransformToParentPoint(npc.robot.transform, Vec(0, 0.5, -lookAheadDist))
	QueryRequire("physical large")
	RejectAllBodies(npc.robot.allBodies)
	local maxDist = npc.hover.distTarget + 1.0
	local hit, dist = QueryRaycast(origin, dir, maxDist, 0.2)
	return not hit
end

function sensorUpdate(npc, dt)
	local maxDist = npc.config.sensorDist
	local blocked = sensorGetBlocked(npc, TransformToParentVec(npc.robot.transform, Vec(0, 0, -1)), maxDist)
	if sensorDetectFall(npc) then
		npc.sensor.detectFall = 1.0
	else
		npc.sensor.detectFall = 0.0
	end
	npc.sensor.blocked = npc.sensor.blocked * 0.9 + blocked * 0.1

	local blockedLeft = sensorGetBlocked(npc, TransformToParentVec(npc.robot.transform, Vec(-0.5, 0, -1)), maxDist)
	npc.sensor.blockedLeft = npc.sensor.blockedLeft * 0.9 + blockedLeft * 0.1

	local blockedRight = sensorGetBlocked(npc, TransformToParentVec(npc.robot.transform, Vec(0.5, 0, -1)), maxDist)
	npc.sensor.blockedRight = npc.sensor.blockedRight * 0.9 + blockedRight * 0.1
end

------------------------------------------------------------------------

function npc_movement_check_alignment(velocity, direction)
    return VecDot(VecNormalize(velocity), VecNormalize(direction))
end