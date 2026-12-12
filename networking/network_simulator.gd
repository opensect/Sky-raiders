class_name NetworkSimulator
extends RefCounted

## Phase 6: Network condition simulator for testing.
##
## Simulates various network conditions for testing network diagnostics
## and multiplayer resilience:
## - Artificial latency (ping)
## - Jitter (latency variance)
## - Packet loss (random and burst)
## - Bandwidth limits
##
## Usage:
##   var sim := NetworkSimulator.new()
##   sim.set_latency(100.0)  # 100ms one-way latency
##   sim.set_packet_loss(0.05)  # 5% loss
##   sim.set_jitter(20.0)  # ±20ms jitter
##   
##   # In your RPC send code:
##   if sim.should_drop_packet():
##       return  # Drop this packet
##   await sim.apply_latency()  # Delay before sending
##   # ... actual send ...

## Configuration
var enabled: bool = false
var latency_ms: float = 0.0  # One-way latency
var jitter_ms: float = 0.0   # Latency variance (±)
var packet_loss_rate: float = 0.0  # 0.0 - 1.0
var burst_loss_enabled: bool = false
var burst_loss_duration: float = 0.0  # Seconds
var burst_loss_interval: float = 10.0  # Seconds between bursts

## State
var burst_timer: float = 0.0
var in_burst: bool = false
var burst_active_timer: float = 0.0
var packets_sent: int = 0
var packets_dropped: int = 0

## Presets
enum Preset {
	PERFECT,      # No simulation
	LAN,          # <5ms, no loss
	GOOD_WIFI,    # 20ms, 1% loss
	FAIR_WIFI,    # 50ms, 3% loss, jitter
	POOR_WIFI,    # 100ms, 5% loss, high jitter
	MOBILE_4G,    # 80ms, 2% loss
	MOBILE_3G,    # 150ms, 5% loss
	HIGH_LATENCY, # 300ms, 10% loss
}


func _init() -> void:
	pass


## ============================================================================
## CONFIGURATION
## ============================================================================

func enable() -> void:
	"""Enable network simulation."""
	enabled = true
	print("NetworkSimulator: Enabled")


func disable() -> void:
	"""Disable network simulation."""
	enabled = false
	packets_sent = 0
	packets_dropped = 0
	print("NetworkSimulator: Disabled")


func apply_preset(preset: int) -> void:
	"""Apply a network condition preset."""
	match preset:
		Preset.PERFECT:
			latency_ms = 0.0
			jitter_ms = 0.0
			packet_loss_rate = 0.0
			burst_loss_enabled = false
			enabled = false
		
		Preset.LAN:
			latency_ms = 2.0
			jitter_ms = 1.0
			packet_loss_rate = 0.0
			burst_loss_enabled = false
			enabled = true
		
		Preset.GOOD_WIFI:
			latency_ms = 20.0
			jitter_ms = 5.0
			packet_loss_rate = 0.01
			burst_loss_enabled = false
			enabled = true
		
		Preset.FAIR_WIFI:
			latency_ms = 50.0
			jitter_ms = 15.0
			packet_loss_rate = 0.03
			burst_loss_enabled = false
			enabled = true
		
		Preset.POOR_WIFI:
			latency_ms = 100.0
			jitter_ms = 30.0
			packet_loss_rate = 0.05
			burst_loss_enabled = true
			burst_loss_duration = 1.0
			burst_loss_interval = 8.0
			enabled = true
		
		Preset.MOBILE_4G:
			latency_ms = 80.0
			jitter_ms = 20.0
			packet_loss_rate = 0.02
			burst_loss_enabled = false
			enabled = true
		
		Preset.MOBILE_3G:
			latency_ms = 150.0
			jitter_ms = 40.0
			packet_loss_rate = 0.05
			burst_loss_enabled = true
			burst_loss_duration = 0.5
			burst_loss_interval = 15.0
			enabled = true
		
		Preset.HIGH_LATENCY:
			latency_ms = 300.0
			jitter_ms = 50.0
			packet_loss_rate = 0.10
			burst_loss_enabled = true
			burst_loss_duration = 2.0
			burst_loss_interval = 10.0
			enabled = true
	
	print("NetworkSimulator: Applied preset %s" % _preset_name(preset))
	print("  Latency: %.0f ms ± %.0f ms" % [latency_ms, jitter_ms])
	print("  Loss: %.1f%%" % (packet_loss_rate * 100.0))
	if burst_loss_enabled:
		print("  Burst loss: %.1fs every %.1fs" % [burst_loss_duration, burst_loss_interval])


func set_latency(ms: float) -> void:
	"""Set one-way latency in milliseconds."""
	latency_ms = maxf(0.0, ms)


func set_jitter(ms: float) -> void:
	"""Set jitter (latency variance) in milliseconds."""
	jitter_ms = maxf(0.0, ms)


func set_packet_loss(rate: float) -> void:
	"""Set packet loss rate (0.0 - 1.0)."""
	packet_loss_rate = clampf(rate, 0.0, 1.0)


func set_burst_loss(duration_s: float, interval_s: float) -> void:
	"""Configure burst packet loss."""
	burst_loss_enabled = duration_s > 0.0
	burst_loss_duration = maxf(0.0, duration_s)
	burst_loss_interval = maxf(1.0, interval_s)


## ============================================================================
## SIMULATION
## ============================================================================

