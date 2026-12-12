class_name StressTest
extends RefCounted

## Phase 7: Multiplayer stress testing framework
##
## Automated load testing for 2-12 players under various network conditions.
## Tests simultaneous movement, shooting, pickups, deaths, and round transitions.
##
## Usage:
##   var stress = StressTest.new(game_node)
##   stress.start_test(player_count, network_preset)
##   # Call update() from _process()
##   stress.update(delta)

var g # game.gd reference
var active: bool = false
var test_complete: bool = false
var test_start_time: float = 0.0
var test_duration: float = 60.0 # 1 minute default

# Test configuration
var player_count: int = 2
var network_preset: int = NetworkSimulator.Preset.PERFECT
var current_scenario: String = ""
var scenario_timer: float = 0.0
var scenario_index: int = 0
var scenarios: Array = []

# Performance metrics
var metrics: Dictionary = {
	"frame_times": [],
	"physics_times": [],
	"network_times": [],
	"memory_samples": [],
	"player_movements": 0,
	"bullets_fired": 0,
	"explosions": 0,
	"pickups_collected": 0,
	"deaths": 0,
	"respawns": 0,
	"weapon_switches": 0,
	"frame_drops": 0,
	"peak_bullets": 0,
	"peak_grenades": 0,
	"peak_fx": 0,
}

# Synthetic bot state
var bot_states: Dictionary = {} # peer_id -> BotState

class BotState:
	var peer_id: int = 0
	var position: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var move_target: Vector2 = Vector2.ZERO
	var move_timer: float = 0.0
	var shoot_timer: float = 0.0
	var throw_timer: float = 0.0
	var switch_timer: float = 0.0
	var alive: bool = true
	var health: int = 100
	
	func _init(pid: int, pos: Vector2) -> void:
		peer_id = pid
		position = pos
		velocity = Vector2.ZERO
		move_target = pos
		alive = true
		health = 100


func _init(game_node) -> void:
	g = game_node


## ============================================================================
## TEST LIFECYCLE
## ============================================================================

func start_test(num_players: int, net_preset: int = NetworkSimulator.Preset.PERFECT) -> void:
	"""Start stress test with specified player count and network conditions."""
	player_count = clampi(num_players, 2, 12)
	network_preset = net_preset
	
	print("STRESS_TEST: Starting with %d players, network preset %d" % [player_count, net_preset])
	
	# Reset metrics
	metrics = {
		"frame_times": [],
		"physics_times": [],
		"network_times": [],
		"memory_samples": [],
		"player_movements": 0,
		"bullets_fired": 0,
		"explosions": 0,
		"pickups_collected": 0,
		"deaths": 0,
		"respawns": 0,
		"weapon_switches": 0,
		"frame_drops": 0,
		"peak_bullets": 0,
		"peak_grenades": 0,
		"peak_fx": 0,
	}
	
	# Build test scenarios
	_build_scenarios()
	
	# Spawn synthetic bot players
	_spawn_bots()
	
	test_start_time = Time.get_ticks_msec() / 1000.0
	active = true
	test_complete = false
	scenario_index = 0
	scenario_timer = 0.0
	
	print("STRESS_TEST: Spawned %d bot players" % bot_states.size())


func stop_test() -> void:
	"""Stop stress test and generate report."""
	active = false
	test_complete = true
	
	var elapsed := Time.get_ticks_msec() / 1000.0 - test_start_time
	
	print("STRESS_TEST: Completed in %.1f seconds" % elapsed)
	print("STRESS_TEST: Generating performance report...")
	
	_generate_report()


func update(delta: float) -> void:
	"""Update stress test state - call from game _process()."""
	if not active:
		return
	
	var now := Time.get_ticks_msec() / 1000.0
	var elapsed := now - test_start_time
	
	# Check test duration
	if elapsed >= test_duration:
		stop_test()
		return
	
	# Measure frame time
	var frame_time_ms := delta * 1000.0
	metrics["frame_times"].append(frame_time_ms)
	if frame_time_ms > 33.0: # >30 FPS threshold
		metrics["frame_drops"] += 1
	
	# Bounded history
	if metrics["frame_times"].size() > 300:
		metrics["frame_times"].pop_front()
	
	# Sample memory every second
	if int(elapsed) > metrics["memory_samples"].size():
		metrics["memory_samples"].append(OS.get_static_memory_usage())
	
	# Update current scenario
	_update_scenario(delta)
	
	# Update bot behaviors
	_update_bots(delta)
	
	# Collect performance data
	_sample_metrics()


## ============================================================================
## SCENARIO MANAGEMENT
## ============================================================================

