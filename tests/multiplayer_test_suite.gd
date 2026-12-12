class_name MultiplayerTestSuite
extends RefCounted

## Phase 7: Comprehensive multiplayer test suite runner
##
## Orchestrates stress tests, network simulations, and performance profiling
## for 2-12 player scenarios under various network conditions.
##
## Usage:
##   var suite := MultiplayerTestSuite.new(game_node)
##   suite.run_full_suite()
##   # Or specific test:
##   suite.run_stress_test(8, NetworkSimulator.Preset.POOR_WIFI)

var g # game.gd reference

# Test components
var stress_test: StressTest
var network_simulator: NetworkSimulator
var network_profiler: NetworkProfiler
var performance_profiler: PerformanceProfiler

# Test state
var current_test: String = ""
var test_queue: Array = []
var test_index: int = 0
var test_results: Array[Dictionary] = []
var suite_active: bool = false

# Configuration
var player_counts: Array[int] = [2, 4, 6, 8, 10, 12]
var network_presets: Array = [
	NetworkSimulator.Preset.PERFECT,
	NetworkSimulator.Preset.GOOD_WIFI,
	NetworkSimulator.Preset.FAIR_WIFI,
	NetworkSimulator.Preset.POOR_WIFI,
]


func _init(game_node) -> void:
	g = game_node
	
	# Initialize test components
	stress_test = StressTest.new(game_node)
	network_simulator = NetworkSimulator.new()
	network_profiler = NetworkProfiler.new()
	performance_profiler = PerformanceProfiler.new()
	
	print("MultiplayerTestSuite: Initialized")


## ============================================================================
## SUITE EXECUTION
## ============================================================================

func run_full_suite() -> void:
	"""Run complete test suite - all player counts and network conditions."""
	print("")
	print("=" + "=".repeat(79))
	print("MULTIPLAYER TEST SUITE - FULL RUN")
	print("=" + "=".repeat(79))
	print("")
	
	test_queue.clear()
	test_results.clear()
	
	# Build test matrix: player count × network preset
	for player_count in player_counts:
		for preset in network_presets:
			test_queue.append({
				"type": "stress",
				"players": player_count,
				"network": preset,
			})
	
	print("Queued %d tests" % test_queue.size())
	
	test_index = 0
	suite_active = true
	_run_next_test()


func run_player_count_suite(players: int) -> void:
	"""Run tests for a specific player count across all network conditions."""
	print("Running test suite for %d players" % players)
	
	test_queue.clear()
	test_results.clear()
	
	for preset in network_presets:
		test_queue.append({
			"type": "stress",
			"players": players,
			"network": preset,
		})
	
	test_index = 0
	suite_active = true
	_run_next_test()


func run_network_suite(preset: int) -> void:
	"""Run tests for a specific network preset across all player counts."""
	print("Running test suite for network preset %d" % preset)
	
	test_queue.clear()
	test_results.clear()
	
	for player_count in player_counts:
		test_queue.append({
			"type": "stress",
			"players": player_count,
			"network": preset,
		})
	
	test_index = 0
	suite_active = true
	_run_next_test()


func run_stress_test_single(players: int, network: int = NetworkSimulator.Preset.PERFECT) -> void:
	"""Run a single stress test configuration."""
	print("Running stress test: %d players, network preset %d" % [players, network])
	
	# Apply network conditions
	network_simulator.apply_preset(network)
	
	# Start stress test
	stress_test.start_test(players, network)
	
	# Reset profilers
	network_profiler.reset()
	performance_profiler.reset()


## ============================================================================
## TEST ORCHESTRATION
## ============================================================================

func _run_next_test() -> void:
	"""Execute the next test in the queue."""
	if test_index >= test_queue.size():
		_finish_suite()
		return
	
	var test_config: Dictionary = test_queue[test_index]
	
	current_test = "%d players, preset %d" % [
		test_config["players"],
		test_config["network"]
	]
	
	print("")
	print("=" + "=".repeat(79))
	print("TEST %d/%d: %s" % [test_index + 1, test_queue.size(), current_test])
	print("=" + "=".repeat(79))
	print("")
	
	# Run the test
	run_stress_test_single(test_config["players"], test_config["network"])


func update(delta: float) -> void:
	"""Update test suite - call from game _process()."""
	if not suite_active:
		return
	
	# Update network simulator
	network_simulator.update(delta)
	
	# Update stress test
	if stress_test.active:
		stress_test.update(delta)
	
	# Update profilers
	network_profiler.update(delta)
	
	# Check if current test is complete
	if stress_test.test_complete:
		_on_test_complete()


