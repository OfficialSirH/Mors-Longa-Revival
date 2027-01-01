# Mors Longa Revival — performance

Part of the technical reference (index and conventions: [TECHNICAL_REFERENCE.md](TECHNICAL_REFERENCE.md)).
Marks: **[verified in-game]**, **[official source]**, **[unverified]**.

Phase 5 step 4 (2026-11-14/15). How generation and NPCs work otherwise: [SYSTEMS.md](SYSTEMS.md).

## Road generation and cleanup
* Roadside decor (2026-11-14, performance): in 16 of 20 road segments 73-98% of the ~3400 shapes were the `decor`
  group (about 42 bushes per segment, each 60-90 small rotated pieces), all built in the segment's one Spawn: the
  1-several-second freeze at each new segment. `tools/porting/split_decor.py` moved the decor into
  `prefabs/spawnables/roadsegments/decor/<Segment>_left/right.xml` (same parent chain as text, so every shape keeps
  its placement and the group defaults `collide=false`, `tags=veg`; the tool proves it, and is re-runnable), with
  the list in the generated `world/generation/DecorParts.lua`. GenerateRoad spawns the parts one per frame from the
  frame after the segment (`server.tick`, not the 60 Hz update that can run several times in one frame), shifts
  waiting parts with the world, thins them with the foliage setting as before, and skips them on Nightmare (it
  deletes all veg) or with the debug switch "spawn roadside decor" off. M8's animated derricks (script + joints)
  stay in the segment. The horde level and the credits prefab place the decor parts next to RoadSegment1.
  test_decor.lua. In-game tests then showed the decor was NOT the main cost (debug menu "Performance tests", left
  column: test spawns 40 m above the host; "piece by piece" spawns RoadSegment1 cut into its content groups by
  `tools/porting/perf_pieces.py` into `dev/perftest/`). User's ranking: hidden bedrock floor > terrain > sand; a
  1.6M-cell sand box, 1600 bush shapes, RemoveRoad's scan and deletes felt instant. A shape seems to cost by its
  whole (cropped) box, empty air included (engine not readable; reading of the tests).
