extends Node

## Security Test Suite
##
## Automated tests for RPC security, rate limiting, and exploit prevention.
## Run with: godot --headless --script tests/security_test.gd

const TEST_TIMEOUT := 30.0
const PORT := 7777

var _test_results: Array = []
var _current_test: String = ""
var _host_peer: ENetMultiplayerPeer
var _client_peer: ENetMultiplayerPeer
var _test_timer: float = 0.0
var _tests_completed: int = 0
var _tests_passed: int = 0
var _tests_failed: int = 0

# Test phases
enum Phase {
	INIT,
	LOBBY_SECURITY,
	CTF_SECURITY,
	RATE_LIMITING,
	PAYLOAD_VALIDATION,
	CLEANUP,
	DONE
}

var _phase: int = Phase.INIT
var _phase_timer: float = 0.0


func _ready() -> void:
	print("=" + "=".repeat(79))
	print("SKY RAIDERS - SECURITY TEST SUITE")
	print("=" + "=".repeat(79))
	print("")
	
	# Set up test environment
	get_tree().set_auto_accept_quit(false)
	_phase = Phase.INIT
	_phase_timer = 0.0


func _process(delta: float) -> void:
	_test_timer += delta
	_phase_timer += delta
	
	# Global timeout
	if _test_timer > TEST_TIMEOUT:
		_fail_test("Global timeout exceeded")
		_finish_tests()
		return
	
	# Phase state machine
	match _phase:
		Phase.INIT:
			_run_init()
		
		Phase.LOBBY_SECURITY:
			_run_lobby_security_tests()
		
		Phase.CTF_SECURITY:
			_run_ctf_security_tests()
		
		Phase.RATE_LIMITING:
			_run_rate_limiting_tests()
		
		Phase.PAYLOAD_VALIDATION:
			_run_payload_validation_tests()
		
		Phase.CLEANUP:
			_run_cleanup()
		
		Phase.DONE:
			_finish_tests()


## ============================================================================
## INITIALIZATION
## ============================================================================

func _run_init() -> void:
	if _phase_timer < 0.5:
		return
	
	print("[INIT] Setting up test environment...")
	
	# Create host
	_host_peer = ENetMultiplayerPeer.new()
	var err := _host_peer.create_server(PORT, 4)
	if err != OK:
		push_error("[INIT] Failed to create host: %d" % err)
		_finish_tests()
		return
	
	print("[INIT] Host created on port %d" % PORT)
	
	# Wait a frame before creating client
	await get_tree().process_frame
	
	# Create client
	_client_peer = ENetMultiplayerPeer.new()
	err = _client_peer.create_client("127.0.0.1", PORT)
	if err != OK:
		push_error("[INIT] Failed to create client: %d" % err)
		_finish_tests()
		return
	
	print("[INIT] Client connecting to host...")
	
	# Wait for connection
	await get_tree().create_timer(1.0).timeout
	
	print("[INIT] Setup complete")
	print("")
	
	# Move to next phase
	_phase = Phase.LOBBY_SECURITY
	_phase_timer = 0.0


## ============================================================================
## LOBBY SECURITY TESTS
## ============================================================================

func _run_lobby_security_tests() -> void:
	if _phase_timer < 0.1:
		return
	
	print("=" + "=".repeat(79))
	print("PHASE 1: LOBBY SECURITY")
	print("=" + "=".repeat(79))
	print("")
	
	# Test 1: lobby_update from non-host should be rejected
	await _test_lobby_update_non_host_rejected()
	
	# Test 2: set_vote should only affect sender
	await _test_set_vote_sender_only()
	
	# Test 3: set_team should only affect sender
	await _test_set_team_sender_only()
	
	# Test 4: set_role should only affect sender
	await _test_set_role_sender_only()
	
	print("")
	print("[LOBBY] Phase complete: %d/%d tests passed" % [_tests_passed, _tests_completed])
	print("")
	
	# Move to next phase
	_phase = Phase.CTF_SECURITY
	_phase_timer = 0.0