func _on_test_complete() -> void:
	"""Handle completion of a single test."""
	var test_config: Dictionary = test_queue[test_index]
	
	# Collect results
	var result := {
		"test_name": current_test,
		"players": test_config["players"],
		"network_preset": test_config["network"],
		"metrics": stress_test.metrics.duplicate(),
		"network_report": network_profiler.get_report(),
		"performance_report": performance_profiler.get_report(),
	}
	
	test_results.append(result)
	
	# Print test summary
	_print_test_summary(result)
	
	# Move to next test
	test_index += 1
	
	# Wait a bit before next test
	await g.get_tree().create_timer(2.0).timeout
	_run_next_test()


func _finish_suite() -> void:
	"""Complete the test suite and generate final report."""
	suite_active = false
	
	print("")
	print("=" + "=".repeat(79))
	print("TEST SUITE COMPLETE")
	print("=" + "=".repeat(79))
	print("")
	
	_print_suite_summary()
	_save_results()


## ============================================================================
## REPORTING
## ============================================================================

func _print_test_summary(result: Dictionary) -> void:
	"""Print summary for a single test."""
	var metrics: Dictionary = result["metrics"]
	
	var frame_times: Array = metrics.get("frame_times", [])
	var avg_frame_time := 0.0
	var min_fps := 0.0
	
	if not frame_times.is_empty():
		var sum := 0.0
		var max_time := 0.0
		for ft in frame_times:
			sum += float(ft)
			max_time = maxf(max_time, float(ft))
		avg_frame_time = sum / float(frame_times.size())
		min_fps = 1000.0 / max_time if max_time > 0.0 else 0.0
	
	var mem_samples: Array = metrics.get("memory_samples", [])
	var mem_growth := 0
	if mem_samples.size() >= 2:
		mem_growth = mem_samples[-1] - mem_samples[0]
	
	print("")
	print("Test Summary:")
	print("  Average FPS: %.1f" % (1000.0 / avg_frame_time if avg_frame_time > 0.0 else 0.0))
	print("  Minimum FPS: %.1f" % min_fps)
	print("  Frame Drops: %d" % metrics.get("frame_drops", 0))
	print("  Memory Growth: %.2f MB" % (mem_growth / 1024.0 / 1024.0))
	print("  Peak Bullets: %d" % metrics.get("peak_bullets", 0))
	print("  Peak Explosions: %d" % metrics.get("peak_grenades", 0))
	print("")


func _print_suite_summary() -> void:
	"""Print overall suite summary."""
	if test_results.is_empty():
		print("No test results to summarize")
		return
	
	print("Ran %d tests total" % test_results.size())
	print("")
	
	# Aggregate by player count
	print("--- RESULTS BY PLAYER COUNT ---")
	for player_count in player_counts:
		var relevant := _filter_results_by_players(player_count)
		if relevant.is_empty():
			continue
		
		var avg_fps := _calculate_avg_fps(relevant)
		var min_fps := _calculate_min_fps(relevant)
		
		print("  %d players: Avg FPS %.1f, Min FPS %.1f" % [
			player_count, avg_fps, min_fps
		])
	
	print("")
	
	# Aggregate by network preset
	print("--- RESULTS BY NETWORK CONDITION ---")
	for preset in network_presets:
		var relevant := _filter_results_by_network(preset)
		if relevant.is_empty():
			continue
		
		var avg_fps := _calculate_avg_fps(relevant)
		var min_fps := _calculate_min_fps(relevant)
		var preset_name := _get_preset_name(preset)
		
		print("  %s: Avg FPS %.1f, Min FPS %.1f" % [
			preset_name, avg_fps, min_fps
		])
	
	print("")
	
	# Identify worst cases
	var worst_fps_test := _find_worst_fps_test()
	var worst_memory_test := _find_worst_memory_test()
	
	if worst_fps_test != null:
		print("Worst FPS: %s (%.1f FPS)" % [
			worst_fps_test["test_name"],
			_calculate_min_fps([worst_fps_test])
		])
	
	if worst_memory_test != null:
		var mem_growth := _calculate_memory_growth(worst_memory_test)
		print("Worst Memory: %s (%.2f MB growth)" % [
			worst_memory_test["test_name"],
			mem_growth / 1024.0 / 1024.0
		])
	
	print("")


func _save_results() -> void:
	"""Save test results to file."""
	var file_path := "user://multiplayer_test_results.json"
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	
	if file == null:
		push_error("Failed to save test results")
		return
	
	var output := {
		"timestamp": Time.get_datetime_string_from_system(),
		"tests_run": test_results.size(),
		"results": test_results,
	}
	
	file.store_string(JSON.stringify(output, "  "))
	file.close()
	
	print("Results saved to: %s" % file_path)


## ============================================================================
## ANALYSIS HELPERS
## ============================================================================

