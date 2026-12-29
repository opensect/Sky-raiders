class_name PlayerSync
extends RefCounted


# PHASE 2: Advanced multiplayer movement synchronization
# - Client-side input prediction with sequence numbers
# - Host-authoritative movement simulation
# - Improved snapshot interpolation with adaptive buffering
# - Reconciliation with correction thresholds
# - Network resilience (packet loss, jitter, reordering)


var p # the owner (player/player.gd)

# Token bucket rate limiting for server snapshot acceptance
var _server_snapshot_tokens: float = 8.0
var _server_snapshot_last_refill: float = 0.0

# PHASE 2: Input prediction system
var _input_sequence: int = 0 # Local input sequence counter
var _pending_inputs: Array = [] # Unacknowledged inputs: {seq, mx, my, jh, jp, ff, aim, face, timestamp}
const MAX_PENDING_INPUTS := 90 # ~1.5s at 60 FPS
var _last_acked_input: int = -1 # Last input sequence acknowledged by host

# PHASE 2: Snapshot replication config
var _snapshot_rate: float = PhysicsConfig.SNAPSHOT_INTERVAL # Adaptive: 15-30 Hz
const SNAPSHOT_RATE_GOOD := 0.033 # 30 Hz
const SNAPSHOT_RATE_MODERATE := 0.05 # 20 Hz
const SNAPSHOT_RATE_POOR := 0.067 # 15 Hz

# PHASE 2: Interpolation improvements
const INTERP_BUFFER_MIN := 0.08 # 80ms minimum
const INTERP_BUFFER_MAX := 0.25 # 250ms maximum
const INTERP_ADJUST_RATE := 0.01 # 10ms per 0.5s max change
const INTERP_ADJUST_INTERVAL := 0.5

# PHASE 2: Reconciliation thresholds
const RECONCILE_THRESHOLD_SMALL := 2.0 # Smooth correction
const RECONCILE_THRESHOLD_MEDIUM := 50.0 # Blended correction
const RECONCILE_THRESHOLD_LARGE := 300.0 # Hard snap
const RECONCILE_BLEND_SPEED := 60.0 # px/s base blend speed
const RECONCILE_BLEND_FACTOR := 0.2 # fraction of error per frame


func _init(owner) -> void:
	p = owner


# PHASE 2: Send movement input (client) or authoritative state (host)
func _send_move_snapshot(force: bool = false) -> void:
	if not p.is_local_player():
		return
	if not p.multiplayer.has_multiplayer_peer():
		return
	if p.multiplayer.get_peers().is_empty():
		return
	
	p._move_snap_seq += 1
	var stamp := Time.get_ticks_msec() / 1000.0
	var payload: Dictionary
	
	if p.multiplayer.is_server():
		# Host sends authoritative state
		payload = _build_state_snapshot(p._move_snap_seq, stamp)
	else:
		# PHASE 2: Client sends input intent with sequence number
		_input_sequence += 1
		payload = {
			"seq": p._move_snap_seq,
			"input_seq": _input_sequence, # PHASE 2: Input sequence for prediction
			"st": stamp,
			"id": p.peer_id,
			"mx": p._move_axis,
			"my": p._move_stick_y,
			"jh": p._jump_held,
			"jp": p._net_jump_pending,
			"ff": p._fast_fall,
			"aim": p.aim_angle,
			"face": p.facing,
			"resp": p._net_respawn_pending,
			"fire": p._want_fire,
			"rel": p.reloading,
			"wpn": p.weapon,
		}
		
		# PHASE 2: Store this input for reconciliation
		_store_pending_input(payload)
	
	p.rpc("receive_move_snapshot", payload)
	p._net_jump_pending = false
	p._net_respawn_pending = false
	
	if force:
		p._move_snap_timer = 0.0


# PHASE 2: Store pending input for reconciliation
func _store_pending_input(input: Dictionary) -> void:
	_pending_inputs.append({
		"seq": input["input_seq"],
		"mx": input["mx"],
		"my": input["my"],
		"jh": input["jh"],
		"jp": input["jp"],
		"ff": input["ff"],
		"aim": input["aim"],
		"face": input["face"],
		"timestamp": Time.get_ticks_msec() / 1000.0,
	})
	
	# Bounded history
	while _pending_inputs.size() > MAX_PENDING_INPUTS:
		_pending_inputs.pop_front()


