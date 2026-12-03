# Sky Raiders multiplayer engineering review

**Scope:** static source review of the Godot project in this workspace, including core movement, weapons, projectiles, ENet/LAN discovery, player sync, pickups, spawn/match systems, touch input, Android export settings, and map documentation. This is a source audit, not a live exploit, multiplayer, device, load, or compatibility test. “Confirmed” means visible in the reviewed code path; candidate catalogs describe concrete cases to exercise, not 200 bugs proven to occur. Scores are provisional until playtests and telemetry exist.

## Executive assessment

This is a capable small LAN arena prototype with useful foundations: swept projectile collision, a bullet pool, sequence-numbered 30 Hz movement inputs, host-simulated remote movement, spawn protection, version handshake, pickup retry/join timeout handling, and host-side damage routing. The source now keeps movement and pickup outcomes on the host, but the game is **not ready to claim competitive or internet-safe multiplayer**: the host is trusted, LAN discovery remains unauthenticated broadcast, and there is no dedicated service, rewind, reconnect session, or release-test evidence.

| Dimension | Provisional score | Reason |
|---|---:|---|
| Launch readiness (competitive/public) | 3/10 | Several RPC abuse paths are closed, but authority, reconnect, telemetry, and release evidence remain incomplete. |
| Security / cheat resistance | 4/10 | Movement inputs and combat outcomes are host-processed; trusted-host limits and test evidence remain. |
| Networking | 5/10 | Host-simulated movement and bounded relays exist; rewind, recovery, and live impairment testing remain incomplete. |
| Gameplay | 6/10 | Clear arcade loop and movement tools; balance evidence and several mechanic classes are absent. |
| Retention | 2/10 | Local lifetime stats/progression only; no persistent reward, quest, or social loop. |
| Scalability | 3/10 | Eight-player LAN scope; no server fleet, matchmaking, account service, or load data. |
| Competitive fairness | 4/10 | Informal LAN can be fun, but host/client trust and spawn/weapon asymmetries undermine ranked fairness. |

These scores rate code evidence and product scope, not the feel of the game. A trusted-host LAN party prototype is a narrower and more favorable use case than public ranked play.

### Fix progress and score history

| Review point | Launch | Security | Network | What changed |
|---|---:|---:|---:|---|
| Initial source audit | 2/10 | 2/10 | 4/10 | Client-trust and permissive RPC issues were open. |
| Batch 1: RPC containment | 3/10 | 3/10 | 4/10 | Host guards/bounds for roster, pickup, hazard, ping, rematch and related state; room packet validation. |
| Batch 2: combat validation | 3/10 | 3/10 | 4/10 | Host validates and relays shots/grenades, applies per-weapon fire/magazine tracking, and rate-limits grenade requests. No additional score increase: reserve ammo and player snapshots are still client-influenced. |
| Batch 3: snapshot hardening | 3/10 | 3/10 | 4/10 | Reject malformed/extreme snapshot geometry and clamp replicated resources/timers. No additional score increase: range checks do not make movement/health/fuel authoritative. |
| Batch 4: host snapshot relay | 3/10 | 4/10 | 5/10 | Clients now accept remote player snapshots only from host; host relays bounded snapshots and rate-limits each sender. This closes peer-to-peer state spoofing, but the host still accepts owner-supplied legal-range values. |
| Source follow-up: input simulation and owned pickups | unchanged | unchanged | unchanged | Owner packets now carry input intents; the host simulates remote movement and owns pickup, magazine, reload, and grenade state. Two-device and network-impairment validation remains outstanding. |

This is a source-based score revision only. It does not claim validated network behavior; regressions must be checked in two-device sessions before treating the improvement as release evidence.

## 1. Architecture and verified findings

### P0 — block public competitive release

