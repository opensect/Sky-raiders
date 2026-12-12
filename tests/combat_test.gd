extends Node

# PHASE 3: Combat networking tests
# Tests host-authoritative shooting, lag compensation, and synchronization

var shooting_sync: ShootingSync
var lag_comp: LagCompensation
var test_results: Array = []


func _ready() -> void:
	print("\n=== PHASE 3 COMBAT NETWORKING TESTS ===\n")
	shooting_sync = ShootingSync.new()
	lag_comp = LagCompensation.new()
	_run_all_tests()
	_print_results()


func _run_all_tests() -> void:
	# Shooting validation tests
	_test_valid_shot()
	_test_fire_rate_violation()
	_test_empty_magazine()
	_test_reload_refill()
	_test_duplicate_shot()
	_test_multi_pellet_weapon()
	
	# Grenade tests
	_test_valid_grenade()
	_test_grenade_cooldown()
	_test_empty_grenades()
	
	# Lag compensation tests
	_test_lag_comp_recording()
	_test_lag_comp_query()
	_test_lag_comp_hit_detection()
	_test_lag_comp_rewind_limit()
	
	# Edge cases
	_test_disconnect_cleanup()
	_test_simultaneous_shots()
	_test_weapon_switch_cancel()


# ===== SHOOTING TESTS =====

func _test_valid_shot() -> void:
	var peer_id := 1
	var weapon := 0 # Rifle
	var mag := 35
	var shot_no := 10
	
	# Set initial magazine
	shooting_sync.set_authoritative_magazine(peer_id, weapon, mag)
	
	var result := shooting_sync.validate_shot(peer_id, weapon, mag, shot_no)
	
	_assert(result["accepted"], "Valid shot should be accepted")
	_assert(result["remaining_ammo"] == mag - 1, "Ammo should decrease by 1")
	_record_test("Valid Shot", result["accepted"])


func _test_fire_rate_violation() -> void:
	var peer_id := 2
	var weapon := 0 # Rifle, 0.10s rate
	var mag := 35
	
	shooting_sync.set_authoritative_magazine(peer_id, weapon, mag)
	
	# First shot
	var result1 := shooting_sync.validate_shot(peer_id, weapon, mag, 10)
	_assert(result1["accepted"], "First shot should be accepted")
	
	# Immediate second shot (should fail)
	var result2 := shooting_sync.validate_shot(peer_id, weapon, mag - 1, 20)
	_assert(not result2["accepted"], "Immediate second shot should be rejected")
	_assert(result2["reason"] == "fire_rate_exceeded", "Rejection reason should be fire_rate_exceeded")
	
	_record_test("Fire Rate Violation", not result2["accepted"])


func _test_empty_magazine() -> void:
	var peer_id := 3
	var weapon := 5 # Pistol
	var mag := 0 # Empty
	
	shooting_sync.set_authoritative_magazine(peer_id, weapon, mag)
	
	var result := shooting_sync.validate_shot(peer_id, weapon, mag, 10)
	
	_assert(not result["accepted"], "Empty magazine shot should be rejected")
	_assert(result["reason"] == "empty_magazine", "Rejection reason should be empty_magazine")
	_record_test("Empty Magazine", not result["accepted"])


func _test_reload_refill() -> void:
	var peer_id := 4
	var weapon := 0 # Rifle
	var mag := 10 # Partial
	
	shooting_sync.set_authoritative_magazine(peer_id, weapon, mag)
	shooting_sync.observe_player_snapshot(peer_id, weapon, mag, true) # Start reload
	
	# Simulate time passing
	await get_tree().create_timer(2.1).timeout # Rifle reload time
	
	shooting_sync.observe_player_snapshot(peer_id, weapon, 35, false) # Complete reload
	
	var remaining := shooting_sync.magazine_remaining(peer_id, weapon)
	_assert(remaining == 35, "Magazine should be refilled after reload")
	_record_test("Reload Refill", remaining == 35)


func _test_duplicate_shot() -> void:
	var peer_id := 5
	var weapon := 0
	var mag := 35
	var shot_no := 10
	
	shooting_sync.set_authoritative_magazine(peer_id, weapon, mag)
	
	var result1 := shooting_sync.validate_shot(peer_id, weapon, mag, shot_no)
	_assert(result1["accepted"], "First shot should be accepted")
	
	# Wait to satisfy fire rate
	await get_tree().create_timer(0.11).timeout
	
	# Same shot_no again (duplicate)
	var result2 := shooting_sync.validate_shot(peer_id, weapon, mag - 1, shot_no)
	_assert(not result2["accepted"], "Duplicate shot should be rejected")
	_assert(result2["reason"] == "duplicate_shot", "Rejection reason should be duplicate_shot")
	
	_record_test("Duplicate Shot", not result2["accepted"])