# PHASE 2: Reconcile against authoritative state
func _reconcile_pending_inputs(acked_seq: int) -> void:
	if acked_seq <= _last_acked_input:
		return
	
	_last_acked_input = acked_seq
	
	# Remove acknowledged inputs
	var i := 0
	while i < _pending_inputs.size():
		var inp: Dictionary = _pending_inputs[i]
		if int(inp["seq"]) <= acked_seq:
			_pending_inputs.remove_at(i)
		else:
			i += 1
	
	# PHASE 2: Replay unacknowledged inputs
	# This is where client-side prediction reconciliation would replay
	# remaining inputs after server correction. For now, we rely on
	# the smooth correction system in apply_authoritative_correction.


func _build_state_snapshot(seq: int, stamp: float) -> Dictionary:
	return {
		"seq": seq, "st": stamp,
		"prot": 1 if p._spawn_protect_timer > 0.0 else 0,
		"id": p.peer_id,
		"jet": 1 if p._jetpacking else 0, "fire": 1 if p._want_fire else 0,
		"rel": 1 if p.reloading else 0, "air": 1 if not p.is_on_floor() else 0,
		"p": p.position, "v": p.velocity,
		"aim": p.aim_angle, "face": p.facing, "wpn": p.weapon,
		"hp": p.health, "k": p.kills, "d": p.deaths, "al": p.alive,
		"fuel": p.fuel, "ls": p.life_state, "mag": p.mag_ammo,
		"gr": p.grenades, "sf": p._shots_fired, "sh": p._shots_hit,
		"shd": p.shield_timer, "spd": p.speed_timer,
		"inv": p.invisibility_timer, "jb": p.jetpack_boost_timer,
		"ab": p.active_boost_kind, "cf": p.carrying_flag,
		"sb": p.stored_boosts.duplicate(),
		"own": p._owned_extra.duplicate(),
		"res": p._reserve.duplicate(),
		"mm": p._mag_memory.duplicate(),
		"ack_input": _last_acked_input if p.multiplayer.is_server() else -1, # PHASE 2: Host acknowledges last processed input
	}


func send_authoritative_snapshot() -> void:
	if not p.multiplayer.is_server() or not p.multiplayer.has_multiplayer_peer():
		return
	if p.multiplayer.get_peers().is_empty():
		return
	p._server_snap_seq += 1
	var payload := _build_state_snapshot(p._server_snap_seq, Time.get_ticks_msec() / 1000.0)
	for peer_id in p.multiplayer.get_peers():
		p.rpc_id(int(peer_id), "receive_move_snapshot", payload)


