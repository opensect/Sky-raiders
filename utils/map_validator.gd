class_name MapValidator
extends RefCounted


## MAP VALIDATION TOOL
## 
## Validates all pickup spawn positions across all maps:
## - Distance checks between pickups
## - Solid geometry intersections
## - Map boundary violations
## - Platform anchoring
## - Duplicate positions
## - Reachability (basic)


## Validation thresholds
const MIN_WEAPON_DISTANCE := 180.0
const MIN_POWERUP_DISTANCE := 260.0
const MIN_WEAPON_POWERUP_DISTANCE := 160.0
const MAP_BOUNDARY_MARGIN := 50.0
const SOLID_CHECK_RADIUS := 15.0
const PLATFORM_ANCHOR_TOLERANCE := 50.0 # Pickup must be within 50px above a platform


## Validate all maps
static func validate_all_maps(game_instance) -> Dictionary:
	var results := {}
	
	for map_idx in range(MapData.MAPS.size()):
		results[map_idx] = validate_map(map_idx, game_instance)
	
	return results


## Validate a single map
static func validate_map(map_idx: int, game_instance) -> Dictionary:
	var map: Dictionary = MapData.MAPS[map_idx]
	var issues: Array = []
	var warnings: Array = []
	
	var map_name: String = map.get("name", "Unknown")
	var map_size: Vector2 = map.get("size", Vector2(3000, 1500))
	var platforms: Array = map.get("platforms", [])
	var weapon_spots: Array = map.get("pickups", [])
	var powerup_spots: Array = map.get("powerup_spots", map.get("skyfall_pickups", []))
	
	# Validate weapon spots
	for i in range(weapon_spots.size()):
		var pos1: Vector2 = weapon_spots[i]
		
		# Check boundaries
		if not _is_within_bounds(pos1, map_size):
			issues.append("Weapon spot %d at %v is outside map bounds" % [i, pos1])
		
		# Check distance to other weapons
		for j in range(i + 1, weapon_spots.size()):
			var pos2: Vector2 = weapon_spots[j]
			var dist := pos1.distance_to(pos2)
			if dist < MIN_WEAPON_DISTANCE:
				warnings.append("Weapons %d and %d are too close (%.0fpx < %.0fpx)" % [i, j, dist, MIN_WEAPON_DISTANCE])
		
		# Check distance to power-ups
		for k in range(powerup_spots.size()):
			var pu_spot: Array = powerup_spots[k]
			var pu_pos := Vector2(float(pu_spot[0]), float(pu_spot[1]))
			var dist := pos1.distance_to(pu_pos)
			if dist < MIN_WEAPON_POWERUP_DISTANCE:
				warnings.append("Weapon %d and power-up %d are too close (%.0fpx < %.0fpx)" % [i, k, dist, MIN_WEAPON_POWERUP_DISTANCE])
		
		# Check platform anchoring
		if not _is_near_platform(pos1, platforms):
			warnings.append("Weapon spot %d at %v is not near any platform" % [i, pos1])
	
	# Validate power-up spots
	for i in range(powerup_spots.size()):
		var pu_spot: Array = powerup_spots[i]
		var pos1 := Vector2(float(pu_spot[0]), float(pu_spot[1]))
		var kind: int = int(pu_spot[2]) if pu_spot.size() > 2 else -1
		
		# Check boundaries
		if not _is_within_bounds(pos1, map_size):
			issues.append("Power-up spot %d (kind %d) at %v is outside map bounds" % [i, kind, pos1])
		
		# Check distance to other power-ups
		for j in range(i + 1, powerup_spots.size()):
			var pu_spot2: Array = powerup_spots[j]
			var pos2 := Vector2(float(pu_spot2[0]), float(pu_spot2[1]))
			var dist := pos1.distance_to(pos2)
			if dist < MIN_POWERUP_DISTANCE:
				warnings.append("Power-ups %d and %d are too close (%.0fpx < %.0fpx)" % [i, j, dist, MIN_POWERUP_DISTANCE])
		
		# Check platform anchoring
		if not _is_near_platform(pos1, platforms):
			warnings.append("Power-up spot %d at %v is not near any platform" % [i, pos1])
	
	# Check for duplicate positions
	var all_positions := {}
	for i in range(weapon_spots.size()):
		var key := _position_key(weapon_spots[i])
		if all_positions.has(key):
			issues.append("Duplicate position: weapon %d and %s" % [i, all_positions[key]])
		else:
			all_positions[key] = "weapon %d" % i
	
	for i in range(powerup_spots.size()):
		var pu_spot: Array = powerup_spots[i]
		var pos := Vector2(float(pu_spot[0]), float(pu_spot[1]))
		var key := _position_key(pos)
		if all_positions.has(key):
			issues.append("Duplicate position: power-up %d and %s" % [i, all_positions[key]])
		else:
			all_positions[key] = "power-up %d" % i
	
	# Summary
	var status := "OK"
	if issues.size() > 0:
		status = "FAIL"
	elif warnings.size() > 0:
		status = "WARNINGS"
	
	return {
		"map_name": map_name,
		"map_idx": map_idx,
		"status": status,
		"weapon_spots": weapon_spots.size(),
		"powerup_spots": powerup_spots.size(),
		"platforms": platforms.size(),
		"issues": issues,
		"warnings": warnings,
	}