1. **Owner-authored movement/player snapshots (closed in source; live validation remains).** Clients send bounded movement/action intents; the host simulates remote movement and sends host-built state snapshots. Owner-supplied position, velocity, health, fuel, inventory, and match outcomes are not applied by the input handler. Validate this with multiplayer tests rather than treating source inspection as runtime evidence.
2. **Shot parameters and ammo/reload state (host-owned in source; live validation remains).** The host verifies sender/player/weapon identity, alive/reload state, finite values, plausible aim and origin, and fire rate; damage, speed, muzzle, magazine decrement, reserve transfer, and reload timing come from host state. Owners still predict shots locally, so rejected-shot visuals and reload synchronization need two-device testing.
3. **Grenade request and count (host-owned in source; live validation remains).** The host checks sender ownership, alive state, finite values, direction/velocity bounds, server count, and cooldown. Pickup grants update the host copy; owner snapshots cannot refill or overwrite the count.
4. **Roster mutation now host-authenticated.** Spawn/despawn/list handlers reject nonhost senders and cap list size; spawn data length/name/ID are bounded. Add a signed/monotonic roster revision and phase checks before public release.
5. **Pickup/world mutation now host-authenticated.** Pickup create/despawn, barrel/Skyfall state, ping, FX, version-error, and rematch receive paths now reject nonhost callers; pickup creation bounds coordinates, kind, name, and active count. Audit every future `any_peer` RPC through the same rule.
6. **Discovery input is bounded.** LAN room packets now require valid integers, legal player/map/mode/port/status fields, and bounded names before the room card is accepted. This prevents malformed advertisements from reaching the lobby; it does not authenticate the advertised host.
7. **Remaining competitive blockers.** The source now uses input-only owner packets and host-owned gameplay results. Remaining work includes centralized phase/epoch checks, rate limits across RPC families, roster revisions, adversarial and packet-impairment tests, and an explicit trusted-host LAN boundary. Do not claim internet or ranked cheat resistance from source changes alone.
8. **Snapshot hardening.** Oversized dictionaries, wrong vector types, non-finite/extreme position/velocity/aim, out-of-range health/resources/timers, and malformed/oversized boost arrays are rejected or clamped. These guards prevent malformed-state failures; clamping does not make the client the right authority for those values.
9. **Host-only state distribution.** Recipients reject snapshots sent directly by other clients. The host validates input packets with a per-player token bucket, simulates remote movement, and distributes its own state snapshots. This is stronger than relay-only movement but remains a trusted-host P2P model.

**Remaining fix order:** validate match phase and epoch on every request; add per-peer rate limits to all RPC families; add roster revisions and tamper-evident match logs; then run adversarial, two-device, and network-impairment tests before reconsidering the provisional scores.

### P1 — important system gaps

- **Networking model:** LAN ENet with UDP broadcast discovery (ports 7777/7778), up to eight players; README explicitly describes LAN/local Wi-Fi and no accounts/bots/online service. Host is trusted and is also a player. There is no server rewind/lag compensation, dedicated server, host migration, or match resume. Movement is host-simulated from a 30 Hz input stream, but hit-after-cover and peek disagreements remain possible under latency.
- **Spawn fairness:** there are map-bounds/static-collision/enemy-distance checks and two-second spawn protection, with team-half preferences. No robust enemy line-of-sight/visibility check, historical danger scoring, recent-spawn avoidance, or fairness scoring. A 150 px enemy exclusion is small relative to long sniper/projectile reach; spawn protection only masks some immediate outcomes.
- **Touch UX:** controls route multi-touch IDs and reset on focus/pause, with aim/fire combined and the movement stick used for jump/flight. That saves screen area but creates simultaneous aim/fire/movement/jetpack contention, especially on small or notched screens. No observed device-lab evidence for touch cancellation, palm rejection, OS interruptions, or refresh rates.
- **Progression/retention:** local `user://` lifetime stats and level-by-kills do not provide durable cross-device progression, match rewards, currency, quests, achievements, unlock cadence, or server-side anti-fraud. Do not add a grind until a fair reward and economy design exists.
- **Matchmaking:** none found. No MMR/rank queue, parties, regions, smurf detection, bot fill, or queue fairness. Current LAN discovery is not matchmaking.
- **Platforms:** export preset is Android arm64 only, debug build, unsigned, version 4.2/code 24. No iOS preset found in reviewed export file. This is a development package, not store-ready evidence.
- **Content scope:** weapon table contains pistol, SMG, shotgun, rifle, sniper, and rocket. No LMG. No melee or fall-damage system was found. Mark these as absent scope, not bugs, unless they are promised features.
- **Performance:** 2D rendering and a projectile pool (96 entries) are good starts; overflow still allocates. Measure 1% low FPS, frame time, memory, thermal throttling, and entity count on target phones. No profiling run was made for this review.

## 2. Gameplay, movement, and weapons

Movement uses ground/air drag and acceleration, jump buffering/coyote time, jetpack fuel, and Skyfall traversal helpers (grapple/wall-jump/jetpack lines). Fuel values in source: 100 capacity, 21/s drain (about 4.76 s continuous baseline), with faster ground than airborne regeneration and a short regen delay. Skyfall line drain discounts deserve a specific abuse test. The host now simulates these mechanics for remote players; validate the input limits, collision, and fuel behavior under adversarial and impaired-network tests.

