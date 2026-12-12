class_name ReconnectIntegration
extends RefCounted

## Phase 5: Integration layer for reconnection manager.
##
## This class provides RPC handlers and integration hooks for both
## the lobby (main.gd) and gameplay (game.gd) scenes.
##
## Usage in main.gd:
##   var reconnect_mgr: ReconnectManager
##   var reconnect_int: ReconnectIntegration
##
##   func _ready():
##     reconnect_mgr = ReconnectManager.new(self)
##     reconnect_int = ReconnectIntegration.new(self, reconnect_mgr)
##     reconnect_int.setup_lobby_rpcs()
##
##   func _process(delta):
##     reconnect_mgr.process(delta)
##
## Usage in game.gd:
##   var reconnect_mgr: ReconnectManager
##   var reconnect_int: ReconnectIntegration
##
##   func _ready():
##     reconnect_mgr = ReconnectManager.new(self)
##     reconnect_int = ReconnectIntegration.new(self, reconnect_mgr)
##     reconnect_int.setup_gameplay_rpcs()

var owner
var reconnect_mgr: ReconnectManager


func _init(owner_ref, manager: ReconnectManager) -> void:
	owner = owner_ref
	reconnect_mgr = manager


## ============================================================================
## LOBBY INTEGRATION (main.gd)
## ============================================================================

## Setup lobby-specific RPC handlers.
## Call this from main.gd _ready() after creating the manager.
func setup_lobby_rpcs() -> void:
	# RPCs are registered via add_user_signal or by defining @rpc functions
	# in the owner script. The integration layer provides the logic.
	pass


## Called when a player registers in the lobby.
## Issues a session token and broadcasts it back to the client.
func lobby_register_player(peer_id: int, player_info: Dictionary) -> void:
	if not owner.multiplayer.is_server():
		return
	
	var result := reconnect_mgr.register_player(peer_id, player_info)
	
	if result.success:
		# Send token back to client (securely, over their peer connection)
		owner.rpc_id(peer_id, "receive_session_token", result.token)
		print("ReconnectIntegration: Issued session token to peer %d" % peer_id)
	else:
		push_warning("ReconnectIntegration: Failed to register peer %d: %s" % [peer_id, result.reason])


## RPC: Client receives their session token.
## Store this locally for reconnection attempts.
## Add to main.gd:
##   @rpc("authority", "call_remote", "reliable")
##   func receive_session_token(token: String) -> void:
##     reconnect_int.on_receive_session_token(token)
func on_receive_session_token(token: String) -> void:
	# Store token locally for reconnection
	GameData.last_session_token = token
	print("ReconnectIntegration: Received session token (length: %d)" % token.length())


## RPC: Client attempts to reconnect with a token.
## Add to main.gd:
##   @rpc("any_peer", "call_remote", "reliable")
##   func attempt_reconnect(token: String) -> void:
##     reconnect_int.on_attempt_reconnect(token)
func on_attempt_reconnect(token: String) -> void:
	if not owner.multiplayer.is_server():
		return
	
	var sender_id: int = owner.multiplayer.get_remote_sender_id()
	var result := reconnect_mgr.attempt_reconnect(sender_id, token)
	
	if result.success:
		print("ReconnectIntegration: Peer %d reconnected (was %d)" % [sender_id, result.old_peer_id])
		
		# Send new token and restored state
		owner.rpc_id(sender_id, "reconnect_success", result.new_token, result.session_data)
		
		# Update lobby player list (move old_peer_id to new sender_id)
		if owner._lobby_players.has(result.old_peer_id):
			var player_data = owner._lobby_players[result.old_peer_id]
			owner._lobby_players.erase(result.old_peer_id)
			owner._lobby_players[sender_id] = player_data
			owner._broadcast_lobby()
	else:
		print("ReconnectIntegration: Reconnect failed for peer %d: %s" % [sender_id, result.reason])
		owner.rpc_id(sender_id, "reconnect_failed", result.reason)


## RPC: Client receives reconnection success.
## Add to main.gd:
##   @rpc("authority", "call_remote", "reliable")
##   func reconnect_success(new_token: String, session_data: Dictionary) -> void:
##     reconnect_int.on_reconnect_success(new_token, session_data)
func on_reconnect_success(new_token: String, session_data: Dictionary) -> void:
	GameData.last_session_token = new_token
	print("ReconnectIntegration: Reconnection successful, restored to lobby")
	owner._set_status("Reconnected successfully!")
	
	# Restore lobby state
	owner.menu_ui._show_only(owner._lobby_panel)
	owner.menu_lobby_setup._refresh_lobby_buttons()
	owner.menu_lobby_setup._refresh_lobby_list()


