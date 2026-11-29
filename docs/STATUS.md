# Mors Longa Revival — status: shelved, open, history

Part of the technical reference (index and conventions: [TECHNICAL_REFERENCE.md](TECHNICAL_REFERENCE.md)).
Marks: **[verified in-game]**, **[official source]**, **[unverified]**.

## Shelved and dead content
* Refugee Van event (VehicleC3, debug "Refugee Van"; user decision 2026-11-08, revisit later): the van zig-zags
  while the convoy script drives it, and its driver stand-in doesn't behave like the bus's (in-game: the van stopped
  near the player without the driver being shot, so the driver stand-in was already gone; only the passenger got
  out). The full-size stand-ins (~1.1 m hips to head) don't fit the UAZ cab (0.9 m headroom) and clip roof/footwell.
  Causes not found: the steering-wheel script (removed) and the scaled stand-in (undone) didn't help. Leads: the
  convoy script's obstacle raycasts start 1 m above the vehicle origin, inside the cab (stand-in bodies may count as
  obstacles); stand-in parts breaking on contact (fakegore swaps a broken stand-in for a limp sitter, which removes
  the TORSOD driver tag). Spawn-menu spawns of event vehicles also misbehave (user); test through the debug event.
* Guns PKM, M9, Bauer-553 (unfinished: missing mag items, wrong mags, pre-ammo-system code); MGL launcher +
  `MGLgrenade.lua`. Revisit after the port.
* **Horde mode** (user: unfinished; revisit after the main game): unreachable in the original (its character-select
  stop sits in an unused `layer="horde"` of main.xml). The v2 conversion exists (`convert_horde.py`, test_horde.lua:
  WaveHandler → `shared.horde`, per-player HordePlaceTool) but is not exposed.
* Custom difficulty (also an unused menu layer, code commented out).
* **Animated NPCs** (dev prototype, user decision 2026-11-28 "temporarily shelve"; `dev/anim_npc/`, debug buttons
  "10 animated NPCs ahead (dev)" / "delete animated NPCs (dev)"): NPCs animated by the game's player animation library
  (server: invisible breakable hit copy; each game: its own visible copy), scripted limb loss + bleed-out (pistol with
  one arm, prone with a leg lost), gore-ragdoll corpse, bullet holes copied to every game. Measured: 10 of them kept the
  active bodies at the scene baseline (10 gore military NPCs: 157). Why shelved: the gore NPCs' fun comes from being
  physical ragdolls (break anywhere, limbs come off where hit); faked here piece by piece, gaps show (a shot-away thigh
  left the shin hanging). Option kept in mind: animated until first hit, then swapped for a gore NPC. Next instead:
  gore NPC performance, then their animation look.
* ~~AS350 rockets on RMB~~ DONE 2026-11-17 (user request): the lean-out was the mod's own drive-by
  (`vehicles/ShootFromCar.lua`, key "Drive By Shooting", default "grab" = RMB). Vehicles tagged `nodriveby_driver`
  (all six AS350 prefabs) skip it for the driver / pilot; passengers still lean out. Verified in local MP (host as
  pilot: RMB fired 2 rockets, the pilot stayed seated).
* **AGS-30 tripod aiming up / down** (user decision 2026-11-13, "Shelve and clean up"): its gun does not pitch, also
  as the unchanged original vehicle under our script (user test with a temporary copy); whether the external AVF of
  v1 could pitch it is unknown. Yaw and firing work. Tried, none moved it (readouts of hinge angle / aim error):
  rays skipping its own parts, the gunner not colliding with it, gun and mount not colliding (script filter),
  dropping its joints' `collide="true"` (the gun rests on the mount, both faces at the hinge line, Blender), driving
  both of its coaxial gun hinges, a speed-command mode, density 0.05 instead of 1e-12 (19 kg: it only sagged to its
  limit). No motor command ever moved its hinge; grabbing the gun by hand does. All reverted except what serves the
  other guns. Its gun weighs ~1e-7 kg (see the freeze in "Open questions and known gaps").
* Test-only levels stay v1: dev/levels/test.xml, dev/levels/lol.xml, test_*.xml, procgen and gore-map test levels, `main.lua`.
  `prefabs/other/Credits.xml` (thiccparticle.lua) is never spawned. `weapons/guns/craftingrecipes.lua` has a syntax
  error and is never loaded. ~478 Lua files existed, ~316 reachable; dead files (`unused/`, `_WORKSHOP/`, the
  Teardown-Totally-Documented dump, `*_old` / `- Copy` leftovers, editor stubs) deleted 2026-11-14 (in git history).

## Open questions and known gaps
MP-only (tested locally since 2026-11-14: the in-game mod editor runs a host and a client window on one PC):
* Found in the first local MP test and fixed, to re-test ([CHANGES](CHANGES.md) "MP fixes"): vanilla tools on for everyone, remote
  players without starter gear and at 0 hunger / thirst: verified fixed in the third test (the second one had run
  the stale release copy). Third test (2026-11-14) → other players' guns as loose parts, remote tool bar
  overlap: fixed, to re-test ([CHANGES](CHANGES.md)). The host runs at about half the client's FPS (21-30 vs 57-60): the host is
  server and client (expected to cost more; part of the performance work).
* World shift in MP (user, 2026-11-14, second local test; causes not verified): for non-hosts everything is thrown
  around for a moment at each shift and then corrects itself; NPCs sometimes struggle to stand for non-hosts while
  driving through generation / shifts; a non-host driving through a generation hitch: the car stopped, after the
  non-host got out the host was in the driver's seat but couldn't drive, and after the host got out nobody could
  get back in. The shift moves every body and trigger 200 m with SetBodyTransform in one server tick
  (`GenerateRoad.lua ReturnToShadowVolume`); there is no API to move bodies without the network smoothing. A host
  readout in the third test (both players in one car): the car moved exactly -200 m and kept driving (+10 m in
  the next second), so the server's car is not put back by a client; the stuck car did not happen that time.
  To measure (2026-11-15): debug menu "shift probe (all players)" (`ui/ShiftProbe.lua`, host toggle mirrored to every
  machine as `level.debug.shiftprobe`): each machine watches up to 80 bodies around its own player (NPC torsos,
  vehicles, dynamic first, then 20 static) and for 1.5 s after a shift shows per frame how many of each kind are at
  the old place / between / the new place, its own player, and how many already-arrived bodies snap (> 1 m beyond
  their velocity in one frame) or are flung (> 10 m/s faster than before). No API teleports a body or player
  without the network path (script_defs.lua: SetBodyTransform has no option; the MP docs say nothing about body
  sync), so the fix depends on what this shows: updates arriving over several frames (old and new mixed), positions
  sliding (between) or corrections after arriving (off). Positions are what scripts read, not render smoothing.
  Result (first probe, client driving, host riding along): host: everything in the shift frame. Client: counter
  +15 ms, its own player and car +37 ms, the ground body +262 ms, the other vehicles +295/+316 ms, the 46 dynamic
  bodies in batches until +429 ms; afterwards its car snapped up to 3.5 m (server corrections). No sliding. So a
  client's own car arrives ~225 ms before its ground (the ~1000 moved bodies reach it in batches) = the "thrown
  around". Tried and reverted (2026-11-15, user): holding a remote driver's car out of the shift until that machine
  reported the new world (moved 200 m later, up to 1.5 s). The car then sat 200 m from its ground in the HOST's
  physics and fell / flipped on both machines (host probe: snaps of 117-200 m). So the server simulates a client-
  driven car; it must move with the world in the shift tick. Don't retry a hold of player cars.