| Weapon | Source values (approx.) | Design impact / risk |
|---|---|---|
| Pistol | 8 dmg, 4 shots/s, mag 15, reload 1.25 s | Reliable fallback; raw sustained DPS ~32. |
| SMG | 7 dmg, 16.7 shots/s, mag 45, reload 1.75 s | Raw DPS ~117; strongest sustained close/medium baseline; spread/range must counterbalance. |
| Shotgun | 25 × 6 pellets, 1.33 shots/s, mag 4, reload 2.5 s | Up to 150 theoretical pellet damage; high burst/low tolerance. Validate pellet damage, region multipliers, and total cap. |
| Rifle | 10 dmg, 10 shots/s, mag 35, reload 2 s | Raw DPS 100; likely dependable map-wide default. |
| Sniper | 75 dmg, 1.25 shots/s, mag 3, reload 2.5 s | Head multiplier 1.5 makes a 112.5 theoretical head hit; potential one-shot if base HP ≤112.5. Dominant long lanes risk. |
| Rocket | 100 direct, 0.8 shots/s, mag 3, reload 4 s, radius 125 | Area burst; distance falloff exists. Client-supplied parameters and explosive overlap must be constrained. |

Theoretical DPS ignores accuracy, reload downtime, damage falloff, hit regions, pellet misses, and time-to-kill thresholds; it is a comparison aid, not balance proof. Current source uses different projectile lifetime/range values per weapon, and region multipliers head 1.5 / torso 1 / legs .75. Test at actual map distances and against shields/boosts.

**Combat gaps to close:** quantify effective TTK, hit probability, ammo uptime, and kills by weapon/map/skill bracket. Establish whether sniper headshots are intended one-shot. Cap shotgun aggregate damage and rocket self-damage consistently. Make cover collision identical on host/client and communicate hit confirmation with event IDs. Ensure aiming while rotating has one agreed aim vector; stop aim/fire touch arbitration from silently consuming shots. Add deliberate melee/fall damage only if part of the product spec.

## 3. Projectiles, pickups, and synchronization

Swept ray collision with center/graze checks reduces tunneling, and damage is generally applied through the host/victim RPC path. Risks remain: clients determine projectile inputs; no rewind means target position depends on host’s current remote interpolation; high-speed forged velocity can cross several collision regions per tick; projectile spawn RPC default reliability may build queues during bursts; pool overflow can cause allocation spikes. Use fixed server projectile IDs, server simulation, bounded fixed-step integration, authoritative collision, one damage event per projectile/target, and a short rewind window for hitscan/fast shots.

Pickup locations/respawn timers are host generated in normal play, but unrestricted remote create/despawn breaks that trust. Pickup acquisition now has a host claim lock and updates the host player copy before sending state to the owner. Still verify claimant eligibility/proximity/LOS and add idempotent event IDs and match epochs so delayed packets from the prior round cannot mutate the next round.

## 4. Map, hazards, and pacing

Map source/docs cover five maps: Ironfall, Neon City, Volcanic Cavern, Pirate Island, and Skyfall. Prior map audit/redesign notes are useful design context but are not a substitute for telemetry or player scrims. Evaluate per-map path reachability, spawn-to-contact time, route count, vertical escape, sightline duration, and weapon win share. Skyfall’s stacked levels and mobility routes can turn jetpack fuel/upper-position access into control over pickup and capture timing; ensure every upper nest has two contest routes and a vulnerable exit. The other maps need repeated-use lane and dead-space review with representative weapon sets.

Hazards should telegraph their active frame, damage boundary, and reset timing. Test rocks, mines, barricades, lava/fire, explosions, and map boundaries during low FPS and late packets. Destructible geometry needs a single authoritative revision and consistent collider update; FX-only RPCs should never decide damage/collision.

## 5. Asset quality and visual readability

This review did not inspect every image pixel-by-pixel or measure all asset dimensions. The repository has extensive generated/project assets and map documentation, but texture resolution alone cannot establish quality. Build an inventory of imported texture dimensions, formats, duplicates, file size, mipmaps/filtering, and in-game scale, then capture screenshots on low/high-density displays. Use hero landmarks 2048² only when screen-space detail and memory justify it; structures/platforms/gameplay-critical elements generally 1024²; props 512²; distant backgrounds 256–512². Prefer atlas reuse and compressed mobile formats, but keep player silhouettes, pickups, hazard edges, and collision outlines high contrast. Replace only assets that fail that rendered review; avoid blindly upscaling small art.

## 6. Anti-cheat and server validation

The current trust model is **host-authoritative for some damage decisions, not authoritative overall**. Client-side aimbot/triggerbot detection is weak evidence and should not be the enforcement basis. Server-side rules should validate:

- Sender identity equals controlled peer; peer owns that player; player is alive and match phase permits action.
- Position delta and velocity obey map collision, acceleration, jump/coyote, jetpack fuel, grapple, and boost envelopes for elapsed server ticks.
- Fire cadence, weapon ownership, magazine/reserve, reload/swap state, muzzle origin, normalized aim, shot sequence, projectile speed/damage/range, grenade count/fuse/radius, and target/hit geometry are server-derived.
- Pickup requests are within authoritative range, available revision, valid kind, and one-time claim; damage/kill/death/score are never accepted from a client as outcomes.
- Payload size, arrays/dictionaries, names, IDs, indices, coordinates, numeric finite-ness, and request rates have hard bounds.
- Repeated impossible inputs are logged with match/peer IDs; use escalating shadow flags, replays, and human review before bans. Avoid punishing packet loss as cheating.

### Threat assessment

| Threat | Present risk | Primary defense |
|---|---|---|
| Aimbot / triggerbot | High in public play; local input is not proof | Server fire intent + aim plausibility telemetry; statistical review, never client-only ban. |
| Speed / teleport / noclip | Reduced by host-simulated movement; collision/input edge cases untested | Server-simulated movement and collision, input-only client messages. |
| Infinite ammo / fire rate | Reduced by host-owned magazine/reload ledger; multiplayer validation outstanding | Server-owned ammo/cooldown and per-weapon cadence. |
| Infinite health / false alive | Owner snapshots no longer apply these fields | Server-owned health/life/death transitions. |
| Packet manipulation / spoofed RPC | Critical due permissive any-peer setters | Authenticated narrow RPCs; validate sender/phase/sequence/ranges. |
| Wall/radar hacks | Medium/high; map data can be extracted client-side | Cannot fully prevent client memory inspection; server visibility rules, fog only if designed, behavior analytics. |
| Lag switching | Medium/high in host P2P | Server timeout policy, bounded pause/reconnect, lag telemetry; dedicated servers for ranked. |
| Memory editing | High for local state | Treat all client state as untrusted; server-owned rewards and outcomes. |

## 7. Launch quality gates

Before public release, do not ship until P0 trust issues are fixed and a dedicated multiplayer test pass exists. Minimum gates: security review of every `@rpc`; packet fuzzing/oversized values; 2/4/8-player latency/loss/jitter matrix; reconnect/round-transition soak; Android low/mid/high device frame-time and thermal run; touch/device interruption pass; map spawn/weapon scrims; server-side economy integrity; crash and match-replay telemetry; store signing/privacy/account/recovery policies if adding services.

### Top 50 critical pre-release fixes

Items related to host authentication, input bounds, and shot relay have partial code changes in this follow-up. Treat them as regression-test tasks now; the remaining movement, health, reserve-ammo, and service work stays release-blocking.

1. Establish explicit trusted-host LAN boundary in UI/docs. 2. Introduce authoritative server movement. 3. Make snapshots input-only. 4. Validate sender→player ownership centrally. 5. Remove client-supplied bullet damage. 6. Remove client-supplied projectile speed/range. 7. Derive muzzle from authoritative player. 8. Validate normalized aim and bounds. 9. Own ammo server-side. 10. Own fire cooldown server-side. 11. Validate weapon ownership. 12. Validate reload/swap state. 13. Validate shot sequence. 14. Authenticate grenade requests. 15. Own grenade count/fuse/trajectory. 16. Authenticate spawn/despawn/list RPCs. 17. Make roster revisioned host state. 18. Authenticate pickup spawn/despawn. 19. Make pickup claims atomic/idempotent. 20. Authenticate barrel/hazard state. 21. Authenticate Skyfall state setters. 22. Validate CTF transition prerequisites. 23. Validate payload length/depth/type. 24. Reject NaN/Inf/extreme coordinates. 25. Add per-peer RPC rate limits. 26. Cap projectiles/entities/FX per peer and match. 27. Add event IDs and match epoch. 28. Prevent duplicate damage events. 29. Add server hit rewind for fast weapons. 30. Define ping/loss timeout policy. 31. Add safe reconnect or clear abandon UX. 32. Test round transition with delayed packets. 33. Add spawn LOS/danger scoring. 34. Avoid recent spawn repetition. 35. Protect against surrounded spawn loops. 36. Test team imbalance at all player counts. 37. Decide sniper headshot lethality. 38. Cap shotgun pellet aggregate damage. 39. Rebalance SMG/rifle using TTK data. 40. Test rockets vs cover/self-damage. 41. Add visible hazard telegraph timing rules. 42. Verify all hazard colliders match artwork. 43. Audit every map’s out-of-bounds geometry. 44. Test low-FPS projectile/hazard consistency. 45. Add low-end device profiling. 46. Reduce projectile pool overflow spikes. 47. Audit touch safe areas/multitouch cancellation. 48. Test background/resume and network loss. 49. Produce signed release exports and platform matrix. 50. Add crash, match, and anti-abuse telemetry with privacy limits.

