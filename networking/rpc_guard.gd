class_name RpcGuard
extends RefCounted

## Phase 7: RPC security validation and rate limiting
##
## Validates RPC calls for:
## - Authority (host-only RPCs)
## - Rate limiting (per-peer, per-RPC)
## - Argument validation
## - Payload size limits
##
## Usage:
##   var guard := RpcGuard.new()
##   if not guard.validate_rpc(sender_id, "method_name", args):
##       return # Reject RPC

# Rate limiting configuration
const DEFAULT_RATE_LIMIT := 60.0 # 60 calls per second
const BURST_CAPACITY := 10 # Allow bursts of 10 calls

# Per-RPC rate limits (calls/second)
const RPC_RATE_LIMITS: Dictionary = {
	"receive_move_snapshot": 35.0,  # Movement snapshots (30 Hz + margin)
	"spawn_bullet": 25.0,           # Shooting (max fire rate + margin)
	"spawn_grenade": 5.0,           # Grenade throws
	"request_spawn": 2.0,           # Spawn requests
	"take_damage": 100.0,           # Combat (multiple shooters)
	"hit_confirm": 100.0,           # Hit confirmations
	"try_fire": 25.0,               # Fire requests
	"start_reload": 10.0,           # Reload requests
	"throw_grenade": 5.0,           # Grenade requests
}

# Host-only RPCs (only peer 1 can call these)
const HOST_ONLY_RPCS: Array[String] = [
	"spawn_player_remote",
	"player_list_remote",
	"match_countdown",
	"round_reset",
	"match_end",
	"ctf_sync",
	"sf_event_sync",
	"spawn_pickup_remote",
	"remove_pickup_remote",
]

# Owner-only RPCs (only the owning peer can call)
const OWNER_ONLY_RPCS: Array[String] = [
	"receive_move_snapshot",  # Only owner sends their movement
]

# Maximum payload sizes (bytes)
const MAX_PAYLOAD_SIZES: Dictionary = {
	"receive_move_snapshot": 300,
	"spawn_bullet": 150,
	"spawn_grenade": 150,
	"take_damage": 100,
	"request_spawn": 200,
}

# Rate limiting state
var _rate_buckets: Dictionary = {} # "{peer_id}:{rpc_name}" -> TokenBucket
var _rejected_count: Dictionary = {} # peer_id -> count
var _total_rejected: int = 0

# Token bucket for rate limiting
class TokenBucket:
	var tokens: float = 0.0
	var capacity: float = 10.0
	var refill_rate: float = 60.0 # tokens per second
	var last_update: float = 0.0
	
	func _init(rate: float, burst: float) -> void:
		refill_rate = rate
		capacity = burst
		tokens = burst
		last_update = Time.get_ticks_msec() / 1000.0
	
	func try_consume() -> bool:
		_refill()
		if tokens >= 1.0:
			tokens -= 1.0
			return true
		return false
	
	func _refill() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		var elapsed := now - last_update
		tokens = minf(capacity, tokens + refill_rate * elapsed)
		last_update = now


func _init() -> void:
	print("RpcGuard: Initialized")


## ============================================================================
## RPC VALIDATION
## ============================================================================

func validate_rpc(sender_id: int, rpc_name: String, args: Array = []) -> bool:
	"""
	Validate an RPC call.
	
	Returns true if the RPC should be accepted, false if rejected.
	"""
	
	# Validate sender
	if sender_id <= 0:
		_reject(sender_id, rpc_name, "invalid_sender")
		return false
	
	# Validate host-only RPCs
	if rpc_name in HOST_ONLY_RPCS:
		if sender_id != 1:
			_reject(sender_id, rpc_name, "not_host")
			return false
	
	# Rate limiting
	if not _check_rate_limit(sender_id, rpc_name):
		_reject(sender_id, rpc_name, "rate_limit")
		return false
	
	# Payload size validation
	if not _check_payload_size(rpc_name, args):
		_reject(sender_id, rpc_name, "payload_too_large")
		return false
	
	# Argument validation
	if not _validate_arguments(rpc_name, args):
		_reject(sender_id, rpc_name, "invalid_arguments")
		return false
	
	return true


func validate_host_only(sender_id: int, rpc_name: String) -> bool:
	"""Quick check for host-only RPCs."""
	if sender_id != 1:
		_reject(sender_id, rpc_name, "not_host")
		return false
	return true


func validate_owner(sender_id: int, target_peer_id: int, rpc_name: String) -> bool:
	"""Validate owner-only RPC (e.g., player movement)."""
	if sender_id != target_peer_id:
		_reject(sender_id, rpc_name, "not_owner")
		return false
	return true


## ============================================================================
## RATE LIMITING
## ============================================================================

func _check_rate_limit(sender_id: int, rpc_name: String) -> bool:
	"""Check if RPC is within rate limit."""
	var key := "%d:%s" % [sender_id, rpc_name]
	
	if not _rate_buckets.has(key):
		var rate := RPC_RATE_LIMITS.get(rpc_name, DEFAULT_RATE_LIMIT)
		_rate_buckets[key] = TokenBucket.new(rate, BURST_CAPACITY)
	
	var bucket: TokenBucket = _rate_buckets[key] as TokenBucket
	return bucket.try_consume()


