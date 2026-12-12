class_name PickupSpawnDirector
extends RefCounted


## CENTRALIZED PICKUP SPAWN DIRECTOR
## 
## This module is the single authority for ALL pickup spawning decisions:
## - When to spawn (global cooldowns, staggered timing)
## - Where to spawn (spatial validation, distance checks)
## - What to spawn (weapon distribution, repetition prevention)
## - Validation (collision, boundaries, cluster prevention)
##
## It works WITH the existing GamePickups and SkyfallPowerups modules,
## not as a replacement. All spawn requests pass through this director.


var g # the game node (game.gd)


## ============================================================================
## CONFIGURATION
## ============================================================================

# Global spawn intervals (prevent bursts)
const NORMAL_SPAWN_INTERVAL := 2.5 # Minimum seconds between normal pickups
const POWERUP_SPAWN_INTERVAL := 3.5 # Minimum seconds between power-ups
const DROPPED_WEAPON_SPAWN_INTERVAL := 0.3 # Minimum seconds between dropped weapons

# Spatial separation requirements (pixels)
const WEAPON_TO_WEAPON_MIN_DISTANCE := 180.0
const POWERUP_TO_POWERUP_MIN_DISTANCE := 260.0
const WEAPON_TO_POWERUP_MIN_DISTANCE := 160.0
const ANY_PICKUP_MIN_DISTANCE := 140.0 # Fallback minimum

# Map-specific distance overrides (can be tuned per map)
const MAP_DISTANCE_OVERRIDES := {
	# Map ID -> {weapon_to_weapon, powerup_to_powerup, weapon_to_powerup}
	# Example: 4: {weapon_to_weapon: 220.0}  # Skyfall needs more space
}

# Validation parameters
const MAX_POSITION_SEARCH_ATTEMPTS := 24 # Spiral search attempts
const POSITION_SEARCH_RADIUS_STEP := 25.0 # Pixels per search ring
const SOLID_GEOMETRY_CHECK_RADIUS := 15.0 # Circle radius for solid checks
const MAP_BOUNDARY_MARGIN := 50.0 # Stay away from edges

# Weapon selection weights (higher = more likely)
const WEAPON_WEIGHTS := {
	1: 10.0, # SMG
	2: 10.0, # Shotgun
	3: 7.0,  # Sniper (slightly rarer)
	4: 7.0,  # Rocket (slightly rarer)
	5: 12.0, # Health (more common)
	6: 9.0,  # Grenades
}

# Recent weapon memory
const RECENT_WEAPON_MEMORY := 5 # Track last 5 spawned weapons
static var _recent_weapons: Array[int] = []

# Pending spawn queue (deferred spawns when position unavailable)
var _pending_normal_spawns: Array = [] # [{spot_idx, kind, attempts, deferred_at}]
var _pending_powerup_spawns: Array = [] # [{spot_idx, kind, attempts, deferred_at}]
const MAX_PENDING_SPAWNS := 12
const PENDING_SPAWN_TIMEOUT := 10.0 # Give up after 10 seconds

# Global cooldown tracking
var _last_normal_spawn_time: float = -999.0
var _last_powerup_spawn_time: float = -999.0
var _last_dropped_weapon_spawn_time: float = -999.0

# Reserved positions (spawn requests in progress)
var _reserved_positions: Dictionary = {} # position_key -> {pos: Vector2, until: float}
const RESERVATION_DURATION := 0.5 # seconds


func _init(owner) -> void:
	g = owner


## ============================================================================
## MAIN API: SPAWN REQUEST VALIDATION
## ============================================================================