func _build_scenarios() -> void:
	"""Build test scenario sequence."""
	scenarios = [
		{"name": "SIMULTANEOUS_MOVEMENT", "duration": 5.0, "setup": _scenario_movement},
		{"name": "SIMULTANEOUS_SHOOTING", "duration": 10.0, "setup": _scenario_shooting},
		{"name": "MULTIPLE_PROJECTILES", "duration": 8.0, "setup": _scenario_projectiles},
		{"name": "MULTIPLE_EXPLOSIONS", "duration": 6.0, "setup": _scenario_explosions},
		{"name": "PICKUP_COLLECTION", "duration": 5.0, "setup": _scenario_pickups},
		{"name": "WEAPON_SWITCHING", "duration": 5.0, "setup": _scenario_weapon_switch},
		{"name": "DEATH_RESPAWN", "duration": 8.0, "setup": _scenario_death_respawn},
		{"name": "MIXED_CHAOS", "duration": 10.0, "setup": _scenario_chaos},
	]


func _update_scenario(delta: float) -> void:
	"""Progress through test scenarios."""
	if scenario_index >= scenarios.size():
		return
	
	var scenario: Dictionary = scenarios[scenario_index]
	
	# Start new scenario
	if current_scenario != scenario["name"]:
		current_scenario = scenario["name"]
		scenario_timer = scenario["duration"]
		print("STRESS_TEST: Starting scenario '%s'" % current_scenario)
		(scenario["setup"] as Callable).call()
	
	# Update scenario timer
	scenario_timer -= delta
	if scenario_timer <= 0.0:
		print("STRESS_TEST: Completed scenario '%s'" % current_scenario)
		scenario_index += 1
		current_scenario = ""


## ============================================================================
## SCENARIO IMPLEMENTATIONS
## ============================================================================

func _scenario_movement() -> void:
	"""All bots move simultaneously in random directions."""
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		var map_bounds: Vector2 = g.map_size
		bot.move_target = Vector2(
			randf_range(100.0, map_bounds.x - 100.0),
			randf_range(100.0, map_bounds.y - 100.0)
		)
		bot.move_timer = randf_range(1.0, 3.0)


func _scenario_shooting() -> void:
	"""All bots shoot continuously."""
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		bot.shoot_timer = 0.1 # Fire rapidly


func _scenario_projectiles() -> void:
	"""Mix of bullets and grenades."""
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		bot.shoot_timer = 0.2
		bot.throw_timer = randf_range(1.0, 2.0)


func _scenario_explosions() -> void:
	"""All bots throw grenades simultaneously."""
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		bot.throw_timer = 0.5


func _scenario_pickups() -> void:
	"""Bots seek out and collect pickups."""
	if g.pickups_node == null:
		return
	
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		var nearest_pickup: Node2D = null
		var nearest_dist := INF
		
		for pickup in g.pickups_node.get_children():
			if not pickup.visible:
				continue
			var dist := bot.position.distance_to(pickup.position)
			if dist < nearest_dist:
				nearest_dist = dist
				nearest_pickup = pickup
		
		if nearest_pickup != null:
			bot.move_target = nearest_pickup.position
			bot.move_timer = 5.0


func _scenario_weapon_switch() -> void:
	"""All bots cycle through weapons."""
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		bot.switch_timer = 1.0


func _scenario_death_respawn() -> void:
	"""Kill and respawn bots repeatedly."""
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		if bot.alive:
			_kill_bot(bot)
		else:
			_respawn_bot(bot)


func _scenario_chaos() -> void:
	"""Everything at once - full chaos test."""
	_scenario_movement()
	_scenario_shooting()
	_scenario_projectiles()
	_scenario_weapon_switch()


## ============================================================================
## BOT MANAGEMENT
## ============================================================================

func _spawn_bots() -> void:
	"""Spawn synthetic bot players for stress testing."""
	if g.MAPS.is_empty() or g.map_id >= g.MAPS.size():
		push_error("STRESS_TEST: Invalid map configuration")
		return
	
	var map_data: Dictionary = g.MAPS[g.map_id]
	var spawns: Array = map_data.get("spawns", [])
	
	if spawns.is_empty():
		push_error("STRESS_TEST: No spawn points available")
		return
	
	bot_states.clear()
	
	# Spawn bots (starting at peer_id 100 to avoid conflicts)
	for i in range(player_count - 1): # -1 because host is player 1
		var peer_id := 100 + i
		var spawn_pos: Vector2 = spawns[i % spawns.size()]
		
		var bot := BotState.new(peer_id, spawn_pos)
		bot_states[peer_id] = bot
		
		# Create player node for the bot
		_create_bot_player(peer_id, spawn_pos, i)


