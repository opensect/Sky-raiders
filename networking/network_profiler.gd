class_name NetworkProfiler
extends RefCounted

## Phase 7: Network bandwidth and performance profiler
##
## Measures snapshot payload sizes, RPC frequency, bandwidth usage,
## and identifies optimization opportunities.
##
## Usage:
##   var profiler := NetworkProfiler.new()
##   profiler.on_snapshot_sent(payload)
##   profiler.on_rpc_sent(method_name, payload)
##   profiler.update(delta)
##   var report := profiler.get_report()

# Measurement windows
var snapshot_count: int = 0
var rpc_count: int = 0
var total_bytes_sent: int = 0
var total_bytes_received: int = 0

# Per-RPC tracking
var rpc_calls: Dictionary = {} # method_name -> {count, bytes, avg_size}

# Snapshot payload tracking
var snapshot_sizes: Array[int] = []
var snapshot_frequencies: Array[float] = []
var last_snapshot_time: float = 0.0

# Bandwidth measurement
var bandwidth_samples: Array[float] = [] # bytes/second
var bandwidth_window_start: float = 0.0
var bandwidth_window_bytes: int = 0

# Optimization suggestions
var suggestions: Array[String] = []

# Configuration
const SAMPLE_WINDOW: float = 1.0 # 1 second measurement window
const MAX_SAMPLES: int = 60 # Keep 60 seconds of history


func _init() -> void:
	bandwidth_window_start = Time.get_ticks_msec() / 1000.0
	print("NetworkProfiler: Initialized")


## ============================================================================
## SNAPSHOT TRACKING
## ============================================================================

func on_snapshot_sent(payload: Dictionary) -> void:
	"""Track a sent movement snapshot."""
	var payload_bytes := _calculate_payload_size(payload)
	
	snapshot_count += 1
	snapshot_sizes.append(payload_bytes)
	total_bytes_sent += payload_bytes
	bandwidth_window_bytes += payload_bytes
	
	# Track frequency
	var now := Time.get_ticks_msec() / 1000.0
	if last_snapshot_time > 0.0:
		var interval := now - last_snapshot_time
		snapshot_frequencies.append(interval)
		
		# Bounded history
		if snapshot_frequencies.size() > MAX_SAMPLES:
			snapshot_frequencies.pop_front()
	
	last_snapshot_time = now
	
	# Bounded history
	if snapshot_sizes.size() > MAX_SAMPLES:
		snapshot_sizes.pop_front()


func on_snapshot_received(payload: Dictionary) -> void:
	"""Track a received movement snapshot."""
	var payload_bytes := _calculate_payload_size(payload)
	total_bytes_received += payload_bytes


## ============================================================================
## RPC TRACKING
## ============================================================================

func on_rpc_sent(method_name: String, args: Array = []) -> void:
	"""Track an RPC call."""
	rpc_count += 1
	
	var payload_bytes := _calculate_rpc_size(method_name, args)
	total_bytes_sent += payload_bytes
	bandwidth_window_bytes += payload_bytes
	
	if not rpc_calls.has(method_name):
		rpc_calls[method_name] = {
			"count": 0,
			"total_bytes": 0,
			"sizes": [],
		}
	
	var rpc_data: Dictionary = rpc_calls[method_name]
	rpc_data["count"] += 1
	rpc_data["total_bytes"] += payload_bytes
	rpc_data["sizes"].append(payload_bytes)
	
	# Bounded history
	if rpc_data["sizes"].size() > 100:
		rpc_data["sizes"].pop_front()


func on_rpc_received(method_name: String, args: Array = []) -> void:
	"""Track a received RPC call."""
	var payload_bytes := _calculate_rpc_size(method_name, args)
	total_bytes_received += payload_bytes


## ============================================================================
## BANDWIDTH MEASUREMENT
## ============================================================================

func update(delta: float) -> void:
	"""Update bandwidth measurements - call from _process()."""
	var now := Time.get_ticks_msec() / 1000.0
	var elapsed := now - bandwidth_window_start
	
	if elapsed >= SAMPLE_WINDOW:
		# Calculate bandwidth for this window
		var bandwidth_bps := float(bandwidth_window_bytes) / elapsed
		bandwidth_samples.append(bandwidth_bps)
		
		# Bounded history
		if bandwidth_samples.size() > MAX_SAMPLES:
			bandwidth_samples.pop_front()
		
		# Reset window
		bandwidth_window_start = now
		bandwidth_window_bytes = 0


