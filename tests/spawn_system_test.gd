extends Node


## SPAWN SYSTEM AUTOMATED TESTS
## 
## Tests the centralized pickup spawn director and scheduling system
## 
## Usage:
##   1. From command line: godot --headless --script res://tests/spawn_system_test.gd
##   2. From game: var test = load("res://tests/spawn_system_test.gd").new(); add_child(test)
##   3. As part of test suite: Include in net_test.gd or features_test.gd


var g # game instance
var director: PickupSpawnDirector
var test_results: Array = []
var current_test: String = ""
var _standalone_mode: bool = false


func _ready() -> void:
	var separator := "=" 
	var line := ""
	for i in range(80):
		line += separator
	
	print("\n" + line)
	print("SPAWN SYSTEM AUTOMATED TESTS")
	print(line + "\n")
	
	# Check if running standalone or in-game
	g = get_tree().get_first_node_in_group("game")
	if g == null:
		print("⚠ No game instance found - running in standalone mode")
		print("⚠ Creating minimal test environment...\n")
		_standalone_mode = true
		await _setup_standalone_environment()
	else:
		print("✓ Game instance found - running in-game tests\n")
		_standalone_mode = false
	
	if g == null or g.game_pickups == null:
		print("❌ ERROR: Could not initialize test environment")
		if _standalone_mode:
			get_tree().quit(1)
		return
	
	director = g.game_pickups.spawn_director
	
	await _run_all_tests()
	
	_print_results()
	
	# Exit with appropriate code (only in standalone mode)
	var failed := test_results.filter(func(r): return not r.passed).size()
	if failed > 0:
		print("\n❌ TESTS FAILED: %d/%d" % [failed, test_results.size()])
		if _standalone_mode:
			get_tree().quit(1)
	else:
		print("\n✅ ALL TESTS PASSED: %d/%d" % [test_results.size(), test_results.size()])
		if _standalone_mode:
			get_tree().quit(0)


## Setup minimal environment for standalone testing
func _setup_standalone_environment() -> void:
	# This would need to instantiate a minimal game scene
	# For now, we'll skip this as it requires the full game scene
	# Tests should be run from within the game
	pass


func _run_all_tests() -> void:
	print("Starting test execution...\n")
	
	await _test_director_initialization()
	await _test_multiple_timers_no_burst()
	await _test_same_position_rejection()
	await _test_weapon_repetition_prevention()
	await _test_weapon_powerup_separation()
	await _test_dropped_weapon_positioning()
	await _test_full_capacity_blocking()
	await _test_map_validation()
	await _test_timer_staggering()
	await _test_pending_spawn_queue()
	await _test_position_reservation()
	await _test_global_cooldown_enforcement()
	await _test_alternative_position_search()
	await _test_weapon_weight_distribution()
	
	print("\nTest execution complete.\n")


func _test_director_initialization() -> void:
	current_test = "Director Initialization"
	
	_assert(director != null, "Director instance exists")
	_assert(g.game_pickups != null, "GamePickups exists")
	_assert(g.game_pickups.spawn_director == director, "Director properly linked")
	
	# Check initial state
	var stats := director.get_stats()
	_assert(stats.has("pending_normal_spawns"), "Stats include pending_normal_spawns")
	_assert(stats.has("pending_powerup_spawns"), "Stats include pending_powerup_spawns")
	_assert(stats.has("reserved_positions"), "Stats include reserved_positions")
	_assert(stats.has("recent_weapons"), "Stats include recent_weapons")
	
	print("  Director stats: %s" % str(stats))


