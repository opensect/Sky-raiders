class_name GamePickups
extends RefCounted


# QA-140 (v3.15): extracted from game.gd. This module owns the
# pickup network: spawning pickups over RPC, validating and
# instantiating remote spawns, and the late-joiner catch-up.
# The spawn POLICY (which spot, which kind, when) lives in
# PickupSpawnSchedule; the join-timeout UI lives in GameSpawn
# (it is a connection concern, not a pickup one). Every other
# field this module reads or writes lives on the owner and is
# reached through `g` (dependency injection).


var g # the owner (game.gd)
var spawn_director: PickupSpawnDirector # Centralized spawn validation and scheduling


func _init(owner) -> void:
	g = owner
	spawn_director = PickupSpawnDirector.new(owner)


func _spawn_initial_pickups() -> void:
	# 3 pickups present at match start (GAP-37: the map was empty
	# for the first 14 s), from distinct spots. Phase 4: a health
	# pack is always among them, so the new health pickup is visible
	# from the first seconds.
	if not g.multiplayer.is_server():
		return
	
	# Stagger timers to prevent synchronized spawns
	var spots: Array = g.MAPS[g.map_id]["pickups"]
	PickupSpawnDirector.stagger_initial_timers(g._pickup_spot_timers, spots.size(), PickupSpawnSchedule.RESPAWN_SECONDS)
	
	# [spot, kind]: SMG on the left, SNIPER pinned to the centre
	# spot (index 3), Health on the right.
	for pair in PickupSpawnSchedule.INITIAL_SPAWNS:
		_spawn_pickup_at(int(pair[0]), int(pair[1]))
	g._centre_kind_next = 4 # the next centre weapon is the Rocket


func _spawn_pickup_at(spot_idx: int, kind: int) -> void:
	var spots: Array = g.MAPS[g.map_id]["pickups"]
	
	# Request spawn approval from director
	if not spawn_director.request_normal_spawn(spot_idx, kind):
		# Spawn was deferred - director will retry later
		return
	
	# Approved - execute spawn
	var pos: Vector2 = spots[spot_idx % spots.size()]
	var pname := "pickup_" + str(Time.get_ticks_msec()) + "_" + str(spot_idx)
	g._test_weapon_spawns += 1
	spawn_pickup(pos, kind, spot_idx, pname)


# Single place that sends a pickup spawn over the network (SOLID:
# four call sites used to issue g.rpc("spawn_pickup_remote", ...)
# directly, each hand-rolling its pickup name). Callers decide
# WHAT, WHERE and the pickup's NAME; this decides HOW it is sent.
func spawn_pickup(pos: Vector2, kind: int, spot_idx: int, pname: String) -> void:
	g.rpc("spawn_pickup_remote", pos, pname, kind, spot_idx)


# Late-joiner catch-up for pickups (same pattern as
# _send_all_players_to): pickups are sent by one-shot RPC at
# spawn time only, so a player who joins a running match would
# otherwise see an empty map. Re-send every pickup currently
# on the ground — weapon pickups and Skyfall power-ups alike,
# since both live in pickups_node and spawn through
# spawn_pickup_remote. Idempotent on receipt: spawn_pickup_remote
# drops a name that already exists.
func _send_all_pickups_to(peer_id: int) -> void:
	if g.replsim_test._repl_sim_test:
		# Test hook: record what WOULD be sent — offline there are no
		# real peers, so the guard below would skip the RPCs. The sim
		# delivers the recorded payloads to the shadow client by hand.
		for child in g.pickups_node.get_children():
			g.replsim_test._repl_sim_sent.append({"kind": "spawn_pickup_remote", "to": peer_id, "data": {"pos": child.position, "pname": String(child.name), "kind": int(child.get("kind")), "spot": int(child.get("spot_index"))}})
		return
	if not g.multiplayer.get_peers().has(peer_id):
		return
	for child in g.pickups_node.get_children():
		g.rpc_id(peer_id, "spawn_pickup_remote", child.position, String(child.name), int(child.get("kind")), int(child.get("spot_index")))


# QA-143: spawn a weapon pickup a player dropped when picking up
# a new gun with full slots (reference removePrimaryWeapon 0x8eade4).
# Host-only (the caller checks). spot_idx -1: no spot owns it, so
# no per-spot timer restarts when it is taken or expires.
func spawn_dropped_pickup(pos: Vector2, kind: int, fallback_pos: Vector2 = Vector2.INF) -> void:
	if not g.multiplayer.is_server():
		return
	
	# Request validated position from director
	var validated_pos := spawn_director.request_dropped_weapon_spawn(pos, kind, fallback_pos)
	
	if validated_pos == Vector2.INF:
		# No valid position found - skip this drop
		return
	
	# Execute spawn at validated position
	var pname := "drop_" + str(Time.get_ticks_msec()) + "_" + str(kind) + "_" + str(randi())
	spawn_pickup(validated_pos, kind, -1, pname)


