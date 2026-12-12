class_name NetworkStats
extends RefCounted

## Phase 6: Comprehensive network statistics and diagnostics system.
##
## Collects, analyzes, and provides network performance metrics for
## multiplayer games. Integrates with existing player_sync.gd statistics
## and extends them with ping measurement, packet loss estimation,
## connection quality classification, and structured logging.
##
## Architecture:
## - Host measures client ping via challenge/response
## - Clients track snapshot delivery and jitter
## - Both track reconciliation, extrapolation, and RPC metrics
## - Bounded rolling buffers prevent unbounded memory growth
## - Network quality classification uses combined metrics
##
## Usage:
##   var net_stats := NetworkStats.new(multiplayer_node, is_host)
##   func _process(delta):
##       net_stats.update(delta)
##       var quality := net_stats.get_connection_quality()

## Configuration constants
const PING_INTERVAL: float = 1.0  # Send ping every second
const PING_TIMEOUT: float = 5.0   # Discard pings older than 5s
const MAX_OUTSTANDING_PINGS: int = 3  # Bounded probe count
const STATS_HISTORY_SIZE: int = 60  # 60 samples for rolling buffers

const RTT_BUFFER_SIZE: int = 30  # 30 RTT samples for average
const JITTER_BUFFER_SIZE: int = 30  # 30 jitter samples
const LOSS_WINDOW_SIZE: int = 100  # Track loss over last 100 packets

## Network quality thresholds
const QUALITY_EXCELLENT_RTT: float = 50.0   # ms
const QUALITY_GOOD_RTT: float = 100.0       # ms
const QUALITY_FAIR_RTT: float = 180.0       # ms
const QUALITY_EXCELLENT_LOSS: float = 0.01  # 1%
const QUALITY_GOOD_LOSS: float = 0.03       # 3%
const QUALITY_FAIR_LOSS: float = 0.05       # 5%
const QUALITY_EXCELLENT_JITTER: float = 10.0  # ms
const QUALITY_GOOD_JITTER: float = 25.0       # ms

## Network quality enum
enum ConnectionQuality {
	UNKNOWN,
	EXCELLENT,
	GOOD,
	FAIR,
	POOR,
	DISCONNECTED
}

## Rolling buffer for bounded statistics history
class RollingBuffer:
	var values: Array[float] = []
	var max_size: int = 60
	var total: float = 0.0
	
	func _init(size: int = 60) -> void:
		max_size = size
	
	func add(value: float) -> void:
		values.append(value)
		total += value
		
		if values.size() > max_size:
			total -= values[0]
			values.pop_front()
	
	func average() -> float:
		if values.is_empty():
			return 0.0
		return total / float(values.size())
	
	func minimum() -> float:
		if values.is_empty():
			return 0.0
		return values.min()
	
	func maximum() -> float:
		if values.is_empty():
			return 0.0
		return values.max()
	
	func variance() -> float:
		if values.size() < 2:
			return 0.0
		var avg := average()
		var sum_sq_diff := 0.0
		for v in values:
			var diff := v - avg
			sum_sq_diff += diff * diff
		return sum_sq_diff / float(values.size())
	
	func std_deviation() -> float:
		return sqrt(variance())
	
	func size() -> int:
		return values.size()
	
	func clear() -> void:
		values.clear()
		total = 0.0


## Ping measurement state
class PingProbe:
	var sequence: int = 0
	var send_time: float = 0.0
	var peer_id: int = 0
	
	func _init(seq: int, time: float, pid: int) -> void:
		sequence = seq
		send_time = time
		peer_id = pid


## Owner reference
var multiplayer_api
var is_host: bool = false

## Statistics state
var ping_average: float = 0.0
var ping_min: float = 0.0
var ping_max: float = 0.0
var ping_variance: float = 0.0
var jitter_average: float = 0.0
var packet_loss_estimate: float = 0.0
var snapshot_rate: float = 0.0
var snapshot_interval_avg: float = 0.0
var input_ack_delay: float = 0.0
var reconciliation_count: int = 0
var extrapolation_count: int = 0
var stale_snapshot_count: int = 0
var rpc_rejection_count: int = 0
var host_processing_time: float = 0.0
var connected_peer_count: int = 0

## Per-peer statistics (host only)
var peer_stats: Dictionary = {}  # peer_id -> PeerStats