func _test_multiple_timers_no_burst() -> void:
	current_test = "Multiple Timers - No Burst"
	
	# Clean up any existing pickups
	_cleanup_test_pickups()
	
	# Set up multiple expired timers
	g._pickup_spot_timers.clear()
	var spots: Array = g.MAPS[g.map_id]["pickups"]
	var spot_count := mini(spots.size(), 6)
	
	for i in spot_count:
		g._pickup_spot_timers[i] = 0.0 # All expired
	
	# Track spawns over multiple ticks
	var spawns_per_frame: Array = []
	var total_spawns := 0
	
	# Run 20 ticks to allow multiple spawns
	for frame in range(20):
		var active_spots := {}
		var normal_active := 0
		for child in g.pickups_node.get_children():
			if int(child.get("kind")) <= 6:
				normal_active += 1
				var spot_idx := int(child.get("spot_index"))
				if spot_idx >= 0:
					active_spots[spot_idx] = true
		
		var decided: Array = PickupSpawnSchedule.tick(0.016, g._pickup_spot_timers, active_spots, normal_active, spot_count, 3)
		var spawns: Array = decided[0]
		spawns_per_frame.append(spawns.size())
		total_spawns += spawns.size()
		
		if spawns.size() > 1:
			_assert(false, "Multiple spawns in one frame: %d (frame %d)" % [spawns.size(), frame])
			_cleanup_test_pickups()
			return
		
		# Simulate the actual spawns happening
		await get_tree().process_frame
	
	_assert(true, "No frame had multiple spawns")
	_assert(total_spawns <= 3, "Respects 3-pickup cap (spawned: %d)" % total_spawns)
	
	var max_spawns_per_frame := 0
	for count in spawns_per_frame:
		max_spawns_per_frame = maxi(max_spawns_per_frame, count)
	_assert(max_spawns_per_frame <= 1, "Max spawns per frame: %d" % max_spawns_per_frame)
	
	_cleanup_test_pickups()


func _test_same_position_rejection() -> void:
	current_test = "Same Position Rejection"
	
	var test_pos := Vector2(1000, 1000)
	
	# First spawn should succeed
	var validation1 := director._validate_spawn_position(test_pos, 1, false)
	_assert(validation1.valid, "First spawn at position should be valid")
	
	# Reserve the position
	director._reserve_position(test_pos)
	
	# Second spawn at same position should fail
	var validation2 := director._validate_spawn_position(test_pos, 2, false)
	_assert(not validation2.valid, "Second spawn at same position should be rejected")
	_assert(validation2.reason == "position_reserved", "Rejection reason should be 'position_reserved'")


func _test_weapon_repetition_prevention() -> void:
	current_test = "Weapon Repetition Prevention"
	
	# Clear history
	PickupSpawnDirector.reset_weapon_history()
	
	# Select weapons 10 times
	var selections: Array = []
	for i in range(10):
		var kind := PickupSpawnDirector.select_weapon_kind(1, 3, [1, 2, 5, 6])
		selections.append(kind)
		PickupSpawnDirector._track_weapon_spawn(kind)
	
	# Check for excessive repetition (no more than 3 consecutive)
	var max_consecutive := 1
	var current_consecutive := 1
	for i in range(1, selections.size()):
		if selections[i] == selections[i-1]:
			current_consecutive += 1
			max_consecutive = maxi(max_consecutive, current_consecutive)
		else:
			current_consecutive = 1
	
	_assert(max_consecutive <= 3, "Max consecutive repetitions: %d (acceptable)" % max_consecutive)
	
	# Check variety (at least 3 different types in 10 spawns)
	var unique_types := {}
	for kind in selections:
		unique_types[kind] = true
	_assert(unique_types.size() >= 3, "Weapon variety: %d different types" % unique_types.size())