func receive_move_snapshot(snap: Dictionary) -> void:
	# PHASE 2: Enhanced packet validation
	if snap.size() > 50: # Increased for new fields
		return
	
	var sender: int = p.multiplayer.get_remote_sender_id()
	if sender != 0:
		if p.multiplayer.is_server():
			# Host accepts input only from owner
			if sender != p.peer_id:
				return
		else:
			# Clients accept only host state
			if sender != 1:
				return
	
	# Local player ignores snapshots except from host
	if p.is_local_player() and (p.multiplayer.is_server() or sender != 1):
		return
	
	# Player ID validation
	var snap_id := int(snap.get("id", 0))
	if snap_id != 0 and snap_id != p.peer_id:
		return
	
	# PHASE 2: Type and bounds validation
	var pos_value = snap.get("p", p.position)
	var vel_value = snap.get("v", Vector2.ZERO)
	var aim_value = snap.get("aim", p.aim_angle)
	
	if typeof(pos_value) != TYPE_VECTOR2 or typeof(vel_value) != TYPE_VECTOR2:
		return
	if typeof(aim_value) not in [TYPE_INT, TYPE_FLOAT]:
		return
	
	var packet_pos: Vector2 = pos_value
	var packet_vel: Vector2 = vel_value
	var packet_aim := float(aim_value)
	
	if not is_finite(packet_pos.x) or not is_finite(packet_pos.y):
		return
	if not is_finite(packet_vel.x) or not is_finite(packet_vel.y) or not is_finite(packet_aim):
		return
	if packet_pos.length() > 50000.0 or packet_vel.length() > 10000.0:
		return
	
	# Server-side rate limiting
	if p.multiplayer.is_server() and sender > 0 and not _consume_server_snapshot_token():
		return
	
	# Gameplay state validation (unchanged)
	var sb_value = snap.get("sb", p.stored_boosts)
	if typeof(sb_value) != TYPE_ARRAY or sb_value.size() > 3:
		return
	
	var owned_value = snap.get("own", p._owned_extra)
	if typeof(owned_value) != TYPE_ARRAY or owned_value.size() > 4:
		return
	
	var owned_extra: Array = []
	for value in owned_value:
		if typeof(value) != TYPE_INT or value < 1 or value > 4 or owned_extra.has(value):
			return
		owned_extra.append(value)
	
	var reserve_value = snap.get("res", p._reserve)
	if typeof(reserve_value) != TYPE_DICTIONARY or reserve_value.size() != p.RESERVE_DEFAULT.size():
		return
	
	var reserve: Dictionary = {}
	for weapon_id in p.RESERVE_DEFAULT:
		var reserve_amount = reserve_value.get(weapon_id)
		if typeof(reserve_amount) != TYPE_INT:
			return
		var reserve_cap := int(p.RESERVE_DEFAULT[weapon_id])
		if (reserve_cap == -1 and reserve_amount != -1) or (reserve_cap >= 0 and (reserve_amount < 0 or reserve_amount > reserve_cap)):
			return
		reserve[weapon_id] = reserve_amount
	
	var memory_value = snap.get("mm", p._mag_memory)
	if typeof(memory_value) != TYPE_DICTIONARY or memory_value.size() != p.WEAPONS.size():
		return
	
	var mag_memory: Dictionary = {}
	for weapon_id in p.WEAPONS.size():
		var memory_amount = memory_value.get(weapon_id)
		var mag_cap := int(p.WEAPONS[weapon_id].get("mag", 0))
		if typeof(memory_amount) != TYPE_INT or memory_amount < 0 or memory_amount > mag_cap:
			return
		mag_memory[weapon_id] = memory_amount
	
	var seq := int(snap.get("seq", 0))
	
	# PHASE 2: Improved delivery tracking with duplicate/OOO detection
	if seq == p._last_snap_seq:
		p._net_dup_count += 1
		return
	if seq < p._last_snap_seq:
		p._net_ooo_count += 1
		return
	if p._last_snap_seq >= 0 and seq > p._last_snap_seq + 1:
		p._net_lost_count += seq - p._last_snap_seq - 1
	
	p._last_snap_seq = seq
	p._net_recv_count += 1
	
	var now := Time.get_ticks_msec() / 1000.0
	
	# Updates-per-second tracking
	if p._net_ups_window_start <= 0.0:
		p._net_ups_window_start = now
	p._net_ups_count += 1
	if now - p._net_ups_window_start >= 1.0:
		p._net_ups = float(p._net_ups_count) / (now - p._net_ups_window_start)
		p._net_ups_count = 0
		p._net_ups_window_start = now
	
	# HOST BRANCH: Accept owner input and simulate movement
	if p.multiplayer.is_server() and sender > 0:
		_accept_owner_input(snap, sender, packet_aim, now)
		return
	
	# CLIENT/REMOTE BRANCH: Apply authoritative state
	var local_owner: bool = p.is_local_player()
	p.sync_position = packet_pos
	p.sync_velocity = packet_vel
	if not local_owner:
		p.aim_angle = wrapf(packet_aim, -PI, PI)
	
	var packet_facing := int(snap.get("face", p.facing))
	if not local_owner:
		p.facing = -1 if packet_facing < 0 else 1
	
	# Synced gameplay state
	p._remote_jetpacking = bool(int(snap.get("jet", 1 if p._remote_jetpacking else 0)))
	p._remote_firing = bool(int(snap.get("fire", 1 if p._remote_firing else 0)))
	p._remote_reloading = bool(int(snap.get("rel", 1 if p._remote_reloading else 0)))
	p._remote_airborne = bool(int(snap.get("air", 1 if p._remote_airborne else 0)))
	
	var new_weapon := int(snap.get("wpn", p.weapon))
	if not local_owner and new_weapon != p.weapon and new_weapon >= 0 and new_weapon < p.WEAPONS.size():
		p.weapon = new_weapon
		p._switch_dip_timer = 0.15
		p._update_gun_texture()
	
	# Remote muzzle flash
	if p._remote_firing:
		p._muzzle_timer = maxf(p._muzzle_timer, 0.25)
	
	# Apply authoritative gameplay state
	p.health = clampi(int(snap.get("hp", p.health)), 0, 100)
	p.kills = clampi(int(snap.get("k", p.kills)), 0, 1000000)
	p.deaths = clampi(int(snap.get("d", p.deaths)), 0, 1000000)
	p.alive = bool(snap.get("al", p.alive))
	p.fuel = clampf(float(snap.get("fuel", p.fuel)), 0.0, p.FUEL_MAX)
	p.life_state = clampi(int(snap.get("ls", p.life_state)), 0, 3)
	var ammo_weapon := clampi(int(snap.get("wpn", p.weapon)), 0, p.WEAPONS.size() - 1)
	if not local_owner:
		p.mag_ammo = clampi(int(snap.get("mag", p.mag_ammo)), 0, int(p.WEAPONS[ammo_weapon]["mag"]))
	p.grenades = clampi(int(snap.get("gr", p.grenades)), 0, 4)
	p._owned_extra = owned_extra
	p._reserve = reserve
	p._mag_memory = mag_memory
	# The owner generates shot IDs locally. Replacing this counter with a
	# delayed host snapshot reuses IDs and makes the host reject new shots.
	if not local_owner:
		p._shots_fired = clampi(int(snap.get("sf", p._shots_fired)), 0, 1000000)
	p._shots_hit = clampi(int(snap.get("sh", p._shots_hit)), 0, p._shots_fired)
	
	# Power-up state
	p.shield_timer = clampf(float(snap.get("shd", p.shield_timer)), 0.0, 7.0)
	p.speed_timer = clampf(float(snap.get("spd", p.speed_timer)), 0.0, 8.0)
	p.invisibility_timer = clampf(float(snap.get("inv", p.invisibility_timer)), 0.0, 10.0)
	p.jetpack_boost_timer = clampf(float(snap.get("jb", p.jetpack_boost_timer)), 0.0, 15.0)
	p.active_boost_kind = clampi(int(snap.get("ab", p.active_boost_kind)), 0, 13)
	p.carrying_flag = int(snap.get("cf", p.carrying_flag))
	
	var sb: Array = sb_value
	p.stored_boosts.clear()
	for v in sb:
		var boost_kind := int(v)
		if boost_kind in [8, 9, 10, 11, 12, 13] and not p.stored_boosts.has(boost_kind):
			p.stored_boosts.append(boost_kind)
	
	var sender_t := float(snap.get("st", now))
	
	# PHASE 2: Adaptive interpolation delay with jitter tracking
	if p._prev_snap_sender_t >= 0.0 and now - p._last_snap_receipt <= 0.5:
		var arrival_gap = now - p._prev_snap_receipt_t
		var sender_gap = sender_t - p._prev_snap_sender_t
		var jitter := absf(arrival_gap - sender_gap)
		p._jitter_ewma = lerpf(p._jitter_ewma, jitter, 0.1)
		
		if now >= p._interp_delay_next_adjust:
			var target := clampf(INTERP_BUFFER_MIN + 1.5 * p._jitter_ewma, INTERP_BUFFER_MIN, INTERP_BUFFER_MAX)
			p._interp_delay = move_toward(p._interp_delay, target, INTERP_ADJUST_RATE)
			p._interp_delay_next_adjust = now + INTERP_ADJUST_INTERVAL
	else:
		p._jitter_ewma = 0.0
	
	p._prev_snap_sender_t = sender_t
	p._prev_snap_receipt_t = now
	
	# Spawn protection
	if int(snap.get("prot", 0)) == 1:
		p._spawn_protect_timer = p.SPAWN_PROTECTION
	
	# LOCAL PLAYER BRANCH: Reconciliation
	if p.is_local_player():
		# PHASE 2: Process input acknowledgement
		var ack_input := int(snap.get("ack_input", -1))
		if ack_input > 0:
			_reconcile_pending_inputs(ack_input)
		
		p.player_sync.apply_authoritative_correction(packet_pos, packet_vel, seq)
		return
	
	# REMOTE PLAYER BRANCH: Interpolation buffer
	# Resync detection (join/rejoin/long gap)
	if p._snapshots.is_empty() or now - p._last_snap_receipt > 0.5:
		p._snap_resync = true
	
	p._last_snap_receipt = now
	p._snapshots.append({"t": sender_t, "p": packet_pos, "v": packet_vel, "rt": now})
	
	# PHASE 2: Improved buffer pruning
	var newest_t := sender_t
	# Keep at least 2 snapshots for interpolation
	while p._snapshots.size() > 24:
		p._snapshots.pop_front()
	# Prune stale snapshots (>1s old)
	while p._snapshots.size() > 2 and newest_t - float((p._snapshots[0] as Dictionary)["t"]) > 1.0:
		p._snapshots.pop_front()


