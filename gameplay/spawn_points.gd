class_name SpawnPoints
extends RefCounted


# Spawn-point geometry (SOLID: GameSpawn mixed these pure
# geometry queries with player-spawn orchestration, peer
# membership and the version handshake). Pure queries over the
# map and the physics world; the game node is injected the same
# way GameSpawn gets it. GameSpawn keeps one-line delegates with
# the same names, so game.gd and player.gd callers do not change.


var g # the owner (game.gd)


func _init(owner) -> void:
	g = owner


func get_spawn_point(player_index: int) -> Vector2:
	var spawns: Array = g.MAPS[g.map_id]["spawns"]
	return spawns[(player_index - 1) % spawns.size()]


func is_spawn_valid(pos: Vector2, exclude_peer: int) -> bool:
	# Validated spawn (GAP-45, spec §17.7): inside the map, not
	# overlapping solid geometry, and >150 px from any live enemy.
	if pos.x < 40.0 or pos.y < 40.0 or pos.x > g.map_size.x - 40.0 or pos.y > g.map_size.y - 40.0:
		return false
	for child in g.players_node.get_children():
		if child.peer_id == exclude_peer or not child.alive:
			continue
		if child.global_position.distance_to(pos) < PhysicsConfig.SPAWN_ENEMY_CLEARANCE:
			return false
	var cap := CapsuleShape2D.new()
	cap.radius = 20.0 # QA-071b: 1.20x player capsule (was 17)
	cap.height = 62.0 # QA-071b: 1.20x player capsule (was 52)
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = cap
	q.transform = Transform2D(0.0, pos)
	q.collision_mask = 1
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var space = g.get_world_2d().direct_space_state
	return space.intersect_shape(q, 1).is_empty()


func get_valid_spawn_point(player_index: int, exclude_peer: int, avoid_pos: Vector2 = Vector2.INF) -> Vector2:
	# Try the player's own spawn first, then every other spawn in
	# order; if none is valid, return INF and the caller retries
	# (0.5 s) instead of teleporting into a wall or a camper.
	# Phase 5 (TDM): spawns[0:6] are the left half (team 0) and
	# spawns[6:12] the right half (team 1) — a team tries its own
	# half first, then the other half, so teams never spawn
	# interleaved. FFA keeps the old round-robin order.
	# QA-063: avoid_pos (a stuck player's current spot) — a
	# recovery must never drop the player back into the same trap.
	# First pass skips spawns within 150 px of avoid_pos; if that
	# leaves nothing, fall back to the old behaviour.
	var spawns: Array = g.MAPS[g.map_id]["spawns"]
	var n := spawns.size()
	var start := (player_index - 1) % n
	var order: Array = []
	# QA-112 (v3.9): CTF respawns at the team's highest checkpoint
	# (L1 base / L3 tunnel / L5 top / L7 arena), so a dead carrier
	# does not climb the whole tower again. The checkpoint is tried
	# first; if it is not valid (enemy camping it), the normal
	# team-half order below runs instead.
	if g.game_mode == 4:
		var node = g.players_node.get_node_or_null(str(exclude_peer))
		var team := (player_index - 1) % 2
		if node != null and int(node.team) in [0, 1]:
			team = int(node.team)
		var cps: Array = g.MAPS[g.map_id].get("checkpoints", [])
		var lvl = int(g._ctf_checkpoints.get(team, 0))
		if lvl > 0 and lvl < cps.size():
			var cp: Vector2 = (cps[lvl] as Array)[team]
			if (avoid_pos == Vector2.INF or cp.distance_to(avoid_pos) >= 150.0) and is_spawn_valid(cp, exclude_peer):
				return cp
	if g.game_mode == 1 or g.game_mode == 4:
		# QA-078: use the player's REAL team, not index parity —
		# a lobby team pick can put a player on the other half
		# from what their spawn index would suggest. Fall back to
		# parity only when the node is not there yet (first spawn).
		var team := (player_index - 1) % 2
		var node = g.players_node.get_node_or_null(str(exclude_peer))
		if node != null and int(node.team) in [0, 1]:
			team = int(node.team)
		var half_start := team * 6
		for k in 6:
			order.append(half_start + ((start - half_start + k) % 6))
		for k in 6:
			order.append((1 - team) * 6 + k)
	else:
		for k in n:
			order.append((start + k) % n)
	for idx in order:
		var cand: Vector2 = spawns[int(idx)]
		if avoid_pos != Vector2.INF and cand.distance_to(avoid_pos) < 150.0:
			continue
		if is_spawn_valid(cand, exclude_peer):
			return cand
	if avoid_pos != Vector2.INF:
		for idx in order:
			var cand2: Vector2 = spawns[int(idx)]
			if is_spawn_valid(cand2, exclude_peer):
				return cand2
	return Vector2.INF


func is_point_clear(pos: Vector2, radius: float) -> bool:
	# Circle query on the solid layer: is this point (with the given
	# clearance) free of platforms, walls and solid decor? Used for
	# dropped-weapon placement — a pickup must never spawn inside
	# solid geometry. (is_spawn_valid is too strict here: it tests a
	# full player capsule, which does not fit where a floating pickup
	# legitimately sits 30 px above a platform.)
	var c := CircleShape2D.new()
	c.radius = radius
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = c
	q.transform = Transform2D(0.0, pos)
	q.collision_mask = 1
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var space = g.get_world_2d().direct_space_state
	return space.intersect_shape(q, 1).is_empty()


func is_on_ice(pos: Vector2) -> bool:
	# Ice zone (GAP-51, spec §18.A): the old ice map only — that
	# map is deleted in v3.7 (QA-095), so no map has ice any more.
	# Kept as a query (player.gd calls it) that always answers
	# false; the friction/accel constants in physics_config.gd
	# stay for reference. Do NOT re-add a map-id check here.
	return false


func has_line_of_sight(from: Vector2, to: Vector2) -> bool:
	# Explosion wall obstruction (GAP-12, spec §10): a solid body
	# between the blast and the player blocks the damage/knockback.
	var space = g.get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return true
	var hit_pos: Vector2 = hit["position"]
	return hit_pos.distance_to(from) >= from.distance_to(to) - 10.0