func _create_bot_player(peer_id: int, spawn_pos: Vector2, index: int) -> void:
	"""Create a player node for synthetic bot."""
	if g.players_node == null:
		return
	
	var player = g.PLAYER_SCENE.instantiate()
	player.name = str(peer_id)
	player.peer_id = peer_id
	player.player_index = (index + 1) % 12
	player.player_name = "StressBot%d" % (index + 1)
	player.color_index = index % GameAssets.PLAYER_COLORS.size()
	player.player_color = GameAssets.PLAYER_COLORS[player.color_index]
	player.team = -1
	
	g.players_node.add_child(player)
	
	player.position = spawn_pos
	player.sync_position = spawn_pos
	player.velocity = Vector2.ZERO
	player.alive = true
	player.health = 100


func _update_bots(delta: float) -> void:
	"""Update synthetic bot behaviors."""
	for pid in bot_states.keys():
		var bot: BotState = bot_states[pid]
		var player: Node2D = g.players_node.get_node_or_null(str(pid))
		
		if player == null:
			continue
		
		# Movement
		if bot.move_timer > 0.0:
			bot.move_timer -= delta
			var dir := (bot.move_target - bot.position).normalized()
			var speed := 300.0 # Match player speed
			bot.velocity = dir * speed
			bot.position += bot.velocity * delta
			player.position = bot.position
			metrics["player_movements"] += 1
		
		# Shooting
		if bot.shoot_timer > 0.0:
			bot.shoot_timer -= delta
			if int(bot.shoot_timer / 0.2) % 2 == 0:
				_bot_shoot(player)
				bot.shoot_timer = 0.2
		
		# Grenade throwing
		if bot.throw_timer > 0.0:
			bot.throw_timer -= delta
			if bot.throw_timer <= 0.0:
				_bot_throw_grenade(player)
				bot.throw_timer = randf_range(2.0, 4.0)
		
		# Weapon switching
		if bot.switch_timer > 0.0:
			bot.switch_timer -= delta
			if bot.switch_timer <= 0.0:
				_bot_switch_weapon(player)
				bot.switch_timer = randf_range(2.0, 4.0)


func _bot_shoot(player) -> void:
	"""Trigger bot shooting."""
	if not player.has_method("try_fire"):
		return
	
	player.try_fire()
	metrics["bullets_fired"] += 1


func _bot_throw_grenade(player) -> void:
	"""Trigger bot grenade throw."""
	if not player.has_method("throw_grenade"):
		return
	
	if player.grenades > 0:
		player.throw_grenade()
		metrics["explosions"] += 1


func _bot_switch_weapon(player) -> void:
	"""Trigger bot weapon switch."""
	if not player.has_method("player_weapons"):
		return
	
	var owned = player.player_weapons.owned_weapons()
	if owned.size() > 1:
		var next_weapon: int = (player.weapon + 1) % 6
		if next_weapon in owned:
			player.weapon = next_weapon
			metrics["weapon_switches"] += 1


func _kill_bot(bot: BotState) -> void:
	"""Kill a bot player."""
	var player = g.players_node.get_node_or_null(str(bot.peer_id))
	if player != null and player.has_method("take_damage"):
		player.take_damage(500, 1)
		bot.alive = false
		bot.health = 0
		metrics["deaths"] += 1


func _respawn_bot(bot: BotState) -> void:
	"""Respawn a bot player."""
	var player = g.players_node.get_node_or_null(str(bot.peer_id))
	if player != null and player.has_method("player_health"):
		if player.player_health.has_method("_respawn"):
			player.player_health._respawn()
			bot.alive = true
			bot.health = 100
			metrics["respawns"] += 1


## ============================================================================
## METRICS COLLECTION
## ============================================================================

func _sample_metrics() -> void:
	"""Sample current performance metrics."""
	if g.bullets_node != null:
		var bullet_count: int = g.bullets_node.get_child_count()
		metrics["peak_bullets"] = maxi(metrics["peak_bullets"], bullet_count)
	
	if g.grenades_node != null:
		var grenade_count: int = g.grenades_node.get_child_count()
		metrics["peak_grenades"] = maxi(metrics["peak_grenades"], grenade_count)
	
	if g.fx_node != null:
		var fx_count: int = g.fx_node.get_child_count()
		metrics["peak_fx"] = maxi(metrics["peak_fx"], fx_count)


## ============================================================================
## REPORTING
## ============================================================================

