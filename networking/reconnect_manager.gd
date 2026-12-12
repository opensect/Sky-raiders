class_name ReconnectManager
extends RefCounted

## Phase 5: Multiplayer reconnection and session recovery.
##
## Implements secure client reconnection for the existing ENet architecture.
## Does NOT implement host migration.
##
## Architecture:
## - Cryptographically secure session tokens for reconnection
## - Host-authoritative player state restoration
## - Configurable reconnection windows
## - Automatic cleanup of expired sessions
##
## Lifecycle:
## 1. Client connects → host assigns session token
## 2. Client disconnects → host preserves session for reconnect_window
## 3. Client reconnects with token → host validates and restores state
## 4. Session expires → host cleans up reserved slot
##
## Security:
## - Tokens are 32-byte cryptographically random values
## - Host stores SHA256 hashes, not plaintext tokens
## - Tokens rotate after successful reconnection
## - Expired tokens are rejected
## - Duplicate active sessions are rejected

## Configuration
const RECONNECT_WINDOW_SEC: float = 20.0  # Initial disconnect grace period
const SESSION_TOKEN_LENGTH: int = 32      # Bytes of entropy for session tokens
const TOKEN_HASH_ALGO: String = "sha256"  # Hash algorithm for token storage
const MAX_RECONNECT_ATTEMPTS: int = 5     # Rate limit per session

## Player session state
class PlayerSession:
	var peer_id: int = 0                  ## Current ENet peer ID
	var session_token_hash: String = ""   ## SHA256 of session token
	var player_name: String = ""
	var color_index: int = 0
	var portrait: int = 0
	var team: int = -1                    ## -1 auto, 0 red, 1 blue
	var role: int = 0                     ## Skyfall role (0-3)
	
	## Connection state
	var connected: bool = false
	var last_seen_time: float = 0.0       ## OS.get_ticks_msec()
	var disconnect_time: float = -1.0     ## When disconnect detected
	var reconnect_expires_at: float = -1.0 ## When session expires
	
	## Gameplay state (preserved during disconnect)
	var alive: bool = true
	var health: int = 100
	var armor: int = 0
	var weapons: Array = []               ## [weapon_id, ...]
	var current_weapon: int = 0
	var mag_ammo: int = 30
	var reserve_ammo: Dictionary = {}     ## {weapon_id: ammo}
	var grenades: int = 2
	var powerups: Array = []              ## [powerup_kind, ...]
	var score: int = 0
	var kills: int = 0
	var deaths: int = 0
	var ctf_captures: int = 0             ## CTF mode only
	
	## Match context
	var match_phase: String = "lobby"     ## "lobby", "countdown", "playing", "ended"
	var spawn_position: Vector2 = Vector2.ZERO
	var last_position: Vector2 = Vector2.ZERO
	
	## Reconnection tracking
	var reconnect_attempt_count: int = 0
	var token_issued_at: float = 0.0

	func _init(pid: int, name: String, color: int, port: int, tm: int, rl: int) -> void:
		peer_id = pid
		player_name = name
		color_index = color
		portrait = port
		team = tm
		role = rl
		connected = true
		last_seen_time = Time.get_ticks_msec()

## Session registry
var _sessions: Dictionary = {}  # peer_id -> PlayerSession
var _token_to_peer: Dictionary = {}  # token_hash -> peer_id (reverse lookup)

## Configuration (can be overridden)
var reconnect_window: float = RECONNECT_WINDOW_SEC

## Owner reference (main.gd or game.gd)
var owner


func _init(owner_ref) -> void:
	owner = owner_ref


## ============================================================================
## SESSION CREATION AND MANAGEMENT
## ============================================================================

## Register a newly connected player and issue a session token.
## Returns: {token: String, success: bool, reason: String}
func register_player(peer_id: int, player_info: Dictionary) -> Dictionary:
	if _sessions.has(peer_id):
		push_warning("ReconnectManager: Player %d already registered" % peer_id)
		return {"success": false, "reason": "already_registered"}
	
	var session := PlayerSession.new(
		peer_id,
		str(player_info.get("name", "Player")),
		int(player_info.get("color", 0)),
		int(player_info.get("portrait", 0)),
		int(player_info.get("team", -1)),
		int(player_info.get("role", 0))
	)
	
	# Generate cryptographically secure session token
	var token := _generate_session_token()
	var token_hash := _hash_token(token)
	
	session.session_token_hash = token_hash
	session.token_issued_at = Time.get_ticks_msec()
	session.match_phase = str(player_info.get("match_phase", "lobby"))
	
	_sessions[peer_id] = session
	_token_to_peer[token_hash] = peer_id
	
	print("ReconnectManager: Registered player %d (%s) with session token" % [peer_id, session.player_name])
	
	return {
		"success": true,
		"token": token,
		"peer_id": peer_id
	}