func get_average_bandwidth() -> float:
	"""Get average bandwidth in bytes/second."""
	if bandwidth_samples.is_empty():
		return 0.0
	
	var sum := 0.0
	for bw in bandwidth_samples:
		sum += bw
	
	return sum / float(bandwidth_samples.size())


func get_peak_bandwidth() -> float:
	"""Get peak bandwidth in bytes/second."""
	if bandwidth_samples.is_empty():
		return 0.0
	
	var peak := 0.0
	for bw in bandwidth_samples:
		peak = maxf(peak, bw)
	
	return peak


## ============================================================================
## ANALYSIS
## ============================================================================

func analyze() -> void:
	"""Analyze traffic and generate optimization suggestions."""
	suggestions.clear()
	
	# Analyze snapshot payload sizes
	if not snapshot_sizes.is_empty():
		var avg_snapshot_size := _average_int(snapshot_sizes)
		var max_snapshot_size := _max_int(snapshot_sizes)
		
		if avg_snapshot_size > 200:
			suggestions.append("Snapshot payload average is %d bytes - consider delta compression" % avg_snapshot_size)
		
		if max_snapshot_size > 500:
			suggestions.append("Peak snapshot size is %d bytes - review included state" % max_snapshot_size)
	
	# Analyze snapshot frequency
	if not snapshot_frequencies.is_empty():
		var avg_interval := _average_float(snapshot_frequencies)
		var snapshot_rate := 1.0 / avg_interval if avg_interval > 0.0 else 0.0
		
		if snapshot_rate > 35.0:
			suggestions.append("Snapshot rate is %.1f Hz - consider reducing to 20-30 Hz" % snapshot_rate)
	
	# Analyze RPC usage
	for method_name in rpc_calls.keys():
		var rpc_data: Dictionary = rpc_calls[method_name]
		var avg_size := float(rpc_data["total_bytes"]) / float(rpc_data["count"])
		var call_rate := float(rpc_data["count"]) / SAMPLE_WINDOW
		
		if avg_size > 300:
			suggestions.append("RPC '%s' averages %d bytes - consider payload optimization" % [method_name, int(avg_size)])
		
		if call_rate > 50.0:
			suggestions.append("RPC '%s' called %.1f times/sec - review frequency" % [method_name, call_rate])
	
	# Analyze total bandwidth
	var avg_bw := get_average_bandwidth()
	var avg_bw_kbps := avg_bw / 1024.0
	
	if avg_bw_kbps > 100.0:
		suggestions.append("Average bandwidth is %.1f KB/s - consider reducing snapshot rate or payload size" % avg_bw_kbps)
	
	# Interest management suggestion for large player counts
	if snapshot_count > 1000:
		suggestions.append("Consider interest management for distant players if >8 players")


## ============================================================================
## REPORTING
## ============================================================================

func get_report() -> Dictionary:
	"""Get comprehensive profiling report."""
	analyze()
	
	var avg_snapshot_size := _average_int(snapshot_sizes)
	var max_snapshot_size := _max_int(snapshot_sizes)
	var min_snapshot_size := _min_int(snapshot_sizes)
	
	var avg_interval := _average_float(snapshot_frequencies)
	var snapshot_rate := 1.0 / avg_interval if avg_interval > 0.0 else 0.0
	
	var avg_bw := get_average_bandwidth()
	var peak_bw := get_peak_bandwidth()
	
	# Per-RPC statistics
	var rpc_stats: Dictionary = {}
	for method_name in rpc_calls.keys():
		var rpc_data: Dictionary = rpc_calls[method_name]
		var sizes: Array = rpc_data["sizes"]
		rpc_stats[method_name] = {
			"count": rpc_data["count"],
			"total_bytes": rpc_data["total_bytes"],
			"avg_size": float(rpc_data["total_bytes"]) / float(rpc_data["count"]),
			"min_size": _min_int(sizes),
			"max_size": _max_int(sizes),
		}
	
	return {
		"snapshot_count": snapshot_count,
		"rpc_count": rpc_count,
		"total_bytes_sent": total_bytes_sent,
		"total_bytes_received": total_bytes_received,
		"snapshot_avg_size": avg_snapshot_size,
		"snapshot_min_size": min_snapshot_size,
		"snapshot_max_size": max_snapshot_size,
		"snapshot_rate_hz": snapshot_rate,
		"bandwidth_avg_bps": avg_bw,
		"bandwidth_avg_kbps": avg_bw / 1024.0,
		"bandwidth_peak_bps": peak_bw,
		"bandwidth_peak_kbps": peak_bw / 1024.0,
		"rpc_stats": rpc_stats,
		"suggestions": suggestions,
	}