## Request a normal weapon/health/grenade spawn at a specific spot
## Returns true if spawn can proceed immediately, false if deferred
func request_normal_spawn(spot_idx: int, kind: int) -> bool:
	if not g.multiplayer.is_server():
		return false
	
	var now := Time.get_ticks_msec() / 1000.0
	
	# Check global cooldown
	if now - _last_normal_spawn_time < NORMAL_SPAWN_INTERVAL:
		_defer_normal_spawn(spot_idx, kind)
		return false
	
	# Get spawn position
	var spots: Array = g.MAPS[g.map_id]["pickups"]
	if spot_idx < 0 or spot_idx >= spots.size():
		return false
	
	var desired_pos: Vector2 = spots[spot_idx]
	
	# Validate position
	var validation := _validate_spawn_position(desired_pos, kind, false)
	
	if not validation.valid:
		# Try to find alternative position nearby
		var alt_pos := _find_alternative_position(desired_pos, kind, false)
		if alt_pos != Vector2.INF:
			# Found alternative - use it
			desired_pos = alt_pos
		else:
			# No valid position - defer
			_defer_normal_spawn(spot_idx, kind)
			return false
	
	# Reserve position and proceed
	_reserve_position(desired_pos)
	_last_normal_spawn_time = now
	_track_weapon_spawn(kind)
	
	return true


## Request a power-up spawn at a specific spot
## Returns true if spawn can proceed immediately, false if deferred
func request_powerup_spawn(spot_idx: int, kind: int) -> bool:
	if not g.multiplayer.is_server():
		return false
	
	var now := Time.get_ticks_msec() / 1000.0
	
	# Check global cooldown
	if now - _last_powerup_spawn_time < POWERUP_SPAWN_INTERVAL:
		_defer_powerup_spawn(spot_idx, kind)
		return false
	
	# Get spawn position
	var spots: Array = g.MAPS[g.map_id].get("powerup_spots", g.MAPS[g.map_id].get("skyfall_pickups", []))
	if spot_idx < 0 or spot_idx >= spots.size():
		return false
	
	var spot: Array = spots[spot_idx]
	var desired_pos := Vector2(float(spot[0]), float(spot[1]))
	
	# Validate position
	var validation := _validate_spawn_position(desired_pos, kind, true)
	
	if not validation.valid:
		# Try to find alternative position nearby
		var alt_pos := _find_alternative_position(desired_pos, kind, true)
		if alt_pos != Vector2.INF:
			# Found alternative - use it
			desired_pos = alt_pos
		else:
			# No valid position - defer
			_defer_powerup_spawn(spot_idx, kind)
			return false
	
	# Reserve position and proceed
	_reserve_position(desired_pos)
	_last_powerup_spawn_time = now
	
	return true


## Request a dropped weapon spawn at a specific position
## Returns the validated position (may be adjusted) or INF if invalid
func request_dropped_weapon_spawn(desired_pos: Vector2, kind: int, fallback_pos: Vector2 = Vector2.INF) -> Vector2:
	if not g.multiplayer.is_server():
		return Vector2.INF
	
	var now := Time.get_ticks_msec() / 1000.0
	
	# Dropped weapons have relaxed cooldown (more can spawn)
	if now - _last_dropped_weapon_spawn_time < DROPPED_WEAPON_SPAWN_INTERVAL:
		return Vector2.INF
	
	# Try desired position first
	var validation := _validate_spawn_position(desired_pos, kind, false)
	if validation.valid:
		_reserve_position(desired_pos)
		_last_dropped_weapon_spawn_time = now
		return desired_pos
	
	# Try alternative near desired position
	var alt_pos := _find_alternative_position(desired_pos, kind, false)
	if alt_pos != Vector2.INF:
		_reserve_position(alt_pos)
		_last_dropped_weapon_spawn_time = now
		return alt_pos
	
	# Try fallback position (player position)
	if fallback_pos != Vector2.INF:
		validation = _validate_spawn_position(fallback_pos, kind, false)
		if validation.valid:
			_reserve_position(fallback_pos)
			_last_dropped_weapon_spawn_time = now
			return fallback_pos
	
	return Vector2.INF


## ============================================================================
## POSITION VALIDATION
## ============================================================================

