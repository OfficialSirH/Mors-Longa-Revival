#version 2
DL_LABEL = "MGL"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../lib/DeleteLog.lua"
#include "script/include/player.lua"
#include "gunfunctions.lua"
#include "gunnet.lua"
#include "../../lib/Settings.lua"
-- (v2, 2027-01-01) MGL, a 40 mm grenade launcher with six rounds. Still shelved (docs/STATUS.md): no level loads this
-- script, it is kept in step with the other guns so that it can be added to the GunScripts group of the levels.
-- Built like RPG.lua: the holder's client aims, shoots and counts the rounds in the inventory's item; the server spawns
-- the grenade (weapons/guns/MGLgrenade.lua); the other players hear the shot through the server.
-- Open: no reload (the mod has no 40 mm item), no hands on the model.

Init_Settings()

MGL_ID = "gun-mgl"
MGL_SPEED = 50             -- m/s, as v1
MGL_SPEED_SPREAD = 0.25
MGL_SHOT_TIME = 0.3        -- s between two shots
MGL_KICK = Vec(0, 0.2, 0.3)
MGL_ZOOM = 1.5             -- field of view / (1 + this) when aiming
MGL_SOUND = "MOD/assets/snd/vgo.ogg"

function server.init()
	RegisterTool(MGL_ID, "MGL", "MOD/assets/vox/MGL.vox", 1)
	-- (v2) tools are enabled per player by inventory.lua (server)
	GunNet_ServerInit()
end

function server.tick(dt)
	GunNet_ServerTick(dt)
end

-- the shot for the other players (as RPG.lua server.rpgLaunch)
function server.mglLaunch(playerId, pos)
	ClientCall(0, "client.mglLaunch", playerId, pos)
end

function client.mglLaunch(playerId, pos)
	if IsPlayerLocal(playerId) then return end
	if client.gun3pFired then client.gun3pFired[playerId] = GetTime() end -- third-person pose: shooting
	PlaySound(gunsound, pos)
end

function client.init()
	gunsound = LoadSound(MGL_SOUND)
	emptysound = LoadSound("MOD/assets/snd/Weapons/rpg/RPG_fire_plr_emty_0.ogg")
	ammo = 0
	shootTimer = 0
	kick = 0
	zoom = 0
end

function client.tick(dt)
	GunNet_ClientTick(dt)
	if not GunInInventory(MGL_ID) then return end

	shootTimer = math.max(shootTimer - dt, 0)
	kick = math.max(kick - dt / (MGL_SHOT_TIME * 2), 0)
	if GetPlayerTool() ~= MGL_ID then zoom = 0 return end

	local key = "inventory.guns." .. GetInt("inventory.curprimary") .. ".item"
	local guninfo = Split(GetString(key), "_")
	if guninfo[1] ~= MGL_ID then return end
	ammo = tonumber(guninfo[5]) or 0
	unlimitedammo = GetBool("savegame.mod.unlimitedammo")

	local aiming = GetPlayerCanUseTool() and InputDown("grab") and not IsHandleValid(GetPlayerGrabBody())
	zoom = aiming and math.min(zoom + dt / 0.5, 1) or math.max(zoom - dt / 0.25, 0)
	if zoom > 0 then SetCameraFov(GetInt("options.gfx.fov") / (1 + MGL_ZOOM * zoom)) end

	if GetPlayerCanUseTool() and GetPlayerGrabShape() == 0 and InputPressed("usetool") and shootTimer <= 0 then
		if ammo > 0 or unlimitedammo then
			MglShoot()
			if not unlimitedammo then
				guninfo[5] = ammo - 1
				SetString(key, table.concat(guninfo, "_"))
				SetBool("inventory.update", true)
			end
		else
			PlaySound(emptysound, GetPlayerTransform().pos, 0.7)
		end
	end
	SetToolTransform(Transform(VecScale(MGL_KICK, kick * (1 - shootTimer / MGL_SHOT_TIME))))
end

function MglShoot()
	PlaySound(gunsound)
	local cam = GetPlayerCameraTransform()
	local from = TransformToParentPoint(cam, Vec(0.2, -0.5, -0.8))
	-- a wall closer than that: start just in front of it, not inside or behind it (as RPG.lua)
	local way = VecSub(from, cam.pos)
	QueryRejectBody(GetToolBody())
	local blocked, dist = QueryRaycast(cam.pos, VecNormalize(way), VecLength(way) + 0.3)
	if blocked then from = VecAdd(cam.pos, VecScale(VecNormalize(way), math.max(dist - 0.4, 0.2))) end

	local fwd = TransformToParentVec(cam, Vec(0, 0, -1))
	local speed = MGL_SPEED + (math.random() * 2 - 1) * MGL_SPEED_SPREAD
	GunNet_SpawnCasing("MOD/prefabs/MGLgrenade.xml", Transform(from, cam.rot), VecScale(fwd, speed))
	ServerCall("server.mglLaunch", GetLocalPlayer(), from)
	shootTimer = MGL_SHOT_TIME
	kick = 1
end

function client.draw()
	GunNet_DebugParts()
	if GetPlayerTool() == MGL_ID and GetPlayerCanUseTool() then
		SetBool("hud.aimdot", false)
		UiAlign("center middle")
		UiTranslate(UiCenter() * 1.01, UiMiddle())
		UiImage("ui/hud/crosshair-launcher.png")
	end
end