## Update session when peer reconnects with a valid token.
## Returns: {success: bool, reason: String, old_peer_id: int, session_data: Dictionary}
func attempt_reconnect(new_peer_id: int, token: String) -> Dictionary:
	var token_hash := _hash_token(token)
	
	# Validate token exists
	if not _token_to_peer.has(token_hash):
		return {"success": false, "reason": "invalid_token"}
	
	var old_peer_id: int = _token_to_peer[token_hash]
	
	# Session must exist
	if not _sessions.has(old_peer_id):
		push_error("ReconnectManager: Token maps to non-existent session %d" % old_peer_id)
		_token_to_peer.erase(token_hash)
		return {"success": false, "reason": "session_not_found"}
	
	var session: PlayerSession = _sessions[old_peer_id]
	
	# Check expiration
	var now := Time.get_ticks_msec()
	if session.reconnect_expires_at > 0 and now > session.reconnect_expires_at:
		print("ReconnectManager: Session %d expired (reconnect window closed)" % old_peer_id)
		_cleanup_session(old_peer_id)
		return {"success": false, "reason": "session_expired"}
	
	# Check rate limit
	if session.reconnect_attempt_count >= MAX_RECONNECT_ATTEMPTS:
		print("ReconnectManager: Session %d exceeded reconnect attempts" % old_peer_id)
		return {"success": false, "reason": "too_many_attempts"}
	
	# Reject duplicate active connection
	if session.connected:
		push_warning("ReconnectManager: Session %d still marked connected" % old_peer_id)
		return {"success": false, "reason": "duplicate_connection"}
	
	# Accept reconnection
	session.reconnect_attempt_count += 1
	session.peer_id = new_peer_id
	session.connected = true
	session.last_seen_time = now
	session.disconnect_time = -1.0
	session.reconnect_expires_at = -1.0
	
	# Rotate token for security
	var new_token := _generate_session_token()
	var new_token_hash := _hash_token(new_token)
	
	_token_to_peer.erase(token_hash)
	session.session_token_hash = new_token_hash
	session.token_issued_at = now
	_token_to_peer[new_token_hash] = new_peer_id
	
	# Move session to new peer_id
	_sessions.erase(old_peer_id)
	_sessions[new_peer_id] = session
	
	print("ReconnectManager: Player %d (%s) reconnected as peer %d" % [old_peer_id, session.player_name, new_peer_id])
	
	return {
		"success": true,
		"old_peer_id": old_peer_id,
		"new_peer_id": new_peer_id,
		"new_token": new_token,
		"session_data": _serialize_session(session)
	}


## Mark a player as disconnected and start the reconnection timer.
func on_peer_disconnected(peer_id: int) -> void:
	if not _sessions.has(peer_id):
		return
	
	var session: PlayerSession = _sessions[peer_id]
	
	if not session.connected:
		push_warning("ReconnectManager: Peer %d already marked disconnected" % peer_id)
		return
	
	session.connected = false
	session.disconnect_time = Time.get_ticks_msec()
	session.reconnect_expires_at = session.disconnect_time + (reconnect_window * 1000.0)
	
	print("ReconnectManager: Player %d (%s) disconnected, reconnect window: %.1fs" % [
		peer_id, session.player_name, reconnect_window
	])


## Clean up expired sessions (call from _process).
func process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	var expired: Array = []
	
	for peer_id in _sessions.keys():
		var session: PlayerSession = _sessions[peer_id]
		
		# Check expiration
		if not session.connected and session.reconnect_expires_at > 0:
			if now > session.reconnect_expires_at:
				expired.append(peer_id)
	
	# Clean up expired sessions
	for peer_id in expired:
		print("ReconnectManager: Session %d expired after %.1fs" % [
			peer_id, reconnect_window
		])
		_cleanup_session(peer_id)


## Remove a session completely (expired or player left).
func remove_session(peer_id: int) -> void:
	_cleanup_session(peer_id)


## Update the reconnection window (seconds).
func set_reconnect_window(seconds: float) -> void:
	reconnect_window = clampf(seconds, 5.0, 300.0)
	print("ReconnectManager: Reconnect window set to %.1fs" % reconnect_window)


## ============================================================================
## STATE SYNCHRONIZATION
## ============================================================================