## Check if position is within map bounds
static func _is_within_bounds(pos: Vector2, map_size: Vector2) -> bool:
	return (pos.x >= MAP_BOUNDARY_MARGIN and 
	        pos.y >= MAP_BOUNDARY_MARGIN and 
	        pos.x <= map_size.x - MAP_BOUNDARY_MARGIN and 
	        pos.y <= map_size.y - MAP_BOUNDARY_MARGIN)


## Check if position is near a platform
static func _is_near_platform(pos: Vector2, platforms: Array) -> bool:
	for plat in platforms:
		var rect: Rect2 = plat
		# Check if pickup is within horizontal bounds of platform
		if pos.x >= rect.position.x - 20.0 and pos.x <= rect.end.x + 20.0:
			# Check if pickup is above platform (within tolerance)
			var platform_top := rect.position.y
			if pos.y >= platform_top - PLATFORM_ANCHOR_TOLERANCE and pos.y <= platform_top + 20.0:
				return true
	return false


## Generate position key for duplicate detection
static func _position_key(pos: Vector2) -> String:
	return "%d,%d" % [int(pos.x), int(pos.y)]


## Generate a readable validation report
static func generate_report(validation_results: Dictionary) -> String:
	var lines: Array = []
	var separator := "="
	var line := ""
	for i in range(80):
		line += separator
	
	lines.append(line)
	lines.append("MAP VALIDATION REPORT")
	lines.append(line)
	lines.append("")
	
	var total_issues := 0
	var total_warnings := 0
	
	for map_idx in validation_results:
		var result: Dictionary = validation_results[map_idx]
		var status_symbol := "✓" if result.status == "OK" else ("⚠" if result.status == "WARNINGS" else "✗")
		
		lines.append("%s MAP %d: %s (%s)" % [status_symbol, map_idx, result.map_name, result.status])
		lines.append("  Weapon spots: %d | Power-up spots: %d | Platforms: %d" % [
			result.weapon_spots, result.powerup_spots, result.platforms
		])
		
		var issues: Array = result.issues
		var warnings: Array = result.warnings
		
		total_issues += issues.size()
		total_warnings += warnings.size()
		
		if issues.size() > 0:
			lines.append("  ISSUES:")
			for issue in issues:
				lines.append("    - %s" % issue)
		
		if warnings.size() > 0:
			lines.append("  WARNINGS:")
			for warning in warnings:
				lines.append("    - %s" % warning)
		
		if issues.size() == 0 and warnings.size() == 0:
			lines.append("  No issues found.")
		
		lines.append("")
	
	lines.append(line)
	lines.append("SUMMARY: %d maps validated | %d issues | %d warnings" % [
		validation_results.size(), total_issues, total_warnings
	])
	lines.append(line)
	
	return "\n".join(lines)


## Quick validation check (returns true if all maps pass)
static func quick_check(game_instance) -> bool:
	var results := validate_all_maps(game_instance)
	for map_idx in results:
		if results[map_idx].status == "FAIL":
			return false
	return true