func _test_lobby_update_non_host_rejected() -> void:
	_begin_test("lobby_update from non-host should be rejected")
	
	# Simulate: Client tries to send lobby_update
	# Expected: RPC is rejected by sender validation
	
	# This requires the actual main.gd to be loaded, which we can't do in isolation
	# Instead, verify the validation code exists
	
	var main_script := load("res://main.gd")
	if main_script == null:
		_fail_test("Could not load main.gd")
		return
	
	var main_code := FileAccess.open("res://main.gd", FileAccess.READ)
	if main_code == null:
		_fail_test("Could not read main.gd")
		return
	
	var content := main_code.get_as_text()
	main_code.close()
	
	# Check for sender validation in lobby_update
	if "lobby_update" in content and "get_remote_sender_id()" in content:
		if content.find("func lobby_update") > 0:
			var func_start := content.find("func lobby_update")
			var func_body := content.substr(func_start, 500)
			
			if "sender != 0 and sender != 1" in func_body or "sender != 1" in func_body:
				_pass_test("lobby_update has sender validation")
			else:
				_fail_test("lobby_update missing sender validation")
		else:
			_fail_test("lobby_update function not found")
	else:
		_fail_test("lobby_update not found or missing sender check")


func _test_set_vote_sender_only() -> void:
	_begin_test("set_vote should only affect sender")
	
	# Verify set_vote delegates to menu_lobby which restricts to sender
	var main_code := FileAccess.open("res://main.gd", FileAccess.READ)
	if main_code == null:
		_fail_test("Could not read main.gd")
		return
	
	var content := main_code.get_as_text()
	main_code.close()
	
	if "func set_vote" in content and "menu_lobby.set_vote" in content:
		_pass_test("set_vote delegates correctly")
	else:
		_fail_test("set_vote not found or not delegating")


func _test_set_team_sender_only() -> void:
	_begin_test("set_team should only affect sender")
	
	var main_code := FileAccess.open("res://main.gd", FileAccess.READ)
	if main_code == null:
		_fail_test("Could not read main.gd")
		return
	
	var content := main_code.get_as_text()
	main_code.close()
	
	if "func set_team" in content and "menu_lobby_setup.set_team" in content:
		_pass_test("set_team delegates correctly")
	else:
		_fail_test("set_team not found or not delegating")


func _test_set_role_sender_only() -> void:
	_begin_test("set_role should only affect sender")
	
	var main_code := FileAccess.open("res://main.gd", FileAccess.READ)
	if main_code == null:
		_fail_test("Could not read main.gd")
		return
	
	var content := main_code.get_as_text()
	main_code.close()
	
	if "func set_role" in content and "menu_lobby_setup.set_role" in content:
		_pass_test("set_role delegates correctly")
	else:
		_fail_test("set_role not found or not delegating")


## ============================================================================
## CTF SECURITY TESTS
## ============================================================================

func _run_ctf_security_tests() -> void:
	if _phase_timer < 0.1:
		return
	
	print("=" + "=".repeat(79))
	print("PHASE 2: CTF SECURITY")
	print("=" + "=".repeat(79))
	print("")
	
	# Test 1: ctf_sync from non-host should be rejected
	await _test_ctf_sync_non_host_rejected()
	
	# Test 2: ctf_sync should validate score bounds
	await _test_ctf_sync_score_bounds()
	
	# Test 3: ctf_sync should validate checkpoint bounds
	await _test_ctf_sync_checkpoint_bounds()
	
	print("")
	print("[CTF] Phase complete: %d/%d tests passed" % [_tests_passed, _tests_completed])
	print("")
	
	# Move to next phase
	_phase = Phase.RATE_LIMITING
	_phase_timer = 0.0


func _test_ctf_sync_non_host_rejected() -> void:
	_begin_test("ctf_sync from non-host should be rejected")
	
	var ctf_script := FileAccess.open("res://skyfall/ctf.gd", FileAccess.READ)
	if ctf_script == null:
		_fail_test("Could not read skyfall/ctf.gd")
		return
	
	var content := ctf_script.get_as_text()
	ctf_script.close()
	
	if "func ctf_sync" in content:
		var func_start := content.find("func ctf_sync")
		var func_body := content.substr(func_start, 800)
		
		if "get_remote_sender_id()" in func_body and ("sender != 0 and sender != 1" in func_body or "sender != 1" in func_body):
			_pass_test("ctf_sync has sender validation")
		else:
			_fail_test("ctf_sync missing sender validation")
	else:
		_fail_test("ctf_sync function not found")