func _test_weapon_powerup_separation() -> void:
	current_test = "Weapon-PowerUp Separation"
	
	_cleanup_test_pickups()
	await get_tree().process_frame
	
	# Spawn a weapon pickup
	var weapon_pos := Vector2(1500, 1000)
	var weapon_pickup: Node = g.PICKUP_SCENE.instantiate()
	weapon_pickup.position = weapon_pos
	weapon_pickup.kind = 1
	weapon_pickup.name = "test_weapon_sep"
	weapon_pickup.spot_index = -1
	g.pickups_node.add_child(weapon_pickup)
	
	await get_tree().process_frame
	
	# Try to validate a power-up position too close
	var close_powerup_pos := weapon_pos + Vector2(100, 0)
	var validation := director._validate_spawn_position(close_powerup_pos, 8, true)
	
	if validation.valid:
		print("  ⚠ Expected rejection but position validated")
		print("    Weapon at: %v" % weapon_pos)
		print("    Power-up at: %v" % close_powerup_pos)
		print("    Distance: %.1fpx" % weapon_pos.distance_to(close_powerup_pos))
		print("    Required: %.1fpx" % PickupSpawnDirector.WEAPON_TO_POWERUP_MIN_DISTANCE)
	
	_assert(not validation.valid, "Power-up too close to weapon should be rejected (%.0fpx)" % weapon_pos.distance_to(close_powerup_pos))
	
	if not validation.valid:
		_assert(validation.reason == "too_close_to_existing_pickup", "Rejection reason is correct: %s" % validation.reason)
	
	# Try a power-up position far enough
	var far_powerup_pos := weapon_pos + Vector2(200, 0)
	var validation2 := director._validate_spawn_position(far_powerup_pos, 8, true)
	
	_assert(validation2.valid, "Power-up far enough from weapon should be valid (%.0fpx)" % weapon_pos.distance_to(far_powerup_pos))
	
	# Clean up
	weapon_pickup.queue_free()
	await get_tree().process_frame


func _test_dropped_weapon_positioning() -> void:
	current_test = "Dropped Weapon Positioning"
	
	_cleanup_test_pickups()
	await get_tree().process_frame
	
	# Request a dropped weapon spawn at a valid position
	var desired_pos := Vector2(1200, 1000)
	var fallback_pos := Vector2(1250, 1000)
	
	# Ensure positions are within map bounds
	var map_size: Vector2 = g.map_size
	if desired_pos.x < 100 or desired_pos.x > map_size.x - 100:
		desired_pos.x = map_size.x / 2
		fallback_pos.x = map_size.x / 2 + 50
	if desired_pos.y < 100 or desired_pos.y > map_size.y - 100:
		desired_pos.y = map_size.y / 2
		fallback_pos.y = map_size.y / 2
	
	var validated_pos := director.request_dropped_weapon_spawn(desired_pos, 2, fallback_pos)
	
	_assert(validated_pos != Vector2.INF, "Dropped weapon found a valid position")
	
	if validated_pos != Vector2.INF:
		var dist_to_desired := validated_pos.distance_to(desired_pos)
		var dist_to_fallback := validated_pos.distance_to(fallback_pos)
		var acceptable := dist_to_desired < 100.0 or dist_to_fallback < 100.0
		_assert(acceptable, "Validated position near desired (%.0fpx) or fallback (%.0fpx)" % [dist_to_desired, dist_to_fallback])
		
		# Check it's within map bounds
		var in_bounds := (validated_pos.x >= 50 and validated_pos.x <= map_size.x - 50 and
		                 validated_pos.y >= 50 and validated_pos.y <= map_size.y - 50)
		_assert(in_bounds, "Validated position within map bounds")


func _test_full_capacity_blocking() -> void:
	current_test = "Full Capacity Blocking"
	
	_cleanup_test_pickups()
	await get_tree().process_frame
	
	# Fill pickup capacity (3 weapon pickups)
	for i in range(3):
		var pickup: Node = g.PICKUP_SCENE.instantiate()
		pickup.position = Vector2(500 + i * 300, 1000)
		pickup.kind = 1 + i
		pickup.spot_index = i
		pickup.name = "test_capacity_%d" % i
		g.pickups_node.add_child(pickup)
	
	await get_tree().process_frame
	
	# Count active pickups
	var counted := PickupSpawnSchedule.count_active(g.pickups_node.get_children())
	var normal_active: int = int(counted["normal"])
	
	print("  Current capacity: %d/3 normal pickups" % normal_active)
	_assert(normal_active >= 3, "Capacity is at or above limit: %d" % normal_active)
	
	# Try to spawn another
	var active_spots: Dictionary = counted["spots"]
	var spots: Array = g.MAPS[g.map_id]["pickups"]
	var spot_count := mini(spots.size(), 6)
	
	var decided: Array = PickupSpawnSchedule.tick(0.016, g._pickup_spot_timers, active_spots, normal_active, spot_count, 3)
	var spawns: Array = decided[0]
	
	_assert(spawns.is_empty(), "No spawn when at capacity (spawns: %d)" % spawns.size())
	
	# Clean up
	_cleanup_test_pickups()
	await get_tree().process_frame


