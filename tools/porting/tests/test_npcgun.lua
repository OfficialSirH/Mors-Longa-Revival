-- Mock test for npc_init_gun_entity in npcs/GoreNPCs/scripts/components/goreai_combat.lua (2026-12-25): a new npc's gun
-- appears in its right hand. It used to be spawned at npc.torsoPos, which tick_npcs sets only later: nil = the level's
-- origin, from where the hold constraint pulled the gun across the level. Run from the repo root with Lua 5.1:
-- lua5.1 tools/porting/tests/test_npcgun.lua

local function add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
function Vec(x, y, z) return { x or 0, y or 0, z or 0 } end
VecAdd = add
function VecSub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
function Transform(p, r) return { pos = p or Vec(), rot = r or { 0, 0, 0, 1 } } end -- as the engine: no position = origin
function TransformToLocalPoint(t, p) return VecSub(p, t.pos) end                    -- no rotations in this test
function TransformToParentPoint(t, p) return add(t.pos, p) end
function DeepCopy(t)
	if type(t) ~= "table" then return t end
	local c = {}
	for k, v in pairs(t) do c[k] = DeepCopy(v) end
	return c
end
function ternary(c, a, b) if c then return a else return b end end
function GetRandomArrayValue(t) return t[1] end

-- the soldier stands far from the origin; the gun prefab: one body, its handle 0.3 m behind the body's origin
local L_ARM, R_ARM, GUN = 11, 12, 50
local HANDLE = Vec(0, -0.1, -0.3)
local BODY = { [L_ARM] = Vec(119.6, 5, 100), [R_ARM] = Vec(120.4, 5, 100) }
local SHAPES = { [L_ARM] = { 21 }, [R_ARM] = { 22 }, [GUN] = { 51 } }
local SHAPEBODY = { [21] = L_ARM, [22] = R_ARM, [51] = GUN }
function GetBodyShapes(b) return SHAPES[b] or {} end
function GetShapeWorldTransform(s) return Transform(BODY[SHAPEBODY[s]]) end
function AabbGetShapeCenterBottomPos(s) return add(BODY[SHAPEBODY[s]], Vec(0, -0.4, 0)) end
function GetBodyTransform(b) return Transform(BODY[b]) end
function SetBodyTransform(b, t) BODY[b] = t.pos end
function GetShapeLights(s) return s == 51 and { 52 } or {} end
function GetLightTransform() return Transform(add(BODY[GUN], HANDLE)) end
function GetEntityType(e) return e == GUN and "body" or "shape" end
function HasTag(e, tag) return (e == 52 and tag == "handle") or (e == 51 and tag == "barrel") end
function GetTagValue() return "0.1" end
function SetTag() end
function SetShapeCollisionFilter() end
function GetPlayerVehicle() return 0 end
local spawned
function Spawn(path, tr)
	spawned = { path = path, pos = tr.pos }
	BODY[GUN] = tr.pos
	return { 51, GUN }
end

local function load(path)
	local src = io.open(path, "rb"):read("*a"):gsub("\r", ""):gsub("\n#[^\n]*", "\n")
	assert(loadstring(src, path))()
end
load("npcs/GoreNPCs/scripts/components/goreai_limbs.lua")
load("npcs/GoreNPCs/scripts/components/goreai_combat.lua")
LootsPath = "MOD/loots/"
GUN_CLASSES, GUN_FACTIONS, GUN_PREFABS, GunClassUnlocks = {}, {}, { { gun_path = "gun.xml" } }, {}
NPC_TEAMS = { none = "none" }

local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end print("ok  " .. msg) end
local function dist(a, b) local d = VecSub(a, b) return math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2) end

-- as npc_create / npc_init leave it when the gun's turn comes: limbs measured, no torsoPos yet
local npc = { L_ARM = L_ARM, R_ARM = R_ARM, AllBodies = {}, barrel = 0, ai = { spawnTags = {}, teams = { team = "none" } },
	boss = { isBoss = true, boss_preset = { gun = { gun_path = "gun.xml" } } }, hands = {} }
for key, body in pairs({ left = L_ARM, right = R_ARM }) do
	npc.hands[key] = { body = body, body_local_pos = Vec(0, -0.4, 0) }
end
npc_init_gun_entity(npc)

local hand = npc_get_hand_pos(npc.hands.right)
check(npc.torsoPos == nil, "the torso position is not known yet when the gun is made")
check(spawned.path == "MOD/loots/gun.xml" and dist(spawned.pos, hand) < 1e-6, "the gun is spawned at the right hand, not at the origin")
check(npc.Gun.body == GUN and dist(GetLightTransform(npc.Gun.handle).pos, hand) < 1e-6,
	"its handle lies in the hand: nothing left for npc_hold_gun to pull")
print("all npc gun tests passed")
