extends Node

## Phase 5: Reconnection system test suite.
##
## Tests:
## - Quick reconnect (< 5s)
## - Medium reconnect (< 15s)
## - Timeout reconnect (> 20s)
## - Invalid token
## - Reused token
## - Duplicate connection
## - State restoration
## - Lobby reconnection
## - Gameplay reconnection

var reconnect_mgr: ReconnectManager
var test_results: Array = []
var current_test: String = ""


func _ready() -> void:
	print("\n=== Phase 5 Reconnection Tests ===\n")
	
	reconnect_mgr = ReconnectManager.new(self)
	
	await _run_all_tests()
	
	_print_results()
	
	# Exit with appropriate code
	var failed := test_results.filter(func(r): return not r.passed).size()
	if failed > 0:
		print("\n❌ TESTS FAILED: %d/%d" % [failed, test_results.size()])
		get_tree().quit(1)
	else:
		print("\n✅ ALL TESTS PASSED: %d/%d" % [test_results.size(), test_results.size()])
		get_tree().quit(0)


func _run_all_tests() -> void:
	await _test_session_registration()
	await _test_quick_reconnect()
	await _test_medium_reconnect()
	await _test_timeout_reconnect()
	await _test_invalid_token()
	await _test_reused_token()
	await _test_duplicate_connection()
	await _test_state_capture_and_restore()
	await _test_expired_session_cleanup()
	await _test_token_rotation()
	await _test_rate_limiting()


func _test_session_registration() -> void:
	current_test = "Session Registration"
	
	var player_info := {
		"name": "TestPlayer",
		"color": 0,
		"portrait": 0,
		"team": -1,
		"role": 0,
		"match_phase": "lobby"
	}
	
	var result := reconnect_mgr.register_player(1001, player_info)
	
	_assert(result.success, "Registration should succeed")
	_assert(result.has("token"), "Should return token")
	_assert(result.token.length() == 64, "Token should be 64 hex chars (32 bytes)")
	_assert(reconnect_mgr.has_session(1001), "Session should exist")
	_assert(reconnect_mgr.is_peer_connected(1001), "Player should be connected")
	
	await get_tree().process_frame