## Ping measurement (host only)
var ping_sequence: int = 0
var outstanding_pings: Dictionary = {}  # peer_id -> Array[PingProbe]
var ping_timer: float = 0.0

## Rolling buffers
var rtt_buffer: RollingBuffer
var jitter_buffer: RollingBuffer
var snapshot_intervals: RollingBuffer

## Packet delivery tracking
var last_snapshot_sequence: int = -1
var received_sequences: Array[int] = []
var lost_sequence_count: int = 0
var total_sequence_count: int = 0

## Timing
var last_snapshot_time: float = 0.0
var session_start_time: float = 0.0

## Logging state
var log_cooldowns: Dictionary = {}  # message_key -> next_log_time
const LOG_COOLDOWN: float = 5.0  # Suppress duplicate logs for 5s


func _init(mp_api, host: bool = false) -> void:
	multiplayer_api = mp_api
	is_host = host
	
	rtt_buffer = RollingBuffer.new(RTT_BUFFER_SIZE)
	jitter_buffer = RollingBuffer.new(JITTER_BUFFER_SIZE)
	snapshot_intervals = RollingBuffer.new(STATS_HISTORY_SIZE)
	
	session_start_time = Time.get_ticks_msec() / 1000.0
	
	print("NetworkStats: Initialized (%s)" % ("host" if is_host else "client"))


## ============================================================================
## UPDATE AND MEASUREMENT
## ============================================================================

func update(delta: float) -> void:
	"""Main update loop - call from _process()."""
	
	# Update connected peer count
	if multiplayer_api and multiplayer_api.has_method("get_peers"):
		connected_peer_count = multiplayer_api.get_peers().size()
	
	# Host: Send periodic pings
	if is_host:
		_update_ping_probes(delta)
	
	# Update derived statistics
	_update_derived_stats()
	
	# Clean up old data
	_cleanup_old_data()


func _update_ping_probes(delta: float) -> void:
	"""Host: Send periodic ping challenges to all connected peers."""
	ping_timer += delta
	
	if ping_timer >= PING_INTERVAL:
		ping_timer = 0.0
		_send_ping_challenges()
	
	# Timeout old probes
	var now := Time.get_ticks_msec() / 1000.0
	for peer_id in outstanding_pings.keys():
		var probes: Array = outstanding_pings[peer_id]
		var i := 0
		while i < probes.size():
			var probe: PingProbe = probes[i]
			if now - probe.send_time > PING_TIMEOUT:
				probes.remove_at(i)
				log_warning("Ping timeout for peer %d (seq %d)" % [peer_id, probe.sequence])
			else:
				i += 1


func _send_ping_challenges() -> void:
	"""Send ping challenge to all connected peers."""
	if not multiplayer_api or not multiplayer_api.has_method("get_peers"):
		return
	
	var peers: Array = multiplayer_api.get_peers()
	for peer_id in peers:
		# Rate limit: max MAX_OUTSTANDING_PINGS per peer
		if not outstanding_pings.has(peer_id):
			outstanding_pings[peer_id] = []
		
		var probes: Array = outstanding_pings[peer_id]
		if probes.size() >= MAX_OUTSTANDING_PINGS:
			continue
		
		ping_sequence += 1
		var now := Time.get_ticks_msec() / 1000.0
		var probe := PingProbe.new(ping_sequence, now, peer_id)
		probes.append(probe)
		
		# Send ping RPC (requires owner to implement)
		# Owner should call: rpc_id(peer_id, "net_ping_challenge", ping_sequence)


func on_ping_response(peer_id: int, sequence: int) -> void:
	"""Host: Process ping response from client."""
	if not is_host:
		return
	
	if not outstanding_pings.has(peer_id):
		return
	
	var probes: Array = outstanding_pings[peer_id]
	var now := Time.get_ticks_msec() / 1000.0
	
	# Find matching probe
	for i in range(probes.size()):
		var probe: PingProbe = probes[i]
		if probe.sequence == sequence:
			var rtt := (now - probe.send_time) * 1000.0  # Convert to ms
			
			# Record RTT
			rtt_buffer.add(rtt)
			
			# Update per-peer stats
			if not peer_stats.has(peer_id):
				peer_stats[peer_id] = _create_peer_stats()
			
			var ps: Dictionary = peer_stats[peer_id]
			ps["rtt_history"].append(rtt)
			if ps["rtt_history"].size() > RTT_BUFFER_SIZE:
				ps["rtt_history"].pop_front()
			
			# Calculate jitter (variation from last RTT)
			if ps["last_rtt"] > 0.0:
				var jitter_sample := absf(rtt - ps["last_rtt"])
				jitter_buffer.add(jitter_sample)
				ps["jitter_history"].append(jitter_sample)
				if ps["jitter_history"].size() > JITTER_BUFFER_SIZE:
					ps["jitter_history"].pop_front()
			
			ps["last_rtt"] = rtt
			ps["last_ping_time"] = now
			
			# Remove probe
			probes.remove_at(i)
			return
	
	# Unknown sequence (late/duplicate response)
	rpc_rejection_count += 1