func _test_map_validation() -> void:
	current_test = "Map Validation"
	
	print("  Running validation on all maps...")
	
	# Run validation on all maps
	var results := MapValidator.validate_all_maps(g)
	
	var all_pass := true
	var total_issues := 0
	var total_warnings := 0
	
	for map_idx in results:
		var result: Dictionary = results[map_idx]
		var issues: Array = result.issues
		var warnings: Array = result.warnings
		total_issues += issues.size()
		total_warnings += warnings.size()
		
		if result.status == "FAIL":
			all_pass = false
			print("  ❌ Map %d (%s): %d issues, %d warnings" % [
				map_idx, result.map_name, issues.size(), warnings.size()
			])
			for issue in issues:
				print("     - %s" % issue)
		elif result.status == "WARNINGS":
			print("  ⚠ Map %d (%s): %d warnings" % [
				map_idx, result.map_name, warnings.size()
			])
		else:
			print("  ✓ Map %d (%s): OK" % [map_idx, result.map_name])
	
	_assert(total_issues == 0, "No critical issues in map definitions (found: %d)" % total_issues)
	_assert(all_pass, "All maps pass validation")
	
	if total_warnings > 0:
		print("  ℹ Total warnings across all maps: %d (warnings are acceptable)" % total_warnings)


func _test_timer_staggering() -> void:
	current_test = "Timer Staggering"
	
	# Initialize timers with staggering
	var test_timers := {}
	PickupSpawnDirector.stagger_initial_timers(test_timers, 6, 18.0)
	
	# Check that timers are different
	var unique_values := {}
	for i in test_timers:
		var val := float(test_timers[i])
		unique_values[int(val * 100)] = true # Group to 0.01s precision
	
	_assert(unique_values.size() >= 4, "Timers are staggered (unique values: %d)" % unique_values.size())
	
	# Check that timers are within expected range (70%-100% of base)
	for i in test_timers:
		var val := float(test_timers[i])
		_assert(val >= 12.6 and val <= 18.0, "Timer %d is in range: %.2f" % [i, val])


func _test_pending_spawn_queue() -> void:
	current_test = "Pending Spawn Queue"
	
	# Defer a spawn
	director._defer_normal_spawn(0, 1)
	director._defer_normal_spawn(1, 2)
	
	var pending_count := director._pending_normal_spawns.size()
	_assert(pending_count == 2, "Pending queue has 2 spawns")
	
	# Process pending (may or may not succeed depending on state)
	director.process_pending_spawns(0.016)
	
	# Check that queue doesn't grow unbounded
	for i in range(20):
		director._defer_normal_spawn(i, 1)
	
	_assert(director._pending_normal_spawns.size() <= PickupSpawnDirector.MAX_PENDING_SPAWNS, 
	        "Pending queue respects maximum: %d" % director._pending_normal_spawns.size())
	
	# Clear for next tests
	director._pending_normal_spawns.clear()


