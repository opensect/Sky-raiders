class_name PerformanceProfiler
extends RefCounted

## Phase 7: Server performance profiler
##
## Measures host-side processing time for critical gameplay systems.
## Identifies bottlenecks in physics, networking, and game logic.
##
## Usage:
##   var profiler := PerformanceProfiler.new()
##   profiler.begin_sample("physics")
##   # ... physics processing ...
##   profiler.end_sample("physics")
##   profiler.print_report()

# Sample categories
var samples: Dictionary = {}  # category -> SampleData

class SampleData:
	var category: String = ""
	var sample_count: int = 0
	var total_time_us: int = 0  # microseconds
	var min_time_us: int = 999999999
	var max_time_us: int = 0
	var current_start_us: int = 0
	var is_sampling: bool = false
	var history: Array[int] = []  # Last N samples
	
	const HISTORY_SIZE: int = 60
	
	func _init(cat: String) -> void:
		category = cat
	
	func begin() -> void:
		if is_sampling:
			push_warning("PerformanceProfiler: Nested sampling detected for '%s'" % category)
			return
		is_sampling = true
		current_start_us = Time.get_ticks_usec()
	
	func end() -> void:
		if not is_sampling:
			push_warning("PerformanceProfiler: end() called without begin() for '%s'" % category)
			return
		
		var elapsed_us := Time.get_ticks_usec() - current_start_us
		is_sampling = false
		
		sample_count += 1
		total_time_us += elapsed_us
		min_time_us = mini(min_time_us, elapsed_us)
		max_time_us = maxi(max_time_us, elapsed_us)
		
		history.append(elapsed_us)
		if history.size() > HISTORY_SIZE:
			history.pop_front()
	
	func average_time_ms() -> float:
		if sample_count == 0:
			return 0.0
		return float(total_time_us) / float(sample_count) / 1000.0
	
	func min_time_ms() -> float:
		return float(min_time_us) / 1000.0
	
	func max_time_ms() -> float:
		return float(max_time_us) / 1000.0
	
	func get_percentile(p: float) -> float:
		if history.is_empty():
			return 0.0
		var sorted := history.duplicate()
		sorted.sort()
		var index := int(float(sorted.size()) * p)
		index = clampi(index, 0, sorted.size() - 1)
		return float(sorted[index]) / 1000.0


func _init() -> void:
	print("PerformanceProfiler: Initialized")


## ============================================================================
## SAMPLING API
## ============================================================================

func begin_sample(category: String) -> void:
	"""Begin timing a code section."""
	if not samples.has(category):
		samples[category] = SampleData.new(category)
	
	var data: SampleData = samples[category]
	data.begin()


func end_sample(category: String) -> void:
	"""End timing a code section."""
	if not samples.has(category):
		push_warning("PerformanceProfiler: end_sample() called for unknown category '%s'" % category)
		return
	
	var data: SampleData = samples[category]
	data.end()


func measure(category: String, callable: Callable) -> Variant:
	"""Measure execution time of a callable and return its result."""
	begin_sample(category)
	var result = callable.call()
	end_sample(category)
	return result


## ============================================================================
## REPORTING
## ============================================================================

func get_report() -> Dictionary:
	"""Get performance report as a dictionary."""
	var report := {}
	
	for category in samples.keys():
		var data: SampleData = samples[category]
		report[category] = {
			"count": data.sample_count,
			"avg_ms": data.average_time_ms(),
			"min_ms": data.min_time_ms(),
			"max_ms": data.max_time_ms(),
			"p50_ms": data.get_percentile(0.50),
			"p95_ms": data.get_percentile(0.95),
			"p99_ms": data.get_percentile(0.99),
			"total_ms": float(data.total_time_us) / 1000.0,
		}
	
	return report


func print_report() -> void:
	"""Print formatted performance report."""
	var report := get_report()
	
	if report.is_empty():
		print("PerformanceProfiler: No samples collected")
		return
	
	print("")
	print("=" + "=".repeat(89))
	print("PERFORMANCE PROFILER REPORT")
	print("=" + "=".repeat(89))
	print("")
	
	# Calculate column widths
	var categories: Array = []
	for category in report.keys():
		categories.append(category)
	categories.sort()
	
	# Print header
	print("%-20s %8s %8s %8s %8s %8s %8s %10s" % [
		"Category", "Count", "Avg", "Min", "Max", "P95", "P99", "Total"
	])
	print("-" + "-".repeat(89))
	
	# Print each category
	for category in categories:
		var data: Dictionary = report[category]
		print("%-20s %8d %7.2fms %7.2fms %7.2fms %7.2fms %7.2fms %9.2fms" % [
			category,
			data["count"],
			data["avg_ms"],
			data["min_ms"],
			data["max_ms"],
			data["p95_ms"],
			data["p99_ms"],
			data["total_ms"],
		])
	
	print("")
	print("=" + "=".repeat(89))
	
	# Identify bottlenecks
	_print_bottleneck_analysis(report)


