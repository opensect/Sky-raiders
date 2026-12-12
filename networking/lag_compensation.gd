class_name LagCompensation
extends RefCounted

# PHASE 3: Lag compensation for authoritative hit detection
# - Historical hitbox tracking
# - Bounded rewind duration
# - Safe historical queries without moving live nodes

# Configuration
var history_duration: float = 0.3 # 300ms
var max_rewind: float = 0.2 # 200ms
var sample_interval: float = 0.033 # ~33ms (30 Hz)

# Historical state storage
# Structure: {peer_id: [{timestamp, position, velocity, alive, capsule_radius, capsule_height}]}
var _history: Dictionary = {}
var _last_sample: Dictionary = {} # peer_id -> timestamp

# Bounded history
const MAX_SAMPLES_PER_PLAYER := 15 # 15 samples * 33ms = ~500ms max

# Player reference tracking
var _player_nodes: Dictionary = {} # peer_id -> player_node (weak ref)


# PHASE 3: Record player state for historical queries
func record_player_state(peer_id: int, player_node: Node, force: bool = false) -> void:
	if peer_id <= 0 or player_node == null:
		return
	
	var now := Time.get_ticks_msec() / 1000.0
	
	# Sample rate throttling
	if not force:
		var last := float(_last_sample.get(peer_id, -999.0))
		if now - last < sample_interval:
			return
	
	_last_sample[peer_id] = now
	
	# Track player node weakly
	if not _player_nodes.has(peer_id):
		_player_nodes[peer_id] = weakref(player_node)
	
	# Extract player state
	var state := {
		"timestamp": now,
		"position": player_node.position,
		"velocity": player_node.velocity,
		"alive": player_node.alive,
		"capsule_radius": player_node.CAPSULE_RADIUS,
		"capsule_height": player_node.CAPSULE_HEIGHT,
	}
	
	# Append to history
	if not _history.has(peer_id):
		_history[peer_id] = []
	
	var hist: Array = _history[peer_id]
	hist.append(state)
	
	# Bounded buffer
	while hist.size() > MAX_SAMPLES_PER_PLAYER:
		hist.pop_front()
	
	# Prune by age
	var cutoff := now - history_duration
	while hist.size() > 1 and float(hist[0]["timestamp"]) < cutoff:
		hist.pop_front()


# PHASE 3: Query player position at historical timestamp
func query_player_at_time(peer_id: int, target_time: float) -> Dictionary:
	var result := {
		"valid": false,
		"position": Vector2.ZERO,
		"velocity": Vector2.ZERO,
		"alive": false,
		"capsule_radius": 20.0,
		"capsule_height": 62.0,
	}
	
	if peer_id <= 0:
		return result
	
	if not _history.has(peer_id):
		return result
	
	var hist: Array = _history[peer_id]
	if hist.is_empty():
		return result
	
	var now := Time.get_ticks_msec() / 1000.0
	
	# PHASE 3: Validate rewind duration
	var rewind_duration := now - target_time
	if rewind_duration < 0.0 or rewind_duration > max_rewind:
		return result
	
	# PHASE 3: Validate target is within history
	var oldest := float(hist[0]["timestamp"])
	var newest := float(hist[hist.size() - 1]["timestamp"])
	
	if target_time < oldest or target_time > newest:
		return result
	
	# Find bracketing samples
	for i in range(hist.size() - 1):
		var a: Dictionary = hist[i]
		var b: Dictionary = hist[i + 1]
		var t_a := float(a["timestamp"])
		var t_b := float(b["timestamp"])
		
		if t_a <= target_time and target_time <= t_b:
			# Interpolate between samples
			var f := 0.5
			if t_b - t_a > 0.001:
				f = (target_time - t_a) / (t_b - t_a)
			
			result["valid"] = true
			result["position"] = (a["position"] as Vector2).lerp(b["position"], f)
			result["velocity"] = (a["velocity"] as Vector2).lerp(b["velocity"], f)
			result["alive"] = bool(a["alive"]) and bool(b["alive"])
			result["capsule_radius"] = float(a["capsule_radius"])
			result["capsule_height"] = float(a["capsule_height"])
			return result
	
	# Target exactly matches newest sample
	if abs(target_time - newest) < 0.001:
		var last: Dictionary = hist[hist.size() - 1]
		result["valid"] = true
		result["position"] = last["position"]
		result["velocity"] = last["velocity"]
		result["alive"] = last["alive"]
		result["capsule_radius"] = float(last["capsule_radius"])
		result["capsule_height"] = float(last["capsule_height"])
		return result
	
	return result


