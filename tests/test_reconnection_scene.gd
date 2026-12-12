extends Control

## Phase 5: Interactive reconnection test scene
##
## Run this scene to manually test reconnection without full game setup.
## Simulates host/client interactions in a single process.

var reconnect_mgr: ReconnectManager
var log_text: TextEdit
var status_label: Label
var sessions_label: Label

var simulated_peer_id: int = 1001
var last_token: String = ""


func _ready() -> void:
	# Build simple UI
	var vbox := VBoxContainer.new()
	vbox.anchor_right = 1.0
	vbox.anchor_bottom = 1.0
	add_child(vbox)
	
	# Title
	var title := Label.new()
	title.text = "Phase 5 Reconnection Test"
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	
	# Status
	status_label = Label.new()
	status_label.text = "Ready"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(status_label)
	
	# Sessions
	sessions_label = Label.new()
	sessions_label.text = "Sessions: 0"
	sessions_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sessions_label)
	
	# Buttons
	var btn_container := HBoxContainer.new()
	btn_container.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_container)
	
	var btn_register := Button.new()
	btn_register.text = "1. Register Player"
	btn_register.pressed.connect(_on_register_pressed)
	btn_container.add_child(btn_register)
	
	var btn_disconnect := Button.new()
	btn_disconnect.text = "2. Disconnect"
	btn_disconnect.pressed.connect(_on_disconnect_pressed)
	btn_container.add_child(btn_disconnect)
	
	var btn_reconnect := Button.new()
	btn_reconnect.text = "3. Reconnect"
	btn_reconnect.pressed.connect(_on_reconnect_pressed)
	btn_container.add_child(btn_reconnect)
	
	var btn_clear := Button.new()
	btn_clear.text = "Clear Log"
	btn_clear.pressed.connect(_on_clear_log)
	btn_container.add_child(btn_clear)
	
	# Second row of buttons
	var btn_container2 := HBoxContainer.new()
	btn_container2.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_container2)
	
	var btn_invalid := Button.new()
	btn_invalid.text = "Test Invalid Token"
	btn_invalid.pressed.connect(_on_test_invalid_token)
	btn_container2.add_child(btn_invalid)
	
	var btn_duplicate := Button.new()
	btn_duplicate.text = "Test Duplicate"
	btn_duplicate.pressed.connect(_on_test_duplicate)
	btn_container2.add_child(btn_duplicate)
	
	var btn_expire := Button.new()
	btn_expire.text = "Force Expire"
	btn_expire.pressed.connect(_on_force_expire)
	btn_container2.add_child(btn_expire)
	
	# Log area
	log_text = TextEdit.new()
	log_text.editable = false
	log_text.custom_minimum_size = Vector2(0, 400)
	vbox.add_child(log_text)
	
	# Initialize reconnection manager
	reconnect_mgr = ReconnectManager.new(self)
	log_msg("ReconnectManager initialized")
	log_msg("Default reconnect window: %.1fs" % reconnect_mgr.reconnect_window)


func _process(delta: float) -> void:
	# Update manager
	reconnect_mgr.process(delta)
	
	# Update stats
	sessions_label.text = "Sessions: %d | Connected: %d | Disconnected: %d" % [
		reconnect_mgr.get_session_count(),
		reconnect_mgr.get_session_count() - reconnect_mgr.get_disconnected_count(),
		reconnect_mgr.get_disconnected_count()
	]


func _on_register_pressed() -> void:
	var player_info := {
		"name": "TestPlayer%d" % simulated_peer_id,
		"color": randi() % 6,
		"portrait": randi() % 5,
		"team": -1,
		"role": 0,
		"match_phase": "lobby"
	}
	
	var result := reconnect_mgr.register_player(simulated_peer_id, player_info)
	
	if result.success:
		last_token = result.token
		log_msg("✅ Registered peer %d" % simulated_peer_id)
		log_msg("   Token: %s..." % last_token.substr(0, 16))
		status_label.text = "Player registered (Peer %d)" % simulated_peer_id
	else:
		log_msg("❌ Registration failed: %s" % result.reason)
		status_label.text = "Registration failed"