## RPC: Client receives reconnection failure.
## Add to main.gd:
##   @rpc("authority", "call_remote", "reliable")
##   func reconnect_failed(reason: String) -> void:
##     reconnect_int.on_reconnect_failed(reason)
func on_reconnect_failed(reason: String) -> void:
	print("ReconnectIntegration: Reconnection failed: %s" % reason)
	
	var message := "Reconnection failed"
	match reason:
		"invalid_token":
			message = "Invalid session token. Your session expired."
		"session_expired":
			message = "Reconnection window closed. Session expired."
		"too_many_attempts":
			message = "Too many reconnection attempts."
		"duplicate_connection":
			message = "Already connected from another device."
		_:
			message = "Reconnection failed: %s" % reason
	
	owner._set_status(message)
	GameData.last_session_token = ""


## Called when a peer disconnects in the lobby.
func lobby_peer_disconnected(peer_id: int) -> void:
	if not owner.multiplayer.is_server():
		return
	
	reconnect_mgr.on_peer_disconnected(peer_id)
	
	# Don't immediately remove from lobby - preserve for reconnection
	# The existing _on_peer_disconnected still removes from _lobby_players
	# but we keep the session alive


## ============================================================================
## GAMEPLAY INTEGRATION (game.gd)
## ============================================================================

## Setup gameplay-specific RPC handlers.
## Call this from game.gd _ready() after creating the manager.
func setup_gameplay_rpcs() -> void:
	pass


## Called when a player spawns in the game.
## Capture their initial state for potential reconnection.
func gameplay_player_spawned(peer_id: int, player_node: Node) -> void:
	if not owner.multiplayer.is_server():
		return
	
	var state := {
		"alive": true,
		"health": player_node.health,
		"armor": 0,
		"weapons": [0, 5],  # Rifle + pistol
		"current_weapon": 0,
		"mag_ammo": player_node.mag_ammo,
		"reserve_ammo": player_node._reserve.duplicate(),
		"grenades": player_node.grenades,
		"powerups": [],
		"score": 0,
		"kills": player_node.kills,
		"deaths": player_node.deaths,
		"ctf_captures": 0,
		"match_phase": "playing",
		"last_position": player_node.global_position,
	}
	
	reconnect_mgr.capture_player_state(peer_id, state)


## Periodically update player state (call from game.gd _process).
## Captures current gameplay state for all players.
func gameplay_update_states(delta: float) -> void:
	if not owner.multiplayer.is_server():
		return
	
	# Update every 0.5 seconds
	if not owner.has_meta("_reconnect_update_timer"):
		owner.set_meta("_reconnect_update_timer", 0.0)
	
	var timer: float = owner.get_meta("_reconnect_update_timer")
	timer += delta
	
	if timer >= 0.5:
		timer = 0.0
		owner.set_meta("_reconnect_update_timer", timer)
		
		# Capture state for all players
		for child in owner.players_node.get_children():
			if child.has_method("get"):
				var state := {
					"alive": child.alive,
					"health": child.health,
					"armor": 0,
					"weapons": [child.weapon],
					"current_weapon": child.weapon,
					"mag_ammo": child.mag_ammo,
					"reserve_ammo": child._reserve.duplicate() if child.has("_reserve") else {},
					"grenades": child.grenades,
					"powerups": [],
					"score": 0,
					"kills": child.kills,
					"deaths": child.deaths,
					"ctf_captures": 0,
					"match_phase": "playing",
					"last_position": child.global_position,
				}
				reconnect_mgr.capture_player_state(child.peer_id, state)
	else:
		owner.set_meta("_reconnect_update_timer", timer)


## RPC: Client attempts to reconnect during gameplay.
## Add to game.gd:
##   @rpc("any_peer", "call_remote", "reliable")
##   func attempt_gameplay_reconnect(token: String) -> void:
##     reconnect_int.on_attempt_gameplay_reconnect(token)
func on_attempt_gameplay_reconnect(token: String) -> void:
	if not owner.multiplayer.is_server():
		return
	
	var sender_id: int = owner.multiplayer.get_remote_sender_id()
	var result := reconnect_mgr.attempt_reconnect(sender_id, token)
	
	if result.success:
		print("ReconnectIntegration: Peer %d reconnected to gameplay (was %d)" % [sender_id, result.old_peer_id])
		
		# Send new token and full state restoration
		owner.rpc_id(sender_id, "gameplay_reconnect_success", result.new_token, result.session_data)
		
		# Respawn the player with restored state
		_restore_gameplay_state(sender_id, result.old_peer_id, result.session_data)
	else:
		print("ReconnectIntegration: Gameplay reconnect failed for peer %d: %s" % [sender_id, result.reason])
		owner.rpc_id(sender_id, "gameplay_reconnect_failed", result.reason)