func update(delta: float) -> void:
	"""Update burst loss state (call from _process)."""
	if not enabled or not burst_loss_enabled:
		return
	
	if in_burst:
		burst_active_timer += delta
		if burst_active_timer >= burst_loss_duration:
			in_burst = false
			burst_timer = 0.0
			print("NetworkSimulator: Burst loss ended")
	else:
		burst_timer += delta
		if burst_timer >= burst_loss_interval:
			in_burst = true
			burst_active_timer = 0.0
			print("NetworkSimulator: Burst loss started (%.1fs)" % burst_loss_duration)


func should_drop_packet() -> bool:
	"""Check if this packet should be dropped."""
	if not enabled:
		return false
	
	packets_sent += 1
	
	# Burst loss overrides normal loss
	if in_burst:
		packets_dropped += 1
		return true
	
	# Random packet loss
	if randf() < packet_loss_rate:
		packets_dropped += 1
		return true
	
	return false


func apply_latency() -> void:
	"""Wait for simulated latency (async)."""
	if not enabled or latency_ms <= 0.0:
		return
	
	# Calculate actual latency with jitter
	var actual_latency := latency_ms
	if jitter_ms > 0.0:
		actual_latency += randf_range(-jitter_ms, jitter_ms)
		actual_latency = maxf(0.0, actual_latency)
	
	# Convert to seconds
	var delay_s := actual_latency / 1000.0
	
	# Wait (requires await in caller)
	if delay_s > 0.0:
		await Engine.get_main_loop().create_timer(delay_s).timeout


func get_latency_with_jitter() -> float:
	"""Get current latency including jitter (ms)."""
	if not enabled:
		return 0.0
	
	var actual := latency_ms
	if jitter_ms > 0.0:
		actual += randf_range(-jitter_ms, jitter_ms)
		actual = maxf(0.0, actual)
	
	return actual


## ============================================================================
## STATISTICS
## ============================================================================

func get_actual_loss_rate() -> float:
	"""Get actual measured packet loss rate."""
	if packets_sent == 0:
		return 0.0
	return float(packets_dropped) / float(packets_sent)


func get_stats() -> Dictionary:
	"""Get simulation statistics."""
	return {
		"enabled": enabled,
		"latency_ms": latency_ms,
		"jitter_ms": jitter_ms,
		"packet_loss_rate": packet_loss_rate,
		"burst_loss_enabled": burst_loss_enabled,
		"in_burst": in_burst,
		"packets_sent": packets_sent,
		"packets_dropped": packets_dropped,
		"actual_loss_rate": get_actual_loss_rate(),
	}


func reset_stats() -> void:
	"""Reset simulation statistics."""
	packets_sent = 0
	packets_dropped = 0
	print("NetworkSimulator: Statistics reset")


## ============================================================================
## HELPERS
## ============================================================================

func _preset_name(preset: int) -> String:
	match preset:
		Preset.PERFECT:
			return "Perfect"
		Preset.LAN:
			return "LAN"
		Preset.GOOD_WIFI:
			return "Good WiFi"
		Preset.FAIR_WIFI:
			return "Fair WiFi"
		Preset.POOR_WIFI:
			return "Poor WiFi"
		Preset.MOBILE_4G:
			return "Mobile 4G"
		Preset.MOBILE_3G:
			return "Mobile 3G"
		Preset.HIGH_LATENCY:
			return "High Latency"
		_:
			return "Unknown"


## ============================================================================
## USAGE EXAMPLES
## ============================================================================

## Example 1: Basic usage
"""
var sim := NetworkSimulator.new()
sim.set_latency(50.0)  # 50ms
sim.set_packet_loss(0.03)  # 3%
sim.enable()

func _process(delta):
	sim.update(delta)

func send_snapshot(data):
	if sim.should_drop_packet():
		return  # Simulate packet loss
	
	await sim.apply_latency()  # Simulate latency
	rpc("receive_snapshot", data)
"""

## Example 2: Using presets
"""
var sim := NetworkSimulator.new()

# Test under various conditions
sim.apply_preset(NetworkSimulator.Preset.GOOD_WIFI)
await _test_gameplay()

sim.apply_preset(NetworkSimulator.Preset.POOR_WIFI)
await _test_gameplay()

sim.apply_preset(NetworkSimulator.Preset.MOBILE_3G)
await _test_gameplay()
"""

## Example 3: Dynamic testing
"""
var sim := NetworkSimulator.new()
sim.enable()

func _process(delta):
	sim.update(delta)
	
	# Gradually increase latency for stress testing
	if Input.is_key_pressed(KEY_UP):
		sim.set_latency(sim.latency_ms + delta * 50.0)
	elif Input.is_key_pressed(KEY_DOWN):
		sim.set_latency(max(0.0, sim.latency_ms - delta * 50.0))
	
	# Press L to toggle packet loss
	if Input.is_action_just_pressed("toggle_loss"):
		if sim.packet_loss_rate > 0.0:
			sim.set_packet_loss(0.0)
		else:
			sim.set_packet_loss(0.05)
"""

## Example 4: Command-line simulation
"""
func _ready():
	var sim := NetworkSimulator.new()
	
	# Parse command-line args
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sim-latency="):
			sim.set_latency(float(arg.trim_prefix("--sim-latency=")))
			sim.enable()
		elif arg.begins_with("--sim-loss="):
			sim.set_packet_loss(float(arg.trim_prefix("--sim-loss=")))
			sim.enable()
		elif arg == "--sim-poor-wifi":
			sim.apply_preset(NetworkSimulator.Preset.POOR_WIFI)
"""
