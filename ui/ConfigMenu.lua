#version 2
DL_LABEL = "ConfigMenu"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../lib/DeleteLog.lua"
#include "script/include/player.lua"
#include "../lib/Config.lua"
#include "ShiftProbe.lua"
#include "NpcProbe.lua"
#include "BuildingProbe.lua"

-- (v2) The Mors Longa debug menu (BACKSPACE) and version text, formerly Config.lua's own init/tick/draw.
-- UI + input on the client; objects the menu spawns are created by the server (ConfigSpawn in Config.lua).

function server.init()
    init_config()
    NpcProbe_ServerInit()
end

function server.configSpawn(xml, transform, allowStatic, makeStatic)
    local entities = allowStatic and Spawn(xml, transform, true, true) or Spawn(xml, transform)
    if makeStatic then
        for _, entity in ipairs(entities) do
            if GetEntityType(entity) == "body" then SetBodyDynamic(entity, false) end
        end
    end
end

-- (2026-11-14, performance) Debug menu "Performance tests": each button does ONE piece of a road segment's work,
-- 40 m above the host, so its freeze can be felt on its own (the API has no wall clock to time it). Spawns are tagged
-- "perftest"; "delete test spawns" removes them (and shows what deleting costs).
PERFTEST = {
    segment = "MOD/prefabs/spawnables/roadsegments/RoadSegment1.xml",
    ground = '<voxbox pos="0.0 0.0 0.0" size="2000 1 784" brush="MOD/main/terrain/ground_building_assets_highway.vox" object="sand:normal"/>',
    decor = "MOD/prefabs/spawnables/roadsegments/decor/RoadSegment1_left.xml",
    -- one rock1.vox reference (8 rocks: 7.4M cells in their boxes, 1.47M filled) and variants
    -- (tools/porting/rock_variant.py). Hollow (same boxes, 0.51M filled): hitch about the same (user, 10 at once).
    -- Half resolution at twice the scale (same size and shapes, 0.94M box cells): much less -> option "Low Detail
    -- Rocks" (rock1_low.vox: tools/porting/rock_variant.py, used per rock piece by segment_pieces.py)
    rock = '<vox pos="0.0 0.0 0.0" file="MOD/assets/vox/terrainpieces/rock1.vox"/>',
    rockhollow = '<vox pos="0.0 0.0 0.0" file="MOD/dev/perftest/rock1_hollow.vox"/>',
    rockhalf = '<vox pos="0.0 0.0 0.0" file="MOD/assets/vox/terrainpieces/rock1_low.vox" scale="2"/>',
}
-- several copies in the SAME frame, 15 m apart in a row (a segment's rocks came all at once before split_heavy.py)
PERFTEST_MANY = { rock10 = { "rock", 10 }, rockhollow10 = { "rockhollow", 10 }, rockhalf10 = { "rockhalf", 10 } }
-- placement check for tools/porting/vox_pieces.py: the whole model, and beside it (+x) its pieces spawned one by one
-- (one file per placed model, same scene transform): the copy must look identical, no gaps or offsets
PERFTEST_SPLIT = {
    rockpieces = { "rock1", 8, 25 },
    hillpieces = { "hill1", 22, 80 },
}
function server.perfTest(p, kind)
    local pos = VecAdd(GetPlayerTransform(p).pos, Vec(0, 40, 0))
    if kind == "scan" then
        -- what RemoveRoad's pass does for every shape, without deleting anything
        local n = 0
        for _, s in ipairs(FindShapes(nil, true)) do
            if not HasTag(s, "nodelete") then
                local t = GetShapeWorldTransform(s)
                if t.pos[1] > 1e9 then n = n + 1 end
            end
        end
        DebugPrint("perftest scan: " .. #FindShapes(nil, true) .. " shapes")
        return
    end
    if kind == "animclear" then
        -- (2026-11-28) DEV animated NPCs: remove them all (dev/anim_npc/animnpc_main.lua)
        SetBool("level.animnpc.clear", true)
        return
    end
    if kind == "npcs10" or kind == "mil10" or kind == "anim10" then
        -- (2026-11-15, NPC performance) 10 normal hostile NPCs 25-35 m ahead, through the real spawner: markers like
        -- a road segment's (world/generation/RandomEnemy.lua turns them into NPCs, one per frame). FPS with the
        -- Gore NPCs switches (Thinking / Run and Navigate / Script enabled / Delete All NPCs) shows what costs.
        -- (2026-11-28) "mil10": the same with military gore NPCs; "anim10": 10 DEV animated NPCs in the same places
        -- (dev/anim_npc/animnpc_main.lua, not in the release: the button does nothing there)
        local t = GetPlayerTransform(p)
        local fwd = TransformToParentVec(t, Vec(0, 0, -1))
        fwd = VecNormalize(Vec(fwd[1], 0, fwd[3]))
        local side = Vec(-fwd[3], 0, fwd[1])
        if kind == "anim10" and not GetBool("level.animnpc.manager") then
            if not HasFile("MOD/dev/anim_npc/animnpc_main.lua") then return end
            Spawn('<script file="MOD/dev/anim_npc/animnpc_main.lua"/>', Transform(), true)
        end
        local face = Transform(Vec(), QuatLookAt(Vec(), VecScale(fwd, -1)))
        for i = 0, 9 do
            local guess = VecAdd(VecAdd(t.pos, VecScale(fwd, 25 + (i % 2) * 10)), VecScale(side, (math.floor(i / 2) - 2) * 4))
            local from = VecAdd(guess, Vec(0, 30, 0))
            local hit, dist = QueryRaycast(from, Vec(0, -1, 0), 80)
            local ground = hit and VecAdd(from, Vec(0, -dist + 0.2, 0)) or guess
            if kind == "anim10" then
                Spawn('<location tags="animnpc_spawn"/>', Transform(ground, face.rot), true)
            else
                Spawn('<location tags="RandomRagdoll Type=' .. (kind == "mil10" and "mil" or "civ") .. ' chance=100 outside"/>', Transform(ground), true)
            end
        end
        DebugPrint("perftest: 10 " .. kind .. " NPC markers placed")
        return
    end
    if kind == "pieces" then
        PerfPieces = { i = 0, next = GetTime(), pos = pos }
        DebugPrint("perftest pieces: " .. #PERFTEST_PIECES .. " pieces, one every 2.5 s")
        return
    end
    local count = 1
    local list
    if PERFTEST_MANY[kind] then kind, count = PERFTEST_MANY[kind][1], PERFTEST_MANY[kind][2] end
    if PERFTEST_SPLIT[kind] then
        local s = PERFTEST_SPLIT[kind]
        list = { { '<vox pos="0.0 0.0 0.0" file="MOD/assets/vox/terrainpieces/' .. s[1] .. '.vox"/>', pos } }
        for k = 0, s[2] - 1 do
            list[#list + 1] = { string.format('<vox pos="0.0 0.0 0.0" file="MOD/assets/vox/terrainpieces/pieces/%s_%02d.vox"/>', s[1], k),
                VecAdd(pos, Vec(s[3], 0, 0)) }
        end
    else
        local xml = PERFTEST[kind]
        if not xml then return end
        list = {}
        for i = 1, count do list[i] = { xml, VecAdd(pos, Vec((i - 1) * 15, 0, 0)) } end
    end
    local shapes = 0
    for _, item in ipairs(list) do
        local entities = Spawn(item[1], Transform(item[2]), true)
        for _, e in ipairs(entities) do
            local t = GetEntityType(e)
            if t == "shape" or t == "body" or t == "location" or t == "trigger" or t == "light" then SetTag(e, "perftest") end
            if t == "shape" then shapes = shapes + 1 end
        end
    end
    if count > 1 then kind = kind .. " x" .. count end
    DebugPrint("perftest " .. kind .. ": " .. shapes .. " shapes spawned")
end
function server.perfTestDelete()
    local n = 0
    for _, s in ipairs(FindShapes("perftest", true)) do Delete(s) n = n + 1 end
    for _, b in ipairs(FindBodies("perftest", true)) do Delete(b) end
    for _, l in ipairs(FindLocations("perftest", true)) do Delete(l) end
    for _, t in ipairs(FindTriggers("perftest", true)) do Delete(t) end
    DebugPrint("perftest: deleted " .. n .. " shapes")
end

-- (v2) Debug menu "vehicle event" buttons (ConfigVehicleEvent in Config.lua). world/generation/RandomVehicleEnemy.lua
-- reads this server registry key on its next tick and runs the event. pos = crosshair (only for "roadblock").
function server.configVehicleEvent(name, pos)
    pos = pos or Vec()
    SetFloat("level.debug.vehicle_event_x", pos[1])
    SetFloat("level.debug.vehicle_event_y", pos[2])
    SetFloat("level.debug.vehicle_event_z", pos[3])
    SetString("level.debug.vehicle_event", name)
end

-- (v2) Debug auto-travel (debug menu "Auto Travel" buttons, ConfigTravel in Config.lua): moves the player forward
-- along the road (+x) until the distance counter (savegame.mod.distanceProgressed) reached start + meters, so a long
-- drive (generation, spawns, cleanup, world shifts) happens without playing it. Hovers TRAVEL_HOVER m above the road
-- in the start lane at TRAVEL_SPEED m/s and waits while there is no road ahead yet. After a world shift
-- (level.world_shifts from GenerateRoad.lua) it pauses a few ticks so it never writes back a pre-shift position.
TRAVEL_SPEED = 40
TRAVEL_HOVER = 2.5

-- (2026-11-26, user) while travelling the player collides with nothing and takes no damage: a pile of fallen
-- props on the travel line pinned the host and stopped a crash-hunt run. Both are persistent player params
-- (script_defs.lua SetPlayerParam): set at the start, the previous values restored when the travel ends.
function TravelPlayerParams(tr, on)
    if not tr or not IsPlayerValid(tr.p) then return end
    if on then
        if not tr.saved then
            tr.saved, tr.mask, tr.god = true, GetPlayerParam("CollisionMask", tr.p), GetPlayerParam("godMode", tr.p)
        end
        SetPlayerParam("CollisionMask", 0, tr.p)
        SetPlayerParam("godMode", true, tr.p)
    else
        SetPlayerParam("CollisionMask", tr.mask or 255, tr.p)
        SetPlayerParam("godMode", tr.god and true or false, tr.p)
    end
end

function EndTravel()
    TravelPlayerParams(Travel, false)
    Travel, shared.travel = nil, nil
end

function server.configTravel(p, meters)
    if not meters or meters <= 0 then
        EndTravel()
        return
    end
    if GetPlayerVehicle(p) ~= 0 then SetPlayerVehicle(0, p) end
    local t = GetPlayerTransform(p)
    local groundY = t.pos[2]
    local hit, dist = QueryRaycast(VecAdd(t.pos, Vec(0, 3, 0)), Vec(0, -1, 0), 20)
    if hit then groundY = t.pos[2] + 3 - dist end
    local start = GetFloat("savegame.mod.distanceProgressed")
    Travel = {
        p = p, start = start, target = start + meters, y = groundY + TRAVEL_HOVER, z = t.pos[3],
        rot = t.rot, shifts = GetInt("level.world_shifts"), wait = 0, published = -1,
    }
    TravelPlayerParams(Travel, true)
end

-- (2026-11-17) Test-tool hook: a tool (the MCP bridge) sets level.debug.perftest_request to a perf test kind, to
-- "file:<prefab path>" (any MOD/ prefab, spawned like the kinds above), or to "delete"; it runs once and is cleared.
-- The result lands in level.debug.perftest_result. A bridge script can't spawn this mod's prefabs itself (MOD/ is the
-- spawning script's mod).
-- (DEBUG client-crash hunt 2026-11-27) "freshhole:<ticks>": spawns roadblocks/roadblock3.xml 14 m in front of the host,
-- then on each of the next <ticks> ticks makes 15 holes (like the tank cook-off's MakeHole loop) in its vehicles'
-- bodies. "freshhole:0" makes them all in the spawn tick itself (control). Tests whether changing just-spawned
-- server entities before the client has them all crashes the client.
FreshHole = nil
local function TickFreshHole()
    local f = FreshHole
    if not f then return end
    local made = 0
    for _, b in ipairs(f.bodies) do
        if IsHandleValid(b) then
            local mi, ma = GetBodyBounds(b)
            for i = 1, 15 do
                if made >= 15 then break end
                MakeHole(VecLerp(mi, ma, math.random()), 0.4, 0.4, 0.4)
                made = made + 1
            end
        end
        if made >= 15 then break end
    end
    f.left = f.left - 1
    f.holes = f.holes + made
    if f.left <= 0 then
        SetString("level.debug.perftest_result", string.format("%.2f freshhole done: %d holes", GetTime(), f.holes))
        FreshHole = nil
    end
end

function TickPerfTestRequest()
    if FreshHole and not FreshHole.fresh then TickFreshHole() end
    if FreshHole then FreshHole.fresh = nil end
    local req = GetString("level.debug.perftest_request")
    if req == "" then return end
    SetString("level.debug.perftest_request", "")
    -- (DEBUG 2026-11-27) "freshcall:<call|none>": roadblock3 like freshhole, plus in the same tick a probe script
    -- (Release copy only: dev_probe/ccprobe.lua) that sends a ClientCall every tick for 40 ticks ("none": silent)
    local fcMode = req:match("^freshcall:(%a+)$")
    if fcMode then
        local host = GetPlayerTransform(1)
        local fwd = TransformToParentVec(host, Vec(0, 0, -1)) fwd[2] = 0 fwd = VecNormalize(fwd)
        local side = Vec(fwd[3], 0, -fwd[1])
        local k = GetInt("level.debug.freshhole_n") % 8
        SetInt("level.debug.freshhole_n", k + 1)
        local pos = VecAdd(VecAdd(host.pos, VecScale(fwd, 14)), VecScale(side, (k - 4) * 30))
        SetString("level.debug.freshcall_mode", fcMode)
        local n = #Spawn("MOD/prefabs/spawnables/roadblocks/roadblock3.xml", Transform(pos, host.rot), true)
        Spawn("<script file='MOD/dev_probe/ccprobe.lua'/>", Transform(pos), true)
        SetString("level.debug.perftest_result", string.format("%.2f freshcall %s: %d entities", GetTime(), fcMode, n))
        return
    end
    local fh = tonumber(req:match("^freshhole:(%d+)$") or "")
    if fh then
        local host = GetPlayerTransform(1)
        local fwd = TransformToParentVec(host, Vec(0, 0, -1)) fwd[2] = 0 fwd = VecNormalize(fwd)
        local side = Vec(fwd[3], 0, -fwd[1])
        local k = GetInt("level.debug.freshhole_n") % 8
        SetInt("level.debug.freshhole_n", k + 1)
        local pos = VecAdd(VecAdd(host.pos, VecScale(fwd, 14)), VecScale(side, (k - 4) * 30))
        local bodies = {}
        for _, e in ipairs(Spawn("MOD/prefabs/spawnables/roadblocks/roadblock3.xml", Transform(pos, host.rot), true)) do
            if GetEntityType(e) == "vehicle" then bodies[#bodies + 1] = GetVehicleBody(e) end
        end
        FreshHole = { bodies = bodies, left = math.max(fh, 1), holes = 0, fresh = fh > 0 }
        if fh == 0 then TickFreshHole() end
        return
    end
    if req == "delete" then server.perfTestDelete() SetString("level.debug.perftest_result", "deleted") return end
    -- (2026-11-20) "travel:<km>": the debug menu's Auto Travel for the host (0 stops it), for long crash-hunt runs
    local km = tonumber(req:match("^travel:([%d%.]+)$") or "")
    if km then
        server.configTravel(1, km * 1000)
        SetString("level.debug.perftest_result", string.format("%.2f travel %.1f km", GetTime(), km))
        return
    end
    -- (2026-11-20) "jointcheck:<path>|<path>|...": spawns the files one Spawn call each (like GenerateRoad's chunks)
    -- 400 m above the host, counts their joints / ropes and how many are attached to fewer than 2 shapes, deletes
    -- everything spawned (scripts too, before they start). Compare a segment file whole vs its chunks.
    local jointList = req:match("^jointcheck:(.+)$")
    if jointList then
        local base = VecAdd(GetPlayerTransform().pos, Vec(0, 400, 0))
        local all, joints, loose, kinds, idx = {}, 0, 0, {}, {}
        for path in string.gmatch(jointList, "[^|]+") do
            for _, e in ipairs(Spawn(path, Transform(base), true)) do all[#all + 1] = e end
        end
        for _, e in ipairs(all) do
            if GetEntityType(e) == "joint" then
                joints = joints + 1
                local n = #GetJointShapes(e)
                if n < 2 then
                    loose = loose + 1
                    local k = GetJointType(e) .. n
                    kinds[k] = (kinds[k] or 0) + 1
                    idx[#idx + 1] = joints
                end
            end
        end
        local kl = {}
        for k, v in pairs(kinds) do kl[#kl + 1] = k .. "=" .. v end
        table.sort(kl)
        for i = #all, 1, -1 do if IsHandleValid(all[i]) then Delete(all[i]) end end
        SetString("level.debug.perftest_result", string.format("%.2f jointcheck: %d joints, %d attached to < 2 shapes (%s) #%s",
            GetTime(), joints, loose, table.concat(kl, " "), table.concat(idx, ",")))
        return
    end
    -- (2026-11-20) "ropeends:<path>#<i>,<i>,...": spawns the file 400 m above the host, and for the listed joint
    -- indices (spawn order, ropes with one shape attached) says which end lies in the attached shape's bounds
    -- ("first" / "last"), i.e. the other end is the loose one (tools/porting/joint_anchors.py rope_ends)
    local rePath, reList = req:match("^ropeends:([^#]+)#(.+)$")
    if rePath then
        local base = VecAdd(GetPlayerTransform().pos, Vec(0, 400, 0))
        local all, js = Spawn(rePath, Transform(base), true), {}
        for _, e in ipairs(all) do if GetEntityType(e) == "joint" then js[#js + 1] = e end end
        local out = {}
        for s in string.gmatch(reList, "%d+") do
            local j = js[tonumber(s)]
            local res = "?"
            if j and GetJointType(j) == "rope" then
                local shapes = GetJointShapes(j)
                local n = GetRopeNumberOfPoints(j)
                -- point indices: 0-based or 1-based is not documented; take whichever answers
                local a = GetRopePointPosition(j, 0) or GetRopePointPosition(j, 1)
                local b = GetRopePointPosition(j, n - 1) or GetRopePointPosition(j, n)
                local function inside(p, sh)
                    local mi, ma = GetShapeBounds(sh)
                    local m = 0.15
                    return p[1] >= mi[1] - m and p[1] <= ma[1] + m and p[2] >= mi[2] - m and p[2] <= ma[2] + m
                        and p[3] >= mi[3] - m and p[3] <= ma[3] + m
                end
                if a and b then
                    local fa, fb = false, false
                    for _, sh in ipairs(shapes) do fa = fa or inside(a, sh) fb = fb or inside(b, sh) end
                    res = (fa and "first" or "") .. (fb and "last" or "") .. "/" .. #shapes
                elseif shapes[1] then
                    -- no rope points right after the spawn: the attached shape's bounds relative to the spawn point
                    -- instead (joint_anchors.py compares them with the rope's <location> ends)
                    local mi, ma = GetShapeBounds(shapes[1])
                    mi, ma = VecSub(mi, base), VecSub(ma, base)
                    res = string.format("%.2f,%.2f,%.2f,%.2f,%.2f,%.2f", mi[1], mi[2], mi[3], ma[1], ma[2], ma[3])
                else
                    res = "noshape"
                end
            end
            out[#out + 1] = s .. "=" .. res
        end
        for i = #all, 1, -1 do if IsHandleValid(all[i]) then Delete(all[i]) end end
        SetString("level.debug.perftest_result", string.format("%.2f ropeends: %s", GetTime(), table.concat(out, " ")))
        return
    end
    -- (2026-11-17) "fileground:<prefab path>": on the ground 15 m in front of the host, facing the same way (vehicles)
    local groundPath = req:match("^fileground:(.+)$")
    if groundPath then
        local t = GetPlayerTransform()
        local fwd = TransformToParentVec(t, Vec(0, 0, -1))
        fwd = VecNormalize(Vec(fwd[1], 0, fwd[3]))
        local from = VecAdd(VecAdd(t.pos, VecScale(fwd, 15)), Vec(0, 30, 0))
        local hit, dist = QueryRaycast(from, Vec(0, -1, 0), 80)
        local pos = hit and VecAdd(from, Vec(0, -dist + 0.1, 0)) or VecAdd(t.pos, VecScale(fwd, 15))
        local e = Spawn(groundPath, Transform(pos, QuatLookAt(pos, VecAdd(pos, fwd))), true)
        SetString("level.debug.perftest_result", string.format("%.2f fileground: %d entities", GetTime(), #e))
        return
    end
    local path = req:match("^file:(.+)$")
    if path then
        PERFTEST.file = path
        req = "file"
    end
    local before = #FindShapes("perftest", true)
    server.perfTest(0, req)
    local added = #FindShapes("perftest", true) - before
    SetString("level.debug.perftest_result", string.format("%.2f %s: %d shapes", GetTime(), req, added))
end

function server.tick(dt)
    TickPerfTestRequest()
    TickTravel(dt)
    TickPerfPieces()
    TickActivity()
    ShiftProbe_ServerTick()
    NpcProbe_ServerTick()
    BuildingProbe_ServerTick()
end

-- (2026-11-14, performance) Debug menu "spawn activity" (savegame.mod.debug.activity, host): an on-screen list of
-- what the generation scripts spawned in the last seconds (each spawn writes level.debug.spawned.<name> = GetTime()),
-- the segment parts still waiting and the NPC bodies in the level, so a stretch of lag can be matched to its cause.
ACTIVITY_NAMES = { "segment", "part", "decor", "building", "roadblock", "enemy", "vehicle", "vehicle_event", "loot",
    "roadsign", "burnt", "cleanup", "world_shift" }
-- The server publishes, every tick while the readout is on, when each kind of spawn last happened (server GetTime)
-- and what it was (file / piece cells). The slow-frame log is on the host's CLIENT (TickSlowFrames): the server
-- tick's GetTimeStep() never exceeded 50 ms during visible freezes (capped), the client's is the frame time.
function TickActivity()
    if not GetBool("savegame.mod.debug.activity") then
        shared.activity = nil
        return
    end
    if GetTime() >= (ActivityNpcNext or 0) then
        ActivityNpcNext = GetTime() + 1
        ActivityNpcs = #FindBodies("Torso", true)
        -- (2026-11-15) how much world is alive (more content = lower steady FPS), and the leader's x (shift at ~93)
        ActivityShapes = #FindShapes(nil, true)
        ActivityBodies = #FindBodies(nil, true)
        local lead = -math.huge
        for pl in Players() do lead = math.max(lead, GetPlayerTransform(pl).pos[1]) end
        ActivityLeadX = lead
    end
    local times, what = {}, {}
    for _, name in ipairs(ACTIVITY_NAMES) do
        times[name] = GetFloat("level.debug.spawned." .. name)
        what[name] = GetString("level.debug.what." .. name)
    end
    shared.activity = { now = GetTime(), times = times, what = what, parts = GetInt("level.debug.parts_waiting"),
        npcs = ActivityNpcs or 0, shapes = ActivityShapes or 0, bodies = ActivityBodies or 0, leadX = ActivityLeadX or 0,
        ahead = GetInt("savegame.mod.debug.gen_ahead") > 0 and GetInt("savegame.mod.debug.gen_ahead") or 300 }
end

-- (2026-11-14) Debug menu "probe ground": every shape along the host's line of sight (the ray goes on through each
-- hit), then every shape in a 1 m box under the first hit (the ray may pass through shapes without collision), with
-- what the engine says: material and palette entry at that point, size and voxel size, collision layer/mask,
-- static/dynamic, tags. For the report "no collision on the bottom layer once the top layer is broken".
function ProbeLine(shape, point, dist)
    local mat, _, _, _, _, entry = GetShapeMaterialAtPosition(shape, point, true)
    local sx, sy, sz, vs = GetShapeSize(shape)
    local layer, mask = GetShapeCollisionFilter(shape)
    local body = GetShapeBody(shape)
    local tags = ListTags(shape) or {}
    return string.format("%s%s (pal %d) %dx%dx%d @%.1fm  coll %d/%d  %s  %s", dist and string.format("%.2f m: ", dist) or "",
        mat ~= "" and mat or "-", entry or 0, sx, sy, sz, vs or 0, layer or -1, mask or -1,
        IsBodyDynamic(body) and "dynamic" or "static", table.concat(tags, " "))
end

function server.probeGround(origin, dir)
    local lines, rejected, first = {}, {}, nil
    for i = 1, 6 do
        QueryRejectShapes(rejected)
        local hit, dist, _, shape = QueryRaycast(origin, dir, 80)
        if not hit then
            lines[#lines + 1] = "(ray: no more hits)"
            break
        end
        local p = VecAdd(origin, VecScale(dir, dist + 0.02))
        first = first or p
        lines[#lines + 1] = "ray " .. ProbeLine(shape, p, dist)
        rejected[#rejected + 1] = shape
    end
    if first then
        local seen = {}
        for _, s in ipairs(rejected) do seen[s] = true end
        for _, s in ipairs(QueryAabbShapes(VecAdd(first, Vec(-0.5, -1, -0.5)), VecAdd(first, Vec(0.5, 0, 0.5))) or {}) do
            if not seen[s] then
                -- the deepest voxel of this shape found in the 1 m column under the first hit
                local found
                for k = 0, 20 do
                    local q = VecAdd(first, Vec(0, -k * 0.05, 0))
                    local m = GetShapeMaterialAtPosition(s, q, true)
                    if m ~= "" then found = q end
                end
                lines[#lines + 1] = "box " .. ProbeLine(s, found or first, nil) .. (found and "" or " (no voxel in the column)")
            end
        end
    end
    shared.probe = lines
    DebugPrint("probe: " .. #lines .. " lines (debug menu readout)")
end

function DrawProbe()
    local lines = shared.probe
    if not lines or not IsPlayerHost(GetLocalPlayer()) then return end
    UiPush()
        UiFont("regular.ttf", 18)
        UiAlign("left top")
        UiTranslate(UiWidth() - 760, 200)
        UiTextShadow(0, 0, 0, 0.9, 1.5)
        UiColor(0.7, 0.95, 1, 1)
        UiText("probe (first hit downward / along sight):")
        for _, l in ipairs(lines) do
            UiTranslate(0, 21)
            UiText(l)
        end
    UiPop()
end

-- (2026-11-14) A slow-frame log was tried here and removed: GetTimeStep() / the frame time a script sees is capped
-- at 1/30 s on both server and client (the readout showed 33 ms, max 33 ms, while the game's counter showed 4 FPS),
-- so scripts cannot time a freeze. The readout's "what" line still names the last file of each kind.

function DrawActivity()
    local a = shared.activity
    if not a or not IsPlayerHost(GetLocalPlayer()) then return end
    UiPush()
        UiFont("bold.ttf", 20)
        UiAlign("left top")
        UiTranslate(20, 200)
        UiTextShadow(0, 0, 0, 0.8, 1.5)
        UiColor(1, 1, 1, 1)
        UiText(string.format("segment parts waiting: %d   NPC bodies: %d", a.parts or 0, a.npcs or 0))
        UiTranslate(0, 24)
        UiText(string.format("alive: %d shapes, %d bodies   leader x %.0f   generate ahead %d m", a.shapes or 0,
            a.bodies or 0, a.leadX or 0, a.ahead or 300))
        UiTranslate(0, 24)
        for _, name in ipairs(ACTIVITY_NAMES) do
            local t = a.times and a.times[name] or 0
            local age = t > 0 and a.now - t or -1
            if age >= 0 and age < 3 then UiColor(1, 0.9, 0.3, 1) else UiColor(0.7, 0.7, 0.7, 0.8) end
            local detail = ((a.what and a.what[name]) or ""):gsub("^MOD/prefabs/spawnables/", "")
            UiText(name .. ": " .. (age < 0 and "-" or string.format("%.1f s ago", age)) .. (detail ~= "" and ("  " .. detail) or ""))
            UiTranslate(0, 22)
        end
    UiPop()
end

-- "segment piece by piece": RoadSegment1 cut into its content groups by tools/porting/perf_pieces.py (dev files,
-- not in the release), spawned one every 2.5 s with its name printed, to pin the segment's freeze on one group
PERFTEST_PIECES = {
    { "road", "MOD/dev/perftest/RoadSegment1_01_road.xml" },
    { "highway lights", "MOD/dev/perftest/RoadSegment1_02_highway_lights.xml" },
    { "terrain", "MOD/dev/perftest/RoadSegment1_03_terrain.xml" },
    { "ground sand", "MOD/dev/perftest/RoadSegment1_04_ground_sand.xml" },
    { "ground voxagon", "MOD/dev/perftest/RoadSegment1_06_ground_voxagon.xml" },
    { "ground ditch", "MOD/dev/perftest/RoadSegment1_07_ground_ditch.xml" },
    { "ground water", "MOD/dev/perftest/RoadSegment1_08_ground_water.xml" },
    { "ground wall", "MOD/dev/perftest/RoadSegment1_09_ground_wall.xml" },
    { "ground vox", "MOD/dev/perftest/RoadSegment1_10_ground_vox.xml" },
    { "signs", "MOD/dev/perftest/RoadSegment1_11_signs.xml" },
    { "Power Lines", "MOD/dev/perftest/RoadSegment1_12_Power_Lines.xml" },
    { "Background", "MOD/dev/perftest/RoadSegment1_13_Background.xml" },
    { "trigger", "MOD/dev/perftest/RoadSegment1_14_trigger.xml" },
}
function TickPerfPieces()
    local seq = PerfPieces
    if not seq or GetTime() < seq.next then return end
    seq.i = seq.i + 1
    local piece = PERFTEST_PIECES[seq.i]
    if not piece then
        DebugPrint("perftest pieces: done")
        PerfPieces = nil
        return
    end
    local entities = Spawn(piece[2], Transform(seq.pos), true)
    local shapes = 0
    for _, e in ipairs(entities) do
        local t = GetEntityType(e)
        if t == "shape" or t == "body" or t == "location" or t == "trigger" or t == "light" then SetTag(e, "perftest") end
        if t == "shape" then shapes = shapes + 1 end
    end
    DebugPrint(string.format("piece %d/%d: %s (%d shapes)", seq.i, #PERFTEST_PIECES, piece[1], shapes))
    seq.next = GetTime() + 2.5
end

function TickTravel(dt)
    local tr = Travel
    if not tr then return end
    if not IsPlayerValid(tr.p) or GetPlayerHealth(tr.p) <= 0 then
        EndTravel()
        return
    end
    local dist = GetFloat("savegame.mod.distanceProgressed")
    if dist >= tr.target then
        SetPlayerVelocity(Vec(), tr.p)
        EndTravel()
        return
    end
    TravelPlayerParams(tr, true) -- re-applied every tick (a respawn or another script may reset them)
    local shifts = GetInt("level.world_shifts")
    if shifts ~= tr.shifts then
        tr.shifts = shifts
        tr.wait = 3
    end
    if tr.wait > 0 then
        tr.wait = tr.wait - 1
        return
    end
    if GetPlayerVehicle(tr.p) ~= 0 then SetPlayerVehicle(0, tr.p) end
    local pos = GetPlayerTransform(tr.p).pos
    local roadAhead = QueryRaycast(Vec(pos[1] + 30, tr.y + 20, tr.z), Vec(0, -1, 0), 60)
    local step = roadAhead and TRAVEL_SPEED * dt or 0
    SetPlayerTransform(Transform(Vec(pos[1] + step, tr.y, tr.z), tr.rot), tr.p)
    SetPlayerVelocity(Vec(), tr.p)
    if GetTime() - tr.published > 0.25 then
        tr.published = GetTime()
        shared.travel = { done = math.max(0, dist - tr.start), total = tr.target - tr.start, waiting = not roadAhead }
    end
end

function client.init() ConfigMenu_Init() end
function client.tick() ConfigMenu_Tick() ShiftProbe_ClientTick() NpcProbe_ClientTick() BuildingProbe_ClientTick() end
function client.draw()
    ConfigMenu_Draw()
    DrawActivity()
    DrawProbe()
    ShiftProbe_Draw()
    NpcProbe_Draw()
    BuildingProbe_Draw()
    local tr = shared.travel
    if tr then -- (v2) auto-travel progress
        UiPush()
            UiFont("bold.ttf", 28)
            UiAlign("center top")
            UiTranslate(UiCenter(), 120)
            UiTextShadow(0, 0, 0, 0.8, 1.5)
            UiColor(1, 1, 0.5, 1)
            UiText(string.format("Auto-travel: %.1f / %.1f km%s  (debug menu: Stop)", tr.done / 1000, tr.total / 1000,
                tr.waiting and "  - waiting for road" or ""))
        UiPop()
    end
end
function client.handleCommand(cmd) HandleQuickload(cmd) end

-- (2027-01-01) a quick load turns Settings / config into empty tables: make them again (lib/Settings.lua)
function server.handleCommand(cmd) RestoreAfterQuickload(cmd) end