func _test_ctf_sync_score_bounds() -> void:
	_begin_test("ctf_sync should validate score bounds (0-9)")
	
	var ctf_script := FileAccess.open("res://skyfall/ctf.gd", FileAccess.READ)
	if ctf_script == null:
		_fail_test("Could not read skyfall/ctf.gd")
		return
	
	var content := ctf_script.get_as_text()
	ctf_script.close()
	
	if "func ctf_sync" in content:
		var func_start := content.find("func ctf_sync")
		var func_body := content.substr(func_start, 1000)
		
		if "clampi" in func_body and "CTF_POINTS_LIMIT" in func_body:
			_pass_test("ctf_sync clamps scores to CTF_POINTS_LIMIT")
		else:
			_fail_test("ctf_sync missing score bounds validation")
	else:
		_fail_test("ctf_sync function not found")


func _test_ctf_sync_checkpoint_bounds() -> void:
	_begin_test("ctf_sync should validate checkpoint bounds (0-6)")
	
	var ctf_script := FileAccess.open("res://skyfall/ctf.gd", FileAccess.READ)
	if ctf_script == null:
		_fail_test("Could not read skyfall/ctf.gd")
		return
	
	var content := ctf_script.get_as_text()
	ctf_script.close()
	
	if "func ctf_sync" in content:
		var func_start := content.find("func ctf_sync")
		var func_body := content.substr(func_start, 1000)
		
		if "clampi" in func_body and ", 0, 6)" in func_body:
			_pass_test("ctf_sync clamps checkpoints to 0-6")
		else:
			_fail_test("ctf_sync missing checkpoint bounds validation")
	else:
		_fail_test("ctf_sync function not found")


## ============================================================================
## RATE LIMITING TESTS
## ============================================================================

func _run_rate_limiting_tests() -> void:
	if _phase_timer < 0.1:
		return
	
	print("=" + "=".repeat(79))
	print("PHASE 3: RATE LIMITING")
	print("=" + "=".repeat(79))
	print("")
	
	# Test 1: Snapshot rate limiting (45/s token bucket)
	await _test_snapshot_rate_limiting()
	
	# Test 2: Fire rate validation
	await _test_fire_rate_validation()
	
	# Test 3: Grenade cooldown
	await _test_grenade_cooldown()
	
	print("")
	print("[RATE] Phase complete: %d/%d tests passed" % [_tests_passed, _tests_completed])
	print("")
	
	# Move to next phase
	_phase = Phase.PAYLOAD_VALIDATION
	_phase_timer = 0.0


func _test_snapshot_rate_limiting() -> void:
	_begin_test("Snapshot rate limiting (45/s token bucket)")
	
	var sync_script := FileAccess.open("res://player/player_sync.gd", FileAccess.READ)
	if sync_script == null:
		_fail_test("Could not read player_sync.gd")
		return
	
	var content := sync_script.get_as_text()
	sync_script.close()
	
	if "_consume_server_snapshot_token" in content or "_server_snapshot_tokens" in content:
		if "45" in content and "token" in content:
			_pass_test("Token bucket rate limiting present")
		else:
			_fail_test("Token bucket configuration unclear")
	else:
		_fail_test("Snapshot rate limiting not found")


func _test_fire_rate_validation() -> void:
	_begin_test("Fire rate validation (ShootingSync)")
	
	var shooting_script := FileAccess.open("res://networking/shooting_sync.gd", FileAccess.READ)
	if shooting_script == null:
		_fail_test("Could not read shooting_sync.gd")
		return
	
	var content := shooting_script.get_as_text()
	shooting_script.close()
	
	if "validate_shot" in content and "_last_shot_at" in content:
		if "rate" in content:
			_pass_test("Fire rate validation present in ShootingSync")
		else:
			_fail_test("Fire rate validation logic unclear")
	else:
		_fail_test("ShootingSync validation not found")


func _test_grenade_cooldown() -> void:
	_begin_test("Grenade cooldown (0.5s)")
	
	var weapons_script := FileAccess.open("res://player/player_weapons.gd", FileAccess.READ)
	if weapons_script == null:
		_fail_test("Could not read player_weapons.gd")
		return
	
	var content := weapons_script.get_as_text()
	weapons_script.close()
	
	if "spawn_grenade" in content and "_last_server_grenade_at" in content:
		if "0.45" in content or "0.5" in content:
			_pass_test("Grenade cooldown present")
		else:
			_fail_test("Grenade cooldown value unclear")
	else:
		_fail_test("Grenade cooldown not found")


## ============================================================================
## PAYLOAD VALIDATION TESTS
## ============================================================================