## Validate a spawn position against all safety requirements
func _validate_spawn_position(pos: Vector2, kind: int, is_powerup: bool) -> Dictionary:
	var result := {
		"valid": true,
		"reason": "",
	}
	
	# Check map boundaries
	if not _is_within_map_bounds(pos):
		result.valid = false
		result.reason = "out_of_bounds"
		return result
	
	# Check solid geometry
	if not g.game_spawn.spawn_points.is_point_clear(pos, SOLID_GEOMETRY_CHECK_RADIUS):
		result.valid = false
		result.reason = "solid_geometry"
		return result
	
	# Check distance to all existing pickups
	var min_distance := _get_minimum_distance(kind, is_powerup)
	
	for child in g.pickups_node.get_children():
		var existing_pos: Vector2 = child.position
		var existing_kind: int = int(child.get("kind"))
		var existing_is_powerup: bool = existing_kind >= 8
		
		var required_dist := _get_required_distance_between(kind, is_powerup, existing_kind, existing_is_powerup)
		var actual_dist := pos.distance_to(existing_pos)
		
		if actual_dist < required_dist:
			result.valid = false
			result.reason = "too_close_to_existing_pickup"
			return result
	
	# Check reserved positions
	for key in _reserved_positions:
		var reserved: Dictionary = _reserved_positions[key]
		var reserved_pos: Vector2 = reserved.pos
		if pos.distance_to(reserved_pos) < ANY_PICKUP_MIN_DISTANCE:
			result.valid = false
			result.reason = "position_reserved"
			return result
	
	return result


## Find an alternative spawn position near the desired location
func _find_alternative_position(desired_pos: Vector2, kind: int, is_powerup: bool) -> Vector2:
	# Spiral search outward from desired position
	for ring in range(1, MAX_POSITION_SEARCH_ATTEMPTS + 1):
		var radius := POSITION_SEARCH_RADIUS_STEP * float(ring)
		var angles := 8 if ring == 1 else mini(16, ring * 4)
		
		for a in range(angles):
			var angle := TAU * float(a) / float(angles)
			var candidate := desired_pos + Vector2(cos(angle), sin(angle)) * radius
			
			var validation := _validate_spawn_position(candidate, kind, is_powerup)
			if validation.valid:
				return candidate
	
	return Vector2.INF


## Check if position is within map boundaries
func _is_within_map_bounds(pos: Vector2) -> bool:
	var margin := MAP_BOUNDARY_MARGIN
	return (pos.x >= margin and 
	        pos.y >= margin and 
	        pos.x <= g.map_size.x - margin and 
	        pos.y <= g.map_size.y - margin)


## Get minimum distance for a pickup kind
func _get_minimum_distance(kind: int, is_powerup: bool) -> float:
	# Check map-specific overrides
	var overrides: Dictionary = MAP_DISTANCE_OVERRIDES.get(g.map_id, {})
	
	if is_powerup:
		return overrides.get("powerup_to_powerup", POWERUP_TO_POWERUP_MIN_DISTANCE)
	else:
		return overrides.get("weapon_to_weapon", WEAPON_TO_WEAPON_MIN_DISTANCE)


## Get required distance between two specific pickup types
func _get_required_distance_between(kind1: int, is_powerup1: bool, kind2: int, is_powerup2: bool) -> float:
	var overrides: Dictionary = MAP_DISTANCE_OVERRIDES.get(g.map_id, {})
	
	if is_powerup1 and is_powerup2:
		return overrides.get("powerup_to_powerup", POWERUP_TO_POWERUP_MIN_DISTANCE)
	elif not is_powerup1 and not is_powerup2:
		return overrides.get("weapon_to_weapon", WEAPON_TO_WEAPON_MIN_DISTANCE)
	else:
		return overrides.get("weapon_to_powerup", WEAPON_TO_POWERUP_MIN_DISTANCE)


## ============================================================================
## WEAPON SELECTION ALGORITHM
## ============================================================================