func _update_derived_stats() -> void:
	"""Calculate derived statistics from rolling buffers."""
	
	# RTT statistics
	if rtt_buffer.size() > 0:
		ping_average = rtt_buffer.average()
		ping_min = rtt_buffer.minimum()
		ping_max = rtt_buffer.maximum()
		ping_variance = rtt_buffer.variance()
	
	# Jitter statistics
	if jitter_buffer.size() > 0:
		jitter_average = jitter_buffer.average()
	
	# Snapshot rate
	if snapshot_intervals.size() > 0:
		snapshot_interval_avg = snapshot_intervals.average()
		snapshot_rate = 1.0 / snapshot_interval_avg if snapshot_interval_avg > 0.0 else 0.0
	
	# Packet loss estimate
	if total_sequence_count > 0:
		packet_loss_estimate = float(lost_sequence_count) / float(total_sequence_count)
	else:
		packet_loss_estimate = 0.0


func _cleanup_old_data() -> void:
	"""Clean up stale per-peer statistics."""
	var now := Time.get_ticks_msec() / 1000.0
	var stale_peers: Array = []
	
	for peer_id in peer_stats.keys():
		var ps: Dictionary = peer_stats[peer_id]
		if now - ps["last_ping_time"] > 10.0:
			stale_peers.append(peer_id)
	
	for peer_id in stale_peers:
		peer_stats.erase(peer_id)
		outstanding_pings.erase(peer_id)


func _create_peer_stats() -> Dictionary:
	return {
		"rtt_history": [],
		"jitter_history": [],
		"last_rtt": 0.0,
		"last_ping_time": 0.0,
		"packets_received": 0,
		"packets_lost": 0,
		"reconciliations": 0,
		"extrapolations": 0,
	}


## ============================================================================
## SNAPSHOT TRACKING
## ============================================================================

func on_snapshot_received(sequence: int, is_movement: bool = true) -> void:
	"""Track snapshot delivery for packet loss estimation."""
	var now := Time.get_ticks_msec() / 1000.0
	
	# Track interval
	if last_snapshot_time > 0.0:
		var interval := now - last_snapshot_time
		snapshot_intervals.add(interval)
	
	last_snapshot_time = now
	
	# Track sequence gaps for loss estimation
	if last_snapshot_sequence >= 0:
		var expected := last_snapshot_sequence + 1
		if sequence > expected:
			# Gap detected
			var gap := sequence - expected
			lost_sequence_count += gap
			total_sequence_count += gap
			
			if gap > 1:
				stale_snapshot_count += gap
				log_info("Snapshot gap detected: %d packets lost (seq %d -> %d)" % [gap, last_snapshot_sequence, sequence])
		elif sequence == expected:
			# In-order delivery
			total_sequence_count += 1
		elif sequence < last_snapshot_sequence:
			# Out-of-order (don't count as loss)
			log_verbose("Out-of-order snapshot: seq %d after %d" % [sequence, last_snapshot_sequence])
	
	if sequence > last_snapshot_sequence:
		last_snapshot_sequence = sequence
	
	# Track in received set for duplicate detection
	if received_sequences.has(sequence):
		log_verbose("Duplicate snapshot: seq %d" % sequence)
	else:
		received_sequences.append(sequence)
		
		# Bounded history
		if received_sequences.size() > LOSS_WINDOW_SIZE:
			received_sequences.pop_front()


func on_input_acknowledged(ack_sequence: int, send_time: float) -> void:
	"""Track input acknowledgement delay."""
	var now := Time.get_ticks_msec() / 1000.0
	var delay := now - send_time
	input_ack_delay = delay * 1000.0  # Convert to ms