### Top 50 monitoring metrics

1. Match start failures. 2. Join success rate. 3. Join time p50/p95. 4. Disconnects per match. 5. Reconnect success. 6. Host migration/failure rate. 7. RTT p50/p95/p99. 8. Jitter p95. 9. Packet loss uplink/downlink. 10. Snapshot age p95. 11. Reconciliation count. 12. Correction distance p95. 13. Server tick overrun. 14. Client frame time p50/p95. 15. 1% low FPS. 16. Thermal throttle rate. 17. Battery drain/minute. 18. Peak memory. 19. Crash-free sessions. 20. ANR rate. 21. Projectile count peak. 22. Pool overflow count. 23. RPC bytes/sec/peer. 24. RPC rate-limit rejects. 25. Invalid payload rejects. 26. Movement envelope violations. 27. Impossible fire cadence. 28. Ammo desync incidents. 29. Duplicate hit events. 30. Hit-confirm latency. 31. Kill-after-cover rate. 32. Spawn death within 3s. 33. Spawn repeat rate. 34. Time-to-first-combat. 35. Match duration. 36. AFK/abandon rate. 37. K/D distribution. 38. Weapon pick rate. 39. Weapon kill share. 40. Weapon damage share. 41. Map win-rate by side. 42. Map pick/rematch rate. 43. Hazard death share. 44. Jetpack fuel uptime. 45. Power-up claim/activation rate. 46. Team imbalance. 47. New-player first-session completion. 48. D1/D7 retention. 49. Reward issuance/reconciliation. 50. Queue time and skill spread (once matchmaking exists).

## 8. 100 concrete bug candidates

Severity: **C** critical, **H** high, **M** medium, **L** low. These are reproducible test cases/candidate failure modes; only the source-confirmed issues above are asserted as present.