func print_report() -> void:
	"""Print formatted profiling report."""
	var report := get_report()
	
	print("")
	print("=" + "=".repeat(79))
	print("NETWORK PROFILER REPORT")
	print("=" + "=".repeat(79))
	print("")
	print("--- SNAPSHOT STATISTICS ---")
	print("  Total Snapshots: %d" % report["snapshot_count"])
	print("  Snapshot Rate: %.1f Hz" % report["snapshot_rate_hz"])
	print("  Average Size: %d bytes" % report["snapshot_avg_size"])
	print("  Min Size: %d bytes" % report["snapshot_min_size"])
	print("  Max Size: %d bytes" % report["snapshot_max_size"])
	print("")
	print("--- RPC STATISTICS ---")
	print("  Total RPCs: %d" % report["rpc_count"])
	
	var rpc_stats: Dictionary = report["rpc_stats"]
	if not rpc_stats.is_empty():
		print("  Per-RPC Breakdown:")
		for method_name in rpc_stats.keys():
			var stats: Dictionary = rpc_stats[method_name]
			print("    %s:" % method_name)
			print("      Calls: %d" % stats["count"])
			print("      Avg Size: %.1f bytes" % stats["avg_size"])
			print("      Min/Max: %d / %d bytes" % [stats["min_size"], stats["max_size"]])
	
	print("")
	print("--- BANDWIDTH ---")
	print("  Bytes Sent: %d (%.2f KB)" % [report["total_bytes_sent"], report["total_bytes_sent"] / 1024.0])
	print("  Bytes Received: %d (%.2f KB)" % [report["total_bytes_received"], report["total_bytes_received"] / 1024.0])
	print("  Average Bandwidth: %.2f KB/s" % report["bandwidth_avg_kbps"])
	print("  Peak Bandwidth: %.2f KB/s" % report["bandwidth_peak_kbps"])
	print("")
	
	if not report["suggestions"].is_empty():
		print("--- OPTIMIZATION SUGGESTIONS ---")
		for i in report["suggestions"].size():
			print("  %d. %s" % [i + 1, report["suggestions"][i]])
		print("")
	
	print("=" + "=".repeat(79))


func reset() -> void:
	"""Reset all profiling data."""
	snapshot_count = 0
	rpc_count = 0
	total_bytes_sent = 0
	total_bytes_received = 0
	
	rpc_calls.clear()
	snapshot_sizes.clear()
	snapshot_frequencies.clear()
	bandwidth_samples.clear()
	suggestions.clear()
	
	bandwidth_window_start = Time.get_ticks_msec() / 1000.0
	bandwidth_window_bytes = 0
	last_snapshot_time = 0.0
	
	print("NetworkProfiler: Reset")


## ============================================================================
## PAYLOAD SIZE CALCULATION
## ============================================================================

func _calculate_payload_size(payload: Dictionary) -> int:
	"""Estimate wire size of a dictionary payload."""
	# Godot's var_to_bytes gives exact serialized size
	return var_to_bytes(payload).size()


func _calculate_rpc_size(method_name: String, args: Array) -> int:
	"""Estimate wire size of an RPC call."""
	# Method name + args
	var base_size := method_name.length() + 8 # method overhead
	for arg in args:
		base_size += var_to_bytes(arg).size()
	return base_size


## ============================================================================
## STATISTICS HELPERS
## ============================================================================

func _average_int(arr: Array) -> int:
	if arr.is_empty():
		return 0
	var sum := 0
	for v in arr:
		sum += int(v)
	return sum / arr.size()


func _average_float(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var sum := 0.0
	for v in arr:
		sum += float(v)
	return sum / float(arr.size())


func _min_int(arr: Array) -> int:
	if arr.is_empty():
		return 0
	var min_val := 999999999
	for v in arr:
		min_val = mini(min_val, int(v))
	return min_val


func _max_int(arr: Array) -> int:
	if arr.is_empty():
		return 0
	var max_val := 0
	for v in arr:
		max_val = maxi(max_val, int(v))
	return max_val