func _test_quick_reconnect() -> void:
	current_test = "Quick Reconnect (<5s)"
	
	# Register player
	var player_info := {"name": "QuickPlayer", "color": 1, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(2001, player_info)
	var token: String = reg.token
	
	# Simulate disconnect
	reconnect_mgr.on_peer_disconnected(2001)
	_assert(not reconnect_mgr.is_peer_connected(2001), "Should be disconnected")
	
	# Wait 2 seconds
	await get_tree().create_timer(2.0).timeout
	
	# Attempt reconnect
	var reconnect := reconnect_mgr.attempt_reconnect(2002, token)
	
	_assert(reconnect.success, "Quick reconnect should succeed")
	_assert(reconnect.new_peer_id == 2002, "Should have new peer ID")
	_assert(reconnect.old_peer_id == 2001, "Should reference old peer ID")
	_assert(reconnect.has("new_token"), "Should issue new token")
	_assert(reconnect.new_token != token, "New token should differ from old")
	_assert(reconnect_mgr.is_peer_connected(2002), "Should be connected with new peer ID")
	_assert(not reconnect_mgr.has_session(2001), "Old session should be moved")


func _test_medium_reconnect() -> void:
	current_test = "Medium Reconnect (<15s)"
	
	var player_info := {"name": "MediumPlayer", "color": 2, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(3001, player_info)
	var token: String = reg.token
	
	reconnect_mgr.on_peer_disconnected(3001)
	
	# Wait 10 seconds
	await get_tree().create_timer(10.0).timeout
	
	var reconnect := reconnect_mgr.attempt_reconnect(3002, token)
	
	_assert(reconnect.success, "Medium reconnect should succeed within window")
	_assert(reconnect_mgr.is_peer_connected(3002), "Should be reconnected")


func _test_timeout_reconnect() -> void:
	current_test = "Timeout Reconnect (>20s)"
	
	var player_info := {"name": "TimeoutPlayer", "color": 3, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(4001, player_info)
	var token: String = reg.token
	
	reconnect_mgr.on_peer_disconnected(4001)
	
	# Wait 25 seconds (beyond default 20s window)
	# Speed up by processing manually
	for i in range(25):
		reconnect_mgr.process(1.0)
		await get_tree().process_frame
	
	var reconnect := reconnect_mgr.attempt_reconnect(4002, token)
	
	_assert(not reconnect.success, "Timeout reconnect should fail")
	_assert(reconnect.reason == "session_expired", "Should report session_expired")
	_assert(not reconnect_mgr.has_session(4001), "Expired session should be cleaned up")


func _test_invalid_token() -> void:
	current_test = "Invalid Token"
	
	var fake_token := "0000000000000000000000000000000000000000000000000000000000000000"
	var reconnect := reconnect_mgr.attempt_reconnect(5001, fake_token)
	
	_assert(not reconnect.success, "Invalid token should fail")
	_assert(reconnect.reason == "invalid_token", "Should report invalid_token")


func _test_reused_token() -> void:
	current_test = "Reused Token"
	
	var player_info := {"name": "ReusePlayer", "color": 4, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(6001, player_info)
	var token: String = reg.token
	
	reconnect_mgr.on_peer_disconnected(6001)
	
	# First reconnect succeeds
	var reconnect1 := reconnect_mgr.attempt_reconnect(6002, token)
	_assert(reconnect1.success, "First reconnect should succeed")
	
	var new_token: String = reconnect1.new_token
	
	# Try to reuse original token
	reconnect_mgr.on_peer_disconnected(6002)
	var reconnect2 := reconnect_mgr.attempt_reconnect(6003, token)
	
	_assert(not reconnect2.success, "Reused token should fail")
	_assert(reconnect2.reason == "invalid_token", "Old token should be invalid")
	
	# New token should work
	var reconnect3 := reconnect_mgr.attempt_reconnect(6003, new_token)
	_assert(reconnect3.success, "New token should work")


func _test_duplicate_connection() -> void:
	current_test = "Duplicate Connection"
	
	var player_info := {"name": "DupePlayer", "color": 5, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(7001, player_info)
	var token: String = reg.token
	
	# Don't disconnect - try to reconnect while still connected
	var reconnect := reconnect_mgr.attempt_reconnect(7002, token)
	
	_assert(not reconnect.success, "Duplicate connection should fail")
	_assert(reconnect.reason == "duplicate_connection", "Should report duplicate_connection")


func _test_state_capture_and_restore() -> void:
	current_test = "State Capture and Restore"
	
	var player_info := {"name": "StatePlayer", "color": 0, "portrait": 2, "team": 0, "role": 1, "match_phase": "playing"}
	var reg := reconnect_mgr.register_player(8001, player_info)
	var token: String = reg.token
	
	# Capture gameplay state
	var gameplay_state := {
		"alive": true,
		"health": 75,
		"armor": 50,
		"weapons": [0, 2, 5],
		"current_weapon": 2,
		"mag_ammo": 6,
		"reserve_ammo": {0: 60, 2: 12, 5: -1},
		"grenades": 3,
		"powerups": [8, 10],
		"score": 150,
		"kills": 5,
		"deaths": 2,
		"ctf_captures": 1,
		"match_phase": "playing",
		"last_position": Vector2(1000, 500),
	}
	
	reconnect_mgr.capture_player_state(8001, gameplay_state)
	
	# Disconnect and reconnect
	reconnect_mgr.on_peer_disconnected(8001)
	var reconnect := reconnect_mgr.attempt_reconnect(8002, token)
	
	_assert(reconnect.success, "Should reconnect")
	
	var restored: Dictionary = reconnect.session_data
	
	_assert(restored.health == 75, "Health should be restored")
	_assert(restored.armor == 50, "Armor should be restored")
	_assert(restored.kills == 5, "Kills should be restored")
	_assert(restored.deaths == 2, "Deaths should be restored")
	_assert(restored.grenades == 3, "Grenades should be restored")
	_assert(restored.score == 150, "Score should be restored")
	_assert(restored.ctf_captures == 1, "CTF captures should be restored")
	_assert(restored.weapons.size() == 3, "Weapons should be restored")
	_assert(restored.powerups.size() == 2, "Powerups should be restored")
	_assert(restored.last_position == Vector2(1000, 500), "Position should be restored")


func _test_expired_session_cleanup() -> void:
	current_test = "Expired Session Cleanup"
	
	var player_info := {"name": "ExpirePlayer", "color": 1, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(9001, player_info)
	
	reconnect_mgr.on_peer_disconnected(9001)
	
	_assert(reconnect_mgr.has_session(9001), "Session should exist")
	
	# Process time beyond expiration
	for i in range(25):
		reconnect_mgr.process(1.0)
		await get_tree().process_frame
	
	_assert(not reconnect_mgr.has_session(9001), "Expired session should be cleaned up")


func _test_token_rotation() -> void:
	current_test = "Token Rotation"
	
	var player_info := {"name": "RotatePlayer", "color": 2, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(10001, player_info)
	var token1: String = reg.token
	
	reconnect_mgr.on_peer_disconnected(10001)
	var reconnect1 := reconnect_mgr.attempt_reconnect(10002, token1)
	var token2: String = reconnect1.new_token
	
	_assert(token1 != token2, "Token should rotate on reconnect")
	
	reconnect_mgr.on_peer_disconnected(10002)
	var reconnect2 := reconnect_mgr.attempt_reconnect(10003, token2)
	var token3: String = reconnect2.new_token
	
	_assert(token2 != token3, "Token should rotate again")
	_assert(token1 != token3, "All tokens should be unique")


func _test_rate_limiting() -> void:
	current_test = "Rate Limiting"
	
	var player_info := {"name": "RatePlayer", "color": 3, "portrait": 0, "team": -1, "role": 0, "match_phase": "lobby"}
	var reg := reconnect_mgr.register_player(11001, player_info)
	var token: String = reg.token
	
	# Attempt multiple reconnects rapidly
	for i in range(6):
		reconnect_mgr.on_peer_disconnected(11001 + i)
		var reconnect := reconnect_mgr.attempt_reconnect(11001 + i + 1, token)
		
		if i < 5:
			_assert(reconnect.success, "First 5 attempts should succeed")
			token = reconnect.new_token
		else:
			_assert(not reconnect.success, "6th attempt should be rate limited")
			_assert(reconnect.reason == "too_many_attempts", "Should report too_many_attempts")


func _assert(condition: bool, message: String) -> void:
	var passed := condition
	test_results.append({"test": current_test, "assertion": message, "passed": passed})
	
	if passed:
		print("  ✓ %s" % message)
	else:
		print("  ✗ %s" % message)


func _print_results() -> void:
	print("\n=== Test Results ===\n")
	
	var by_test: Dictionary = {}
	for result in test_results:
		if not by_test.has(result.test):
			by_test[result.test] = []
		by_test[result.test].append(result)
	
	for test_name in by_test.keys():
		var results: Array = by_test[test_name]
		var passed := results.filter(func(r): return r.passed).size()
		var total := results.size()
		
		if passed == total:
			print("✅ %s: %d/%d passed" % [test_name, passed, total])
		else:
			print("❌ %s: %d/%d passed" % [test_name, passed, total])
			for r in results:
				if not r.passed:
					print("   - FAILED: %s" % r.assertion)