func _test_multi_pellet_weapon() -> void:
	var peer_id := 6
	var weapon := 2 # Shotgun, 6 pellets
	var mag := 6
	var trigger := 10
	
	shooting_sync.set_authoritative_magazine(peer_id, weapon, mag)
	
	# First pellet (trigger)
	var result0 := shooting_sync.validate_shot(peer_id, weapon, mag, trigger * 10 + 0)
	_assert(result0["accepted"], "First pellet should be accepted")
	
	# Additional pellets from same trigger
	var all_accepted := true
	for i in range(1, 6):
		var result := shooting_sync.validate_shot(peer_id, weapon, mag - 1, trigger * 10 + i)
		if not result["accepted"]:
			all_accepted = false
			break
	
	_assert(all_accepted, "All pellets from trigger should be accepted")
	
	# Invalid pellet index
	var result_invalid := shooting_sync.validate_shot(peer_id, weapon, mag - 1, trigger * 10 + 10)
	_assert(not result_invalid["accepted"], "Invalid pellet index should be rejected")
	
	_record_test("Multi-Pellet Weapon", all_accepted and not result_invalid["accepted"])


# ===== GRENADE TESTS =====

func _test_valid_grenade() -> void:
	var peer_id := 10
	var count := 2
	
	shooting_sync.set_grenade_count(peer_id, count)
	
	var result := shooting_sync.validate_grenade(peer_id, count)
	_assert(result["accepted"], "Valid grenade should be accepted")
	_assert(result["remaining"] == count - 1, "Grenade count should decrease")
	
	_record_test("Valid Grenade", result["accepted"])


func _test_grenade_cooldown() -> void:
	var peer_id := 11
	var count := 2
	
	shooting_sync.set_grenade_count(peer_id, count)
	
	var result1 := shooting_sync.validate_grenade(peer_id, count)
	_assert(result1["accepted"], "First grenade should be accepted")
	
	# Immediate second throw (should fail)
	var result2 := shooting_sync.validate_grenade(peer_id, count - 1)
	_assert(not result2["accepted"], "Immediate second grenade should be rejected")
	_assert(result2["reason"] == "cooldown", "Rejection reason should be cooldown")
	
	_record_test("Grenade Cooldown", not result2["accepted"])


func _test_empty_grenades() -> void:
	var peer_id := 12
	var count := 0
	
	shooting_sync.set_grenade_count(peer_id, count)
	
	var result := shooting_sync.validate_grenade(peer_id, count)
	_assert(not result["accepted"], "Empty grenade should be rejected")
	_assert(result["reason"] == "empty_inventory", "Rejection reason should be empty_inventory")
	
	_record_test("Empty Grenades", not result["accepted"])


# ===== LAG COMPENSATION TESTS =====

func _test_lag_comp_recording() -> void:
	var peer_id := 20
	
	# Mock player node
	var mock_player := Node2D.new()
	mock_player.set_script(preload("res://player/player.gd"))
	mock_player.position = Vector2(100, 200)
	mock_player.velocity = Vector2(50, -100)
	mock_player.alive = true
	add_child(mock_player)
	
	lag_comp.record_player_state(peer_id, mock_player, true)
	
	var stats := lag_comp.get_stats()
	_assert(stats["tracked_players"] >= 1, "Should track at least 1 player")
	_assert(stats["total_samples"] >= 1, "Should have at least 1 sample")
	
	mock_player.queue_free()
	_record_test("Lag Comp Recording", stats["tracked_players"] >= 1)


func _test_lag_comp_query() -> void:
	var peer_id := 21
	
	var mock_player := Node2D.new()
	mock_player.set_script(preload("res://player/player.gd"))
	mock_player.position = Vector2(300, 400)
	mock_player.velocity = Vector2(0, 0)
	mock_player.alive = true
	add_child(mock_player)
	
	var now := Time.get_ticks_msec() / 1000.0
	lag_comp.record_player_state(peer_id, mock_player, true)
	
	# Query at recorded time
	var state := lag_comp.query_player_at_time(peer_id, now)
	_assert(state["valid"], "Query should return valid state")
	_assert(state["position"].distance_to(Vector2(300, 400)) < 1.0, "Position should match")
	_assert(state["alive"], "Alive state should match")
	
	mock_player.queue_free()
	_record_test("Lag Comp Query", state["valid"])