func _accept_owner_input(snap: Dictionary, sender: int, packet_aim: float, now: float) -> void:
	# PHASE 2: Track last processed input sequence for acknowledgement
	var input_seq := int(snap.get("input_seq", -1))
	if input_seq > _last_acked_input:
		_last_acked_input = input_seq
	
	# Respawn handling
	if bool(snap.get("resp", false)):
		var game = p.get_game_node()
		var mode := int(game.game_mode) if game != null else 0
		if p.alive or mode == 2 or mode == 3 or now - p._net_server_death_at < 2.5:
			return
		p.player_health._respawn()
		p._net_last_input_at = now
		p._net_respawn_pending = false
		p.player_sync.send_authoritative_snapshot()
		return
	
	# PHASE 2: Validate input ranges
	var mx := float(snap.get("mx", 0.0))
	var my := float(snap.get("my", 0.0))
	if not is_finite(mx) or not is_finite(my) or absf(mx) > 1.05 or absf(my) > 1.05:
		return
	
	# Apply bounded input
	p._move_axis = clampf(mx, -1.0, 1.0)
	p._move_mag = absf(p._move_axis)
	p._move_stick_y = clampf(my, -1.0, 1.0)
	p._jump_held = bool(snap.get("jh", false))
	p._net_jump_edge_pending = p._net_jump_edge_pending or bool(snap.get("jp", false))
	p._fast_fall = bool(snap.get("ff", false))
	p._aiming = true
	p.aim_angle = wrapf(packet_aim, -PI, PI)
	
	var face_value := int(snap.get("face", p.facing))
	p.facing = -1 if face_value < 0 else 1
	p._remote_firing = bool(snap.get("fire", false))
	p._net_last_input_at = now
	
	var game = p.get_game_node()
	if bool(snap.get("rel", false)):
		p.player_weapons.start_reload()
	
	# Weapon switching validation
	var requested_weapon := int(snap.get("wpn", p.weapon))
	if requested_weapon >= 0 and requested_weapon < p.WEAPONS.size() and requested_weapon in p.player_weapons.owned_weapons():
		if requested_weapon != p.weapon:
			var reloading_weapon: int = p.weapon
			var was_reloading: bool = p.reloading
			p._mag_memory[p.weapon] = p.mag_ammo
			p.player_weapons._refund_reload()
			p.weapon = requested_weapon
			p.mag_ammo = int(p._mag_memory.get(requested_weapon, int(p.WEAPONS[requested_weapon]["mag"])))
			p.reloading = false
			p.weapon_state = 0
			if was_reloading and game != null:
				game.shooting_sync.cancel_reload(sender, reloading_weapon)
	
	if game != null:
		game.shooting_sync.observe_player_snapshot(sender, p.weapon, p.mag_ammo, p.reloading)
	
	if int(snap.get("prot", 0)) == 1:
		p._spawn_protect_timer = p.SPAWN_PROTECTION