## Select next weapon kind using weighted selection with repetition prevention
static func select_weapon_kind(spot_idx: int, centre_kind_next: int, available_kinds: Array[int] = [1, 2, 3, 4, 5, 6]) -> int:
	# Centre spot always gets the alternating Sniper/Rocket
	if spot_idx == PickupSpawnSchedule.CENTRE_SPOT:
		return centre_kind_next
	
	# Build weighted selection pool, excluding recent weapons
	var candidates := {}
	var total_weight := 0.0
	
	for kind in available_kinds:
		# Skip recently spawned weapons (unless it's the only option)
		if _recent_weapons.has(kind) and available_kinds.size() > _recent_weapons.size():
			continue
		
		var weight := WEAPON_WEIGHTS.get(kind, 5.0)
		candidates[kind] = weight
		total_weight += weight
	
	# If all were filtered, allow any
	if candidates.is_empty():
		for kind in available_kinds:
			var weight := WEAPON_WEIGHTS.get(kind, 5.0)
			candidates[kind] = weight
			total_weight += weight
	
	# Weighted random selection
	var roll := randf() * total_weight
	var cumulative := 0.0
	
	for kind in candidates:
		cumulative += candidates[kind]
		if roll <= cumulative:
			return kind
	
	# Fallback (should never reach)
	return available_kinds[randi() % available_kinds.size()]


## Track a weapon spawn for repetition prevention
static func _track_weapon_spawn(kind: int) -> void:
	if kind < 1 or kind > 6:
		return # Only track normal weapons/items
	
	_recent_weapons.append(kind)
	if _recent_weapons.size() > RECENT_WEAPON_MEMORY:
		_recent_weapons.remove_at(0)


## Reset weapon spawn history (match start)
static func reset_weapon_history() -> void:
	_recent_weapons.clear()


## ============================================================================
## DEFERRED SPAWN QUEUE
## ============================================================================

## Add a normal spawn to the pending queue
func _defer_normal_spawn(spot_idx: int, kind: int) -> void:
	if _pending_normal_spawns.size() >= MAX_PENDING_SPAWNS:
		return # Queue full
	
	_pending_normal_spawns.append({
		"spot_idx": spot_idx,
		"kind": kind,
		"attempts": 0,
		"deferred_at": Time.get_ticks_msec() / 1000.0,
	})


## Add a power-up spawn to the pending queue
func _defer_powerup_spawn(spot_idx: int, kind: int) -> void:
	if _pending_powerup_spawns.size() >= MAX_PENDING_SPAWNS:
		return # Queue full
	
	_pending_powerup_spawns.append({
		"spot_idx": spot_idx,
		"kind": kind,
		"attempts": 0,
		"deferred_at": Time.get_ticks_msec() / 1000.0,
	})