func _test_lag_comp_hit_detection() -> void:
	var peer_id := 22
	
	var mock_player := Node2D.new()
	mock_player.set_script(preload("res://player/player.gd"))
	mock_player.position = Vector2(500, 300)
	mock_player.velocity = Vector2(0, 0)
	mock_player.alive = true
	add_child(mock_player)
	
	var now := Time.get_ticks_msec() / 1000.0
	lag_comp.record_player_state(peer_id, mock_player, true)
	
	# Ray directly at player
	var ray_origin := Vector2(400, 300)
	var ray_direction := Vector2(1, 0)
	var ray_length := 200.0
	
	var hit := lag_comp.check_hit_compensated(peer_id, now, ray_origin, ray_direction, ray_length)
	_assert(hit["hit"], "Ray should hit player")
	
	# Ray missing player
	var miss_origin := Vector2(400, 500)
	var miss := lag_comp.check_hit_compensated(peer_id, now, miss_origin, ray_direction, ray_length)
	_assert(not miss["hit"], "Ray should miss player")
	
	mock_player.queue_free()
	_record_test("Lag Comp Hit Detection", hit["hit"] and not miss["hit"])


func _test_lag_comp_rewind_limit() -> void:
	var peer_id := 23
	
	var mock_player := Node2D.new()
	mock_player.set_script(preload("res://player/player.gd"))
	mock_player.position = Vector2(600, 200)
	mock_player.velocity = Vector2(0, 0)
	mock_player.alive = true
	add_child(mock_player)
	
	var now := Time.get_ticks_msec() / 1000.0
	lag_comp.record_player_state(peer_id, mock_player, true)
	
	# Query with excessive rewind
	var old_time := now - 0.5 # 500ms ago (exceeds max_rewind)
	var state := lag_comp.query_player_at_time(peer_id, old_time)
	_assert(not state["valid"], "Excessive rewind should be rejected")
	
	mock_player.queue_free()
	_record_test("Lag Comp Rewind Limit", not state["valid"])


# ===== EDGE CASE TESTS =====

func _test_disconnect_cleanup() -> void:
	var peer_id := 30
	var weapon := 0
	
	shooting_sync.set_authoritative_magazine(peer_id, weapon, 35)
	var mag_before := shooting_sync.magazine_remaining(peer_id, weapon)
	_assert(mag_before == 35, "Magazine should be set")
	
	shooting_sync.reset_peer(peer_id)
	var mag_after := shooting_sync.magazine_remaining(peer_id, weapon)
	_assert(mag_after == 0, "Magazine should be cleared after disconnect")
	
	lag_comp.clear_player(peer_id)
	
	_record_test("Disconnect Cleanup", mag_after == 0)


func _test_simultaneous_shots() -> void:
	var peer1 := 31
	var peer2 := 32
	var weapon := 0
	var mag := 35
	
	shooting_sync.set_authoritative_magazine(peer1, weapon, mag)
	shooting_sync.set_authoritative_magazine(peer2, weapon, mag)
	
	var result1 := shooting_sync.validate_shot(peer1, weapon, mag, 10)
	var result2 := shooting_sync.validate_shot(peer2, weapon, mag, 20)
	
	_assert(result1["accepted"] and result2["accepted"], "Both shots should be accepted independently")
	_record_test("Simultaneous Shots", result1["accepted"] and result2["accepted"])


func _test_weapon_switch_cancel() -> void:
	var peer_id := 33
	var weapon1 := 0 # Rifle
	var weapon2 := 5 # Pistol
	
	shooting_sync.set_authoritative_magazine(peer_id, weapon1, 35)
	shooting_sync.observe_player_snapshot(peer_id, weapon1, 35, true) # Start reload
	
	# Switch weapon (cancel reload)
	shooting_sync.cancel_reload(peer_id, weapon1)
	
	# Try to shoot with weapon2
	shooting_sync.set_authoritative_magazine(peer_id, weapon2, 15)
	var result := shooting_sync.validate_shot(peer_id, weapon2, 15, 10)
	
	_assert(result["accepted"], "Shot with new weapon should work after switch")
	_record_test("Weapon Switch Cancel", result["accepted"])


# ===== HELPERS =====

func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error("ASSERTION FAILED: " + message)


func _record_test(name: String, passed: bool) -> void:
	test_results.append({"name": name, "passed": passed})
	print("  %s: %s" % [name, "PASS" if passed else "FAIL"])


func _print_results() -> void:
	var passed := 0
	var failed := 0
	
	print("\n=== TEST RESULTS ===\n")
	for result in test_results:
		if result["passed"]:
			passed += 1
		else:
			failed += 1
	
	print("Total: %d passed, %d failed\n" % [passed, failed])
	if failed == 0:
		print("All tests passed! ✓\n")
	else:
		print("Some tests failed.\n")