func _consume_server_snapshot_token() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if _server_snapshot_last_refill <= 0.0:
		_server_snapshot_last_refill = now
	var elapsed := maxf(0.0, now - _server_snapshot_last_refill)
	_server_snapshot_tokens = minf(8.0, _server_snapshot_tokens + elapsed * 45.0)
	_server_snapshot_last_refill = now
	if _server_snapshot_tokens < 1.0:
		return false
	_server_snapshot_tokens -= 1.0
	return true


# PHASE 2: Enhanced reconciliation with correction thresholds
func apply_authoritative_correction(auth_pos: Vector2, auth_vel: Vector2, corr_seq: int) -> void:
	if not p.is_local_player():
		return
	
	var sender: int = p.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	
	# Ignore stale corrections
	if corr_seq <= p._last_corr_seq:
		return
	p._last_corr_seq = corr_seq
	
	var dist = p.position.distance_to(auth_pos)
	
	# PHASE 2: Tiered correction strategy
	if dist > RECONCILE_THRESHOLD_LARGE:
		# Large error: Hard snap (teleport/respawn)
		p.position = auth_pos
		p.velocity = auth_vel
		p._reconcile_active = false
		# Clear prediction buffer on large correction
		_pending_inputs.clear()
		return
	
	if dist < RECONCILE_THRESHOLD_SMALL:
		# Very small error: Ignore
		p._reconcile_active = false
		return
	
	# PHASE 2: Medium/small error: Smooth blend
	p._reconcile_target = auth_pos
	p._reconcile_active = true


