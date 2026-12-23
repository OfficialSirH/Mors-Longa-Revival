#version 2
DL_LABEL = "heliCrashSmoke"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../lib/DeleteLog.lua"
#include "script/include/player.lua"
-- (v2) server: heli wreck smoke, scorch paint and fire loop.
--[[
#include "../../lib/TDSU/tdsu.lua"
#include "../../lib/masterScriptRemoverAPI.lua"
]]

DebugMode = false


function server.init()

	DrawPoints = {}

	CrashLight = FindLight("heliCrash", false)
	local pos = GetLightTransform(CrashLight).pos

	-- (the fire loop is loaded by each client: client.init)

	local width = 5
	local points = 20
	local h = 3.5
	for i = 1, points do

		local paintPos = VecAdd(pos, Vec(
			(math.random() - 0.5) * width * 2,
			(math.random() * -h),
			(math.random() - 0.5) * width * 2
		))

		Paint(paintPos, math.random()*4, "explosion", math.random() + 0.5)

		table.insert(DrawPoints, paintPos)

	end

end

-- (2026-11-26, performance) the smoke (one particle per physics step) and the fire loop are made by each client
-- (client.update / client.tick below): server particles and loops were sent to every client one call at a time.
-- The server only publishes the wreck's light and whether it still burns (shared, changed twice in its life).
function SmokeStep()
	local pos = VecAdd(GetLightTransform(CrashLight).pos, Vec(0, -0.3, 0))

	ParticleReset()
	ParticleType("smoke")
	ParticleRadius(0.5, math.random())
	ParticleAlpha(math.random(), 0, "constant", 0.1, 0.5)
	ParticleGravity(10)
	ParticleDrag(2)
	ParticleColor(
		0 + (math.random()/5),
		0 + (math.random()/5),
		0 + (math.random()/5),
		0 + (math.random()/5),
		0 + (math.random()/5),
		0 + (math.random()/5))

	SpawnParticle(
		pos,
		Vec(2 * math.random(), 5 + math.random(), 2 * math.random()),
		math.random(10,20))

end

function client.init()
	CrashLoop = LoadLoop("MOD/assets/snd/Physics/fire_small.ogg")
end

local function burning()
	CrashLight = shared.light
	return shared.burning and CrashLight and CrashLight ~= 0 and IsHandleValid(CrashLight)
end

function client.update()
	if burning() then SmokeStep() end
end

function client.tick()
	if burning() then PlayLoop(CrashLoop, VecAdd(GetLightTransform(CrashLight).pos, Vec(0, -0.3, 0)), 0.1) end
end

function server.tick()
	if not IsHandleValid(CrashLight) then
		-- (v2) v1 queueRemoval() (pause-menu handle trick) does not work on the server: just stop.
		Finished = true
	end
	if shared.light ~= CrashLight then shared.light = CrashLight end
	if shared.burning ~= not Finished then shared.burning = not Finished end
	if Finished then return end

	if DebugMode then
		for index, pos in ipairs(DrawPoints) do
			DrawDot(pos, 1/10,1/10, 1,0,1,1, false)
		end
	end

end