* Code-survey leads (2026-11-14), status: fixed and mock-tested, to re-test in local MP ([CHANGES](CHANGES.md) "MP fixes, second
  round"): perks (now the host's for everyone), debug menu (host-only, its per-machine settings mirrored), fuel-sale
  money (to the seller), cultist ambush (any player on foot), server bullets' gravity, permadeath (any player's
  death ends the run). Open: effects started only on the server (RPG
  rocket, GAZ doors, car radio, JetBus, convoy sirens: check in MP whether remote players see / hear them),
  per-bullet network traffic (measure with 2+ players).
  Code check (2026-11-15): those five use only PlaySound / PlayLoop / SpawnParticle / PointLight / SetLightEnabled in
  server callbacks (no Draw*, UI or camera reads; grenade.lua's second `server.tick` wraps the first on purpose, its
  DrawSprite / camera code belongs to the disabled spalling). The engine's own v2 scripts do the same (`robot.lua`:
  every sound incl. loops on the server, client only outlines; `mp/ammo.lua`: pickup sound in server.tick), so they
  most likely reach every player: one MP test decides it for all of them. Bullets: per shot a client sends
  `server.gunFire` (13 shell fields + sound path) and `server.gunSpawnCasing`; the server broadcasts
  `client.gunRemoteFire` (shotguns: one per pellet). The casing is a dynamic body spawned on the server and kept until
  RemoveRoad reaches it 250 m behind: every shot adds a body that is synced to everyone and moved by every world
  shift (the shift probe: a client's world arrives in batches, longer with more bodies).
  Casings now capped at the newest 60 ([CHANGES](CHANGES.md)).
* Healing doesn't work with God Mode off (user, MP test 2026-11-15; cause not found by reading: the meds write a
  negative `QueriedDamage` on the limb's local hitbox, the health script applies it unless God Mode, limb HP must
  be > 0 and < max). Debug "healing readout (all players)": the inventory's six limb triggers + the last med use
  (target trigger, its HP / bleed / fracture tags) and the health script's triggers + the last heal it received
  (amount, limb HP then / now, god, armored). A mismatch of trigger handles = the inventory writes to old triggers.
  Later the same day the user found healing working again (user's guess: something with toggling God Mode); not
  reproduced, cause unknown. The readout stays in the debug menu in case it comes back.
* Ambush NPCs on a non-host (user, MP test 2026-11-15, night ambush = cultists): the client saw them piled on the
  ground as if dead and didn't hear their guns; on the host they stood and shot. Causes not known. NPC gunshots are
  PlaySound calls in server code (`goreai_combat.lua`), like the open "server-only effects". Debug menu (host):
  "NPC sync readout (all players)" (`ui/NpcProbe.lua`: the 6 torsos nearest the host, server height vs this
  machine's, apart, speed, handle known here) and "server sound test (all players)" (a sound loaded and played by
  server code at every player, as the engine's robot.lua does). Test: `test_npcprobe.lua`.
  More from the user (same day): NPCs along the road look fine on the client; 10 spawned at once bounced on the
  client for a while, then settled. So only the ambush NPCs stay down. Ambush spawns differ in place (20-90 m from
  the target along and across the road, dropped from a 100 m raycast); same prefabs as road enemies. Not verified.
  Re-test (user, 2026-11-15 evening): "ambush now" + readout OK on both machines (10 torsos on each, server vs
  client height within 0.2 m, all standing, same handles) **[verified in-game]**; server sound test heard on the
  client, so server-side PlaySound reaches clients **[verified in-game]**. Not reproduced since; cause of the first
  report unknown. The readout and sound test stay in the debug menu.
* Buildings missing for non-hosts (user, post-release MP test with a friend 2026-11-16: "some cases where other
  players may not see a building the host sees"). Causes not known: buildings and roadblocks are spawned by server
  code only (`world/generation/RandomBuilding.lua`, synced like every server spawn), their prefabs have no scripts,
  and nothing else deletes them per machine. Lead, not verified: the spawner puts their bodies to sleep
  (`SetSpawnedEntitiesBodyNotActive`) and the world shift moves them with SetBodyTransform; whether a sleeping
  body's move reaches clients is unknown. Debug menu (host): "building sync readout (all players)"
  (`ui/BuildingProbe.lua`, test_buildprobe.lua): the last 8 buildings / roadblocks spawned, per machine: handle
  known here, apart from the server's place, voxels, body shapes, asleep. To test: when a building is missing for
  the non-host, both players read the line for it.
  First use (user screenshot 2026-11-16, ~2.85 km driven): a stretch of the road ahead missing for the non-host
  (flat ground there), the host had it. The listed buildings were all behind (deleted on the server), so the list
  couldn't say. Added the aim check: Ctrl+J on any machine (readout on) casts the camera ray there and on the
  server and compares the hits (NOT HERE / apart). Next test: the non-host aims at the gap and presses Ctrl+J.
  **Cause found (2026-11-17, MCP bridge two-window test, level scan):** pieces spawned around a world shift end up
  200 m off on the client (world body race); fixed by the shift re-sync, see [CHANGES](CHANGES.md) "Buildings / road
  missing for non-hosts". Still open after the fix: one 13,692-voxel static piece near x -107 sits ~40 m apart in z on
  the client, the same in two runs (not along the shift axis; not looked into).
* Local two-window MP test (MCP bridge, 2026-11-16/17): with default options the test windows closed 4 times in a
  row around 1 km of travel (no dump, no Windows event; host log just stops; free RAM down to ~300 MB at times). User:
  most likely the single PC's resources (never crashed with a friend on the published version). With "Reduce Number
  of Objects" on and "Segment Loading Pace" 3, two full 2 km runs (10 shifts each) ran without a crash.
* MP crash (user, 2026-11-15): "quite early" (~13 min into a session), a game window just closes; no Teardown
  crash dump (newest 02:45, the SP driving crash), both logs simply stop, no Windows application error / display
  reset at that time. Unknown. Two more the same evening (18:2x, testing NPCs / vehicle events, ~7 min in): the
  host window closed (client log: "Disconnect from host"), again no dump, no log error, no Windows event.
* **Engine crash in physics (open, 2026-11-20/21):** every Teardown crash dump since 2026-11-17 (SP 11-17 twice, MP
  host 11-19 and 11-20, a friend's MP client 11-20) is an access violation inside the engine's physics step
  (`PhysicsUpdate` -> `ShapeInterpTransform` -> 0x2dd27 for the host ones; the client one a different path in
  `PhysicsUpdate`). The registers held text (inventory item names such as "P17-Drum"): the engine read a freed object
  whose memory was reused. The 11-20 crashes ran a release without the debug probes (`make_release.py` strips them).
  The exe is encrypted on disk, so the dumps cannot be disassembled.
  **Breadcrumbs:** `lib/DeleteLog.lua` (in the 131 scripts that delete or change the scene's structure,
  `tools/porting/add_delete_log.py`) writes one log line per callback with what that callback deleted, spawned or
  changed, plus event lines (`WORLDSHIFT`, `SEGSCRIPTS-<segment>`, `SCRIPTDEL-<requester>`); format and codes in the
  file. A crash report's `log.txt` ends with the last frames of every script, also on clients (the server's lines are
  replicated). A mod script's `print()` never reaches the log (measured). Next: read those lines in the next real
  crash report and compare two or three.
  (2026-11-26) Checked and ruled out as a direct cause: the host's server half lists the host's own client-side
  entities (negative handles), so the world shift moved them and the cleanup could delete them; a server move /
  delete of one stays on the host and did not crash it. Both now skip negative handles anyway (docs/CHANGES.md).
  (2026-11-26) 20 km auto-travel run with everything of that day (client-side decor, voxagon tiles, server effects
  on the clients, synced keys on change, ground-checked buildings): the HOST died (0xC0000005) after ~90 s / ~1.5-2
  km; the client only left on "Disconnect from host". Free RAM never under 609 MB (not memory). The host's
  breadcrumbs as the client logged them: a world shift at game time 94.0 (384 bodies), then in the same frames
  ground pieces spawning with the shift resync (25 shapes per frame) and RemoveRoad deleting 1-120 shapes per
  frame; the crash ~0.6 s after the shift. Still open; the fast repro (90 s) makes repeated A/B runs practical.
  A/B the same evening (user: "A/B the shift"; debug `level.debug.shift_quiet` = seconds without segment spawns
  and RemoveRoad deletions after a world shift, GenerateRoad / RemoveRoad, off unless set): A1 (off) the CLIENT
  died after 337 s, ~9.5 s after the last shift, right after 5x "shape is null in handlePaint" and NPC gore spawns;
  B1 (2 s quiet) the HOST died after 61 s, ~8 s after the last shift, with RemoveRoad deleting 38-75 shapes per
  frame and NPCs spawning. Free RAM ~1.8-1.9 GB at both deaths. So the shift's own frames are not the trigger:
  the quiet period did not prevent it. All three deaths that day came within 1-6 minutes. CORRECTION (same day,
  user's question): inconclusive. The shift runs in GenerateRoad server.update and every frame runs all ticks
  first (measured: T U P U P), so the shift frame's own spawns / deletions happened before the shift; the other
  spawners and the client-side decor were never paused. A fair retest stops spawning and deleting before the shift.
  NPC A/B (user: "NPC spawns off"; debug `level.debug.no_npcs` in RandomEnemy / RandomVehicleEnemy, settable from
  outside: `savegame.mod.*` written through the MCP bridge lands in the bridge's own save data and did nothing): a
  run with NPCs (A2) -> client died after 173 s; NPC-free (C1, 0 NPCs alive checked after 7 segments) -> client died
  after 325 s, during the shift resync, piece spawns and RemoveRoad deletions. So NPCs are not needed either. Five
  of five runs that day died within 1-6 min of two-window auto-travel, whatever was switched off (as in the
  2026-11-20/21 hunt).
  Host-only multiplayer session (user's idea: `mp_test_start players: 1`, no joined client, NPCs on): the host died
  after 184 s (0xC0000005, 3.1 GB RAM free). So no second window or joined client is needed. Crash times against
  the last world shift (0.2-5.1 s in all six) mean nothing at auto-travel speed: a shift comes every ~5 s. What a
  host-only session still has that single-player does not: the shift resync (GenerateRoad ShiftResync, only when
  IsMultiplayer()) and the engine's multiplayer path. A 9.9 km single-player run survived on 2026-11-17.
  Resync A/B (user: "resync off"; debug `level.debug.no_resync`, GenerateRoad ShiftResync_Start, off unless set):
  host-only, resync off (0 resync lines in the log) -> the host died after 31 s, the fastest yet, while RemoveRoad
  deleted 77-120 shapes per frame and ground pieces streamed in. So the resync is not it either. Left of the
  multiplayer-only difference: the engine's own multiplayer path. Next: a real single-player run (the normal game
  writes a crash report with dump and log; the test windows write none).
  **Single-player 20 km run (normal game, same auto-travel, NPCs on, the user's PC): no crash** (101 segments, 99
  world shifts, 16 NPCs alive at the end; memory 4.7 -> 6.5 GB private). Against 7 of 7 multiplayer runs that day
  (two windows or host alone) dying within 31 s - 6 min. So the crash needs a multiplayer session, not a joined
  client. The mod's only multiplayer-only code is the shift resync (ruled out) and a one-time tool upgrade in
  MLSandbox.lua: the trigger is in the engine's multiplayer path (replication of spawns / deletions / moves runs
  even with no client), fed by the mod's streaming workload. Candidates the mod controls: how much it spawns and
  deletes per frame (RemoveRoad up to 120 deletions per frame, the piece budget).
  Cleanup A/B (debug `level.debug.sweep_delete`, RemoveRoad deletions per frame, off unless set): host-only with 20
  per frame (default 120) -> the host died after 284 s (baselines host-only: 184 s, 31 s). The deletion rate is not
  it. Debug switches left in (all off unless set): level.debug.shift_quiet, no_npcs, no_resync, sweep_delete.
  Minimal repro (user: "Build a repro"; local mod `Documents/Teardown/mods/crash-repro`, not in this repo): host
  moved along +x at 40 m/s, static ground tiles / rocks / crates streamed under a 250k-cell budget, everything 250 m
  behind deleted (<= 120 per frame), whole world shifted 200 m back at x 100. X1 (that only): 15 min host-only, 36 km,
  181 shifts, 37k deletions, NO crash. X2 (+ hinged doors, roped crates, a script entity per column, shift in
  server.update as in the mod): 15 min, 183 shifts, 60k deletions, NO crash. So streaming + cleanup + shifts alone do
  not trigger it; something else the mod does does (vehicles, client-side entities, breakage / debris / paint,
  textured vox models, triggers, lights...).
  Spawner bisect (2026-11-26/27, user: "Bisect the mod"; host-only MP test from the release build, 20 km auto-travel
  with collision off / god mode, debug `level.debug.off` = comma list of spawners to skip: vehicles, loot, signs,
  burnt, events, enemies, buildings, roadblocks, decor): E1 all off -> 20 km, NO crash. E2 vehicles, loot, signs,
  burnt off (events, enemies, buildings, roadblocks, decor on) -> 21 km, NO crash. So the trigger is among vehicles,
  loot, signs, burnt (single runs each: a pass can still be luck). E3 (only vehicles + loot on) -> the host died after 205 s (0xC0000005). E4 (only vehicles on) -> died after 264 s
  (0xC0000005). Breadcrumbs: in E3 and E4 an AVF `Immersive_Tank.lua` (military `VehicleM*` prefabs, e.g. BMP-1 d)
  was cooking off (Spawn of debris XML + 15 MakeHole + SpawnFire per burst) in the ~2 s before the crash; E4 had two
  earlier cook-offs that did not crash. Standing-still probes (host alone) did NOT crash: a full BMP cook-off after
  an Explosion (22 hole bursts, 700 fire lines), 40 burning boxes deleted at once. E5 (vehicles on, the tank script's
  server.tick off via `level.debug.off` "tank") -> died after ~12 s, 0.4 s after the first world shift, with no tank
  script active: the cook-off was a coincidence. Probes (host alone, standing): E5's vehicles (wb24, f38, f27, S11)
  moved 200 m and back like the shift, then deleted shape by shape: NO crash. E6 (only wrecks, type "f", via the
  debug `level.debug.vehicle_types` allow-list in RandomVehicle.lua) -> 20 km, NO crash. E7 (only working cars,
  types wg + wb) -> 20 km, NO crash. E8 (only military, type M) -> died after
  185 s with 5 military vehicles spawned (M23, M6, M7, M4, M20; all carry an AVF mounted gun on
  vehicles/MountedGun.lua, which sets joint motors on the turret joints every server tick without checking the
  joints still exist). E5's crash had no military vehicle (wb24, f38, f27, S11 = SHED, whose only feature absent from
  the safe groups is a `night` light tag): unexplained so far. E9 (only military, the mounted guns' server.tick
  after GunNet / shells off via `level.debug.off` "mgjoints") -> died after 490 s (18 military spawned): the gun's
  joint driving is not it. From E10 on, `level.debug.vehicle_types` FORCES its entries (every vehicle roll spawns
  one: a type or a single prefab like "M23"). E10 (forced military, "tank" + "mgjoints" off) -> died after ~60 s
  (22 military spawned): the vehicles' content, not those scripts. Prefab halves (forced, scripts off, 6 min each):
  E11 M1-M12 -> died after 21 s. E12 M1-M6 -> died after 41 s (spawned in both: M1 Humvee .50, M2 ZIS-151
  Katyusha, M6 Van PKM). E13 M1 + M2 -> died after 143 s (56 spawned). E14 M2 alone:
  died after ~10 s (6 s after the first ZIS-151 Katyusha). M2 is the strongest trigger (E11 died 0.6 s after its
  first M2) but not the only one: E3, E4, E5, E8, E9 spawned no M2. M2's file is the only spawnable vehicle with an
  empty dynamic body (`<body name="surport" .../>`, no shape) and with a second `<vehicle>` without wheels (bm-14,
  jointed to the truck). E15 (forced M2, empty body removed in the release copy only) -> died after 41 s: not the empty
  body. E16 (forced M2, also the launcher's `<vehicle name="bm-14">` turned into a group) -> died after 174 s (52
  spawned): not the second vehicle either. E17 (original M2 forced, cleanup off: `level.debug.sweep_delete` -1, new):
  no crash in 5 min wall time, but only 141 s game time (nothing deleted: host 10.8 GB, free RAM ~430 MB, the game
  crawled; 43 Katyushas): inconclusive (forced-M2 crashes came at 10-174 s game time). Stopped. E18 (forced M2,
  normal cleanup but the vehicle spawns tagged `nodelete`: debug `level.debug.vehicle_nodelete`) -> NO crash in 12
  min wall / 346 s game time, 302 Katyushas alive: the trigger is the cleanup DELETING the vehicles. Every forced-M2
  crash ended with RemoveRoad deleting joints (hinge / ball) whose shapes it had just deleted. v1's rule took a
  vehicle apart over many frames (shapes incl. wheels / doors / turret first, then empty bodies, then loose joints,
  the vehicle last). Measured: `Delete(vehicle)` removes all its bodies, shapes, wheels and joints at once (a
  Katyusha: 2 vehicles, 35 shapes, 23 joints -> 0). Fix (2026-11-27, RemoveRoad.lua): vehicle shapes are never
  swept one by one; a vehicle is deleted whole once its body's far end is behind the line ([CHANGES](CHANGES.md)
  "Vehicles deleted whole"). E19 (forced M2, the fix, normal cleanup) -> NO crash in 8 min / 329 s game time (115
  Katyushas spawned, ~94 deletion lines with whole vehicles; the ones left intact, no half-deleted vehicles).
  E20 (normal game, every spawner on, no debug switch, 20 km, host-only MP, with the fix) -> 20 km (101 segments,
  645 s game time), NO crash (before the fix: 7 of 7 such runs died within 31 s - 6 min). E21 (same, host + one
  client, two windows) -> the host finished 20 km; the CLIENT died after 981 s (0xC0000005). The client's log ends
  with two Immersive_Tank cook-offs (replicated server lines); earlier client crashes ended differently (an NPC
  grenade on 11-26, segment generation in the first 20 km run): no pattern yet. The client crash is still open.
  G1 (2026-11-27, host + client, 21 km, after the spawner / plate fixes): both windows lived; no tank cook-off in that
  run. Cook-off repro (user's idea, scratchpad probe: roadblock3 spawned 14 m from the host, its DShK technical blown
  up with Explosion(2) so Immersive_Tank.lua cooks off; a round every few seconds): the CLIENT dies (0xC0000005)
  within 1-4 rounds whenever the tank script runs (7 of 7 sessions: vehicles deleted whole or not deleted at all,
  client next to it or 60 m away), never in the controls (no explosion: 8 rounds; tank script off, level.debug.off
  =tank: 4 and 8 rounds, client answered after each). Debug switches in Immersive_Tank.lua (level.debug.off tk_fire,
  tk_hole, tk_spawn, tk_paint, tk_vel, tk_delete, tk_explode, tk_fx, tk_drive, tk_tag) turned every world op and the
  effect ClientCall off (0 tank breadcrumbs): it STILL crashed. So not its joint / track deletes, holes, fires,
  debris, paint, effects, DriveVehicle or tags. Left: what the switches do not cover (SetValue tweens, the reads, the
  pcall's DebugWatch), or chance (small samples). The client logs before the crash: "shape is null in handlePaint",
  "Init for unknwown script", "Shared state update for unknwown script" (engine errors; one run had an NPC grenade
  spawn just before). Killing / teleporting the client alone (repeatedly, also while dead) did not crash it.
  Step trace (user's idea, 2026-11-27; level.debug.trace, debug only): Immersive_Tank.lua logs every own function
  entry / exit and every engine call (server, once the tank cooks off) and every effect it replays (client), as
  missing-sound lines "TR/<n>_<s|c>_t<time>_<vehicle>_<step>.ogg" (print() never reaches the log);
  PlayerHitboxes.lua logs "TR/s_t<time>_player<p>_removed". Two traced crashes: the client dropped 0.3-0.6 s after a
  fresh round, the server's last ticks before "Disconnect client" held only the routine DriveVehicle + effect
  ClientCall (the fuel leak's Spawn + Paint and the 15 MakeHoles came 0.1-0.4 s earlier). The client's own trace lines
  are lost (its log is written in 4 KB blocks). Ruled out since (each its own session): SetValue off (crashed round
  4), NPC AI frozen (level.goreai.skip, crashed round 1), same-tick Spawn + Paint without a tank (54x, no crash),
  holes in just-spawned vehicles over 20 ticks without a tank ("freshhole:20" in ConfigMenu's test hook, 8 rounds,
  no crash). Still: only "tank script off" has survived (12 rounds).
  Client trace kept through the crash (each client line followed by a ~4 KB missing-sound name, which pushes the log
  block to disk at once): the client's last tank lines are complete frames ("out-client.update"), so it did NOT die
  inside the tank script's Lua; the tank of the round spawned just before (0.33 s of server cook-off) never ran a
  single client frame: the client died while still receiving that round. Then: a fresh probe script spawned with
  roadblock3 sending a ClientCall every tick (40 per round, all received, 6 rounds): no crash. EVERY tank write off at
  once (tk_* incl. tk_setvalue, so the tank script only reads and queries): crashed in round 1-2. Only
  level.debug.off=tank (server.tick returns at once) survives. Unverified idea: timing (the tank's per-tick queries
  over the freshly spawned 1060 entities lengthen the host's frames during the round's replication), not any call.
  Timing test (one session): tank script off (level.debug.off=tank) plus level.debug.tank_busy = 400000 (a pure Lua
  loop of that many steps per tick once the vehicle is below cook-off health, no engine call; host frames at the 33 ms
  cap, vs ~25 ms during a real cook-off, ~16 ms idle) -> the CLIENT crashed in round 2 (0xC0000005). So a slow host
  while the client receives a big fresh spawn seems enough, with no tank work at all. Not yet repeated, and not yet
  tried: a busy host without the fresh spawn.
  Follow-up (tank script off throughout; rounds of roadblock3 spawned WITHOUT the explosion unless noted; host slowed
  by the busy loop of one blown-up round-1 technical, frames at the 33 ms cap):
  - TA1: slow host, no fresh spawn, 70 s: fine; then fresh rounds: rounds 2-4 fine, client crashed right after round 5.
  - TA2 (repeat): slow host 15 s, then 7 fresh rounds fine, 3 more at 3x the loop (1.2 M) fine; then the SAME
    session with the explosion back on at spawn: crashed on that first round (round 12).
  Together with before: explosion on a fresh round, normal host: 12 rounds fine; explosion on a fresh round, slow host
  (TB1, TA2 r12): crashed on the 1st / 2nd such round; fresh rounds without explosion, slow host: 1 crash in 14.
  Reading (inferred, not proven): the client dies while it receives a big fresh spawn that is already being
  destroyed (explosion damage / broken parts), when the host's frames are slow at that moment; the tank cook-off
  was only the usual source of the slowness. The cook-off itself (any of its calls) is not needed.
  Separating explosion from load spike (tank script off; level.debug.tank_busy_any makes every tank burn from its first
  tick, level.debug.tank_busy_only = <handle> only that one; cookoff.lua's level.probe.cook_target = "other" blows up
  another vehicle of the round instead of the technical):
  - load spike at every fresh spawn, NO explosion (busy tanks piling up, host far below 30 fps): 8 rounds fine.
  - steady slow host (one old busy tank), each fresh round's OTHER vehicle blown up: 8 rounds fine.
  - steady slow host (busy only in the old tank), each fresh round's TECHNICAL blown up: crashed after round 6.
  So the crash needs the fresh technical destroyed while the host is slow (a load jump at spawn makes it come
  sooner: 1st-2nd round). The technical differs from the other vehicles by its mounted DShK (MountedGun script,
  jointed gun / turret) - not yet tested which of its parts matters.
  Narrowing (same setup: steady slow host from one old busy tank, fresh rounds blown up at the technical):
  - mounted-gun joint calls off (level.debug.off "mgjoints": no holdJoint / SetJointMotorTarget): crashed round 3.
  - roadblock3 copy whose technical has NO scripts (Release dev_probe/roadblock3_noscript.xml): crashed round 2.
    => engine-level: no mod script on the destroyed vehicle is needed.
  - the lone scriptless technical (dev_probe/technical_noscript.xml, 80 entities): 8 rounds fine; plus 1000 plain
    voxboxes spawned in the same tick: 4 rounds fine.
  - roadblock3_noscript with NPC spawning off (level.debug.no_npcs, no ragdolls from its 13 markers): crashed in
    its 3rd round.
  So: a big fresh prefab (roadblock3: 291 vox, 125 instances, 96 joints, 5 ropes, 4 vehicles, 23 lights) whose
  technical is blown up while the host's frames are slow. Not yet known which of its contents matter.
  Content bisect (2026-11-27, one session each, same protocol: round 1 normal roadblock3 blown up 18-20 s after its
  spawn with the busy loop on its technical, then rounds of the variant (Release dev_probe/, all scriptless) blown up
  at spawn; every variant crashed the client right after its FIRST round, i.e. round 2):
  - H2 rb_H2_nomarkers (no Enemies / Loot / Vires / NormCarSpawn markers, 956 entities): crashed (0xC0000005).
  - H1 rb_H1_nojointprops (no props, crates, other 3 vehicles, left side, checkpoint; 415): crashed (0xC0000005).
  - H3 rb_H3_base_tech (main militarybase model with its 18 joints / 4 ropes + the technical; 257): crashed.
  - H4 rb_H4_tech_nobase (the technical + outer wall + small base / ground / guardrail / 2 crates; 136): crashed.
  - H5 rb_H5_tech_wall (the technical + the outer wall; 117): crashed, this time with exit 0x40010006.
  Against the lone scriptless technical (80 entities, 8 rounds fine). CAVEAT found while reading cookoff.lua: each
  round first deletes the previous round's vehicles, so round 2 deletes round 1's busy technical (the one
  tank_busy_only names): from round 2 on the host is NOT slowed any more, and round 2's tick does three things at once
  (delete round 1's destroyed, long-burning vehicles; spawn the variant; Explosion on it). The "slow host" condition
  is therefore really "the round right after a slowed one", and the lone technical's rounds had the same deletion.
  Further splits (same protocol, 7 rounds of the variant unless it crashed):
  - H6 rb_H6_tech_bits (technical + small base pieces, highway ground, guardrail, 2 crates; 99 spawned): fine.
  - H5's outer wall = "hesco wall" (1 hesco.xml instance + 5 big brush voxboxes, brush airbase_hesco.vox, 9.6-36.8 m)
    + "cinderblocks" / "hedgehogs" (31 barricades.vox shapes).
  - H7 rb_H7_tech_hesco (technical + hesco wall; 86 spawned): fine.
  - H8 rb_H8_tech_barricades (technical + cinderblocks + hedgehogs; 111 spawned): fine.
  - H5 repeated (technical + both halves; 117 spawned): crashed again on its first round (0xC0000005). Reproducible.
  So no single part of the wall is needed: each half alone survives, both together crash. Points to an amount (of
  shapes / voxel data in one spawn that is broken up at once) rather than a particular asset; not proven. Still
  open: the role of the round-1 deletion in the same tick (cook_mode "keep"), and whether it is the explosion's
  breakage volume (e.g. H8 with a bigger Explosion).
  - H5 with cook_mode "keep" (nothing deleted: round 1's blown-up, busy-looping technical stays, so the host stays
    slow the whole time): 7 rounds fine. Against 2 of 2 crashes on the first round with the deletion.
  => The deletion matters: the crashing tick deletes round 1's vehicles (Delete(vehicle) on a wreck blown up ~40 s
  earlier, the one the busy loop names) AND spawns a fresh H5 AND blows up its technical. A steadily slow host alone
  is not enough. Not yet known: whether the busy loop / slow frames matter at all (the deletion with tank_busy 0), and
  whether the spawn + explosion must be in the SAME tick as the deletion.
  - Busy loop off (tank_busy 0, host at normal speed), deletion on, H5 rounds: run 1: the client crashed in ROUND 1
    (0xC0000005, ~3 s after round 1's normal roadblock3 technical was blown up; no deletion, no H5 yet; free RAM read
    1055 MB at the crash vs ~3 GB in the other runs). Repeat: round 1 fine, then 7 H5 rounds incl. the round-2
    deletion fine.
  => The busy loop matters too: deletion + fresh H5 + explosion crashed 2 of 2 with the slowed wreck, 0 of 1 without.
  The run-1 crash (normal host, no deletion, first explosion of a full roadblock3) fits none of the patterns, so
  a plain roadblock3 explosion can crash it too, rarely: these are small samples, not certainties.
  Standalone repro attempt (2026-11-27, mod "MP Client Crash Repro" in Documents/Teardown/mods, NOT in the repo:
  flat 300 m level, main.lua + sandbox.lua, MOD/repro.lua; prefab_a = rb_H2_nomarkers, prefab = rb_H5_tech_wall, their
  vox files copied at the same relative paths; cycle: spawn A, Explosion at its technical 20 s later + server busy
  loop, 40 s later in one tick Delete A's vehicles + spawn B + Explosion at B's technical). NO crash in any of:
  - A = H5 (1 vehicle), host busy 400k then 1M (host frames at the 33 ms cap): 4 crash points;
  - A = H5 + roadblock3's 3 other vehicles (4 vehicles deleted): 1 crash point;
  - A = full no-marker roadblock3 (956 entities, exactly H2): 1 crash point;
  - + client busy loop (client frames ~30-33 ms): 3 crash points;
  - + 300 small dynamic boxes pushed every tick (network load): 3 crash points.
  So the same spawn / explosion / delete sequence that crashes 2 of 2 inside Mors Longa does not crash in an empty
  level, even with both sides at the frame cap. Something else in the Mors Longa scene is needed (not identified:
  the large static scene / terrain, the mod's many scripts and their ClientCalls / synced keys, NPCs, ...).
  Stripping Mors Longa (same H5 sequence; level copies with only some of the level's script groups, written by
  scratchpad strip_level.py into Release dev_probe/strip_<tag>*.xml; scene unchanged; host busy loop raised to 1.2 M
  where the lighter level stayed under the 33 ms cap; "crash point" = one deletion + H5 spawn + explosion round):
  - S0 control (every script, via the same tool): crashed on its first crash point (0xC0000005).
  - S1 only MLSandbox: 0 / 2.   S2 player side (PlayerBody, InventoryMod, ToolsAndWeapons + base): 0 / 2.
  - S3 world side (MorsLonga, ProceduralGeneration, NPCs + base): 0 / 2.   S4 = S3 + InventoryMod: 0 / 2.
  - S5 = S4 + PlayerBody (= everything except ToolsAndWeapons: PlaceTool, Weld, Grenades): 0 / 2.
  - S6 only ToolsAndWeapons + base: 0 / 1.
  With every script: 3 of 3 crash points crashed (H5 x2 earlier + S0); every subset: 0 of 11. No single group is
  enough, and even "all but the three tool scripts" survived twice. Reading (not proven): it needs the combined
  load / traffic of (nearly) all scripts, or the samples are too small. Next would be leave-one-out runs (S0 minus
  one group each) with more crash points per variant.
  Leave-one-out and controls (same day):
  - L_NPCs (all but RandomEnemy / RandomVehicleEnemy, host loop 1.2 M to stay at the cap): 0 / 2.
  - S0 control again: crash point 1 survived, crash point 2 crashed (1 / 2). In a third S0 session the client
    crashed right after the round-1 roadblock3 spawn, before any explosion / deletion / slow host.
  - S1 with the host's REAL frame time matched to S0 (the 33 ms readout is capped; S0's game clock runs at ~0.6x
    real time = ~56 ms real frames; S1 needed a 1.9 M loop for the same): 0 / 2.
  - lib/DeleteLog.lua (crash breadcrumbs, always on; ~380 of the client's first 580 log lines are its replicated
    missing-sound loads, mostly GenerateRoad and goreai_main) switched off via a probe switch (Release copy only:
    level.debug.dl_off): S0 still crashed (1 / 2). Not the cause. (Its constant traffic is still worth gating before
    the Workshop release.)
  Totals with the full script set: 5 crashes in 8 crash points + 2 crashes outside them (plain roadblock3 spawn);
  every reduced variant: 0 in 17. The crash is probabilistic; with 2 samples per variant the bisect cannot tell
  "needed" from "unlucky". The last game crash report on disk (2026-11-20, a Workshop session) has the native stack
  ... ShapeInterpTransform+0x1a <- PhysicsUpdate <- SceneUpdate <- GameTick: the engine reading a shape's
  interpolated transform inside its physics step, as in "Engine crash in physics" above. The MP test windows
  write no crash report of their own.
  Mitigation try (user OK): the cook-off's per-pulse burst (15 MakeHoles + debris Spawns in one tick) queued and
  drained 3 holes + 1 spawn per tick (Immersive_Tank.lua IT_QueueWork / IT_DrainWork; level.debug.it_burst = old
  behaviour; mock-tested). In-game, full level, tank script on, real cook-off rounds: the client crashed during
  round 1 (0xC0000005; its log ends at the join, so the moment is unknown: possibly the roadblock3 spawn itself,
  as in the two plain-spawn crashes above). So spreading the cook-off's work does NOT prevent the crash.
  Reverted (user, 2026-11-27): Immersive_Tank.lua makes the holes / spawns in the same tick again.
  lib/DeleteLog.lua is now off unless savegame.mod.debug_deletelog (kept: it was constant replicated traffic).
* Stacked roadblocks / loot after a fast run (user screenshot 2026-11-27, E21's end: a sign gantry pile): measured.
  (1) Starvation: during auto-travel the spawners after RandomVehicle got (almost) no spawn slot: from minute 1 to 8
  no roadblock, building, loot, enemy or sign spawned, then at travel end 8 roadblocks within 1 s, 487 loot, 56 signs
  (level.segment.loading is true nearly all the time at travel speed; RandomVehicle runs first in script order and
  takes the short gaps). (2) Markers do NOT move with the world shift (probe: a location, also one spawned with a
  shape, stayed at x -140.5 through a shift while the world moved 200 m; there is no SetLocationTransform). A marker
  still waiting at a shift keeps its old absolute place, which is where the next segment of the same layout puts its
  own marker: two roadblock2 and two roadblock3 spawned on identical positions (bodies 211545 / 212081, 212507 /
  213578). One marker gives one spawn and is deleted (probe). Fixed 2026-11-27 ([CHANGES](CHANGES.md) "Spawners
  take turns"): spawn turns + marker shift offset + stale markers swept. In-game check F1 (8 km): no stacked or
  duplicated bodies, no marker left waiting, BUT the first turns version deadlocked (a spawner refused once whose
  markers then went stayed "waiting" and blocked everyone served after it: almost nothing spawned until the travel
  stopped). Fixed (a wait counts only while the spawner still has markers; test_spawnslot covers it). F2 (8 km):
  every spawner spawned throughout the travel (per 30 s, e.g. loot 2 13 10 0 2 0 3 30, enemies 2 0 4 0 3 0 7 9).
* Slab over a ditch in RoadSegmentM6 (user screenshot 2026-11-27, "town" with farms): the original level's hidden
  floor ("bedrock" voxagon, sand:cliff) reaches over the ditch there; same in 9dde6dd. Measured in game: the original
  voxagon and our plates (lighten_terrain.py) are solid on the same ground, to one 10 cm cell along the edges (ray
  grid, 24381 cells of 0.25 m: 284 edge cells only in the plates, none only in the original). Found on the way:
  the plates' top is 10 cm LOWER than the original floor's (44.31 vs 44.41; the tool's "top at the same height" is
  off by half the plate thickness). Fixed 2026-11-27 ([CHANGES](CHANGES.md) "Hidden-floor plates at the original
  height"); re-measured: plates and original voxagon both y 43.971 .. 44.211.
  Still open: whether other content taken apart the same way (jointed non-vehicle props, ropes) can trigger it too
  (the wreck-only and car-only runs passed 20 km; M2 is by far the fastest trigger).
  **Local hunt 2026-11-20/21 (MCP bridge, two-window MP test, debug auto-travel started with the ConfigMenu hook
  `level.debug.perftest_request = "travel:<km>"`):** the test windows close without a dump (`teardown_modtest.exe`
  writes none), at random times from ~30 s to 25 min, whatever was switched off; free RAM was often 100-500 MB (two
  windows use 10-12 GB), so part of it may be the setup. Tried, each still crashing: joints deleted with their shapes,
  the cleanup off (memory grew without bound), ShiftResync off, the original one-pass cleanup (one run clean 15 min,
  the next crashed after 1 min), a bisect over 11-17 / 11-18 (single runs; changes that cannot run during auto-travel
  also "crashed", so the results were luck). Direct repros that did NOT crash (host + client): deleting shapes / bodies
  under ropes, hinges, ball joints and `jointExisting` joints, a car's shapes / joints / vehicle (also next to the
  client), shapes of 400 bodies moved 200 m (same / next frame), 300 static shapes moved 1 mm then deleted (same /
  next frame), a screen's shape, segment scripts. One run per build cannot tell a cause from luck here.
* Log errors seen in that session (not crashes): all files that never existed in the original mod (checked against
  9dde6dd), not reorganization misses. Fixed 2026-11-15 ([CHANGES](CHANGES.md) "Sounds pointing at files that never
  existed"; pistol and MK36 NPCs now audible). "Script not found:" (empty) follows the engine's "Single player script
  disabled: main.lua" in MP: the engine's own message. A static scan finds ~300 more broken literal `MOD/` paths,
  almost all in content that is never loaded (unused vehicles, boss scripts, dev levels); not fixed.
* Pause button primary slot shared with other mods; main menu for non-hosts; straggler teleport.
* Server-side particles/tracers reaching remote clients (sounds: verified 2026-11-15, see the ambush entry); `shared` nested tables on remote clients; entity
  handles sent client→server referring to the same entity (melee, PlaceTool, Weld, NPC controller).
* Per-player tools/hitboxes; a client's savegame (money, bounty) in MP; host player id (0 vs 1; routing works
  either way via `GoreAI_IsMe`).
* Vehicles: players in passenger seats and `floor` positions (and `stand`, unused so far); SteeringWheel.lua shape
  transforms reaching remote clients; NPC seat icons for non-hosts.
* AS350: a remote pilot's flight (aim sent every tick, server reads the pilot's keys), `SetBodyAngularVelocity` on a
  body jointed to the spinning rotor seen by remote clients, bullets/tracers per client, "Take a ride" commanded by a
  non-host, rocket homing on a non-host.

Known gaps:
* Camo variants of LoadTool guns not registered; scope zoom tweak disabled.
* Leftover scripts from non-segment spawns (NPC initializers, vehicles) accumulate ~20/km (no measured cost).
* KS23/N870 start a reload with 0 reserve ammo (v1 behaviour).
* Unverified for vox guns: whether gun melee (MakeHole at the stock) or a first bullet raycast can damage the
  engine-built tool body (only LoadTool parts are tagged `ml_toolpart unbreakable`).
* Seen once, cause unknown: Simonov-545 ADS tilted left after RPG use (fixed by re-equipping).
* AS350 windows stop bullets (user, 2026-11-13): the cabin glass is palette index 81 (MagicaVoxel glass look); by the
  engine's palette-index materials that is likely not glass. Same .vox as the original; not verified which material
  the engine reports. Not changed (would alter the original).
* Screens in MP: RESOLVED 2026-11-28. The old note ("the engine disables v1 screen scripts in MP, all screens dead")
  was never measured and is wrong: v1 `<screen>` scripts run in MP, once on the host, and every player sees the
  picture (teardown-modding skill, measured 2026-11-22). Checked here in the two-window test (2026-11-28, temporary
  registry readout in dash.lua): the Cadillac speedometer script ran and lit while the joined player drove with the
  host on foot, and went dark when they got out. It had only lit for the host (`GetPlayerVehicle()` = the host's
  vehicle); fixed to any player ([CHANGES](CHANGES.md)). Not seen by eye on the client yet (the test camera could not
  get a view of the dash or the AS350 panel): the user can glance at them in the next MP session. The other screens
  (tutorial TV `tutMedTV.lua`, AS350 / CH-47 instruments, `binge.lua`, `BlankScreen.lua`) read no player state, so
  they need no change.
* T-72 (user, 2026-11-09; to look at later, cause not investigated): heavy frame drops while it is driven (reported
  while its scripts were still v1). Candidates, none verified: Immersive_Tank.lua / MountedGun.lua (now v2), the many
  small body parts (wheels, ERA bricks, cage armour), track physics. Compare with the other tanks and with 9dde6dd.
* Players cannot switch seats in a vehicle (user, 2026-11-09). Which seat an entering player gets is the engine's
  choice (not investigated); rear seats, floor spots and tank deck riders may be reachable only that way. Mounted guns
  have their own way in (interact on the gun). A seat-switch control (e.g. a key cycling the free rigs with
  `SetPlayerRig`) would be our own addition: wanted later (user, 2026-11-09).
* Enemy AI driving (user, 2026-11-09; to improve later, cause not investigated): some vehicles are driven much worse
  than others: the AAF Jeep (VehicleAAF2) keeps driving in circles while it slowly closes in, the BRDM (VehicleD7)
  drives very long zig-zags; both take a long time to reach the player. Likely the driving code (`chaseOperator*.lua`,
  `ConvoyOperatorTransport.lua`: steering toward the target / obstacle rays) rather than the vehicles themselves.
  Not yet compared with v1 (original branch 9dde6dd). The refugee van's zig-zag ("Shelved and dead content") may be the same problem.

## History (summary)
* 2026-11-03: plan agreed; UMF replaced by `lib/TDSU/compat.lua`; tools started.
* 2026-11-04/05: guns (AK74 tool-prefab design after three attempts; all 38 converted, all verified except shelved
  ones), melee. Phase 1 (55 level scripts) done and verified 2026-11-06.
* 2026-11-06: Phase 2 (per-player health/inventory/hitboxes) verified. Phase 3: GoreNPCs, co-op road generation,
  enemy cars, props batch A, debug vehicle events.
* 2026-11-07, crash hunt: native engine crashes (worker-thread access violation) appeared with the GoreNPCs v2
  conversion. Ruled out by tests: missing script files, other mods, synced lists, server-side effects and sounds,
  co-op extras, path queries, tag churn, the whole update. Bisected to the NPC gun constraints in tick (tests A-N);
  moving Constrain* to server.update fixed it (no crash in any 5-20 km run since). The same runs found the long-run
  slowdown (NPC/table leaks, RemoveRoad pulse) and showed that many NPCs cost FPS exactly as in v1.
* 2026-11-07: tutorial, RPG rocket, main menu, NPC client view + controller, crew ragdolls, unlimited-ammo fix
  (all verified unless listed in "Open questions and known gaps"); horde converted then shelved; PlayerVehicleSeat retired; passenger seats
  moved to Phase 4.
* 2026-11-08: repo normalized to LF (separate commit before "phase 4"); Blender MCP + vehicle importer and seat
  mannequin; Phase 4 seats: Humvee, UAZ-452 (5), GAZ-24 (3); friendly NPCs ride in the seat rigs; scripted UAZ
  steering wheel; original-mod fixes (ambulance spawn entry, GAZ `vehicle` tag).
* 2026-11-09: seats for every drivable vehicle in use ([VEHICLES](VEHICLES.md) table); small vehicle scripts v2 (doors, Cadillac / LeBoat
  joints, semis' toggles, GAZ-24 EVF, JetBus).
* 2026-11-12: `vehicles/MountedGun.lua` (machine guns: DShK, M2, PKM); AVF's shell code ported (`port_avf.py`):
  ZU-23-2, BMP-1/1P/2/3; playtest fixes (sandstorms, Simonov-9 mags, loot table, med rotation).
* 2026-11-13: tanks (gunner place + driver fallback), launchers (Katyusha, WMIK MILAN), coax MGs and BMP ATGMs,
  Immersive_Tank.lua, AVF performance fixes; AS350 helicopter (vehicle with seats, v2 port, mouse-aim flight;
  rockets on RMB shelved); v1 survey of normal play → minivan helper, crew sitters, T-72A, GMG offroad, SPG-9
  technical, Kornet / AGS-30 tripods converted and verified SP (tripods as gun emplacements; AGS-30
  pitch shelved), AVF body pushes capped (freeze); docs tidied (dated logs → this summary and git).