func _print_bottleneck_analysis(report: Dictionary) -> void:
	"""Identify and print performance bottlenecks."""
	print("")
	print("--- BOTTLENECK ANALYSIS ---")
	print("")
	
	var issues: Array[String] = []
	
	for category in report.keys():
		var data: Dictionary = report[category]
		
		# Check if average time is concerning
		if data["avg_ms"] > 5.0:
			issues.append("'%s' averages %.2f ms per call (target <5ms)" % [category, data["avg_ms"]])
		
		# Check if P99 is spiking
		if data["p99_ms"] > 16.0:
			issues.append("'%s' P99 is %.2f ms (target <16ms for 60 FPS)" % [category, data["p99_ms"]])
		
		# Check if max time is way beyond average (indicating spikes)
		if data["max_ms"] > data["avg_ms"] * 5.0 and data["max_ms"] > 10.0:
			issues.append("'%s' has severe spikes: max %.2f ms vs avg %.2f ms" % [
				category, data["max_ms"], data["avg_ms"]
			])
	
	if issues.is_empty():
		print("  No significant bottlenecks detected.")
	else:
		for i in issues.size():
			print("  %d. %s" % [i + 1, issues[i]])
	
	print("")


func reset() -> void:
	"""Reset all profiling data."""
	samples.clear()
	print("PerformanceProfiler: Reset")


## ============================================================================
## FRAME BUDGET ANALYSIS
## ============================================================================

func check_frame_budget(target_fps: int = 60) -> Dictionary:
	"""Check if samples fit within target frame budget."""
	var frame_budget_ms := 1000.0 / float(target_fps)
	var report := get_report()
	
	var total_avg_ms := 0.0
	var total_p99_ms := 0.0
	
	for category in report.keys():
		var data: Dictionary = report[category]
		total_avg_ms += data["avg_ms"]
		total_p99_ms += data["p99_ms"]
	
	var avg_budget_pct := (total_avg_ms / frame_budget_ms) * 100.0
	var p99_budget_pct := (total_p99_ms / frame_budget_ms) * 100.0
	
	return {
		"target_fps": target_fps,
		"frame_budget_ms": frame_budget_ms,
		"total_avg_ms": total_avg_ms,
		"total_p99_ms": total_p99_ms,
		"avg_budget_used_pct": avg_budget_pct,
		"p99_budget_used_pct": p99_budget_pct,
		"avg_within_budget": total_avg_ms < frame_budget_ms,
		"p99_within_budget": total_p99_ms < frame_budget_ms,
	}


func print_frame_budget(target_fps: int = 60) -> void:
	"""Print frame budget analysis."""
	var budget := check_frame_budget(target_fps)
	
	print("")
	print("--- FRAME BUDGET ANALYSIS (%d FPS) ---" % target_fps)
	print("  Frame Budget: %.2f ms" % budget["frame_budget_ms"])
	print("  Average Used: %.2f ms (%.1f%%)" % [budget["total_avg_ms"], budget["avg_budget_used_pct"]])
	print("  P99 Used: %.2f ms (%.1f%%)" % [budget["total_p99_ms"], budget["p99_budget_used_pct"]])
	print("")
	
	if budget["avg_within_budget"]:
		print("  ✓ Average performance within budget")
	else:
		print("  ✗ Average performance EXCEEDS budget")
	
	if budget["p99_within_budget"]:
		print("  ✓ P99 performance within budget")
	else:
		print("  ✗ P99 performance EXCEEDS budget")
	
	print("")


## ============================================================================
## CONTINUOUS MONITORING
## ============================================================================

func get_live_stats(category: String) -> Dictionary:
	"""Get live statistics for a category without stopping the profiler."""
	if not samples.has(category):
		return {}
	
	var data: SampleData = samples[category]
	return {
		"count": data.sample_count,
		"avg_ms": data.average_time_ms(),
		"min_ms": data.min_time_ms(),
		"max_ms": data.max_time_ms(),
	}


func get_summary() -> String:
	"""Get one-line summary of key metrics."""
	var report := get_report()
	
	if report.is_empty():
		return "No samples"
	
	var total_avg := 0.0
	var max_category := ""
	var max_time := 0.0
	
	for category in report.keys():
		var data: Dictionary = report[category]
		total_avg += data["avg_ms"]
		if data["avg_ms"] > max_time:
			max_time = data["avg_ms"]
			max_category = category
	
	return "Total avg: %.2f ms | Slowest: %s (%.2f ms)" % [total_avg, max_category, max_time]