func _on_disconnect_pressed() -> void:
	if not reconnect_mgr.has_session(simulated_peer_id):
		log_msg("⚠ No session to disconnect")
		return
	
	reconnect_mgr.on_peer_disconnected(simulated_peer_id)
	log_msg("🔌 Disconnected peer %d" % simulated_peer_id)
	status_label.text = "Disconnected (%.1fs to reconnect)" % reconnect_mgr.reconnect_window


func _on_reconnect_pressed() -> void:
	if last_token == "":
		log_msg("⚠ No token available for reconnection")
		return
	
	var new_peer_id := simulated_peer_id + 1
	var result := reconnect_mgr.attempt_reconnect(new_peer_id, last_token)
	
	if result.success:
		log_msg("✅ Reconnected as peer %d (was %d)" % [new_peer_id, simulated_peer_id])
		log_msg("   New token: %s..." % result.new_token.substr(0, 16))
		simulated_peer_id = new_peer_id
		last_token = result.new_token
		status_label.text = "Reconnected successfully"
		
		# Show restored state
		var state: Dictionary = result.session_data
		log_msg("   Restored: %s, Health=%d, Kills=%d" % [
			state.player_name,
			state.health,
			state.kills
		])
	else:
		log_msg("❌ Reconnection failed: %s" % result.reason)
		status_label.text = "Reconnection failed: %s" % result.reason


func _on_test_invalid_token() -> void:
	var fake_token := "0000000000000000000000000000000000000000000000000000000000000000"
	var result := reconnect_mgr.attempt_reconnect(9999, fake_token)
	
	if not result.success:
		log_msg("✅ Invalid token rejected: %s" % result.reason)
	else:
		log_msg("❌ Invalid token was accepted (BUG!)")


func _on_test_duplicate() -> void:
	if not reconnect_mgr.has_session(simulated_peer_id):
		log_msg("⚠ No active session to duplicate")
		return
	
	if not reconnect_mgr.is_peer_connected(simulated_peer_id):
		log_msg("⚠ Session not connected, can't test duplicate")
		return
	
	# Try to reconnect while still connected
	var result := reconnect_mgr.attempt_reconnect(simulated_peer_id + 1, last_token)
	
	if not result.success and result.reason == "duplicate_connection":
		log_msg("✅ Duplicate connection rejected")
	else:
		log_msg("❌ Duplicate connection allowed (BUG!)")


func _on_force_expire() -> void:
	if reconnect_mgr.get_disconnected_count() == 0:
		log_msg("⚠ No disconnected sessions to expire")
		return
	
	log_msg("⏱ Forcing expiration (processing 25 seconds)...")
	
	for i in range(25):
		reconnect_mgr.process(1.0)
		await get_tree().process_frame
	
	log_msg("✅ Expired sessions cleaned up")
	status_label.text = "Sessions expired"


func _on_clear_log() -> void:
	log_text.text = ""


func log_msg(message: String) -> void:
	var time := Time.get_ticks_msec() / 1000.0
	log_text.text += "[%.2fs] %s\n" % [time, message]
	
	# Auto-scroll to bottom
	await get_tree().process_frame
	log_text.scroll_vertical = 999999


## Simulate state capture
func _on_capture_state_pressed() -> void:
	if not reconnect_mgr.has_session(simulated_peer_id):
		log_msg("⚠ No session for state capture")
		return
	
	var state := {
		"alive": true,
		"health": randi() % 100,
		"armor": randi() % 50,
		"weapons": [0, 2, 5],
		"current_weapon": 2,
		"mag_ammo": randi() % 30,
		"reserve_ammo": {0: 60, 2: 12, 5: -1},
		"grenades": randi() % 4,
		"powerups": [],
		"score": randi() % 500,
		"kills": randi() % 20,
		"deaths": randi() % 10,
		"ctf_captures": 0,
		"match_phase": "playing",
		"last_position": Vector2(randf() * 1000, randf() * 500),
	}
	
	reconnect_mgr.capture_player_state(simulated_peer_id, state)
	log_msg("📸 Captured state: Health=%d, Kills=%d, Score=%d" % [
		state.health, state.kills, state.score
	])