func _test_position_reservation() -> void:
	current_test = "Position Reservation"
	
	var test_pos := Vector2(2000, 1200)
	
	# Reserve a position
	director._reserve_position(test_pos)
	
	var reserved_count_before := director._reserved_positions.size()
	_assert(reserved_count_before > 0, "Position was reserved")
	
	# Check that nearby position is blocked
	var nearby_pos := test_pos + Vector2(50, 0)
	var validation := director._validate_spawn_position(nearby_pos, 1, false)
	_assert(not validation.valid, "Nearby position blocked by reservation")
	
	# Wait for expiration
	await get_tree().create_timer(0.6).timeout
	
	# Clean expired reservations
	director._clean_expired_reservations()
	
	var reserved_count_after := director._reserved_positions.size()
	_assert(reserved_count_after < reserved_count_before, "Expired reservations were cleaned")


func _test_global_cooldown_enforcement() -> void:
	current_test = "Global Cooldown Enforcement"
	
	# Reset cooldowns
	director._last_normal_spawn_time = -999.0
	director._last_powerup_spawn_time = -999.0
	
	# First spawn should succeed immediately
	var can_spawn_1 := director.request_normal_spawn(0, 1)
	_assert(can_spawn_1, "First spawn request succeeds")
	
	# Wait just a bit (less than cooldown)
	await get_tree().create_timer(0.5).timeout
	
	# Second spawn should be deferred due to cooldown
	var can_spawn_2 := director.request_normal_spawn(1, 2)
	_assert(not can_spawn_2, "Second spawn request deferred (too soon)")
	
	# Check pending queue
	var stats := director.get_stats()
	_assert(stats.pending_normal_spawns > 0, "Deferred spawn added to queue")
	
	# Wait for cooldown to expire
	await get_tree().create_timer(2.5).timeout
	
	# Third spawn should succeed
	var can_spawn_3 := director.request_normal_spawn(2, 3)
	_assert(can_spawn_3, "Third spawn request succeeds after cooldown")
	
	# Clean up
	director._pending_normal_spawns.clear()


func _test_alternative_position_search() -> void:
	current_test = "Alternative Position Search"
	
	_cleanup_test_pickups()
	
	# Create a pickup at a test position
	var blocked_pos := Vector2(1500, 1000)
	var test_pickup: Node = g.PICKUP_SCENE.instantiate()
	test_pickup.position = blocked_pos
	test_pickup.kind = 1
	test_pickup.name = "test_blocker"
	test_pickup.spot_index = -1
	g.pickups_node.add_child(test_pickup)
	
	# Try to find alternative near the blocked position
	var desired_pos := blocked_pos + Vector2(50, 0) # Too close
	var alt_pos := director._find_alternative_position(desired_pos, 2, false)
	
	_assert(alt_pos != Vector2.INF, "Alternative position found")
	
	if alt_pos != Vector2.INF:
		var dist_to_blocked := alt_pos.distance_to(blocked_pos)
		_assert(dist_to_blocked >= PickupSpawnDirector.WEAPON_TO_WEAPON_MIN_DISTANCE, 
		        "Alternative position respects minimum distance: %.0fpx" % dist_to_blocked)
		
		var dist_to_desired := alt_pos.distance_to(desired_pos)
		_assert(dist_to_desired < 500.0, "Alternative position reasonably near desired: %.0fpx" % dist_to_desired)
	
	# Clean up
	test_pickup.queue_free()
	await get_tree().process_frame


func _test_weapon_weight_distribution() -> void:
	current_test = "Weapon Weight Distribution"
	
	# Reset history
	PickupSpawnDirector.reset_weapon_history()
	
	# Select weapons 100 times and track distribution
	var distribution := {1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0}
	var sample_size := 100
	
	for i in range(sample_size):
		var kind := PickupSpawnDirector.select_weapon_kind(1, 3, [1, 2, 3, 4, 5, 6])
		var current_count: int = distribution.get(kind, 0)
		distribution[kind] = current_count + 1
		# Don't track in history for this test - we want pure weight distribution
	
	print("  Weapon distribution over %d samples:" % sample_size)
	for kind in [1, 2, 3, 4, 5, 6]:
		var count: int = int(distribution.get(kind, 0))
		var percentage := (float(count) / float(sample_size)) * 100.0
		var expected_weight := PickupSpawnDirector.WEAPON_WEIGHTS.get(kind, 5.0)
		print("    Kind %d: %d spawns (%.1f%%) [weight: %.1f]" % [kind, count, percentage, expected_weight])
	
	# Check that health (weight 12.0) spawned more than sniper (weight 7.0)
	var health_count: int = distribution[5]
	var sniper_count: int = distribution[3]
	_assert(health_count > sniper_count, "Health (weight 12) spawned more than Sniper (weight 7)")
	
	# Check that no weapon was completely ignored
	for kind in distribution:
		_assert(distribution[kind] > 0, "Kind %d spawned at least once" % kind)
	
	# Reset history after test
	PickupSpawnDirector.reset_weapon_history()