## Restore a player's gameplay state after reconnection.
func _restore_gameplay_state(new_peer_id: int, old_peer_id: int, state: Dictionary) -> void:
	# Remove old player node if it exists
	var old_node = owner.players_node.get_node_or_null(str(old_peer_id))
	if old_node:
		old_node.queue_free()
	
	# Respawn at last known position
	var spawn_data := {
		"id": new_peer_id,
		"index": int(state.get("player_index", 1)),
		"name": str(state.get("player_name", "Player")),
		"color": int(state.get("color_index", 0)),
		"team": int(state.get("team", -1)),
	}
	
	owner.spawner.spawn(spawn_data)
	
	# Wait for spawn to complete, then restore state
	await owner.get_tree().process_frame
	
	var player_node = owner.players_node.get_node_or_null(str(new_peer_id))
	if player_node:
		# Restore gameplay state
		player_node.health = int(state.get("health", 100))
		player_node.kills = int(state.get("kills", 0))
		player_node.deaths = int(state.get("deaths", 0))
		player_node.grenades = int(state.get("grenades", 2))
		player_node.global_position = Vector2(state.get("last_position", Vector2.ZERO))
		
		if not bool(state.get("alive", true)):
			# Player was dead - start respawn timer
			player_node.alive = false
		
		print("ReconnectIntegration: Restored gameplay state for peer %d" % new_peer_id)


## RPC: Client receives gameplay reconnection success.
## Add to game.gd:
##   @rpc("authority", "call_remote", "reliable")
##   func gameplay_reconnect_success(new_token: String, session_data: Dictionary) -> void:
##     reconnect_int.on_gameplay_reconnect_success(new_token, session_data)
func on_gameplay_reconnect_success(new_token: String, session_data: Dictionary) -> void:
	GameData.last_session_token = new_token
	print("ReconnectIntegration: Gameplay reconnection successful")
	
	# Hide error screen if shown
	if owner.error_panel:
		owner.error_panel.visible = false
	
	# Show brief reconnection message
	if owner.message_label:
		owner.message_label.text = "Reconnected!"
		owner.message_label.visible = true


## RPC: Client receives gameplay reconnection failure.
## Add to game.gd:
##   @rpc("authority", "call_remote", "reliable")
##   func gameplay_reconnect_failed(reason: String) -> void:
##     reconnect_int.on_gameplay_reconnect_failed(reason)
func on_gameplay_reconnect_failed(reason: String) -> void:
	print("ReconnectIntegration: Gameplay reconnection failed: %s" % reason)
	GameData.last_session_token = ""
	
	# Show error and return to menu
	if owner._show_error:
		owner._show_error("Reconnection failed: %s\nReturning to lobby..." % reason)
	
	await owner.get_tree().create_timer(3.0).timeout
	owner._leave_game()


## Called when a peer disconnects during gameplay.
func gameplay_peer_disconnected(peer_id: int) -> void:
	if not owner.multiplayer.is_server():
		return
	
	reconnect_mgr.on_peer_disconnected(peer_id)
	
	# Mark player inactive but don't despawn yet
	var player_node = owner.players_node.get_node_or_null(str(peer_id))
	if player_node and player_node.has_method("set"):
		# Remove collision so they can't block movement
		player_node.set_collision_layer_value(1, false)
		player_node.set_collision_mask_value(1, false)
		
		# Make invulnerable (can't be attacked while disconnected)
		player_node.set_meta("_disconnected", true)
		
		# Visual indication
		if player_node.has_node("Sprite"):
			player_node.get_node("Sprite").modulate = Color(0.5, 0.5, 0.5, 0.5)
	
	print("ReconnectIntegration: Player %d disconnected, slot reserved for %.1fs" % [
		peer_id, reconnect_mgr.reconnect_window
	])


## ============================================================================
## CLIENT-SIDE RECONNECTION LOGIC
## ============================================================================

## Called when client detects disconnection.
## Attempts to reconnect if we have a valid token.
func client_attempt_reconnect() -> void:
	if owner.multiplayer.is_server():
		return
	
	var token: String = GameData.last_session_token if GameData.last_session_token != "" else ""
	
	if token == "":
		print("ReconnectIntegration: No session token available for reconnection")
		return
	
	print("ReconnectIntegration: Attempting to reconnect...")
	
	# Reconnect to same IP
	var ip := GameData.host_ip
	if ip == "":
		print("ReconnectIntegration: No host IP available")
		return
	
	# Create new ENet connection
	var peer := ENetMultiplayerPeer.new()
	var port := 7777  # TODO: Use actual port from main.gd
	var err := peer.create_client(ip, port)
	
	if err != OK:
		print("ReconnectIntegration: Failed to create client connection: %d" % err)
		return
	
	owner.multiplayer.multiplayer_peer = peer
	
	# Wait for connection
	await owner.multiplayer.connected_to_server
	
	# Send reconnection request
	if owner.has("_room_status"):
		# In lobby
		owner.rpc_id(1, "attempt_reconnect", token)
	else:
		# In game
		owner.rpc_id(1, "attempt_gameplay_reconnect", token)