func on_reconciliation() -> void:
	"""Record a reconciliation event."""
	reconciliation_count += 1


func on_extrapolation() -> void:
	"""Record an extrapolation event."""
	extrapolation_count += 1


func on_rpc_rejected(reason: String = "") -> void:
	"""Record an RPC rejection."""
	rpc_rejection_count += 1
	if reason != "":
		log_info("RPC rejected: %s" % reason)


## ============================================================================
## NETWORK QUALITY CLASSIFICATION
## ============================================================================

func get_connection_quality() -> int:
	"""Classify connection quality using combined metrics."""
	
	# Check if connected
	if connected_peer_count == 0 and not is_host:
		return ConnectionQuality.DISCONNECTED
	
	# No data yet
	if rtt_buffer.size() < 3:
		return ConnectionQuality.UNKNOWN
	
	# Combined quality score
	var rtt_quality := _classify_rtt()
	var loss_quality := _classify_packet_loss()
	var jitter_quality := _classify_jitter()
	
	# Use worst metric (conservative)
	var overall_quality := mini(rtt_quality, mini(loss_quality, jitter_quality))
	
	return overall_quality


func _classify_rtt() -> int:
	"""Classify connection based on RTT."""
	if ping_average < QUALITY_EXCELLENT_RTT:
		return ConnectionQuality.EXCELLENT
	elif ping_average < QUALITY_GOOD_RTT:
		return ConnectionQuality.GOOD
	elif ping_average < QUALITY_FAIR_RTT:
		return ConnectionQuality.FAIR
	else:
		return ConnectionQuality.POOR


func _classify_packet_loss() -> int:
	"""Classify connection based on packet loss."""
	if packet_loss_estimate < QUALITY_EXCELLENT_LOSS:
		return ConnectionQuality.EXCELLENT
	elif packet_loss_estimate < QUALITY_GOOD_LOSS:
		return ConnectionQuality.GOOD
	elif packet_loss_estimate < QUALITY_FAIR_LOSS:
		return ConnectionQuality.FAIR
	else:
		return ConnectionQuality.POOR


func _classify_jitter() -> int:
	"""Classify connection based on jitter."""
	if jitter_average < QUALITY_EXCELLENT_JITTER:
		return ConnectionQuality.EXCELLENT
	elif jitter_average < QUALITY_GOOD_JITTER:
		return ConnectionQuality.GOOD
	else:
		return ConnectionQuality.FAIR


func get_quality_string(quality: int = -1) -> String:
	"""Get human-readable quality string."""
	if quality < 0:
		quality = get_connection_quality()
	
	match quality:
		ConnectionQuality.EXCELLENT:
			return "Excellent"
		ConnectionQuality.GOOD:
			return "Good"
		ConnectionQuality.FAIR:
			return "Fair"
		ConnectionQuality.POOR:
			return "Poor"
		ConnectionQuality.DISCONNECTED:
			return "Disconnected"
		_:
			return "Unknown"


func get_quality_color(quality: int = -1) -> Color:
	"""Get color for quality visualization."""
	if quality < 0:
		quality = get_connection_quality()
	
	match quality:
		ConnectionQuality.EXCELLENT:
			return Color(0.231, 1.0, 0.647)  # Mint green
		ConnectionQuality.GOOD:
			return Color(0.0, 0.898, 1.0)    # Cyan
		ConnectionQuality.FAIR:
			return Color(1.0, 0.773, 0.239)  # Amber
		ConnectionQuality.POOR:
			return Color(1.0, 0.302, 0.427)  # Coral red
		ConnectionQuality.DISCONNECTED:
			return Color(0.5, 0.5, 0.5)      # Gray
		_:
			return Color(0.847, 0.957, 1.0)  # Ice


## ============================================================================
## DATA EXPORT
## ============================================================================