func get_net_stats() -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	return {
		"recv": p._net_recv_count,
		"lost": p._net_lost_count,
		"dup": p._net_dup_count,
		"ooo": p._net_ooo_count,
		"ups": p._net_ups,
		"buf": p._snapshots.size(),
		"delay_ms": p._interp_delay * 1000.0,
		"jitter_ms": p._jitter_ewma * 1000.0,
		"extrap_ms": p._net_extrap_s * 1000.0,
		"gap_ms": (now - p._last_snap_receipt) * 1000.0 if p._last_snap_receipt > 0.0 else 0.0,
		"auth_pos": p.sync_position,
		"pos": p.position,
		"jet": p._remote_jetpacking,
		"fire": p._remote_firing,
		"rel": p._remote_reloading,
		"pending_inputs": _pending_inputs.size(), # PHASE 2: Diagnostic
		"snapshot_rate": _snapshot_rate, # PHASE 2: Diagnostic
	}


# PHASE 2: Improved interpolation with better extrapolation handling
func _interp_position(now: float) -> Vector2:
	if p._snapshots.is_empty():
		p._net_extrap_s = 0.0
		return p.position.lerp(p.sync_position, clampf(1.0 / 60.0 * 14.0, 0.0, 1.0))
	
	var first: Dictionary = p._snapshots[0]
	var last: Dictionary = p._snapshots[p._snapshots.size() - 1]
	
	# PHASE 2: Single snapshot handling with limited extrapolation
	if p._snapshots.size() < 2:
		var dt0 := clampf(now - float(last.get("rt", now)), 0.0, 0.15)
		p._net_extrap_s = dt0
		return (last["p"] as Vector2) + (last["v"] as Vector2) * dt0
	
	var newest_t := float(last["t"])
	var since_last := now - float(last.get("rt", now))
	
	# PHASE 2: Improved gap handling
	if since_last > _snapshot_rate:
		newest_t += since_last - _snapshot_rate
	
	var target_render_t = newest_t
	var render_t = target_render_t
	
	# PHASE 2: Monotonic render clock with resync
	if p._snap_resync:
		p._render_t_last = target_render_t
	elif p._render_t_last > -INF:
		render_t = maxf(target_render_t, p._render_t_last)
		p._render_t_last = render_t
	else:
		p._render_t_last = render_t
	
	# Before oldest snapshot
	if render_t <= float(first["t"]):
		p._net_extrap_s = 0.0
		return first["p"]
	
	# PHASE 2: Controlled extrapolation past newest snapshot
	if render_t >= float(last["t"]):
		var dt := minf(render_t - float(last["t"]), 0.15) # Cap at 150ms
		p._net_extrap_s = dt
		return (last["p"] as Vector2) + (last["v"] as Vector2) * dt
	
	# PHASE 2: Interpolation between snapshots
	p._net_extrap_s = 0.0
	for i in range(p._snapshots.size() - 1):
		var a: Dictionary = p._snapshots[i]
		var b: Dictionary = p._snapshots[i + 1]
		if float(a["t"]) <= render_t and render_t <= float(b["t"]):
			var span := float(b["t"]) - float(a["t"])
			var f := 0.5 if span <= 0.0 else clampf((render_t - float(a["t"])) / span, 0.0, 1.0)
			return (a["p"] as Vector2).lerp(b["p"], f)
	
	return last["p"]


# PHASE 2: Adaptive snapshot rate adjustment
func _adjust_snapshot_rate(packet_loss: float, avg_jitter: float) -> void:
	if not p.multiplayer.is_server():
		return
	
	# Simple adaptive policy (host only)
	if packet_loss > 0.05 or avg_jitter > 0.05:
		_snapshot_rate = SNAPSHOT_RATE_POOR # 15 Hz
	elif packet_loss > 0.03 or avg_jitter > 0.03:
		_snapshot_rate = SNAPSHOT_RATE_MODERATE # 20 Hz
	else:
		_snapshot_rate = SNAPSHOT_RATE_GOOD # 30 Hz
