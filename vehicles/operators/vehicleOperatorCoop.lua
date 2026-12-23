-- (v2, Phase 3) Co-op helpers for the enemy / convoy car scripts (chaseOperator.lua, chaseOperatorTransport.lua,
-- ConvoyOperations.lua, ConvoyOperatorTransport.lua). Those scripts run on the SERVER only; v1 asked for "the player"
-- (on the server that would always be the host). Include AFTER masterScriptRemoverAPI.lua (queueRemoval is
-- redefined here) and after "script/include/player.lua" (Players()).

--- Nearest living player to pos (all dead: nearest player; no players: 0 = host).
function OpTargetPlayer(pos)
	local best, bestD, bestAlive = nil, math.huge, false
	for p in Players() do
		local alive = GetPlayerHealth(p) > 0
		local d = VecLength(VecSub(GetPlayerTransform(p).pos, pos))
		if (alive and not bestAlive) or (alive == bestAlive and d < bestD) then
			best, bestD, bestAlive = p, d, alive
		end
	end
	return best or 0
end

function OpTargetTransform(pos)
	return GetPlayerTransform(OpTargetPlayer(pos))
end

--- v1 "GetPlayerVehicle() == vehicle": is any player in this vehicle (driver or passenger)?
function OpAnyPlayerInVehicle(vehicle)
	for p in Players() do
		if GetPlayerVehicle(p) == vehicle then return true end
	end
	return false
end

--- v1 played the distant crash layer at the player's camera, volume = distance / 10. Now for every player.
function OpPlayDistantSound(sound, pos)
	for p in Players() do
		local cam = GetPlayerCameraTransform(p).pos
		PlaySound(sound, cam, VecLength(VecSub(pos, cam)) / 10)
	end
end

--- v1 lookatcarnage (ConvoyOperations): a dying car within 45 m blurs the player's camera (depth of field, client)
--- and slows time to 0.3 (server). Slow motion only with one player (it would slow everyone down).
OpCarnageSent = {}
function OpCarnage(vehiclePos)
	local near = false
	for p in Players() do
		local d = VecLength(VecSub(vehiclePos, GetPlayerTransform(p).pos))
		if d < 45 then
			near = true
			if GetTime() - (OpCarnageSent[p] or -1) > 0.1 then
				OpCarnageSent[p] = GetTime()
				ClientCall(p, "client.opCarnageDof", p, d)
			end
		end
	end
	if near and GetPlayerCount() == 1 then SetTimeScale(0.3) end
end

function client.opCarnageDof(target, dist)
	local me = GetLocalPlayer()
	if target ~= me and not (target == 0 and IsPlayerHost(me)) then return end
	OpDofDist = dist
	OpDofUntil = GetTime() + 0.2
end

-- (2026-11-26, performance) Effects run on each client, not the server. The server's SpawnParticle / PointLight /
-- PlayLoop / DrawBodyOutline calls were sent to every client one call at a time, every frame (smoke, siren, radio,
-- fire light; teardown-modding skill, measured). Now the server only says WHICH effects are on:
--   OpFx(name)        marks a per-frame effect as on for this frame (name = a global function of the script, e.g.
--                     "smokedmg"); OpFxCommit() at the end of server.tick writes the set to shared.opfx, only when
--                     it changed (shared is sent to every client on each change)
--   OpFxOnce(name)    a one-time effect (the explosion's sparks and debris): one ClientCall to everyone
--   OpFxBodies(list)  the bodies fxDying outlines (the script's own, from the server's FindBodies)
-- Each client's half of the script then calls those functions every frame with its own `vehicle` (shared.opfxv),
-- after loading its own sounds (OpFxClientInit, defined by the script). The functions are the v1 ones, unchanged:
-- they exist in both halves (the file is loaded in both).
OpFxNow = {}
function OpFx(name) OpFxNow[name] = true end

function OpFxCommit()
	local names = {}
	for n in pairs(OpFxNow) do names[#names + 1] = n end
	table.sort(names)
	local s = table.concat(names, " ")
	OpFxNow = {}
	if shared.opfxv ~= vehicle then shared.opfxv = vehicle end
	if s ~= OpFxLast then
		OpFxLast = s
		shared.opfx = s
	end
end

function OpFxOnce(name)
	if shared.opfxv ~= vehicle then shared.opfxv = vehicle end
	ClientCall(0, "client.opFxOnce", name)
end

function OpFxBodies(list)
	local old = shared.opfxb
	if old and #old == #list then return end
	shared.opfxb = list
end

local function opFxRun(name)
	if not OpFxLoaded then
		OpFxLoaded = true
		if OpFxClientInit then OpFxClientInit() end
	end
	vehicle = shared.opfxv or 0
	if vehicle == 0 or not IsHandleValid(vehicle) then return end
	local f = _G[name]
	if type(f) == "function" then f() end
end

function client.opFxOnce(name) opFxRun(name) end

--- (client) the dying car's fire light, smoke and outlines of its bodies (v1, from OperatorTick)
function fxDying()
	smoke()
	PointLight(GetVehicleTransform(vehicle).pos, 1, 0.75, 0.25, 20)
	for _, b in ipairs(shared.opfxb or {}) do
		if IsHandleValid(b) then
			DrawBodyOutline(b)
			B = GetBodyTransform(b)
			if smokeBody then smokeBody(b) else smokeall() end
		end
	end
end

function client.tick(dt)
	if OpDofUntil and GetTime() < OpDofUntil then SetCameraDof(OpDofDist) end
	local s = shared.opfx
	if s and s ~= "" then
		for name in string.gmatch(s, "%S+") do opFxRun(name) end
	end
end

--- v1 queueRemoval (masterScriptRemoverAPI) registers a pause menu button to find the script's own handle; that
--- trick does not work on the server. The script now just goes idle (server callbacks check OpFinished).
function queueRemoval()
	OpFinished = true
	ScriptSelfDelete() -- (2026-11-17) now possible: GetScriptId() (lib/ScriptSelfDelete.lua)
end