## Process pending spawns (call every frame from game.gd)
func process_pending_spawns(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	
	# Process normal spawns
	var i := 0
	while i < _pending_normal_spawns.size():
		var spawn: Dictionary = _pending_normal_spawns[i]
		
		# Timeout check
		if now - float(spawn.deferred_at) > PENDING_SPAWN_TIMEOUT:
			_pending_normal_spawns.remove_at(i)
			continue
		
		var spot_idx: int = int(spawn.spot_idx)
		var kind: int = int(spawn.kind)
		
		# Retry spawn
		if request_normal_spawn(spot_idx, kind):
			# Success - actually execute the spawn
			execute_normal_spawn(spot_idx, kind)
			_pending_normal_spawns.remove_at(i)
		else:
			var attempts: int = int(spawn.get("attempts", 0)) + 1
			spawn["attempts"] = attempts
			i += 1
	
	# Process power-up spawns
	i = 0
	while i < _pending_powerup_spawns.size():
		var spawn: Dictionary = _pending_powerup_spawns[i]
		
		# Timeout check
		if now - float(spawn.deferred_at) > PENDING_SPAWN_TIMEOUT:
			_pending_powerup_spawns.remove_at(i)
			continue
		
		var spot_idx: int = int(spawn.spot_idx)
		var kind: int = int(spawn.kind)
		
		# Retry spawn
		if request_powerup_spawn(spot_idx, kind):
			# Success - actually execute the spawn
			execute_powerup_spawn(spot_idx, kind)
			_pending_powerup_spawns.remove_at(i)
		else:
			var attempts: int = int(spawn.get("attempts", 0)) + 1
			spawn["attempts"] = attempts
			i += 1
	
	# Clean up expired reservations
	_clean_expired_reservations()


## Execute a normal spawn (called after validation passes)
func execute_normal_spawn(spot_idx: int, kind: int) -> void:
	# Delegate to GamePickups - call the actual spawn, not the validation
	if g.game_pickups != null:
		var spots: Array = g.MAPS[g.map_id]["pickups"]
		var pos: Vector2 = spots[spot_idx % spots.size()]
		var pname := "pickup_" + str(Time.get_ticks_msec()) + "_" + str(spot_idx)
		g._test_weapon_spawns += 1
		g.game_pickups.spawn_pickup(pos, kind, spot_idx, pname)


## Execute a power-up spawn (called after validation passes)
func execute_powerup_spawn(spot_idx: int, kind: int) -> void:
	# Delegate to Skyfall powerup spawn
	var spots: Array = g.MAPS[g.map_id].get("powerup_spots", g.MAPS[g.map_id].get("skyfall_pickups", []))
	if spot_idx < 0 or spot_idx >= spots.size():
		return
	
	var spot: Array = spots[spot_idx]
	var pos := Vector2(float(spot[0]), float(spot[1]))
	var pname := "powerup_" + str(Time.get_ticks_msec()) + "_" + str(spot_idx)
	g._test_powerup_spawns += 1
	g.game_pickups.spawn_pickup(pos, kind, 100 + spot_idx, pname)


## ============================================================================
## POSITION RESERVATION
## ============================================================================

## Reserve a position temporarily to prevent concurrent spawns
func _reserve_position(pos: Vector2) -> void:
	var key := _position_key(pos)
	var now := Time.get_ticks_msec() / 1000.0
	_reserved_positions[key] = {
		"pos": pos,
		"until": now + RESERVATION_DURATION,
	}


## Generate a string key from a position
func _position_key(pos: Vector2) -> String:
	return "%d,%d" % [int(pos.x / 10.0), int(pos.y / 10.0)]


## Clean up expired position reservations
func _clean_expired_reservations() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var to_remove: Array = []
	
	for key in _reserved_positions:
		var reserved: Dictionary = _reserved_positions[key]
		if now > float(reserved.until):
			to_remove.append(key)
	
	for key in to_remove:
		_reserved_positions.erase(key)


## ============================================================================
## DEBUGGING & STATISTICS
## ============================================================================

## Get spawn statistics
func get_stats() -> Dictionary:
	return {
		"pending_normal_spawns": _pending_normal_spawns.size(),
		"pending_powerup_spawns": _pending_powerup_spawns.size(),
		"reserved_positions": _reserved_positions.size(),
		"recent_weapons": _recent_weapons.duplicate(),
		"time_since_last_normal": Time.get_ticks_msec() / 1000.0 - _last_normal_spawn_time,
		"time_since_last_powerup": Time.get_ticks_msec() / 1000.0 - _last_powerup_spawn_time,
	}


## Stagger initial timers to prevent synchronized spawns
## Call this when initializing a new match
static func stagger_initial_timers(timers: Dictionary, spot_count: int, base_time: float) -> void:
	for i in spot_count:
		# Stagger between 70% and 100% of base time
		var stagger_factor := 0.7 + (randf() * 0.3)
		timers[i] = base_time * stagger_factor


## Clear all state (match end)
func clear() -> void:
	_pending_normal_spawns.clear()
	_pending_powerup_spawns.clear()
	_reserved_positions.clear()
	_last_normal_spawn_time = -999.0
	_last_powerup_spawn_time = -999.0
	_last_dropped_weapon_spawn_time = -999.0
	PickupSpawnDirector.reset_weapon_history()