func _filter_results_by_players(player_count: int) -> Array:
	"""Filter results by player count."""
	var filtered: Array = []
	for result in test_results:
		if result.get("players", 0) == player_count:
			filtered.append(result)
	return filtered


func _filter_results_by_network(preset: int) -> Array:
	"""Filter results by network preset."""
	var filtered: Array = []
	for result in test_results:
		if result.get("network_preset", -1) == preset:
			filtered.append(result)
	return filtered


func _calculate_avg_fps(results: Array) -> float:
	"""Calculate average FPS across results."""
	if results.is_empty():
		return 0.0
	
	var total_fps := 0.0
	var count := 0
	
	for result in results:
		var metrics: Dictionary = result.get("metrics", {})
		var frame_times: Array = metrics.get("frame_times", [])
		
		if not frame_times.is_empty():
			var sum := 0.0
			for ft in frame_times:
				sum += float(ft)
			var avg_ft := sum / float(frame_times.size())
			total_fps += 1000.0 / avg_ft if avg_ft > 0.0 else 0.0
			count += 1
	
	return total_fps / float(count) if count > 0 else 0.0


func _calculate_min_fps(results: Array) -> float:
	"""Calculate minimum FPS across results."""
	var min_fps := INF
	
	for result in results:
		var metrics: Dictionary = result.get("metrics", {})
		var frame_times: Array = metrics.get("frame_times", [])
		
		if not frame_times.is_empty():
			var max_ft := 0.0
			for ft in frame_times:
				max_ft = maxf(max_ft, float(ft))
			var fps := 1000.0 / max_ft if max_ft > 0.0 else 0.0
			min_fps = minf(min_fps, fps)
	
	return min_fps if min_fps != INF else 0.0


func _calculate_memory_growth(result: Dictionary) -> int:
	"""Calculate memory growth for a result."""
	var metrics: Dictionary = result.get("metrics", {})
	var mem_samples: Array = metrics.get("memory_samples", [])
	
	if mem_samples.size() < 2:
		return 0
	
	return mem_samples[-1] - mem_samples[0]


func _find_worst_fps_test() -> Dictionary:
	"""Find test with worst FPS."""
	var worst = null
	var worst_fps := INF
	
	for result in test_results:
		var min_fps := _calculate_min_fps([result])
		if min_fps < worst_fps:
			worst_fps = min_fps
			worst = result
	
	return worst


func _find_worst_memory_test() -> Dictionary:
	"""Find test with worst memory growth."""
	var worst = null
	var worst_growth := 0
	
	for result in test_results:
		var growth := _calculate_memory_growth(result)
		if growth > worst_growth:
			worst_growth = growth
			worst = result
	
	return worst


func _get_preset_name(preset: int) -> String:
	"""Get human-readable preset name."""
	match preset:
		NetworkSimulator.Preset.PERFECT:
			return "Perfect"
		NetworkSimulator.Preset.LAN:
			return "LAN"
		NetworkSimulator.Preset.GOOD_WIFI:
			return "Good WiFi"
		NetworkSimulator.Preset.FAIR_WIFI:
			return "Fair WiFi"
		NetworkSimulator.Preset.POOR_WIFI:
			return "Poor WiFi"
		NetworkSimulator.Preset.MOBILE_4G:
			return "Mobile 4G"
		NetworkSimulator.Preset.MOBILE_3G:
			return "Mobile 3G"
		NetworkSimulator.Preset.HIGH_LATENCY:
			return "High Latency"
		_:
			return "Unknown"


## ============================================================================
## CUSTOM TESTS
## ============================================================================

func run_bandwidth_profiling_test(duration: float = 60.0) -> void:
	"""Run focused bandwidth profiling test."""
	print("Running bandwidth profiling test for %.0f seconds" % duration)
	
	network_profiler.reset()
	
	var start_time := Time.get_ticks_msec() / 1000.0
	
	# Wait for duration
	while Time.get_ticks_msec() / 1000.0 - start_time < duration:
		network_profiler.update(Engine.get_process_frames() * 0.016)
		await g.get_tree().process_frame
	
	# Print report
	network_profiler.print_report()


func run_server_profiling_test(duration: float = 60.0) -> void:
	"""Run focused server performance profiling test."""
	print("Running server profiling test for %.0f seconds" % duration)
	
	performance_profiler.reset()
	
	var start_time := Time.get_ticks_msec() / 1000.0
	
	# Profile for duration
	while Time.get_ticks_msec() / 1000.0 - start_time < duration:
		# Sample frame
		performance_profiler.begin_sample("frame")
		await g.get_tree().process_frame
		performance_profiler.end_sample("frame")
	
	# Print report
	performance_profiler.print_report()
	performance_profiler.print_frame_budget(60)
