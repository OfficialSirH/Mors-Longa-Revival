#version 2
DL_LABEL = "MGLgrenade"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../lib/DeleteLog.lua"
#include "../../lib/ScriptSelfDelete.lua"
#include "script/include/player.lua"
-- (v2, 2027-01-01) 40 mm grenade of the MGL (weapons/guns/MGL.lua, still shelved: docs/STATUS.md). v1 by elboydo.
-- server: explodes on the first contact; its shrapnel makes holes, starts fires and hurts any player.
-- client: the glowing sprites of the shrapnel. They fly a path of their own (random, as the server's), so nothing has to
-- be sent for them but the place and the number.

weapon = {
	explosionSize   = 0.1,
	shrapnel_damage = 0.35,
	spall_value     = 380,
}
SPALL_GRAVITY = Vec(0, 0, 0)
SPALL_DISPERSION = 10
GRENADE_DONE_TICKS = 600 -- the script goes 10 s after the grenade: its explosion sound and shrapnel end first

spall = {} -- pieces in flight

function rnd(mi, ma)
	return math.random() * (ma - mi) + mi
end

function rndVec(length)
	local v = VecNormalize(Vec(math.random(-100, 100), math.random(-100, 100), math.random(-100, 100)))
	return VecScale(v, length)
end

function clamp(val, lower, upper)
	return math.max(lower, math.min(upper, val))
end

function server.init()
	munition = FindShape("grenade")
	body = GetShapeBody(munition)
	exploded = false
	explosion_sound = LoadSound("MOD/assets/snd/Weapons/Handheld/Grenade/grenade_explosion.ogg")
end

function server.tick(dt)
	if exploded then
		TickSpall(dt, ServerSpallStep)
		if #spall == 0 then ScriptSelfDeleteAfter(GRENADE_DONE_TICKS) end
		return
	end
	if not IsHandleValid(munition) then return ScriptSelfDeleteAfter(0) end -- cleared away before it hit anything

	QueryRejectBody(body)
	QueryRejectShape(munition)
	for p in Players() do QueryRejectBody(GetToolBody(p)) end -- it starts beside the launcher
	local pos = GetShapeWorldTransform(munition).pos
	if IsShapeBroken(munition) or IsBodyBroken(body) or QueryClosestPoint(pos, 0.1) then
		exploded = true
		if IsHandleValid(body) then Delete(body) end -- first, or the explosion leaves pieces of it
		Explosion(pos, weapon.explosionSize)
		PlaySound(explosion_sound, pos, 50)
		local from = VecAdd(pos, Vec(0, 0.5, 0))
		local amount = weapon.spall_value * weapon.explosionSize
		local count = math.random(amount, amount * 3)
		AddSpall(from, count)
		ClientCall(0, "client.mglSpall", from[1], from[2], from[3], count)
	end
end

function client.init()
	spalling_sprite = LoadSprite("MOD/assets/img/spalling.png")
end

function client.mglSpall(x, y, z, count)
	AddSpall(Vec(x, y, z), count)
end

function client.tick(dt)
	if #spall > 0 then TickSpall(dt, ClientSpallStep) end
end

-- Host: the server half and the client half are two Lua states, each with its own `spall`.
function AddSpall(from, count)
	for i = 1, count do
		local size = math.random(1, 4) / 10
		local damage = rnd(weapon.shrapnel_damage * 0.5, weapon.shrapnel_damage * 1.5) * size
		spall[#spall + 1] = {
			pos = VecCopy(from), vel = rndVec(math.random() * 15),
			life = 3 * (size + 0.2) * (math.random(50, 100) / 100),
			damage = { damage, damage * 0.7, damage * 0.5 },
			width = math.min(math.random(), 0.1), height = math.min(math.random(), 0.1),
			r = 2 + math.random(0, 5) / 10, g = 1.7 + math.random(0, 5) / 10, b = 1 + math.random(0, 10) / 10,
		}
	end
end

--- Moves every piece; `step(piece, next, hit, dist)` returns true when the piece ends.
function TickSpall(dt, step)
	for i = #spall, 1, -1 do
		local s = spall[i]
		s.life = s.life - dt
		local ended = s.life <= 0
		if not ended then
			s.vel = VecScale(s.vel, 0.99)
			s.vel = VecAdd(s.vel, VecScale(Vec(math.random(-1, 1), math.random(-1, 1), math.random(-1, 1)), SPALL_DISPERSION * dt))
			s.vel = VecAdd(s.vel, VecScale(SPALL_GRAVITY, dt))
			local to = VecAdd(s.pos, VecScale(s.vel, dt))
			local dir = VecSub(to, s.pos)
			QueryRequire("physical")
			local hit, dist = QueryRaycast(s.pos, VecNormalize(dir), VecLength(dir))
			ended = step(s, to, hit, dist)
			s.pos = to
		end
		if ended then
			spall[i] = spall[#spall]
			spall[#spall] = nil
		end
	end
end

function ServerSpallStep(s, to, hit, dist)
	local hurt = HurtPlayers(s, to)
	if not hit and not hurt then return false end
	local at = hit and VecAdd(s.pos, VecScale(VecNormalize(VecSub(to, s.pos)), dist)) or s.pos
	if math.random(0, 100) / 100 > 0.96 then SpawnFire(at) end
	MakeHole(at, s.damage[1] * 1.4, s.damage[2] * 1.2, s.damage[3] * 1.2)
	return true
end

function ClientSpallStep(s, to, hit)
	local glow = math.random()
	local r, g, b = s.r * glow, s.g * glow, s.b * glow
	local rot = QuatRotateQuat(QuatLookAt(to, s.pos), QuatEuler(0, 90, 90))
	DrawSprite(spalling_sprite, Transform(s.pos, rot), s.width, s.height, r, g, b, 1, 0, false)
	DrawSprite(spalling_sprite, Transform(s.pos, QuatRotateQuat(rot, QuatEuler(0, 90, 0))), s.width, s.height, r, g, b, 1, 0, false)
	DrawSprite(spalling_sprite, Transform(s.pos, QuatRotateQuat(rot, QuatEuler(90, 0, 0))), s.width, s.width, r, g, b, 1, 0, false)
	return hit
end

--- v1's rule for the one player, for every player: a piece that passes within its own step of the chest hurts.
function HurtPlayers(s, to)
	local reach = VecLength(VecSub(s.pos, to))
	if reach <= 0 then return false end
	local back = VecNormalize(VecSub(s.pos, to))
	for p in Players() do
		local chest = VecLerp(GetPlayerTransform(p).pos, GetPlayerEyeTransform(p).pos, 0.5)
		local toPlayer = VecSub(chest, s.pos)
		local dist = VecLength(toPlayer)
		local scale = clamp(1 - dist / reach, 0, 1)
		if scale > 0 and GetPlayerHealth(p) > 0 then
			toPlayer = VecNormalize(toPlayer)
			if VecDot(back, toPlayer) > 0.9 or dist < 1 then
				if dist < 0.7 or not QueryRaycast(s.pos, toPlayer, dist) then
					local harm = 0.035 * s.damage[1] * scale * 2 * 25 * math.log(math.max(VecLength(s.vel), 1))
					SetPlayerHealth(GetPlayerHealth(p) - harm, p)
					return true
				end
			end
		end
	end
	return false
end