* Segment weight (2026-11-14, user OK for all three):
  * `tools/porting/lighten_terrain.py`: the hidden unbreakable floors under the sand ("bedrock" voxagons, 4-8M
    cells; "unbreakable ground" voxboxes, up to 4M) became unbreakable plates of 40 cm voxels (scale 4, same top
    height, colour of the brush object): ~30x fewer cells. Behaviour change: only visible if someone digs
    through the sand. MorsLongaHill / MorsLongaDunes (cropped boxes 0.6M / 2.1M cells, 0.5-3.4% filled) are cut
    into cropped tiles (`assets/vox/terrainpieces/tiles/`, identical voxels). Placement rule from
    `blender_vehicle.py` (vox origin = bottom centre of the cropped model, x/depth centred by floor(size/2));
    voxagon vertex (a, b) = local (x, z), extruded up (checked against the sand boxes' edges). The tool checks
    every voxel's placement and the plates' cover before writing.
  * `tools/porting/split_heavy.py`: each child of a segment's `terrain` / `Background` groups (rocks: rock1.vox is 8
    solid rocks of ~1M cells per reference, up to 25 references per segment; tiled hills) became its own prefab in
    `prefabs/spawnables/roadsegments/parts/` (`HeavyParts.lua`), spawned one per frame after the segment, before
    its decor. Nothing under a script / vehicle / body moves (RoadSegmentH's shop script owns a Background group).
    The marker spawners (buildings, enemies, loot, vehicles, road signs, burnt bodies) wait while
    `level.segment.loading` is set. Horde level / credits prefab place the parts next to RoadSegment1.
  * Rocks still hitch after that (user: ~5 s of low FPS while a segment's rocks come in). Debug-menu tests with 10
    rock1.vox references in one frame (`tools/porting/rock_variant.py`, `dev/perftest/`): hollow (same boxes,
    filled 1.47M -> 0.51M) about the same; half resolution at twice the scale (box cells 7.4M -> 0.94M) much
    less. So box cells cost, filled voxels don't. Tiling barely helps rocks (compact: 32-voxel tiles 7.4M -> 3.3M
    cells, 8 -> 239 shapes). Fix (user: all rocks, as a graphics option like Disable Shadows): option
    "Low Detail Rocks" (Performance > Visual, `low_detail_rocks`, on by default; the host's, read at each spawn).
    `tools/porting/low_rocks.py` writes `assets/vox/terrainpieces/rock1_low.vox` (half resolution, node offsets
    halved; placed at twice the scale, within one original voxel) and, for each road-segment file using rock1.vox
    (129 split parts + RoadSegmentM4, whose rocks sit in its `ground` group / voxagon-holding background groups),
    a copy under `prefabs/spawnables/roadsegments/lowrocks/` with only those tags changed;
    `world/generation/LowRocks.lua` maps original -> copy, `GenerateRoad.lua` `RockVariant` swaps at Spawn. Re-run
    the tool after editing a segment or part (the mock test `test_decor` fails on a missing copy).
    rock1.vox is ONE rock cut into 8 octant models meeting at 0 (a model's centre voxel, size // 2, sits at its
    node `_t`). The first rock1_low reduced each model from its own (odd) edge: blocks straddled the cuts and left
    1-voxel gaps (user screenshot, big rocks). Now blocks follow the file's even coordinates and `rock_variant.py`
    checks that the pieces reproduce the reduced whole rock exactly (fails on the old file).
  * Debug menu "spawn activity" (Performance tests, host): on-screen list of what was spawned in the last seconds
    (segment, its parts / decor, buildings, roadblocks, enemies, vehicles, vehicle events, loot, road signs, burnt
    bodies, RemoveRoad's cleanup pass), segment parts waiting, NPC bodies (`Torso`). Each spawn writes
    `level.debug.spawned.<name>`; `ui/ConfigMenu.lua` TickActivity / DrawActivity. User (after Low Detail Rocks):
    hitches shorter, but big hitches turn into long stretches of lag: to match with this readout.
    Readout result (user screenshots): most lag stretches = a segment's parts spawning (segment < 1 s ago, part
    now, 4-8 parts waiting); two with nothing spawned for ~12 s (world shift added to the readout since); the
    spawners all fire in one frame when the parts are done.
  * Offline estimate of box cells (scratch script, low rocks; voxbox = its size, vox = cropped models): parts
    155.6M in all, a low rock part 0.92M; RoadSegment1's own file 5.9M (felt 0.5-1 s in the debug test). Segment
    files spawned in ONE frame: S1 84M (12 refs of hill1.vox / hill1r.vox: 22 thin terrace models, 5.85M per
    ref, 40-90% filled, tiling saves only ~25%), L1 37M (border wall voxboxes), B1 31M (+ part B1_002 19M: 4
    hills), F 30M, M4 28.5M (16 low rocks in its `ground` group, never split), M1/M2 17M (overpass voxboxes).
    Voxboxes may cost less than vox per cell (a 1.6M sand voxbox felt instant): not measured.
  * Pieces under a per-frame budget (user OK 2026-11-14; replaces one part per frame and the lowrocks copies):
    `split_heavy.py` also moved every rock1 / hill1 / hill1r / hill2 reference out of the segment files (M4's 16
    rocks, S1's 12 hills, B1's 2) into parts; `vox_pieces.py` wrote each placed model of those files as its own
    .vox with the same scene transform node (`assets/vox/terrainpieces/pieces/`: rock octants up to 1.27M cells,
    low 0.16M, hill layers up to 0.66M); `segment_pieces.py` cut every part into pieces (groups / compounds into
    children above 100k cells, model references into their pieces; rock pieces carry their low-detail element) ->
    `world/generation/SegmentPieces.lua` (2187 pieces, shared ancestor heads). GenerateRoad's queue spawns pieces
    from the frame after the segment, as many per frame as fit in the budget (250k box cells by default, debug menu
    "piece budget" 100k / 250k / 500k / 1M; at least one per frame), then the decor one per frame. Low Detail
    Rocks is now chosen per piece at spawn. A hill reference sits alone in a `<compound>`: each piece keeps a copy
    of it. To verify in-game: debug menu "rock: whole | pieces" / "hill: whole | pieces" (the cut copy +x of the
    whole: it relies on the engine placing a one-model file by its scene node like the full file).
  * Spawners one spawn per frame (`world/generation/SpawnSlot.lua`): RandomBuilding / Enemy / Loot / Vehicle /
    RoadSign / DeceasedBurnt stop for the frame when another spawn happened (`level.spawn.slot` vs GenerateRoad's
    `level.frame`); RandomBuilding's "big roadblock suppresses buildings" flag is global now (the loops may run in
    different frames).
  * Readout after the pieces (user screenshots, 2026-11-14): freezes at several moments: 0.5-1 s after a segment
    (segment file + RemoveRoad's cleanup pass, pieces still waiting), during the spawners (vehicle / enemy / loot),
    and 1 s after a world shift. The readout cannot time frames, so it got a slow-frame log: `GetTimeStep()` in a
    server tick (real time since the last frame per the API doc; a cap, if any, is unknown) > 50 ms -> logged with
    everything stamped since the previous tick and what it was (`level.debug.what.<name>`: file, piece cells).
    Result: the list stayed EMPTY during visible lag: the server tick's GetTimeStep() is capped / fixed. Moved to
    the host's client (client.tick GetTimeStep(), spawns of the last 0.35 s from `shared.activity`), with the
    current / 5 s max frame time and the server dt on screen to learn what each reports.
  * Scripts cannot time a freeze: GetTimeStep() is capped at 1/30 s on server AND client (readout: 33 ms, max 33
    ms, while the game's counter showed 4 FPS). The slow-frame log was removed again.
  * BUG FIXED (user 2026-11-14): "no collision on the bottom layer, once the top layer is broken off you and
    everything else fall through" (later segments; the starting segment's floor is the level's own). Debug menu
    "probe ground (aim)" (every shape along the line of sight + a 1 m box under the first hit: material, palette
    entry, size, voxel size, collision layer/mask, static/dynamic, tags) on that layer: the 40 cm plate
    (250x250x1 @0.4 m, coll 1/255, unbreakable) was hit by the raycast, but GetShapeMaterialAtPosition found NO
    voxel there (material "", palette 0). One-voxel 40 cm (scale 4) shapes are not reliable floors. Fix:
    `lighten_terrain.py --replate` rebuilt every coarse:* group from its original in git HEAD at 10 cm with the
    original thickness (voxagon extrude / voxbox height, top at the same height): 447 plate files, 4125 plates,
    1.7-7.9M cells per segment, so `split_heavy.py` moves the coarse:* groups into parts and they stream as
    pieces, FIRST in each segment's queue. `segment_pieces.py` bundles small siblings into one piece up to 100k
    cells (RoadSegment3 / M8: 1325 thin plates from diagonal outlines). Lesson: don't use scaled one-voxel shapes
    for anything that must hold the player. User verified: the floor holds (2026-11-14). Deleted with the user's
    OK: the 209 old 40 cm plate files, `HeavyParts.lua`, `LowRocks.lua`, the `lowrocks/` copies and
    `low_rocks.py` (all superseded; never committed). 27 floor groups moved into parts (2837 pieces now, SegmentPieces.lua 960 KB);
    RoadSegmentH's floor stays in its segment (under the shop `<script>`, which owns it). Horde level and credits
    prefab also place RoadSegment1_006 / _007 (its floors).
* Continuous cleanup (2026-11-15, user: "everything should be gradual and continuous", also for cheaper shifts; no
  fade on shifts: the user prefers to see them). `world/generation/RemoveRoad.lua` was one pass deleting
  everything 250 m behind the rearmost player after each new segment (a segment's shapes in one frame). Now a
  sweep in server.tick: per frame it checks up to 600 objects of the current phase (shapes, bodies, triggers,
  joints, vehicles; each phase listed once with Find*) and deletes at most 120, with v1's per-object rules; it waits
  3 frames after each world shift (positions half-updated: near objects would look 200 m further behind).
  Test `test_removeroad` (rules, gradual, shift wait, no players). User: smooth.
  Regression found 2026-11-15 (user: debug vehicle events "just don't appear"): the convoy / chase events spawn at
  x -300 and drive in; players live between x ~-107 and 93 (shift past 93, pointOreturn at 292.9), so the event is
  past the deletion line whenever the rearmost player is past x ~-45, and the every-frame sweep deleted it within a
  second (v1 checked only after each new segment, giving it time to drive in). Fix: every event spawn
  (`RandomVehicleEnemy.lua addSpawnedVehicleXMLToRegistry`) tags its bodies / triggers `ml_grace` = spawn time, and
  the sweep skips them for `CLEANUP_GRACE` = 90 s (`InGrace`). Test: test_removeroad.lua. Vehicle events drive in
  again **[verified in-game]** (user, MP, 2026-11-15).
* Gradual generation (2026-11-15, same request). `split_heavy.py` now also moves ALL static geometry out of the
  segment files (highest subtrees made only of group / vox / voxbox / voxagon / vertex / compound / light, outside
  scripts / vehicles / bodies; one part per parent): 347 more parts. What stays in a segment file: markers,
  triggers, scripts, joints / ropes, vehicles, dynamic bodies, and buildings with dynamic parts attached (M6 mosque,
  M7 quarantine buildings: up to 5.6M cells). `segment_pieces.py` orders each segment's pieces by their position
  along the road (pos / rot of the chain composed; QuatEuler order Y, Z, X), nearest first: 4376 pieces,
  SegmentPieces.lua 3.4 MB. GenerateRoad `QueueSegment`: pieces, then the segment FILE (dynamic objects after the
  ground under them; `SpawnSegmentFile` does v1's after-spawn work: veg thinning, scripts, enemy spawn count incl.
  M6 / town override, shop refresh, the level.roadgen pulse, raised by the next server.update as in v1), then the
  decor; a segment is queued at 300 m (v1: 200). Foliage thinning (ManageVegDeleting) applies to every piece (veg
  shapes of the segment files are pieces now). Bug fixed: Nightmare queued no pieces (floors / rocks missing since
  the pieces). RoadSegmentF refers to 226 never-shipped `Voxel/probs/...` files (original; the engine skips them).
  User (2026-11-15): far fewer big hitches; some hitches remain (one right after a segment file + its spawners);
  large parts deleted in sight. Fixes: RemoveRoad judges shapes / triggers by their bounds' far end (v1: origin,
  a 200 m road / sand box with its origin at its back corner went while its front end was ~50 m behind); and
  `segment_pieces.py` cuts voxboxes over 200k cells into tiles whose starts are whole multiples of the brush repeat
  (brush model size: MagicaVoxel x / y / z -> local x / z / y; sand 256 x 256, highway road 162 x 100), positions
  rotated with the box, all other attributes kept: sand boxes -> 25.6 m tiles, roads -> 30 m lengths; 5766 pieces.
  User next: steady FPS while driving feels low (22-29 shown), ground visible beyond the boundary wall. Not
  measured yet whether more content is alive now (look-ahead 300 m, long objects kept until their far end passes).
  Readout shows alive shapes / bodies and the leader's x; debug "generate ahead" 200 / 250 / 300 m to compare.
* User observation (2026-11-15, after the segment / spawner timing changes): more starter-vehicle variety, enemy
  events not seen before near the start, a double-rotor helicopter falling. Checked: spawn lists, chances and
  event timers are unchanged (diff vs HEAD: only the loading wait, one spawn per frame, readout stamps, the
  renamed vehicle-events switch). No event spawns a flying CH-47 (the heli event is AS350 only); in normal play
  the CH-47 appears as the rare special building constructionSpecial2.xml (3%: a crash site with loose dynamic
  parts placed above ground) or from the spawn menu (its flight script is still v1). Not verified: the mod never
  seeds math.random, so picks follow the order of random draws; the new spawn timing changes that order per run,
  which would explain the variety (the old timing may have repeated the same draws every run). The readout's
  vehicle_event line names the event file since.
* BUG FIXED (introduced by gradual generation, 2026-11-15; user screenshot: a pile of identical roadblock
  checkpoints on one spot). A deleted PuzzlePiece trigger is still returned by FindTriggers until the end of the
  frame, and server.update runs 2-3 times per frame below 60 FPS. v1 raised level.roadgen at once, which skipped
  the extra updates; with queued segments the pulse comes when the file spawns, so the extra updates queued the
  SAME segment again: overlapping duplicate segments (roadblock markers on one spot, double enemies / vehicles /
  pieces), also inflating the performance readings of that period. Fix: GenerateRoad `UnusedPuzzlePieces()` skips
  triggers already used until they are really gone (handles can be reused later); test in test_decor.
* Hidden floors under the sand of every road segment: rectangles of 10 cm plates with the original thickness
  instead of the polygon voxagons (performance, user OK 2026-11-14; `tools/porting/lighten_terrain.py`; the 40 cm
  plates of the first version let players fall through and were replaced). They appear in the frames after the
  road (before the rocks); diagonal outline edges are covered by small steps (up to one 10 cm cell of overhang). A segment's rocks,
  hills and roadside decor appear over the frames after the road (one prefab per frame), and the segment's cars,
  buildings, enemies and loot right after that.
* New option "Low Detail Rocks" (Performance > Visual, on by default, user decision 2026-11-14): the road segments'
  rocks at half resolution (20 / 60 cm / 1.2 m voxels instead of 10 / 30 / 60 cm), blockier and breaking in
  coarser chunks; off = the original rocks. The host's setting decides for everyone (the server spawns the world).
* Real frame time from a script (2026-11-17, MCP bridge): `GetFps()` follows the real frame time (it read 0.2-1 during
  multi-second freezes; matched frames / wall clock at idle), unlike `GetTimeStep()` (capped at 1/30 s). A per-frame
  `GetFps() < 15` log next to the debug "spawn activity" keys (`level.debug.spawned.*`) names what each slow frame
  spawned. SP run at 25 m/s after the shift re-sync cost fix ([CHANGES](CHANGES.md) "Buildings / road missing"):
  idle 50-57 FPS, moving 40-65; slowest frames: road segment ~0.4 s (2.3-4.9 FPS), vehicle 0.15-0.3 s, the shift
  itself 0.13-0.26 s, each roadside decor part ~0.2 s (2 per segment), 1.6M-cell parts ~90 ms. Local MP (two windows on
  one PC) closed itself twice during such runs (no dump): measure in SP.
* Segment file and decor chunks (2026-11-17, [CHANGES](CHANGES.md)): measured the segment files' content one subtree
  at a time (a test hook in `ui/ConfigMenu.lua`: `level.debug.perftest_request` = a kind or `file:<prefab or xml>`,
  for tools that cannot spawn this mod's prefabs themselves): RoadSegmentH's static ground under its script 0.23 s,
  M6 town 2354 shapes, M7 toll+base 0.35 s, M3's train 0.2 s. After decor + segment chunks, first km at 25 m/s: no
  frame under 5 FPS (before: a 0.2-0.5 s frame every few segments). Throughput: a segment is ~100-600 spawn frames of
  pieces (`SegmentPieces.lua`, 250k cells each); at pace > 1 the ground needs the urgent rule (CHANGES).
* Crashes during these runs (2026-11-17; crash dumps, `%LOCALAPPDATA%/Teardown/crash/`; every callstack starts in the
  crash handler's `strncpy`, the first game frame tells them apart). Type A (`0x2dd27`): also on 2026-11-15, before
  today's changes; normal play with a full world; three of four had the shadow volume's "Max Size" at 1.7-4.5 GB
  (normal ~280 MB), the last one did not. Type B (`0x15b6b4` / `0x15c200`): three times, each with an almost empty
  world (5-114 KB spawned voxels): the road had fallen behind or ended. Not caused by a death restart (tested: a
  death does not restart the level). Lead, unverified: every crash log shows `Could not find prefab: <mod folder>`
  and `Script not found: data` about once a minute, the latter right before two of three Type A crashes. Both
  sources found and fixed ([CHANGES](CHANGES.md) "Empty prefab instance", "Screens without a script"); whether the
  crashes stop with them is untested. The game's log.txt is buffered: it is written at level changes / crashes, not
  live (read it after a reload_scene).
  Long run after both fixes and the SafeZone fix (2026-11-17, SP, 25 m/s, pace 3): 9.9 km in ~400 s with no crash
  (earlier runs crashed at 1.5-5.5 km). Average 34 FPS; frames under 3 FPS: 9, 3-6 FPS: 41. Remaining slowest:
  RoadSegmentM6 chunk #2 (its town, joints keep it whole) ~0.4 s, M7 #3 (camp) ~0.4 s, H #6 (the shop) ~0.25 s,
  world shifts 0.2-0.25 s each. One run is not proof the crash is gone.

* Shooting lag on big ground (user, MP, 2026-11-26: "shooting at the large ground / road around this bridge causes a
  lot of lag"; RoadSegmentM4). Measured with the MCP bridge (probe script timing every frame with GetFps, three
  rifle-sized holes every 0.25 s): holes in M4's breakable "cliff" voxagon (polygon box 636 x 35 x 2000 = 44.5M
  cells, 6 % filled) -> average frame 214-254 ms, worst 1.95-2.5 s, against 30-53 ms without shots; holes in a
  1.6M-cell, 1-voxel sand plate or a small shape cost nothing. `segment_pieces.py` cut voxboxes into tiles but never
  voxagons: now voxagons over TILE_CELLS are clipped into grid tiles too (each tile a voxagon with the same pos /
  rot / brush / extrude; tested in game: same voxels and colours, ~1 % of outline voxels differ by one voxel).
  Largest piece 44.61M -> 4.57M cells (M4 1.27M; M4's pieces 253M -> 156M cells, less empty air to spawn); the
  cliff as 53 tiles: holes in a tile cost nothing measurable. Untiled shapes over 2M cells left: L1's border walls
  (3.9M, collide=false, voxboxes with children), RoadSegment1237's unbreakable floor (4.0M).

* Client-side decor (2026-11-26, docs/CHANGES.md "Roadside decor made by each player's game"): the server no
  longer spawns, replicates, sweeps (RemoveRoad) or shifts the ~3300 decor pieces per segment; each game builds and
  deletes its own (`ClientDecor.lua`, one ~200-shape chunk per frame). At the start of a run decor was 7700 of
  8555 shapes; after 1 km the server held 5768 shapes with no decor. Not measured yet: frame times against the
  old server decor in the same run (the worlds are random; needs repeated runs).

## NPCs
* NPC cost (Phase 5 step after generation, 2026-11-15). Survey of the per-tick Lua work (server, per NPC):
  `tick_npcs` recomputes mass and voxel count of every body/shape of every NPC (alive or dead) each tick;
  `npc_find_random_enemy` calls FindBodies("Heli") per call ("todo optimize" in v1) and loops all NPCs;
  `npc_navigation_update` serializes two positions into the registry per NPC at 60 Hz (util.serialize) and each
  NPC's goreai_initializer.lua reads/writes its nav state through a registry-backed structured table every tick;
  `tick_bones` re-sets bone tags every tick; `update_npcs` runs the robot movement (raycasts) and the gun / head
  constraints at 60 Hz. Engine-side: ragdoll physics and constraints. Scripts cannot time any of it (frame time
  capped), so the measurement is the game's FPS: debug menu "10 NPCs ahead" (Performance tests) places 10
  RandomRagdoll markers 25-35 m ahead (RandomEnemy spawns them; v1 cap: 14 living NPCs), then the Gore NPCs
  switches turn parts off: Thinking enabled, Run and Navigate, Script enabled (limp ragdolls = physics only),
  Delete All NPCs (baseline). Cuts follow the numbers.
  User result (10 NPCs): none 40 FPS, 10 NPCs 25, Thinking off ~25, Run and Navigate off 25, Script enabled off
  40-45, deleted 40-45. So the cost is the always-on per-NPC work or the physics of ragdolls kept standing (limp
  ragdolls sleep), not thinking / navigation. Test-only skip switches (Performance tests, `npccost.*`):
  bookkeeping (mass/voxel recount), health, standing/walking (npc_robot_update: feet/hover raycasts and forces),
  head/jaw/gun holds (constraints), per-NPC path scripts (goreai_initializer.lua).
  User result: each of those five alone ~25 FPS (no change). Tested one at a time, so the ragdolls stayed awake
  (standing off still left the holds on). Added: "other server systems" (every goreai_main server system except
  tick_npcs / update_npcs / tick_spawning) and "NPC client side" (goreai_main client.tick + client.draw). Next
  round: all switches together, standing + holds together (physics asleep), the two new ones alone.
  User result (10 NPCs, 25 FPS = 40 ms/frame vs 25 ms without NPCs): all skips 40 FPS; standing + holds 30
  (~7 ms); other server systems 27 (~3 ms); NPC client side 28 (~4 ms). BUT the user's save had the mod's
  "Debug Mode" (config.db, default off) ON: then GoreAI_PublishNPCs sends a FULL record of every NPC (path, debug
  fields) every 0.1 s and each client rebuilds them and draws per-NPC debug UI each frame, which is what the
  "systems" and "client" switches skipped. To re-measure with Debug Mode off before cutting.
  Debug Mode off (user): no NPCs 40 FPS (25 ms), 10 NPCs 30 (33 ms: ~8 ms), all skips 38-40, standing + holds
  only 35 (~5 ms). So ~5 ms = keeping ragdolls upright (Constrain* solver work, feet / hover / ground raycasts,
  awake physics; server.update runs 2-3 times per frame when a frame is slower than 1/60 s), ~3 ms = the rest.
  Cuts (same results, test_npcperf): no mass recount (read nowhere after init); voxels counted for living npcs
  only (only their health reads them); FindBodies("Heli") once per tick (GoreHelisTick); robot_pos written after
  0.5 m of movement or a world shift, startPos no more (the path script computes it from robot_pos); bone tags
  set once per npc / setting change; path script writes its state only on change. The constraint work is how
  these npcs stand (same in v1): reducing it means a behaviour change (e.g. lighter work for far npcs).
* NPC research (2026-11-15, user: "better research into optimizing these AI scripts", look at GYMP).
  GYMP = "[GLaD] GYMP Ragdoll Framework" (Workshop 3668043935, installed): v2 ragdoll / gore / medical framework
  (server-side per-ragdoll `lua/gore.lua`, ragdoll pool, client UI). Its walking soldier example is the official
  robot script adapted (v1 `update`: hover raycasts + Constrain* on limbs, like our robot / feet / hover code). Its
  performance pattern: tiered update rates per ragdoll: motor control (standing / walking constraints) every
  update; physical stats (mass / voxels), falling, bleeding, state machine, registry sync every 10th update; tags,
  special states, drowning, blood paint every 100th; idle ("still") ragdolls apply no forces; disabled ones delete
  their own script; avoids global FindBodies (registers its parts in the registry). Ours runs most bookkeeping
  every tick / update. Measurement tool: debug "NPC call profile" (`systems/goreai_profiler.lua`, names from
  `lib/EngineApiNames.lua`, generated from script_defs.lua): counts every engine call and npc_* / tick_* / robot /
  feet / hover function of goreai_main per frame and per living NPC, top 26 on screen (host).
  TEARDOWN HAS A BUILT-IN PROFILER (user, 2026-11-15): SHIFT+ALT+F3 (F3 hides it): CPU ms per engine part and per
  Lua script; pause the game and click a script for per-function detail. It runs one update per frame, capped at
  60 FPS. First reading (2 NPCs): CPU 9.9 ms; physics 0.36, rendering 0.67, scripts 2.95 (server) + 5.11; top
  scripts inventory.lua 1.30, goreai_main 0.95, RemoveRoad 0.57, AdvancedHealthScript 0.37, ConfigMenu 0.26
  (debug readout), MLSandbox 0.26, daynight_main 0.21. Call profile (10 NPCs): 16k engine calls per frame, of
  which QueryRejectBody 8242 (1030 per NPC): TDSU RejectAllBodies looped QueryRejectBody per handle and was
  called before most npc raycasts with NPC_Bodies = every body of every npc ever spawned (never pruned).
  Fixes (same results): RejectAllBodies / RejectAllShapes use QueryRejectBodies / QueryRejectShapes (one call);
  NPC_Bodies pruned to live bodies once a second (tick_cleanup_leaks); inventory.lua SaveInventory, which runs
  every frame (original: updateCounter stays 0) rewriting ~240 slots, now writes only changed slots plus a full
  rewrite once a second (test_invsave); RemoveRoad sweep 600 -> 200 objects per frame.
  Second reading (10 NPCs): CPU 29.5 ms: scripts 15.1 (server) + 10.4 (client), physics 1.6, rendering 1.1;
  goreai_main 5.8 (tick 4.2 + update 3.6 avg, peaks 15-18), inventory 1.85, AdvancedHealthScript tick 0.35 avg
  with random peaks to 1.8 (likely Lua garbage collection; it also searched the level for two hitbox triggers
  every tick: now kept while valid). The script detail view only splits by callback, so the call profiler is now
  `lib/CallProfiler.lua` (any script): it attributes each engine call to the innermost wrapped script function;
  used by goreai_main (debug "NPC call profile") and inventory.lua (debug "inventory call profile", client).
  Profiles after the reject fix (8 npcs alive): goreai_main 6353 engine calls / frame (was ~16k). By function:
  npc_point_gun 542, npc_constrain_head_towards_pos 495, npc_process_shield 441 (the damage intake of EVERY npc:
  2 registry floats per body part per tick), feetUpdate 429, npc_check_if_can_see_target 418, npc_get_voxels 296,
  robotUpdate 294, hoverUpdate 248, npc_is_valid 240, npc_turn_towards 232, npc_projectile_operations 226,
  npc_process_thinking 176, npc_run_assist 155, npc_get_mass 155 (robotUpdate summed the mass every update).
  Top engine functions: Vec 531, VecLength 466, HasKey 462 (registry-backed tables: config, nav state),
  GetBodyTransform 397. inventory.lua: only 180 engine calls / frame, so its 1.85 ms is Lua work: Split 261 /
  frame (GetDimensions 127 / frame from the weight total, 2 splits each), getItemType 127, InvToolEnable 100.
  Cuts (same results): GetDimensions cached per item string (pure: constant table + attList of the string);
  robotUpdate recomputes mass when npc.voxels changes (or once a second); `config` in goreai_main wrapped by
  MemoConfig (each field read from the registry once per frame, writes through). Next candidates (behaviour /
  timing questions): shield damage reads only when damage is pending, line-of-sight raycasts at a lower rate,
  voxel recount every few ticks (GYMP: every 10th update).
  Third reading: inventory.lua 1.85 -> ~0.5 ms. goreai_main 8.7 ms with 10 npcs, but probably taken with the
  call profile ON (every engine call wrapped): re-measure with it off. WITHOUT npcs: CPU 16.3 ms, scripts 3.8
  (server) + 8.7 (client): many scripts at 0.2-0.5 ms each (MLSandbox 0.55, AdvancedHealthScript 0.51,
  creativemode 0.35, RPG 0.27, Offroad_WMIK 0.27, playerbody 0.21, ...; the list is not sorted by cost and was
  cut off). MLSandbox (the engine sandbox copy) listed every tool and set its ammo for every player each tick:
  now every 0.5 s. Each of the 52 gun scripts runs GunNet_ClientTick, checkUnlimitedBulletsValid and an
  inventory check every frame even when not held (~10 engine calls each): a candidate once the full list shows
  what the 8.7 ms is made of.
  Fourth reading (call profiles off). 10 npcs: CPU 26.8, scripts 15.2 (server) + 6.1 (client), physics 3.0,
  goreai_main tick 4.5 + update 4.4 avg (peaks 16); the enemy prefabs hold only goreai_initializer (0.55 ms for
  10), so the +11 ms of server scripts with npcs is essentially goreai_main. No npcs: CPU 18.0, scripts 4.2 +
  10.6 (client); the user: unrelated weapon scripts take 0.2-0.5 ms each. Fix: the 36 gun scripts with an
  inventory check return from client.tick right after GunNet_ClientTick + WeaponBackgroundTick when the gun is
  not in the player's inventory (GunIdleNote in gunfunctions.lua). `weapons/guns/craftingrecipes.lua` is loaded
  by nothing and does not compile (original, unchanged).
  Fifth reading (no npcs): client scripts 10.6 -> 6.5 ms after the idle-gun exit; spikes: RemoveRoad 2.27 (its
  FindShapes of ~10k shapes each pass), daynight_main 1.85. Fixes: RemoveRoad's shapes phase uses
  QueryAabbShapes for the region behind the line, a full FindShapes only every 30 s (non-colliding shapes might
  not be returned by queries); inventory: the held tool read once per frame (was ~50 GetPlayerTool), weapon-wheel
  keys written on change; daynight_main: FindLights("Campfire") once a second (server and client), its four
  SYNCED registry keys (sent to every client) written on change instead of every tick. creativemode.lua and
  playerbody.lua are the engine's (added to every 2.x level). Audit tool `tools/porting/tick_audit.py`: per-frame
  callbacks and the same-file functions they call, costly-call counts x XML references (a reading list; the
  engine's profiler gives real times). Its top items checked: fakegore (only on breakage), the heli crews' Gore
  Ragdolls 2 scripts (scoped searches every update, small subtrees).
* Result of the NPC tiers (user, 10 npcs): "they seem to work the exact same", ~10 FPS more; goreai_main ~5 ms
  (tick 3.2 + update 4.0 avg in the profiler's one-update-per-frame mode; in play below 60 FPS the update runs
  2-3 times per frame). Physics 3.6 ms with 1086 bodies in that fight (debris, ragdoll parts). Declined by the
  user: far-NPC rest (immersion). The remaining NPC cost is the AI's real work (thinking, standing, aiming joints).
* NPCs vs the game's own robots (2026-11-17, user request: mimic the robots if they are much cheaper). Robots: the
  built-in Robot Showcase "Basic mech" (data/script/robot.lua, 6 bodies), spawnable from any mod script as
  `Spawn("builtin-robotshowcase:spawn/mech-basic.xml", ...)` (an inline `<instance file="builtin-...">` spawns
  nothing). Deleting only a robot's script leaves its legs / feet / head; deleting only its "body" leaves its script
  running (~0.1 ms each): delete every entity Spawn returned. Same spot on the road, 15 s windows (GetFps):
  nothing 55.5 / 56.2 FPS; 10 robots +4.6 / +5.4 ms; 8-9 NPCs +6.3 / +12.4 ms (the second round with leftover robot
  scripts and debris). Profiler (1 update per frame): physics about equal (robots 2.2-3.2 ms with 95 simulated
  bodies, NPCs 1.2-2.2 ms with 96); script: robot.lua 2.0-2.8 ms for 10 (~0.25 ms each), goreai_main ~0.35 ms per
  living NPC (tick ~0.11, update ~0.25). So a living NPC costs ~1.5x a robot in Lua (it also has guns, melee, part
  damage, gore, more states): copying the robots would gain little. Per-function cost with the debug switch
  `level.goreai.skip` (systems/goreai_skip.lua: listed global functions do nothing; DEBUG ONLY, changes behaviour
  while set), read in the profiler's goreai_main Tick / Update averages with 14 NPCs: whole tick_npcs 1.4 ms;
  npc_process_target, npc_manage_gun, health + shield each within noise (~0.4 ms); those plus voxels, stun and
  sway together ~0.5 ms. The rest was DEAD npcs: they stay in NPCs (and in tick_npcs, tick_npcs_info,
  update_npcs) until RemoveRoad deletes their torso; deleting 12 dead torsos took tick from 2.59 to 1.48 ms
  (~0.09 ms per dead npc per frame: validity checks over all body parts twice, transform / bounds, target-player
  pick with raycasts, light, loot tag write every step). Fix: settled dead npcs take `npc_rest_dead_tick`
  (docs/CHANGES.md). After: tick 0.87 / 0.88 / 0.95 ms with 10 settled dead npcs vs 0.14 with none (~0.07 ms each,
  was ~0.09). The light path itself is cheap (skipping it: -0.1 ms for 10; skipping API_npcs_dead: no change), but
  skipping the whole tick_npcs still gives 0.33: ~0.4 ms of the dead npcs' cost inside tick_npcs is not explained
  yet (open; possibly garbage collection from per-tick tables). Movement code (npc_robot_update) off with 10 living
  npcs: update 2.16 -> 1.64 ms, but the baseline then drifted to 1.36 (npcs falling / fighting): profiler averages
  swing ~0.8 ms with npc state, so readings below ~0.5 ms are not reliable this way.
* NPC manager garbage (2026-11-17). The unexplained part was garbage collection. Debug tools in
  systems/goreai_skip.lua (all off unless set): `level.goreai.alloc_probe` stops the collector every other second
  and writes the allocation rate to level.debug.npc_alloc and the live heap to level.debug.npc_heap;
  `level.goreai.alloc_fns` (list of global function names) adds per-function allocation to level.debug.npc_alloc_fns;
  `level.goreai.gc_off` stops the collector; level.debug.npc_table (always, 1/s) counts npc records by state and
  their projectile records. Numbers are exact (no frame-time noise). Findings:
  - 10 living npcs: ~21-25 MB/s of garbage (~2 MB/s each), live heap only ~2.3 MB: many full collector cycles
    per second. kB/s by function: npc_robot_update 5270, npc_process_thinking 3312, npc_point_gun 3089, tick_npcs
    3074, npc_constrain_head_towards_target 2053, npc_hold_gun 1014, npc_constrain_jaw 993 (mostly Vec / Quat /
    Transform tables). Collector on vs off (5 s windows, GetFps): 22.8 vs 21.2 ms per frame, ~1.5 ms (noisy).
  - Settled dead npcs (16): 2.8 MB/s, heap +114 kB each (150 deep-copied projectile records per npc);
    tick_npc_aim_alignment alone 1.4 MB/s for dead npcs. After the fixes (docs/CHANGES.md "Settled dead NPCs"):
    no npcs 293 kB/s / 1389 kB heap; 10 settled dead 865 kB/s / 1980 kB: ~57 kB/s and ~60 kB per dead npc
    (was ~156 kB/s and ~114 kB).
  - Living npcs' garbage: unused per-update values removed (robotUpdate: playerPos, blocked, navigationCenter,
    distToPlayer / dirToPlayer; npc_turn_towards: unused GetQuatEuler dir; npc_hold_gun: unused gun transform;
    npc_point_gun: unused left arm, torso read once instead of 3x; feetUpdate: the step's torso transform reused,
    each foot read once, constant ray samples): ~48-50 -> ~45 kB per living npc per tick (~8%). The rest is vector
    maths the code needs; cutting it further means a broad rewrite.
  - Collector pause (`collectgarbage("setpause", n)`, debug `level.goreai.gc_pause`), profiler goreai_main tick +
    update with 6-7 living npcs: 200 (Lua default) 3.26 / 2.85 ms, 1000 2.47 / 2.54 ms, 500 2.32 ms (heap ~10 MB
    instead of ~2-6). goreai_main now sets 500 in server.init (GORE_GC_PAUSE).
  - Other scripts (2026-11-17, lib/GcProbe.lua: included by gunfunctions.lua, inventory.lua and
    AdvancedHealthScript.lua; wraps server.tick / client.tick; `level.debug.gc_probe` writes per-script garbage
    rate and live heap to level.debug.gc.<label>.<side><id>, `level.debug.gc_pause` sets their collector pause; off
    unless set). Idle player, no fight: gun scripts (38 client / 37 server) 2.3 MB/s and 20 kB/s in total (~60 kB/s
    each against ~0.9 MB live: a collector cycle every ~15 s per script), health client 1.5 MB/s on 0.7 MB live
    (~2 cycles/s), inventory server 0.6 MB/s on 0.9 MB, client 0.1 MB/s. So the ~12 ms of client scripts is their
    own code, not the collector (goreai_main: 20+ MB/s on ~2.3 MB, ~10 cycles/s); a pause change would gain little
    there. Not measured while firing guns.
  - Many small scripts (2026-11-17): the main level runs 119 script entities (level_scripts.xml: 39 guns, 8 melee,
    12 generation, ...), each with a server and a client half. Engine cost of a script by itself: 200 copies of
    dev/perf/empty_tick.lua (empty server.tick / client.tick, spawned through the ConfigMenu "file:" hook) took the
    frame from 14.9 to 15.8 ms with no npcs, ~5 us per script per frame: the script count costs ~0.6 ms, merging
    scripts would gain little. An idle gun still runs every frame: GunNet_ClientTick (two shell lists, 3P pose, scope
    check, debug keys), WeaponBackgroundTick (a loop over its 200 projectile slots), GunInInventory in tick and draw
    (4 registry reads + string building each), client.render's Gun3P_Update, server GunNet_ServerTick.
  - Idle weapons, measured (2026-11-17, GcProbe skip switch `level.debug.skip_scripts` = "gun,melee", 5 s GetFps
    windows alternated, no npcs): profiler open 18.1 vs 17.3 ms; profiler closed 16.1-16.9 vs 14.1-14.5 ms (~2.3 ms
    for the 47 weapon scripts). Fix in gunfunctions.lua: the 200-slot projectile / grenade scan is skipped while
    nothing is in flight and shellNum has not moved (every gun's FireRound / ShootGrenade fills shells[shellNum]
    and then advances it: checked in all 38 guns), and GunInInventory reads the registry once per frame per gun.
    Old vs new code alternated live (debug `level.debug.gun_old`): 15.0 / 17.7 / 18.3 / 14.3 vs 13.5 / 14.6 / 16.2 /
    12.8 ms, ~2 ms per frame, new faster in all 4 pairs (tools/porting/tests/test_gunidle.lua). Melee scripts are
    already close to the engine floor when idle.
  - Bigger scripts ranked (2026-11-17, GcProbe labels in RemoveRoad, daynight_main, Convoy / chaseOperatorTransport,
    LootOutline, MLSandbox, GenerateRoad + inventory / health; each skipped against a base window, 2 rounds, no
    npcs, profiler closed; round 2 had +-6 ms swings for daynight / chase / sandbox / generateroad, not usable):
    consistent were LootOutline 0.82 / 0.87 ms, inventory 1.03 / 0.38, RemoveRoad 0.76 / 0.42, convoy 1.15 / 0.50.
    - LootOutline searched every "Loot" body in the world and measured it each frame (outlines only show within
      8 m): now the bodies within 20 m are collected 4x a second and the per-frame checks run on those. After:
      skipping it saves nothing measurable (4 rounds: -0.88 -0.99 0.34 -0.55 ms), i.e. ~0.85 ms gained.
    - inventory (client): 128 engine calls per frame (call profiler, `level.debug.invprofile` now also switches it),
      its busiest Lua functions (GetDimensions, InvToolEnable) are already cached / trivial: cost spread out, left.
    - RemoveRoad: the sweep checks 200 objects per frame by design (cleanup speed); left as is.
  - Long run (2026-11-17, scratch long_run.lua: host moved along +x at 25 m/s, God Mode, per 250 m: mean / worst
    frame, npcs, bodies, shapes, scripts; summaries also saved to the bridge's savegame). Run 1 (before the script
    fix): 25.5 ms per frame over the first 250 m, rising to 46-58 ms from 1.5 km on, also stretches with no npcs and
    fewer shapes than at the start; script entities 114 -> 153 (171 at 3.2 km); 70 frames under 10 FPS in 2.9 km;
    standing at the end 48.7 ms. Profiler there: server scripts 10.35 ms (top 10 only half of it);
    goreai_initializer.lua had 38 instances (one per npc ever spawned, ~34 MB of Lua memory). Cause: finished spawned
    scripts never went away. v1 removed them with masterScriptRemoverAPI's pause-menu trick, which does not work on
    the v2 server, so they only went idle (goreai_initializer, enemy / convoy operators) and stayed loaded and called.
    Bodies have no parent entities in the scene (GetEntityParent = 0), so the script <-> object link cannot be read
    from outside; the profiler's script list (click "..." while paused, click a name: "Instances N") can.
    Fix (lib/ScriptSelfDelete.lua): a finished script queues GetScriptId() (undocumented, returns the calling
    script's entity) and lib/masterScriptRemover.lua deletes it from its own tick. A script deleting ITSELF in its
    own tick crashed the game (exception in a lock on a worker thread, right after 11 npcs died): never do that.
    Checked: 14 npcs killed -> 14 initializer scripts gone, corpses stay, no crash. Run 2 (same distance, fresh
    level, with this fix and the idle gun / loot outline fixes): 24.8 / 29.5 / 30.2 / 26.9 / 19.9 / 17.0 / 15.1 /
    19.1 / 33.5 / 25.0 ms per 250 m, scripts 131-143, 36 frames under 10 FPS; standing at the end 16.7 ms
    (13 npcs, 151 awake bodies). The worlds are random (npc counts differ), but the climb is gone.
    Still open: RemoveRoad makes ~4.2 MB/s of garbage on 151 kB live late in a run (its sweep lists); ParkingSpot
    stays loaded after it stops (kept: it still draws its garage message); stalls on segment / part / vehicle spawns.
  - Native code: not possible for mods (checked in game: Lua 5.1, no LuaJIT / ffi; require, package, loadlib, io,
    os, debug are nil). Only the game's own native functions are available.
* NPC step replay (2026-11-17, user request "NPC holds once per frame"; `systems/goreai_stepreplay.lua`,
  test_stepreplay.lua). Profiler (SHIFT+ALT+F3, which runs ONE physics update per frame) with 12 npcs vs none:
  goreai_main 3.9 vs 1.25 ms, physics 3.8 vs 1.1 ms, client scripts 11-12.6 ms either way (~90 scripts: ~50 gun
  scripts, melee, inventory, UI; each 0.1-0.3 ms), Book.lua (the instruction book while open) 0.6-1.3 ms. Outside the
  profiler server.update runs once per 1/60 s step, 2-3 times per slow frame, and update_npcs ran in full each time.
  Now the frame's first step runs it and records its Constrain* calls; the other steps re-apply them (body's own
  point / rotation refreshed); skipped time goes into the next full run (GetTimeStep() inside update_npcs returns
  it); the thinking's re-navigate check is 4x per second of game time (was every 15th step). Off switch
  `level.goreai.no_step_replay`, readout `level.debug.npc_steps`. Measured (SP, ~20 npcs, alternating 12 s windows):
  replay on 30.2 / 36.1 / 34.5 FPS, off 29.0 / 31.1 / 34.0 (avg +2.2 FPS, ~2 ms per frame); ~45% of steps replayed
  at ~30 FPS. Standing: 10 fresh npcs fully upright for 12 s with replay on (falls came with a fight, also with it
  off). User play test: npcs look and act the same. The game's own robot (data/script/robot.lua) runs everything every step and moves heavy parts to native
  helpers (RobotProcessSamplesCPP, RobotFootStepCPP, RobotSetFootConstraintsCPP, RobotHoverUprightCPP,
  RobotAimUpdateCPP, ...); our robot movement is a retuned Lua port, so only the foot holds match a helper exactly.
  The rest of the npc cost is physics (constraint solving, awake ragdolls), native already.
* NPC rate tiers (2026-11-15, all four approved by the user; GYMP-style):
  1. Damage only when hit: npc_process_shield reads / resets the per-body-part damage values only when
     level.goreai.damage_pending is set; all 7 writers of level.goreai.body_damage_* set it (gunfunctions, melee,
     npc bullets in goreai_combat, AS350 HeliV2 / Weapons, Hind Weapons, AVF shells; test_npcperf checks every
     SetFloat(path_damage) has the flag); tick_npcs takes and clears it before the npcs (a hit written later in the
     tick is read on the next one). Without a pending hit: no damage flags, the kill-credit timer still advanced
     once per body part as in v1.
  2. Ground raycasts every 2nd physics update per npc (hoverUpdate / feetUpdate): between them the hover distance
     = last distance + the torso's movement along its up axis, foot step candidates kept; forces every update.
  3. Line of sight 5x per second (SEE_INTERVAL 0.2 s, staggered start). Original-mod bug: the interval was read
     with GetFloat("savegame.mod.config.goreai.see_timer"), a key never written (the 0.5 default exists only in the
     config table), so it was 0: every npc raycast every tick. v1 meant 0.5 s in attack range, 2.5 s in hunt range.
  4. Voxel recount every 3rd tick per npc (staggered): voxel loss is applied at the next count (<= 2 ticks later).
* NPC timing (2026-11-15, user OK, performance): NPCs check their line of sight 5 times per second (v1: every tick
  because of the unset see_timer key; v1's intent was 0.5 s / 2.5 s), damage from lost voxels registers up to 2
  ticks later, standing ground raycasts every 2nd physics step, body-part damage read only after a reported hit.

* NPC cost split with the profiler reader (2026-11-29; MCP profiler_read / profiler_ab: the panel's numbers averaged
  over ~40 readings per window, A/B rounds alternated; MP test host only, God Mode, 10 military NPCs, profiler open =
  one physics update per frame). The panel's per-script row shows only part of a script's time: switching off
  `update_npcs` (goreai_main's server.update) cut "Script (server)" by 4.6 ms but the goreai_main row only by 1.6.
  Read "Script (server)" for the NPC manager's full cost, not its row.
  - Same scene, 10 NPCs vs deleted (debug Delete All NPCs): CPU 27.7 vs 12.3 ms, Script (server) 13.2 vs 3.1,
    physics 2.3 vs 0.5, client scripts 8.8 vs 6.2. So 10 NPCs cost ~15 ms per frame.
  - `update_npcs` off (NPCs go limp): CPU -8.0 ms (server scripts -4.6, physics -2.0: simulated bodies 154 -> 37).
  - Its parts (fresh NPCs, calm; each within ~1 sd of noise): robot movement + run assist ~-1.5 ms server scripts,
    head / jaw / gun / melee holds ~-1.0 (physics -0.2), thinking + navigation ~-0.6 (physics -0.3). No single
    hot spot: the per-step work is spread over all parts.
  - Per-NPC goreai_initializer.lua instances (all of them): ~0.3 ms in total. Collector stopped (gc_off): goreai_main
    -0.75 ms, server scripts -1.2.
  - Fighting scenes don't hold still: 8 of 10 NPCs died within ~30 s (crossfire), so A/Bs need fresh NPCs.
  - Half-rate update tried (user request; `level.goreai.update_every` = 2: a full npc run every 2nd physics step at
    60 FPS, the recorded holds replayed between): no gain. Profiler A/B, 10 rounds: Script (server) -0.3 +-0.7 ms,
    CPU total +0.05 +-1.1. Not replaying the holds on the skipped steps: +0.9 +-0.8 (noise). One full run records 182
    Constrain* calls for 10 npcs (110 orientation, 50 position, 22 velocity; readout level.debug.npc_steps). So
    neither the per-step decision code nor the holds are where the ~10 ms go; the -4.6 ms of `update_npcs` off is
    mostly what limp npcs stop doing (fighting, shooting, effects). Default stays 1 (unchanged behaviour).
  - Fighting side (2026-11-29, same setup, fresh 10 NPCs before every A/B, 4 rounds x 3 s; `level.goreai.skip`):
    - `tick_npcs` off: CPU -3.9 +-1.9 ms, goreai_main -2.0 +-0.6, server scripts -2.2 +-1.3, physics -0.8 +-0.3.
      Its parts: npc bullets (`npc_projectile_operations`) goreai_main -0.6 +-0.5 + physics -0.8 +-0.6 (the hits:
      impulses, holes, debris); `npc_manage_gun` -0.5 +-0.4; `npc_process_target` -0.1 +-0.4 and health / shield /
      stun / sway / voxel count together -0.5 +-0.9 (noise).
    - `tick_combat`, `tick_blood`, `tick_grenades`, `tick_teams` off together: physics -2.2 +-0.6 (simulated bodies
      273 -> 145), scripts unchanged. `tick_blood` alone: physics -0.9 +-0.8 (blood drops are dynamic 2-voxel
      bodies, up to 200-300 kept); the rest is grenade explosions' debris (gameplay, not overhead).
    - Aim alignment, publishing, bones, npc info, sitting, leak cleanup off together: all noise (+-0.6).
    - Client scripts with vs without NPCs ("Script" row): -0.4 +-0.5 ms (noise); the earlier +2.6 was another scene.
    - One round, NPCs fighting vs deleted: CPU 17.5 vs 9.9 ms, server scripts 6.5 vs 2.4, physics 3.0 vs 0.6
      (simulated bodies 205 vs 12).
    - Bodies pile up during fights (507 -> 1338 in ~10 min of A/Bs; almost all asleep: small debris, s1 v1-50).
    - Ranking: the per-step update (`update_npcs`, ~4.6 ms) > `tick_npcs` (~2 ms: bullets ~0.6 + ~0.8 physics,
      gun handling ~0.5) > blood drops (~0.9 physics). No single hot spot in the Lua.
  - Ragdoll physics itself (2026-11-29, freshly restarted level, 10 NPCs standing still: thinking, navigation,
    gun and target skipped, holds and robot running; ~80 readings per window): physics 0.9-1.2 ms vs 0.3 with the
    NPCs deleted, so ~0.08 ms per standing NPC (~12 awake bodies each). Turning off collision for every NPC shape
    (280 shapes; shins already have none): no change (2.9 vs 2.4-3.0 ms in the older scene). So the physics seen in
    fights (2-5 ms) is impacts, debris, blood drops and explosions, plus a test scene that degrades (bodies
    507 -> 1670 when fighting in one place for ~15 min; in play RemoveRoad clears what the players leave behind),
    not the ragdolls. Not worth merging bodies (eyes / jaw) or cutting shapes for physics. Same calm scene: server
    scripts 5.4-6.8 vs 2.9 ms, CPU total 13.6-15.8 vs 10.5.

* Lua allocation of the NPC manager (2026-11-29). No clock in the game's Lua (no `os`, no `debug`, plain Lua 5.1
  without JIT), so the per-function cost was measured as allocation (`level.goreai.alloc_probe` + `alloc_fns`, kB of
  new Lua objects while the collector is stopped) and engine calls (call profiler, `level.debug.npcprofile`).
  - Before: ~16 MB/s with 8-10 NPCs fighting = ~42 kB per living NPC per tick (per-step update ~25-31 kB per NPC per
    run, NPC tick ~11 kB). Collector off (`gc_off`): goreai_main -0.75 ms, server scripts -1.2 ms.
  - Largest allocators were the step-replay recorder (~5 tables per Constrain* call, ~180 calls per run), repeated
    GetBodyTransform of the same bodies within a run (3 tables each), the TDSU helpers (`QuatAngle` ~12 tables per call,
    alone 2 MB/s from the head hold; `VecDist`, `DirLookAt`, `QuatDiff`), the friendly-fire check (O(n^2), ~15 tables
    per NPC pair per run) and the NPC bullets' per-player miss distance.
  - After the changes (docs/CHANGES.md "NPC script performance, Lua side"): ~23 kB per living NPC per tick (update
    ~16.5 kB per run, tick ~4.6 kB), i.e. -45%. Collector off now: server scripts -0.1 +-0.4 ms, goreai_main
    -0.01 +-0.3 (6 rounds): the garbage collector's share is below the noise (was ~1 ms).
  - Engine calls: ~3400 per frame with 9 NPCs (GetBodyTransform 40 per NPC, Vec* maths ~100 per NPC).
  - Second round (robot movement, gun pointing, FeetData): update ~11.9 kB per NPC per run, tick ~4.3 kB, ~17.6 kB
    per living NPC per tick in all (-58% from the start). No Lua errors in the log.
  - Indicative cost now (one round, freshly restarted level, 10 fresh military NPCs fighting vs deleted): CPU total
    +4.3 ms, server scripts +2.8 (goreai_main row +2.5), physics +1.5. Earlier today, same kind of measurement in an
    older scene: CPU +7.6, server scripts +4.1, physics +2.4; at the start of the day +15.4 / +10.1. Not a controlled
    A/B (fights differ, the old code cannot be switched on live), so the gain is an estimate.
  - Third round, where the rest goes (freshly restarted level, profiler A/Bs):
    - Half-rate update (`update_every` 2, checked active: 30 full / 30 replayed runs per second) still saves nothing
      measurable (5 rounds, fighting: server scripts +0.3 +-1.1): the per-step Lua of the npc update is now below the
      noise; switching parts off measures mostly what NPCs stop doing (fighting, standing), not their code.
    - One npc ground raycast (rejects as in hoverUpdate, 2 m, radius 0.1): ~6 us (100 extra per tick: server scripts
      +0.55 +-0.42, goreai_main +0.60 +-0.27). The npcs cast ~35-60 per frame: ~0.2-0.35 ms.
    - The per-tick part (`tick_npcs`) with 10 standing npcs (thinking, gun, target switched off): server scripts
      -1.0 +-0.46, goreai_main -0.51 +-0.18. After the shell-scan flag (8 npcs): -0.06 +-0.36 / -0.34 +-0.18.
    - What is left is spread thinly over many small functions (validity checks, health / shield / stun, sway, voxel
      recount, targeting) and the fighting itself (bullets, raycasts, physics of impacts); no single hot spot.
  - Remaining allocators (kB/s, 9 alive, inclusive, with the probe's own overhead): robot movement ~2000 (feet / hover
    ~800 each), thinking ~1000 without the friendly check, gun pointing ~950, hold gun ~370, run assist ~420.
  - Test-setup pitfall: the MCP bridge's `savegame.mod.*` is its own save data; earlier "God Mode" / book switches set
    that way never reached the mod (the profiling numbers stand; the player was simply not invulnerable). Use level
    keys or `SetPlayerParam("godMode", true)`.


## Script tail: callbacks of idle scripts (2026-11-29)

* About 95 scripts run in a normal level (profiler "..." list); the top ten covered ~1.9 of ~5 ms of script time
  (calm scene, no NPCs), so ~3 ms sat in the tail. Profiler A/Bs (live switches, 6-8 rounds x 3 s):
  - A plain engine call is cheap: 20,000 `GetTime()` per frame +0.4 +-0.5 ms (noise), i.e. ~0.02 us each.
    `GetString` of a registry key ~0.36 us (20,000 = +7.1 +-0.5 ms): fine in hundreds, not in tens of thousands.
  - Entering a callback is not cheap: the 36 gun scripts each had server.tick, client.tick, client.draw and
    client.render called every frame. Taking client.draw + client.render away from the ~35 idle guns (their bodies
    already returned at once) saved 0.55 +-0.31 ms of client script time: several microseconds per callback entry
    (~4-8 us; the machine was in a slow phase), against ~1 us for the work inside.
  - The engine looks the callbacks up every frame, so a script can swap one out and back in at run time. Set to
    nil, the engine logs a WARNING with the script's path on every call it would have made (thousands of lines a
    second, 87,000 in a few minutes). Set to an engine function (`GetTime`) instead: no warning, and the cost is
    gone. All idle guns this way (weapons/guns/gunnet.lua GunNet_Asleep) vs all awake: Script (client) -2.3 +-0.4
    ms, CPU total -3.4 +-0.7 ms per frame (8 rounds; b lower in every round). `level.debug.gun_cb_awake` (client)
    keeps the old behaviour for A/Bs.
  - Making the idle guns' remaining Lua cheaper (render returning at once, cached keys) measured nothing (+0.00 +-
    0.20 ms): the cost was the callback entries, not their bodies.
  Re-measured 2026-11-29 in the 2-player MP test (host window, 6 rounds): Script (client) -1.0 +-0.24 ms, CPU total
  -1.0 +-0.44 ms. With the client window open every reading roughly doubles (calm scene CPU total ~6 ms with one
  player, ~14 ms with two): the client is a second game on the same PC. Likely the "slow phases" noted above (they
  coincided with an open client window; not checked further). Compare A and B within one session only.
* Rule for new scripts: define only the callbacks a script needs; a callback that is idle most of the time should
  swap itself for `GetTime` and be swapped back by whatever gives it work (a ServerCall / ClientCall handler, a
  queue function, another callback of the same script). One that only watches for a rare change has to stay.
* Done the same way: melee scripts' client.postUpdate (sends queued swings / hits; asleep while the queue is empty),
  PlayerID's client.tick (only acts for a banned player). No longer callbacks (they did nothing): ToolManager
  server.tick, Die.lua server.tick, PlayerID client.draw.
* Smaller cuts: inventory SaveInventory built ~500 strings per frame for its change check (now none; the calls per
  frame stayed ~133, from the inventory call profile); AdvancedHealthScript drew up to five full-screen pictures
  every frame at alpha <= 0 (now only while visible). Not measured one by one (below the noise).
* Day / night (2026-11-29, `world/daynight/script/env.lua` LerpENVs, server, every tick): both phase templates were
  deep-copied per tick (~100 new tables), the night-vision state read once per property (~35 times), and with night
  vision off colour balance / saturation reset once per property. Now reused tables; the night-vision part left the
  server altogether (MP fix, docs/CHANGES.md "Night vision per player"). A mock check of the copy-free blend against
  the old code (before the night-vision move) gave the identical SetEnvironmentProperty sequence.
  `level.IsSandstorm` (synced) written on change instead of every tick.
* AdvancedHealthScript (2026-11-29): debug call profile `level.debug.healthprofile` (client; lib/CallProfiler.lua, drawn
  on screen like the inventory's): 573 engine calls per frame, idle. The limb name of each local hitbox (its
  "localhitbox" tag) was read 19 places, ~78 times per frame (six reads per hitbox in SetHitboxes): now read once per
  handle (HitboxLimb). 445 calls per frame after. The rest is the HUD (~200 Ui* calls), the hitbox placement and the
  per-limb state tags the inventory and guns read (kept). Time not measured (machine in a slow phase).
* Before / after, calm scene, 10 s readings in two separate sessions (indicative; the A/Bs above were taken while the
  machine ran 2-3x slower overall): CPU total 6.7 -> 6.2 ms, Script (client) 3.23 -> 2.71, Script (server) 1.74 ->
  1.54, daynight_main 0.27 -> 0.18, inventory 0.38 -> 0.33, AdvancedHealthScript 0.42 -> 0.43.
* Not changed: the remaining small scripts' ticks watch for something each frame (generation, doors, mines, radios,
  lean keys, pause-menu buttons) and need their callback; ~80 entries left outside the guns.

## Network traffic (2026-11-26)

* Server-side effects reach every client call by call (teardown-modding skill, measured on 2.2.0); every change of
  `shared` and every synced registry write too. Per-frame server effects found by a scan of all `#version 2`
  scripts (effect calls reachable from server.tick / update / postUpdate within the file): the four car operators,
  Debri, heliCrashSmoke, grenade (RPG rocket), jet bus, GAZ-24 radio / EVF; one-shot ones (lampa, PerkMachine,
  Grenades) left. Moved to the clients: docs/CHANGES.md "Server effects moved to the clients". A dying chase car
  had sent ~15 particle / light / outline calls per frame, its explosion ~300; the RPG exhaust ~15 per frame in
  flight; each of the 10 burning debris pieces 2 per frame. Bytes could not be measured (the skill: the game's
  traffic does not show in Windows' per-process counters).
* Synced keys written every tick (GenerateRoad, Fuel, inventory): now on change. In another mod (Hive Breach) the
  same fix halved a server tick (0.70 -> 0.35 ms).
  Two GenerateRoad leftovers fixed 2026-11-28: the world-shift keys (`level.map_moved`, `level.map_move_vec.1-3`) were
  cleared with 4 synced writes on every tick without a shift (now once, on the tick after a shift: same one-tick
  pulse for the readers), and `savegame.mod.distanceProgressed` was a synced write every tick (now written locally
  every tick for the host's scripts, synced only when the whole meter changes, which is all the HUD shows). Mock
  test in test_generateroad.lua; saving not measured.
* Collector pause (re-checked 2026-11-26 against the skill's "pause 500: -25 % in a heavy script"): already done
  where it pays (goreai_main, 2026-11-17 above); the other scripts' collector runs every few seconds (their garbage
  is small against their heap), RemoveRoad's share of its 0.4-0.8 ms is small. No change.
* Crash breadcrumbs (lib/DeleteLog.lua): each log line costs ~1 KB of memory on every machine for the rest of the
  level (20,000 lines: +22 MB host, +19 MB client, measured) and is sent to every client. Fine while hunting the
  crash; remove with `add_delete_log.py --remove` afterwards.

## Long drive (2027-01-01)

The mod before and after finished scripts are removed (docs/CHANGES.md "Finished scripts are removed"), 17 minutes of auto travel (39 km,
40 m/s, one player) on the dedicated-server project's host, both at the same time on one machine. One run each, and what spawns differs
between them, so single rows vary; not measured in Teardown itself, whose step times are others.

| Minutes | Scripts before | Scripts now | Step before | Step now |
|---|---|---|---|---|
| start | 115 | 116 | | |
| 6 | 480 | 159 | 31 ms | 24 ms |
| 10 | 658 | 155 | 30 ms | 24 ms |
| 14 | 923 | 189 | 44 ms | 34 ms |
| 17 | 1152 | 197 | 44 ms | 29 ms |

Steps are averages over the two minutes from there, the last over what was left. Memory of the whole program at the end: 1445 MB before, 1085 MB now (about 620 to 660 MB
after loading). It still grows, and so do the joints in the level (about 440 to 1190, before and now alike): cause not looked into.