| # | Reproduction / failure to detect | Sev |
|---:|---|:---:|
| 1 | Regression: guest calls `spawn_player_remote`; confirm host sender guard rejects. | H |
| 2 | Regression: guest calls `despawn_player_remote`; confirm roster unchanged. | H |
| 3 | Regression: guest sends forged `player_list_remote`; confirm no roster pruning. | H |
| 4 | Regression: spam `spawn_pickup_remote`; confirm sender guard and 64-item cap. | H |
| 5 | Regression: guest calls pickup `despawn`; confirm item remains on host. | H |
| 6 | Forge bullet damage/speed/origin; confirm server derives stats and rejects implausible origin. | H |
| 7 | Forge grenade owner/velocity repeatedly; confirm sender validation and server cooldown. | H |
| 8 | Keep snapshot magazine high while firing/reloading; verify observed reload gate and expose remaining reserve-state weakness. | H |
| 9 | Regression: direct guest-to-guest or malformed snapshot; confirm clients ignore it and host applies bounded, rate-limited input only. | H |
| 10 | Submit legal-range teleport or false health/alive snapshot; confirm this remaining authority hole is visible in telemetry. | C |
| 11 | Submit invalid weapon index to firing RPC; inspect errors/crash. | H |
| 12 | Submit NaN/Inf vectors; inspect physics and serialization. | H |
| 13 | Submit huge finite coordinates; inspect broadphase cost. | H |
| 14 | Fire at < configured cadence; compare accepted shots. | H |
| 15 | Reuse same `shot_no`; check duplicate hit/accuracy accounting. | H |
| 16 | Replay delayed old shot after round reset; check epoch rejection. | H |
| 17 | Send owner ID for another player; inspect attribution. | C |
| 18 | Send bullet origin behind a wall; inspect muzzle tolerance. | C |
| 19 | Send zero-length direction; inspect normalized aim fallback. | M |
| 20 | Send unbounded knockback on hit RPC; inspect victim motion. | C |
| 21 | Call `take_damage` as nonhost; verify rejection. | C |
| 22 | Call `give_pickup` as nonhost; verify rejection. | H |
| 23 | Spam `request_weapon_drop` with invalid position/kind; count items. | H |
| 24 | Trigger duplicate pickup claims same tick; verify one grant. | H |
| 25 | Claim pickup during death/respawn; inspect inventory race. | M |
| 26 | Two clients collect the same ammo pickup simultaneously. | H |
| 27 | Disconnect during pickup grant; reconnect and inspect duplication. | H |
| 28 | Delayed despawn arrives after same-name pickup respawns. | M |
| 29 | Claim pickup across wall at edge of pickup radius. | M |
| 30 | Send pickup kind outside defined enum. | H |
| 31 | Request spawn with spoofed pid; inspect server rejection. | C |
| 32 | Flood spawn requests before roster updates; exceed room cap. | H |
| 33 | Send huge player name/dictionary; inspect UI/network memory. | H |
| 34 | Spawn while match is over/resetting; inspect phase gate. | H |
| 35 | Trigger two simultaneous deaths and kill credit. | H |
| 36 | Lethal damage arrives twice with same event ID. | H |
| 37 | Victim disconnects after lethal hit before credit. | M |
| 38 | Kill and respawn packets reorder; check score/death count. | H |
| 39 | Late round reset resets new-round stats unexpectedly. | H |
| 40 | Delayed end-screen packet ends rematch. | H |
| 41 | Two match-end conditions fire same frame. | M |
| 42 | Countdown packet from previous match is applied. | M |
| 43 | Match timer jumps after host pause/resume. | M |
| 44 | Reconnect during match after join timeout UI. | H |
| 45 | Host closes while clients remain; inspect stuck game state. | H |
| 46 | Client backgrounds app then returns after timeout. | H |
| 47 | Device loses Wi-Fi then rejoins same LAN. | H |
| 48 | Host changes network interface while broadcasting discovery. | M |
| 49 | Malformed discovery integer fields parsed as zero/unbounded. | M |
| 50 | Discovery packet with oversized names floods room UI. | M |
| 51 | Duplicate IP announcements from multiple rooms overwrite. | M |
| 52 | Same host has Wi-Fi + hotspot IP; stale room remains. | L |
| 53 | UDP port bind denied; menu still claims discovery active. | M |
| 54 | Room reports more players than max; verify display clamping. | M |
| 55 | Room port outside valid range; attempt join behavior. | H |
| 56 | Rapid snapshot sequence wrap/restart; stale packet acceptance. | M |
| 57 | Clock skew makes interpolation buffer negative/huge. | M |
| 58 | Packet burst overflows snapshot buffer. | M |
| 59 | Long packet gap invokes >150 ms extrapolation repeatedly. | M |
| 60 | Remote replica crosses thin platform between snapshots. | H |
| 61 | Client camera sees interpolated body behind actual host collision. | H |
| 62 | Shoot target during high RTT and behind cover. | H |
| 63 | Two shotgun pellets hit same victim same frame. | H |
| 64 | Rocket direct hit plus explosion double damage. | C |
| 65 | Explosion radius intersects victim through solid cover. | H |
| 66 | Grenade lands on map edge and sticks/escapes. | M |
| 67 | Grenade bounces repeatedly at low frame rate. | M |
| 68 | Grenade timer expires during pause/background. | M |
| 69 | Bullet hits player and wall same tick; collision order differs. | H |
| 70 | High-speed projectile tunnels through thin destructible wall. | H |
| 71 | Pool reuse retains old owner/damage/travelled state. | H |
| 72 | Pool overflow at max players produces frame spike. | M |
| 73 | Deleted projectile remains in active pool reference. | M |
| 74 | Map transition leaves bullets in old world. | M |
| 75 | Weapon swap while firing yields old weapon projectile. | M |
| 76 | Reload completes during death; ammo is duplicated/refunded. | H |
| 77 | Switch during reload then switch back; magazine memory mismatch. | H |
| 78 | Empty magazine autofire causes repeated reload RPCs. | M |
| 79 | Shotgun reload interrupted by death or weapon pickup. | M |
| 80 | Rocket self-damage applies twice across owner/host. | H |
| 81 | Sniper head multiplier yields unintended one-shot. | H |
| 82 | Shield and explosion apply inconsistent order of operations. | H |
| 83 | Health regeneration starts before final pellet resolves. | M |
| 84 | Jump buffer survives death/round reset. | M |
| 85 | Coyote timer survives landing on moving/bounce platform. | M |
| 86 | Jetpack held through empty fuel then refill bypasses release lock. | H |
| 87 | Fuel regenerates while paused/frozen/flag carrying unexpectedly. | M |
| 88 | Grapple activates outside map / through geometry. | H |
| 89 | Wall jump triggers repeatedly on one wall contact. | H |
| 90 | Jetpack line reduces drain below intended; hover indefinitely. | H |
| 91 | Low ceiling traps player during boosted jump. | M |
| 92 | Stuck recovery teleports through one-way geometry. | H |
| 93 | Spawn point passes static test but overlaps a moving hazard. | H |
| 94 | Spawn protection ends while player remains visibly invulnerable. | H |
| 95 | Repeated spawn picks same contested point. | H |
| 96 | Skyfall checkpoint invalid; fallback selects enemy-facing point. | M |
| 97 | CTF carrier death leaves flag/carrier state stale. | H |
| 98 | CTF sync array shorter/longer than flags; partial update persists. | H |
| 99 | Hazard collider toggles one frame later than sprite. | H |
| 100 | Touch focus cancellation leaves fire/jetpack logically held. | H |