func reset_rate_limits(peer_id: int) -> void:
	"""Reset rate limits for a peer (on disconnect)."""
	var prefix := "%d:" % peer_id
	for key in _rate_buckets.keys():
		if String(key).begins_with(prefix):
			_rate_buckets.erase(key)
	
	_rejected_count.erase(peer_id)


## ============================================================================
## PAYLOAD VALIDATION
## ============================================================================

func _check_payload_size(rpc_name: String, args: Array) -> bool:
	"""Check if RPC payload is within size limits."""
	if not MAX_PAYLOAD_SIZES.has(rpc_name):
		return true # No limit defined
	
	var max_size: int = MAX_PAYLOAD_SIZES[rpc_name]
	var actual_size := _calculate_payload_size(args)
	
	return actual_size <= max_size


func _calculate_payload_size(args: Array) -> int:
	"""Estimate payload size in bytes."""
	var total := 0
	for arg in args:
		total += var_to_bytes(arg).size()
	return total


func _validate_arguments(rpc_name: String, args: Array) -> bool:
	"""Validate RPC arguments (extensible per-RPC validation)."""
	
	# Movement snapshot validation
	if rpc_name == "receive_move_snapshot":
		if args.size() != 1 or typeof(args[0]) != TYPE_DICTIONARY:
			return false
		return _validate_movement_snapshot(args[0])
	
	# Bullet spawn validation
	if rpc_name == "spawn_bullet":
		if args.size() < 4:
			return false
		# Position, direction, weapon, shot_no
		return typeof(args[0]) == TYPE_VECTOR2 and typeof(args[1]) == TYPE_VECTOR2
	
	# Grenade spawn validation
	if rpc_name == "spawn_grenade":
		if args.size() < 2:
			return false
		return typeof(args[0]) == TYPE_VECTOR2 and typeof(args[1]) == TYPE_VECTOR2
	
	# Spawn request validation
	if rpc_name == "request_spawn":
		if args.size() < 2:
			return false
		# peer_id, name
		return typeof(args[0]) == TYPE_INT and typeof(args[1]) == TYPE_STRING
	
	# Default: accept (not all RPCs need special validation)
	return true


func _validate_movement_snapshot(snap: Dictionary) -> bool:
	"""Validate movement snapshot payload."""
	
	# Required fields
	if not snap.has("seq") or not snap.has("st") or not snap.has("id"):
		return false
	
	# Type validation
	if typeof(snap.get("seq")) != TYPE_INT:
		return false
	if typeof(snap.get("st")) != TYPE_FLOAT and typeof(snap.get("st")) != TYPE_INT:
		return false
	if typeof(snap.get("id")) != TYPE_INT:
		return false
	
	# Position/velocity validation (if present)
	if snap.has("p"):
		if typeof(snap["p"]) != TYPE_VECTOR2:
			return false
		var pos: Vector2 = snap["p"]
		if not is_finite(pos.x) or not is_finite(pos.y):
			return false
		if pos.length() > 50000.0:
			return false
	
	if snap.has("v"):
		if typeof(snap["v"]) != TYPE_VECTOR2:
			return false
		var vel: Vector2 = snap["v"]
		if not is_finite(vel.x) or not is_finite(vel.y):
			return false
		if vel.length() > 10000.0:
			return false
	
	return true


## ============================================================================
## REJECTION TRACKING
## ============================================================================

func _reject(sender_id: int, rpc_name: String, reason: String) -> void:
	"""Record RPC rejection."""
	_total_rejected += 1
	
	if not _rejected_count.has(sender_id):
		_rejected_count[sender_id] = 0
	
	_rejected_count[sender_id] += 1
	
	# Log suspicious activity
	if _rejected_count[sender_id] > 10:
		push_warning("RpcGuard: Peer %d has %d rejected RPCs (latest: %s, reason: %s)" % [
			sender_id, _rejected_count[sender_id], rpc_name, reason
		])


func get_rejection_count(peer_id: int) -> int:
	"""Get number of rejections for a peer."""
	return _rejected_count.get(peer_id, 0)


func get_total_rejections() -> int:
	"""Get total rejections across all peers."""
	return _total_rejected


func get_stats() -> Dictionary:
	"""Get security statistics."""
	var per_peer := {}
	for peer_id in _rejected_count.keys():
		per_peer[peer_id] = _rejected_count[peer_id]
	
	return {
		"total_rejections": _total_rejected,
		"per_peer": per_peer,
		"active_buckets": _rate_buckets.size(),
	}


func reset_stats() -> void:
	"""Reset statistics."""
	_rejected_count.clear()
	_total_rejected = 0


## ============================================================================
## HELPER FUNCTIONS
## ============================================================================

func is_host_rpc(rpc_name: String) -> bool:
	"""Check if RPC is host-only."""
	return rpc_name in HOST_ONLY_RPCS


func is_owner_rpc(rpc_name: String) -> bool:
	"""Check if RPC is owner-only."""
	return rpc_name in OWNER_ONLY_RPCS


func get_rate_limit(rpc_name: String) -> float:
	"""Get rate limit for an RPC."""
	return RPC_RATE_LIMITS.get(rpc_name, DEFAULT_RATE_LIMIT)