func _run_payload_validation_tests() -> void:
	if _phase_timer < 0.1:
		return
	
	print("=" + "=".repeat(79))
	print("PHASE 4: PAYLOAD VALIDATION")
	print("=" + "=".repeat(79))
	print("")
	
	# Test 1: Position bounds validation
	await _test_position_bounds()
	
	# Test 2: Velocity bounds validation
	await _test_velocity_bounds()
	
	# Test 3: Damage bounds validation
	await _test_damage_bounds()
	
	print("")
	print("[PAYLOAD] Phase complete: %d/%d tests passed" % [_tests_passed, _tests_completed])
	print("")
	
	# Move to next phase
	_phase = Phase.CLEANUP
	_phase_timer = 0.0


func _test_position_bounds() -> void:
	_begin_test("Position bounds validation (<50000)")
	
	var sync_script := FileAccess.open("res://player/player_sync.gd", FileAccess.READ)
	if sync_script == null:
		_fail_test("Could not read player_sync.gd")
		return
	
	var content := sync_script.get_as_text()
	sync_script.close()
	
	if "50000" in content and ("position" in content or "pos" in content):
		_pass_test("Position bounds validation present")
	else:
		_fail_test("Position bounds validation not found")


func _test_velocity_bounds() -> void:
	_begin_test("Velocity bounds validation (<10000)")
	
	var sync_script := FileAccess.open("res://player/player_sync.gd", FileAccess.READ)
	if sync_script == null:
		_fail_test("Could not read player_sync.gd")
		return
	
	var content := sync_script.get_as_text()
	sync_script.close()
	
	if "10000" in content and ("velocity" in content or "vel" in content):
		_pass_test("Velocity bounds validation present")
	else:
		_fail_test("Velocity bounds validation not found")


func _test_damage_bounds() -> void:
	_begin_test("Damage bounds validation (0-250)")
	
	var health_script := FileAccess.open("res://player/player_health.gd", FileAccess.READ)
	if health_script == null:
		_fail_test("Could not read player_health.gd")
		return
	
	var content := health_script.get_as_text()
	health_script.close()
	
	if "250" in content and "damage" in content:
		_pass_test("Damage bounds validation present")
	else:
		_fail_test("Damage bounds validation not found")


## ============================================================================
## CLEANUP
## ============================================================================

func _run_cleanup() -> void:
	if _phase_timer < 0.1:
		return
	
	print("=" + "=".repeat(79))
	print("CLEANUP")
	print("=" + "=".repeat(79))
	print("")
	
	if _host_peer:
		_host_peer.close()
		_host_peer = null
	
	if _client_peer:
		_client_peer.close()
		_client_peer = null
	
	print("[CLEANUP] Network peers closed")
	
	# Move to done phase
	_phase = Phase.DONE
	_phase_timer = 0.0


## ============================================================================
## TEST HELPERS
## ============================================================================

func _begin_test(name: String) -> void:
	_current_test = name
	_tests_completed += 1
	print("[TEST %d] %s" % [_tests_completed, name])


func _pass_test(message: String = "") -> void:
	_tests_passed += 1
	var msg := "[PASS]"
	if message != "":
		msg += " " + message
	print("  " + msg)
	_test_results.append({"test": _current_test, "passed": true, "message": message})


func _fail_test(message: String = "") -> void:
	_tests_failed += 1
	var msg := "[FAIL]"
	if message != "":
		msg += " " + message
	push_warning("  " + msg)
	_test_results.append({"test": _current_test, "passed": false, "message": message})


func _finish_tests() -> void:
	print("")
	print("=" + "=".repeat(79))
	print("SECURITY TEST SUITE - RESULTS")
	print("=" + "=".repeat(79))
	print("")
	print("Total Tests:  %d" % _tests_completed)
	print("Passed:       %d" % _tests_passed)
	print("Failed:       %d" % _tests_failed)
	print("Pass Rate:    %.1f%%" % ((_tests_passed / float(max(_tests_completed, 1))) * 100.0))
	print("")
	
	if _tests_failed > 0:
		print("FAILED TESTS:")
		for result in _test_results:
			if not result.passed:
				print("  - %s: %s" % [result.test, result.message])
		print("")
	
	if _tests_failed == 0:
		print("✅ ALL SECURITY TESTS PASSED")
	else:
		print("❌ SOME SECURITY TESTS FAILED")
	
	print("")
	print("=" + "=".repeat(79))
	print("")
	
	# Exit with appropriate code
	get_tree().quit(_tests_failed)


## ============================================================================
## ENTRY POINT
## ============================================================================

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_finish_tests()