func _clear_drop_pos(pos: Vector2, fallback_pos: Vector2) -> Vector2:
	if fallback_pos == Vector2.INF:
		fallback_pos = pos
	var to_player := fallback_pos - pos
	var dist := to_player.length()
	if dist > 0.01:
		to_player /= dist
		var steps := int(ceil(dist / 10.0))
		for i in range(steps + 1):
			var cand := pos + to_player * (10.0 * float(i))
			if g.game_spawn.spawn_points.is_point_clear(cand, 12.0):
				return cand
	if g.game_spawn.spawn_points.is_point_clear(fallback_pos, 12.0):
		return fallback_pos
	# No usable fallback (direct call with no player context): search
	# outward rings around the requested point for the nearest clear
	# spot, so a drop never lands inside solid geometry.
	for radius in [20.0, 40.0, 60.0, 80.0, 110.0, 160.0, 240.0]:
		for a in range(8):
			var ang := TAU * float(a) / 8.0
			var cand2: Vector2 = pos + Vector2(cos(ang), sin(ang)) * radius
			if g.game_spawn.spawn_points.is_point_clear(cand2, 12.0):
				return cand2
	return pos


func on_pickup_gone(spot_idx: int, grabbed: bool = true) -> void:
	# A pickup was collected or despawned: restart its per-spot
	# 14 s timer (GAP-37). Only the server tracks this.
	# QA-112: power-up spots (100+) restart the 30 s power-up
	# timer instead — they must stay rarer than weapons.
	# `grabbed` splits the two cases: on a GRAB, every other EMPTY
	# spot's timer restarts too, so the next respawn anywhere is a
	# full cooldown after the grab (a timer that sat at ~0 while
	# the cap was full would otherwise pop in instantly — measured
	# 0.1 s on Skyfall). On an EXPIRY, only the expired spot's
	# timer restarts: an expiry elsewhere must not push every other
	# spot's respawn back, or pickups took far too long to return.
	if spot_idx >= 200:
		# QA-114: comeback bonus (200+team) — the next bonus comes
		# 25 s after this one is collected, via the comeback timer.
		g._sf_comeback_pu_timer = 25.0
		return
	if spot_idx >= 100:
		g._sf_pickup_timers[spot_idx - 100] = g.SF_POWERUP_COOLDOWN
		if grabbed:
			var pu_spots: Array = g.MAPS[g.map_id].get("powerup_spots", g.MAPS[g.map_id].get("skyfall_pickups", []))
			var active_pu := {}
			for child in g.pickups_node.get_children():
				var si := int(child.get("spot_index"))
				if si >= 100 and si < 200:
					active_pu[si - 100] = true
			for i in pu_spots.size():
				if not active_pu.has(i):
					g._sf_pickup_timers[i] = g.SF_POWERUP_COOLDOWN
		return
	g._pickup_spot_timers[spot_idx] = PickupSpawnSchedule.RESPAWN_SECONDS
	# GAP-37 fix: empty spots' timers tick down from match start
	# while the 3-cap is full and go deeply negative, so the next
	# respawn after a grab was instant instead of 14 s later. A
	# slot just freed by a grab, so reset every other EMPTY spot's
	# timer too — the next pickup anywhere must wait the full 14 s.
	# Active spots are untouched (their timers restart when they
	# are taken). On expiry, only the expired spot restarts (above).
	if grabbed:
		var counted := PickupSpawnSchedule.count_active(g.pickups_node.get_children())
		var spots: Array = g.MAPS[g.map_id]["pickups"]
		PickupSpawnSchedule.reset_empty_spot_timers(g._pickup_spot_timers, counted["spots"], spots.size())


func _update_pickup_spawn(delta: float) -> void:
	if not g.multiplayer.is_server() or g.match_over:
		return
	
	# Process pending spawns from the director
	spawn_director.process_pending_spawns(delta)
	
	if not g._initial_pickups_done:
		g._initial_pickups_done = true
		_spawn_initial_pickups()
	# Per-spot timers (GAP-37): each spot respawns after its
	# pickup was collected/despawned; total active never exceeds the cap.
	# Kinds 1-6 share the three-pickup cap; Skyfall power-ups
	# (kind 8+) have a separate cap and cooldown.
	var spots: Array = g.MAPS[g.map_id]["pickups"]
	var counted := PickupSpawnSchedule.count_active(g.pickups_node.get_children())
	var decided: Array = PickupSpawnSchedule.tick(delta, g._pickup_spot_timers, counted["spots"], int(counted["normal"]), spots.size(), g._centre_kind_next)
	g._centre_kind_next = int(decided[1])
	for pair in decided[0]:
		_spawn_pickup_at(int(pair[0]), int(pair[1]))


func spawn_pickup_remote(pos: Vector2, pname: String, kind: int, spot_idx: int = -1) -> void:
	var sender: int = g.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if not is_finite(pos.x) or not is_finite(pos.y) or pos.length() > 50000.0:
		return
	if pname.is_empty() or pname.length() > 64 or kind not in PickupKinds.VALID_KINDS:
		return
	if g.pickups_node.get_child_count() >= 64:
		return
	if g.pickups_node.has_node(pname):
		return
	var p = g.PICKUP_SCENE.instantiate()
	p.name = pname
	p.position = pos
	p.kind = kind
	p.spot_index = spot_idx
	g.pickups_node.add_child(p)