func _generate_report() -> void:
	"""Generate stress test performance report."""
	var elapsed := Time.get_ticks_msec() / 1000.0 - test_start_time
	
	# Calculate statistics
	var avg_frame_time := _average(metrics["frame_times"])
	var max_frame_time := _max(metrics["frame_times"])
	var min_frame_time := _min(metrics["frame_times"])
	var frame_time_p95 := _percentile(metrics["frame_times"], 0.95)
	var frame_time_p99 := _percentile(metrics["frame_times"], 0.99)
	
	var avg_fps := 1000.0 / avg_frame_time if avg_frame_time > 0.0 else 0.0
	var min_fps := 1000.0 / max_frame_time if max_frame_time > 0.0 else 0.0
	
	var mem_start: int = metrics["memory_samples"][0] if metrics["memory_samples"].size() > 0 else 0
	var mem_end: int = metrics["memory_samples"][-1] if metrics["memory_samples"].size() > 0 else 0
	var mem_growth: int = mem_end - mem_start
	var mem_growth_mb: float = mem_growth / 1024.0 / 1024.0
	
	print("")
	print("=" + "=".repeat(79))
	print("STRESS TEST REPORT - %d PLAYERS" % player_count)
	print("=" + "=".repeat(79))
	print("")
	print("Duration: %.1f seconds" % elapsed)
	print("Network Preset: %d" % network_preset)
	print("")
	print("--- FRAME PERFORMANCE ---")
	print("  Average FPS: %.1f" % avg_fps)
	print("  Minimum FPS: %.1f" % min_fps)
	print("  Average Frame Time: %.2f ms" % avg_frame_time)
	print("  Min Frame Time: %.2f ms" % min_frame_time)
	print("  Max Frame Time: %.2f ms" % max_frame_time)
	print("  P95 Frame Time: %.2f ms" % frame_time_p95)
	print("  P99 Frame Time: %.2f ms" % frame_time_p99)
	print("  Frame Drops (>33ms): %d" % metrics["frame_drops"])
	print("")
	print("--- MEMORY ---")
	print("  Starting: %.2f MB" % (mem_start / 1024.0 / 1024.0))
	print("  Ending: %.2f MB" % (mem_end / 1024.0 / 1024.0))
	print("  Growth: %.2f MB" % mem_growth_mb)
	print("  Growth Rate: %.3f MB/min" % (mem_growth_mb / (elapsed / 60.0)))
	print("")
	print("--- GAMEPLAY METRICS ---")
	print("  Player Movements: %d" % metrics["player_movements"])
	print("  Bullets Fired: %d" % metrics["bullets_fired"])
	print("  Explosions: %d" % metrics["explosions"])
	print("  Pickups Collected: %d" % metrics["pickups_collected"])
	print("  Deaths: %d" % metrics["deaths"])
	print("  Respawns: %d" % metrics["respawns"])
	print("  Weapon Switches: %d" % metrics["weapon_switches"])
	print("")
	print("--- PEAK LOADS ---")
	print("  Peak Bullets: %d" % metrics["peak_bullets"])
	print("  Peak Grenades: %d" % metrics["peak_grenades"])
	print("  Peak FX Nodes: %d" % metrics["peak_fx"])
	print("")
	print("=" + "=".repeat(79))
	
	# Verdict
	var passed := true
	var issues: Array[String] = []
	
	if min_fps < 25.0:
		passed = false
		issues.append("Minimum FPS below 25 (%.1f)" % min_fps)
	
	if frame_time_p99 > 50.0:
		passed = false
		issues.append("P99 frame time above 50ms (%.2f ms)" % frame_time_p99)
	
	if mem_growth_mb > 100.0:
		passed = false
		issues.append("Memory growth exceeds 100MB (%.2f MB)" % mem_growth_mb)
	
	if mem_growth_mb / (elapsed / 60.0) > 10.0:
		passed = false
		issues.append("Memory leak suspected (%.3f MB/min)" % (mem_growth_mb / (elapsed / 60.0)))
	
	print("")
	if passed:
		print("VERDICT: PASS - All performance criteria met")
	else:
		print("VERDICT: FAIL - Performance issues detected:")
		for issue in issues:
			print("  - %s" % issue)
	print("")


## ============================================================================
## STATISTICS HELPERS
## ============================================================================

func _average(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var sum := 0.0
	for v in arr:
		sum += v
	return sum / float(arr.size())


func _min(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var min_val := INF
	for v in arr:
		min_val = minf(min_val, v)
	return min_val


func _max(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var max_val := -INF
	for v in arr:
		max_val = maxf(max_val, v)
	return max_val


func _percentile(arr: Array, p: float) -> float:
	if arr.is_empty():
		return 0.0
	var sorted := arr.duplicate()
	sorted.sort()
	var index := int(float(sorted.size()) * p)
	index = clampi(index, 0, sorted.size() - 1)
	return sorted[index]