# PHASE 3: Check if shot would hit player at compensated time
func check_hit_compensated(peer_id: int, shooter_timestamp: float, ray_origin: Vector2, ray_direction: Vector2, ray_length: float) -> Dictionary:
	var result := {
		"hit": false,
		"hit_position": Vector2.ZERO,
		"distance": 0.0,
	}
	
	var state := query_player_at_time(peer_id, shooter_timestamp)
	if not state["valid"] or not state["alive"]:
		return result
	
	var pos: Vector2 = state["position"]
	var radius: float = state["capsule_radius"]
	var height: float = state["capsule_height"]
	
	# PHASE 3: Capsule intersection test
	# Simplified: treat as circle at center + vertical extent
	var capsule_center := pos
	var ray_end := ray_origin + ray_direction * ray_length
	
	# Point-to-line-segment distance
	var closest := _closest_point_on_segment(ray_origin, ray_end, capsule_center)
	var dist := closest.distance_to(capsule_center)
	
	if dist <= radius:
		# Check vertical bounds
		var relative_y := closest.y - capsule_center.y
		if abs(relative_y) <= height / 2.0:
			result["hit"] = true
			result["hit_position"] = closest
			result["distance"] = ray_origin.distance_to(closest)
	
	return result


# PHASE 3: Validate client timestamp for lag compensation
func validate_client_timestamp(peer_id: int, client_timestamp: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	
	# Reject future timestamps
	if client_timestamp > now + 0.1:
		return false
	
	# Reject excessively old timestamps
	if now - client_timestamp > max_rewind:
		return false
	
	# Validate timestamp is reasonable for this peer's RTT
	# (Future enhancement: track per-peer RTT)
	
	return true


# PHASE 3: Clear history for disconnected player
func clear_player(peer_id: int) -> void:
	_history.erase(peer_id)
	_last_sample.erase(peer_id)
	_player_nodes.erase(peer_id)


# PHASE 3: Clear all history (round reset)
func clear_all() -> void:
	_history.clear()
	_last_sample.clear()
	_player_nodes.clear()


# PHASE 3: Get statistics
func get_stats() -> Dictionary:
	var total_samples := 0
	var oldest_sample := 0.0
	var newest_sample := 0.0
	
	for peer_id in _history:
		var hist: Array = _history[peer_id]
		total_samples += hist.size()
		if not hist.is_empty():
			var t_old := float(hist[0]["timestamp"])
			var t_new := float(hist[hist.size() - 1]["timestamp"])
			if oldest_sample == 0.0 or t_old < oldest_sample:
				oldest_sample = t_old
			if t_new > newest_sample:
				newest_sample = t_new
	
	var now := Time.get_ticks_msec() / 1000.0
	return {
		"tracked_players": _history.size(),
		"total_samples": total_samples,
		"history_span_ms": (newest_sample - oldest_sample) * 1000.0 if oldest_sample > 0.0 else 0.0,
		"oldest_sample_age_ms": (now - oldest_sample) * 1000.0 if oldest_sample > 0.0 else 0.0,
	}


# Helper: Closest point on line segment
func _closest_point_on_segment(a: Vector2, b: Vector2, p: Vector2) -> Vector2:
	var ab := b - a
	var ap := p - a
	var ab_len_sq := ab.length_squared()
	
	if ab_len_sq < 0.0001:
		return a
	
	var t := clampf(ap.dot(ab) / ab_len_sq, 0.0, 1.0)
	return a + ab * t