For each case, add a deterministic seed, match replay/event log, network profile, and one assertion for the intended invariant. Prioritize all C/H rows before content polish.

## 9. 100 multiplayer exploit hypotheses

These describe abuse opportunities to verify in an authorized local test room; they are not instructions for attacking a public service. Risk reflects potential competitive impact.

| # | Abuse / prevention |
|---:|---|
| 1 | Regression: forge remote player creation → confirm host-only roster handlers reject it; add roster revision. |
| 2 | Regression: despawn arbitrary victim → confirm host auth; add roster epoch. |
| 3 | Regression: prune peers with fake roster → confirm host auth; add monotonic roster revision. |
| 4 | Regression: inject arbitrary pickup → confirm host creation, validation and entity cap. |
| 5 | Regression: delete pickup remotely → confirm host-only despawn; make claim atomic. |
| 6 | Regression: forge bullet stats → confirm host derives weapon stats from its table. |
| 7 | Regression: fire from arbitrary position → confirm muzzle origin/tolerance rejection. |
| 8 | Regression: set extreme projectile speed → confirm server-derived speed. |
| 9 | Regression: set malformed aim vector → confirm finite/unit checks. |
| 10 | Regression: claim another shooter’s owner ID → confirm sender/player binding. |
| 11 | Submit shot every packet → server cooldown token bucket. |
| 12 | Reuse shot IDs for repeat hits → unique monotonic shot IDs. |
| 13 | Inflate replicated ammo → server-owned ammo ledger. |
| 14 | Fire while reloading → server weapon state machine. |
| 15 | Fire weapon never collected → server inventory check. |
| 16 | Fire after death → life-state guard. |
| 17 | Spawn grenade without ammo → server decrements on accepted intent. |
| 18 | Spawn grenade at enemy → validated throw origin. |
| 19 | Set grenade velocity/aimed flag → server calculates throw. |
| 20 | Flood grenades for denial → per-player and match entity cap. |
| 21 | Teleport via snapshots → simulate client input on host. |
| 22 | Speed hack via huge velocity → acceleration envelope + collision. |
| 23 | Noclip via positions through walls → authoritative physics. |
| 24 | Infinite jetpack via fuel snapshot → server fuel resource. |
| 25 | Refill fuel by snapshot rollback → monotonic server resource. |
| 26 | Ignore low-fuel lockout → server movement state machine. |
| 27 | Fly across grapple line at abnormal speed → validate tether impulse. |
| 28 | Wall-jump macro at high rate → server contact/cooldown validation. |
| 29 | Exploit coyote/jump buffer for extra jumps → server jump count/state. |
| 30 | Reverse velocity instantly → acceleration/turn envelope. |
| 31 | Claim false health → server health only. |
| 32 | Claim false alive after death → server life transition. |
| 33 | Claim kill/death counters → compute outcomes server-side. |
| 34 | Claim invisibility/boost without pickup → server powerup inventory. |
| 35 | Spam `give_pickup` → host-only grant and eligibility checks. |
| 36 | Use shield through forbidden damage → centralized damage pipeline. |
| 37 | Apply knockback from forged hit → hit event generated by authority. |
| 38 | Damage arbitrary target via RPC → host validates projectile collision. |
| 39 | Kill via negative/overflow damage → bounded positive damage enum. |
| 40 | Duplicate explosion damage → event ID + per-target dedupe. |
| 41 | Increase explosion radius → server weapon constants only. |
| 42 | Ignore cover with forged explosion position → server LOS policy. |
| 43 | Rocket direct-plus-splash double dip → single damage event resolution. |
| 44 | Spawn/despawn barrel state to reveal/destroy cover → host-auth state. |
| 45 | Trigger mines remotely → host simulates contact. |
| 46 | Spawn Skyfall rocks at chosen lane → server-owned hazard scheduler. |
| 47 | Forge beacon/tornado visual for distraction → FX host-auth and rate limited. |
| 48 | Toggle barricades through RPC → host-auth revision only. |
| 49 | Modify CTF scores/flags → host-only validated transitions. |
| 50 | Teleport/drop flag via stale CTF packet → epoch + transition prerequisites. |
| 51 | Ping spam / false enemy location → team sender binding and rate cap. |
| 52 | Name spoofing impersonates player → server-assigned display name. |
| 53 | Oversized names crash UI → length/character allowlist. |
| 54 | Invalid weapon/map/team enum crashes code → validate enum ranges. |
| 55 | NaN positions poison physics → finite-number guard. |
| 56 | Huge arrays/dictionaries exhaust memory → schema and byte limits. |
| 57 | Reliable RPC flood starves game state → rate and byte budget. |
| 58 | UDP discovery room spoofing → do not trust discovery for identity; handshake host. |
| 59 | Fake room advertises malicious port → port range and safe connect UX. |
| 60 | Repeated discovery floods list → per-IP throttle and expiry dedupe. |
| 61 | Replay old spawn request → nonce/session/epoch validation. |
| 62 | Join with spoofed peer ID → transport identity only. |
| 63 | Spam joins before full state updates → atomic slots/reservations. |
| 64 | Join name/color exploit UI/rendering → sanitize and clamp cosmetics. |
| 65 | Request another player list to prune peers → sender-auth host only. |
| 66 | Force spawn camping via repeated spawn request → server spawn cooldown. |
| 67 | Abuse spawn protection by death-looping → anti-repeat spawn/damage policy. |
| 68 | Camp spawn beyond 150 px with sniper → LOS/danger spawn scoring. |
| 69 | Stand in spawn path during transition → safe point reservation. |
| 70 | Team preference stack creates imbalance → server team balancing. |
| 71 | Quit/rejoin to reset K/D or kill credit → persistent match identity/ledger. |
| 72 | Kill trade race duplicates scores → atomic victim death state. |
| 73 | Farm friend kills repeatedly → party/reciprocal farm detection, match rules. |
| 74 | AFK/idle rewards farming → activity and contribution checks. |
| 75 | Manipulate local stats/rewards → server-earned durable progression. |
| 76 | Change local save coins/level → never trust local reward values. |
| 77 | Clock change accelerates local timers → server time for competitive state. |
| 78 | Pause/freeze app to avoid timeout → bounded server timeout. |
| 79 | Lag switch around firefight → server RTT/loss history and disconnect policy. |
| 80 | Abuse latency for peek advantage → dedicated server + bounded rewind. |
| 81 | High-ping packet burst causes hit inconsistency → timestamp cap and rewind limit. |
| 82 | Replay delayed hit after cover → server hit-time validation. |
| 83 | Manipulate client timestamp to rewind too far → server receipt clock. |
| 84 | Spam corrections to cause rubberband → host-only sequenced corrections. |
| 85 | Drop snapshots to hide movement → authoritative input timeout. |
| 86 | Flood unreliable state channel → per-peer datagram budget. |
| 87 | Reorder spawn/death to revive → epoch and life sequence. |
| 88 | Replay prior-round reset → epoch monotonicity. |
| 89 | Forge end-screen winner → host-auth match result. |
| 90 | Trigger rematch RPC to disrupt → host-only lobby transition. |
| 91 | Fire through one-way platform seam → authoritative collision validation. |
| 92 | Pixel-camp in collision gaps → geometry overlap/edge fuzzing. |
| 93 | Reach outside map with grapple/jetpack → hard world bounds and recovery. |
| 94 | Hide in unreachable ledge → reachable-region validation and kill boundary. |
| 95 | Hover indefinitely on Skyfall jetpack line → server fuel drain floor. |
| 96 | Grenade bounce into out-of-bounds → world bounds and despawn. |
| 97 | Shoot through scenery due ray mask mismatch → shared collision masks and test map. |
| 98 | Use invisible pickup/hazard due asset mismatch → server telegraph and collider state. |
| 99 | Detect hidden players through client map data → server visibility policy if intended. |
| 100 | Exploit host authority by host cheating → dedicated server for ranked; disclose host advantage for casual LAN. |

## 10. Recommended implementation sequence

1. Close P0 trust holes and centralize RPC authorization. 2. Move movement, ammo, weapons, pickups, damage, score, hazards, and match transitions to authoritative host state. 3. Add bounded rewind and deterministic event IDs. 4. Add replayable test harnesses and network impairment testing. 5. Measure weapon/map outcomes and tune spawns/lanes. 6. Profile target mobile hardware, reduce allocation/FX churn, and validate touch on device. 7. Only then design account-backed matchmaking, ranked progression, rewards, and retention.

**Limitations:** no runtime sessions, packet fuzzing, device profiling, asset-by-asset visual inspection, or live user testing were performed for this report. Treat the bug/exploit catalogs as test plans, not confirmed incident counts. Re-run the audit after the authority boundary is redesigned.