## Helper function to clean up test pickups
func _cleanup_test_pickups() -> void:
	for child in g.pickups_node.get_children():
		var pickup_name: String = child.name
		if pickup_name.begins_with("test_") or pickup_name.begins_with("pickup_"):
			child.queue_free()
	
	# Wait for cleanup
	await get_tree().process_frame


func _assert(condition: bool, message: String) -> void:
	var passed := condition
	test_results.append({"test": current_test, "assertion": message, "passed": passed})
	
	if passed:
		print("  ✓ %s" % message)
	else:
		print("  ✗ %s" % message)


func _print_results() -> void:
	var separator := "="
	var line := ""
	for i in range(80):
		line += separator
	
	print("\n" + line)
	print("TEST RESULTS SUMMARY")
	print(line + "\n")
	
	var by_test: Dictionary = {}
	for result in test_results:
		if not by_test.has(result.test):
			by_test[result.test] = []
		by_test[result.test].append(result)
	
	var total_tests := by_test.size()
	var passed_tests := 0
	var failed_tests := 0
	
	for test_name in by_test.keys():
		var results: Array = by_test[test_name]
		var passed := results.filter(func(r): return r.passed).size()
		var total := results.size()
		var all_passed := passed == total
		
		if all_passed:
			passed_tests += 1
		else:
			failed_tests += 1
		
		var status_symbol := "✅" if all_passed else "❌"
		print("%s %s: %d/%d assertions passed" % [status_symbol, test_name, passed, total])
		
		if not all_passed:
			for r in results:
				if not r.passed:
					print("   ✗ FAILED: %s" % r.assertion)
	
	print("\n" + line)
	print("TESTS: %d total | %d passed | %d failed" % [total_tests, passed_tests, failed_tests])
	print("ASSERTIONS: %d total | %d passed | %d failed" % [
		test_results.size(),
		test_results.filter(func(r): return r.passed).size(),
		test_results.filter(func(r): return not r.passed).size()
	])
	print(line)
	
	# Print director statistics
	if director != null:
		print("\nDIRECTOR STATISTICS:")
		var stats := director.get_stats()
		print("  Pending normal spawns: %d" % stats.pending_normal_spawns)
		print("  Pending powerup spawns: %d" % stats.pending_powerup_spawns)
		print("  Reserved positions: %d" % stats.reserved_positions)
		print("  Recent weapons: %s" % str(stats.recent_weapons))
		print("  Time since last normal: %.2fs" % stats.time_since_last_normal)
		print("  Time since last powerup: %.2fs" % stats.time_since_last_powerup)
	
	# Print map state
	if g != null:
		print("\nMAP STATE:")
		print("  Current map: %d (%s)" % [g.map_id, g.MAPS[g.map_id]["name"]])
		print("  Active pickups: %d" % g.pickups_node.get_child_count())
		print("  Map size: %v" % g.map_size)
		
		var normal_count := 0
		var powerup_count := 0
		for child in g.pickups_node.get_children():
			if int(child.get("kind")) >= 8:
				powerup_count += 1
			else:
				normal_count += 1
		print("  Normal pickups: %d" % normal_count)
		print("  Power-ups: %d" % powerup_count)