## Capture current gameplay state for a player.
func capture_player_state(peer_id: int, state: Dictionary) -> void:
	if not _sessions.has(peer_id):
		return
	
	var session: PlayerSession = _sessions[peer_id]
	
	# Update gameplay state
	session.alive = bool(state.get("alive", true))
	session.health = clampi(int(state.get("health", 100)), 0, 100)
	session.armor = clampi(int(state.get("armor", 0)), 0, 100)
	session.weapons = Array(state.get("weapons", []))
	session.current_weapon = int(state.get("current_weapon", 0))
	session.mag_ammo = int(state.get("mag_ammo", 30))
	session.reserve_ammo = Dictionary(state.get("reserve_ammo", {}))
	session.grenades = clampi(int(state.get("grenades", 2)), 0, 4)
	session.powerups = Array(state.get("powerups", []))
	session.score = int(state.get("score", 0))
	session.kills = int(state.get("kills", 0))
	session.deaths = int(state.get("deaths", 0))
	session.ctf_captures = int(state.get("ctf_captures", 0))
	session.last_position = Vector2(state.get("last_position", Vector2.ZERO))
	
	session.last_seen_time = Time.get_ticks_msec()


## Update match phase for all sessions.
func set_match_phase(phase: String) -> void:
	for session in _sessions.values():
		session.match_phase = phase


## Get restored state for a reconnected player.
func get_restored_state(peer_id: int) -> Dictionary:
	if not _sessions.has(peer_id):
		return {}
	
	return _serialize_session(_sessions[peer_id])


## ============================================================================
## QUERY AND DIAGNOSTICS
## ============================================================================

## Check if a player has an active session.
func has_session(peer_id: int) -> bool:
	return _sessions.has(peer_id)


## Check if a player is currently connected.
func is_peer_connected(peer_id: int) -> bool:
	if not _sessions.has(peer_id):
		return false
	return _sessions[peer_id].connected


## Get session count.
func get_session_count() -> int:
	return _sessions.size()


## Get disconnected player count.
func get_disconnected_count() -> int:
	var count := 0
	for session in _sessions.values():
		if not session.connected:
			count += 1
	return count


## Get all active session peer IDs.
func get_active_peer_ids() -> Array:
	var ids: Array = []
	for peer_id in _sessions.keys():
		if _sessions[peer_id].connected:
			ids.append(peer_id)
	return ids


## Get all sessions (for debugging).
func get_all_sessions() -> Dictionary:
	return _sessions.duplicate()


## ============================================================================
## INTERNAL HELPERS
## ============================================================================

## Generate a cryptographically secure session token.
func _generate_session_token() -> String:
	var crypto := Crypto.new()
	var random_bytes := crypto.generate_random_bytes(SESSION_TOKEN_LENGTH)
	
	# Encode as hex string for transmission
	var token := ""
	for byte in random_bytes:
		token += "%02x" % byte
	
	return token


## Hash a session token for storage.
func _hash_token(token: String) -> String:
	var crypto := Crypto.new()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(token.to_utf8_buffer())
	var hash := ctx.finish()
	
	# Return hex string
	var hash_str := ""
	for byte in hash:
		hash_str += "%02x" % byte
	
	return hash_str


## Serialize session data for network transmission.
func _serialize_session(session: PlayerSession) -> Dictionary:
	return {
		"peer_id": session.peer_id,
		"player_name": session.player_name,
		"color_index": session.color_index,
		"portrait": session.portrait,
		"team": session.team,
		"role": session.role,
		"alive": session.alive,
		"health": session.health,
		"armor": session.armor,
		"weapons": session.weapons.duplicate(),
		"current_weapon": session.current_weapon,
		"mag_ammo": session.mag_ammo,
		"reserve_ammo": session.reserve_ammo.duplicate(),
		"grenades": session.grenades,
		"powerups": session.powerups.duplicate(),
		"score": session.score,
		"kills": session.kills,
		"deaths": session.deaths,
		"ctf_captures": session.ctf_captures,
		"match_phase": session.match_phase,
		"last_position": session.last_position,
	}


## Clean up a session and free resources.
func _cleanup_session(peer_id: int) -> void:
	if not _sessions.has(peer_id):
		return
	
	var session: PlayerSession = _sessions[peer_id]
	
	# Remove reverse token lookup
	if session.session_token_hash != "":
		_token_to_peer.erase(session.session_token_hash)
	
	_sessions.erase(peer_id)
	
	print("ReconnectManager: Cleaned up session for peer %d" % peer_id)