func get_stats_dict() -> Dictionary:
	"""Export all statistics as a dictionary."""
	return {
		"ping_avg_ms": ping_average,
		"ping_min_ms": ping_min,
		"ping_max_ms": ping_max,
		"ping_variance": ping_variance,
		"ping_std_dev_ms": sqrt(ping_variance),
		"jitter_avg_ms": jitter_average,
		"packet_loss_pct": packet_loss_estimate * 100.0,
		"snapshot_rate_hz": snapshot_rate,
		"snapshot_interval_ms": snapshot_interval_avg * 1000.0,
		"input_ack_delay_ms": input_ack_delay,
		"reconciliation_count": reconciliation_count,
		"extrapolation_count": extrapolation_count,
		"stale_snapshot_count": stale_snapshot_count,
		"rpc_rejection_count": rpc_rejection_count,
		"host_processing_time_ms": host_processing_time,
		"connected_peers": connected_peer_count,
		"connection_quality": get_connection_quality(),
		"connection_quality_str": get_quality_string(),
		"session_uptime_s": Time.get_ticks_msec() / 1000.0 - session_start_time,
	}


func get_per_peer_stats() -> Dictionary:
	"""Get per-peer statistics (host only)."""
	if not is_host:
		return {}
	
	var result := {}
	for peer_id in peer_stats.keys():
		var ps: Dictionary = peer_stats[peer_id]
		result[peer_id] = {
			"rtt_avg_ms": _average_array(ps["rtt_history"]),
			"rtt_min_ms": _min_array(ps["rtt_history"]),
			"rtt_max_ms": _max_array(ps["rtt_history"]),
			"jitter_avg_ms": _average_array(ps["jitter_history"]),
			"packets_received": ps["packets_received"],
			"packets_lost": ps["packets_lost"],
			"reconciliations": ps["reconciliations"],
			"extrapolations": ps["extrapolations"],
			"last_seen_s": Time.get_ticks_msec() / 1000.0 - ps["last_ping_time"],
		}
	
	return result


func _average_array(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var sum := 0.0
	for v in arr:
		sum += v
	return sum / float(arr.size())


func _min_array(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	return arr.min()


func _max_array(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	return arr.max()


## ============================================================================
## STRUCTURED LOGGING
## ============================================================================

func log_connection_established(peer_id: int) -> void:
	log_info("Connection established: peer %d" % peer_id)


func log_connection_lost(peer_id: int) -> void:
	log_warning("Connection lost: peer %d" % peer_id)


func log_reconnection_attempt(peer_id: int, attempt: int) -> void:
	log_info("Reconnection attempt %d: peer %d" % [attempt, peer_id])


func log_snapshot_timeout(peer_id: int, last_seen_s: float) -> void:
	var key := "snapshot_timeout_%d" % peer_id
	if _can_log(key):
		push_warning("NetworkStats: Snapshot timeout for peer %d (last seen %.1fs ago)" % [peer_id, last_seen_s])


func log_match_sync_error(error: String) -> void:
	var key := "match_sync"
	if _can_log(key):
		push_error("NetworkStats: Match synchronization error: %s" % error)


func log_info(message: String) -> void:
	print("NetworkStats: INFO: %s" % message)


func log_warning(message: String) -> void:
	push_warning("NetworkStats: WARNING: %s" % message)


func log_error(message: String) -> void:
	push_error("NetworkStats: ERROR: %s" % message)


func log_verbose(message: String) -> void:
	# Only in debug builds
	if OS.is_debug_build():
		print("NetworkStats: VERBOSE: %s" % message)


func _can_log(key: String) -> bool:
	"""Check if message can be logged (rate limiting)."""
	var now := Time.get_ticks_msec() / 1000.0
	
	if log_cooldowns.has(key):
		if now < log_cooldowns[key]:
			return false
	
	log_cooldowns[key] = now + LOG_COOLDOWN
	return true


## ============================================================================
## RESET AND CLEANUP
## ============================================================================

func reset_session_stats() -> void:
	"""Reset statistics for a new session."""
	reconciliation_count = 0
	extrapolation_count = 0
	stale_snapshot_count = 0
	rpc_rejection_count = 0
	
	rtt_buffer.clear()
	jitter_buffer.clear()
	snapshot_intervals.clear()
	
	received_sequences.clear()
	lost_sequence_count = 0
	total_sequence_count = 0
	
	last_snapshot_sequence = -1
	last_snapshot_time = 0.0
	
	session_start_time = Time.get_ticks_msec() / 1000.0
	
	log_info("Session statistics reset")


func reset_peer_stats(peer_id: int) -> void:
	"""Reset statistics for a specific peer."""
	if peer_stats.has(peer_id):
		peer_stats.erase(peer_id)
	
	if outstanding_pings.has(peer_id):
		outstanding_pings.erase(peer_id)
