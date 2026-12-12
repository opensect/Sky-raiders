class_name PickupAuthority
extends RefCounted

# PHASE 4: Server-authoritative pickup and inventory system
# - Unique pickup identification
# - Request validation
# - Atomic consumption
# - Inventory authority
# - Duplicate prevention

# Pickup state tracking
var _pickups: Dictionary = {} # pickup_id → {type, position, available, respawn_time, spot_index}
var _next_pickup_id: int = 1
var _consumed_pickups: Dictionary = {} # pickup_id → timestamp (bounded history)

# Request tracking
var _last_pickup_request: Dictionary = {} # peer_id → timestamp
var _pickup_requests: Dictionary = {} # peer_id → Array[request_id] (bounded)

# Inventory state (authoritative)
var _player_weapons: Dictionary = {} # peer_id → Array[weapon_id]
var _player_ammo: Dictionary = {} # peer_id → {weapon_id → magazine_count}
var _player_reserve: Dictionary = {} # peer_id → {weapon_id → reserve_count}
var _player_grenades: Dictionary = {} # peer_id → count
var _player_health: Dictionary = {} # peer_id → current_health
var _player_powerups: Dictionary = {} # peer_id → Array[powerup_kind]

# Configuration
const MAX_PICKUP_DISTANCE := 50.0 # Maximum collection distance (pixels)
const PICKUP_REQUEST_COOLDOWN := 0.1 # Minimum time between requests (seconds)
const MAX_CONSUMED_HISTORY := 128 # Bounded duplicate prevention
const MAX_REQUEST_HISTORY := 32 # Bounded request tracking
const DROPPED_WEAPON_LIFETIME := 20.0 # Dropped weapon expiration


# PHASE 4: Register pickup with unique ID
func register_pickup(pickup_node: Node, pickup_type: int, position: Vector2, spot_index: int = -1) -> int:
	if pickup_node == null or pickup_type not in PickupKinds.VALID_KINDS:
		return -1
	
	var pickup_id := _next_pickup_id
	_next_pickup_id += 1
	
	_pickups[pickup_id] = {
		"node": weakref(pickup_node),
		"type": pickup_type,
		"position": position,
		"available": true,
		"respawn_time": 0.0,
		"spot_index": spot_index,
		"registered_at": Time.get_ticks_msec() / 1000.0,
	}
	
	return pickup_id


# PHASE 4: Validate pickup request
func validate_pickup_request(peer_id: int, pickup_id: int, player_node: Node, player_position: Vector2) -> Dictionary:
	var result := {
		"valid": false,
		"reason": "",
		"pickup_type": -1,
	}
	
	# PHASE 4: Peer identity validation
	if peer_id <= 0:
		result["reason"] = "invalid_peer"
		return result
	
	# PHASE 4: Player validation
	if player_node == null or not player_node.alive:
		result["reason"] = "player_not_alive"
		return result
	
	# PHASE 4: Request rate limiting
	var now := Time.get_ticks_msec() / 1000.0
	var last_req := float(_last_pickup_request.get(peer_id, -999.0))
	if now - last_req < PICKUP_REQUEST_COOLDOWN:
		result["reason"] = "request_too_fast"
		return result
	
	# PHASE 4: Pickup existence validation
	if not _pickups.has(pickup_id):
		result["reason"] = "pickup_not_found"
		return result
	
	var pickup: Dictionary = _pickups[pickup_id]
	
	# PHASE 4: Availability validation
	if not pickup["available"]:
		result["reason"] = "pickup_unavailable"
		return result
	
	# PHASE 4: Duplicate consumption check
	if _consumed_pickups.has(pickup_id):
		result["reason"] = "pickup_already_consumed"
		return result
	
	# PHASE 4: Distance validation
	var pickup_pos: Vector2 = pickup["position"]
	var distance := player_position.distance_to(pickup_pos)
	if distance > MAX_PICKUP_DISTANCE:
		result["reason"] = "too_far"
		return result
	
	# PHASE 4: Type-specific validation
	var pickup_type: int = pickup["type"]
	
	if pickup_type >= 1 and pickup_type <= 4:
		# Weapon pickup - check inventory capacity
		if not _can_add_weapon(peer_id, pickup_type):
			result["reason"] = "inventory_full"
			return result
	elif pickup_type == 5:
		# Health pickup - check if at max health
		var current_health := int(_player_health.get(peer_id, 100))
		if current_health >= 100:
			result["reason"] = "health_full"
			return result
	elif pickup_type == 6:
		# Grenade pickup - check if at max
		var current_grenades := int(_player_grenades.get(peer_id, 0))
		if current_grenades >= 4:
			result["reason"] = "grenades_full"
			return result
	elif pickup_type >= 8 and pickup_type <= 13:
		# Power-up pickup - check slot availability
		var current_powerups: Array = _player_powerups.get(peer_id, [])
		if current_powerups.size() >= PickupKinds.MAX_STORED:
			result["reason"] = "powerup_slots_full"
			return result
		if pickup_type in current_powerups:
			result["reason"] = "powerup_duplicate"
			return result
	
	# Valid request
	_last_pickup_request[peer_id] = now
	result["valid"] = true
	result["pickup_type"] = pickup_type
	return result


# PHASE 4: Atomically consume pickup and apply effect
func consume_pickup(peer_id: int, pickup_id: int, player_node: Node) -> Dictionary:
	var result := {
		"consumed": false,
		"effect_applied": false,
		"new_state": {},
	}
	
	if not _pickups.has(pickup_id):
		return result
	
	var pickup: Dictionary = _pickups[pickup_id]
	
	# PHASE 4: Atomic availability check and lock
	if not pickup["available"]:
		return result
	
	pickup["available"] = false
	var now := Time.get_ticks_msec() / 1000.0
	_consumed_pickups[pickup_id] = now
	
	# Bounded history
	while _consumed_pickups.size() > MAX_CONSUMED_HISTORY:
		var oldest_id := -1
		var oldest_time := INF
		for pid in _consumed_pickups:
			var t := float(_consumed_pickups[pid])
			if t < oldest_time:
				oldest_time = t
				oldest_id = pid
		if oldest_id >= 0:
			_consumed_pickups.erase(oldest_id)
	
	result["consumed"] = true
	
	# PHASE 4: Apply effect based on pickup type
	var pickup_type: int = pickup["type"]
	
	if pickup_type >= 1 and pickup_type <= 4:
		# Weapon pickup
		result["new_state"] = _apply_weapon_pickup(peer_id, pickup_type, player_node)
		result["effect_applied"] = true
	elif pickup_type == 5:
		# Health pickup
		result["new_state"] = _apply_health_pickup(peer_id, 50)
		result["effect_applied"] = true
	elif pickup_type == 6:
		# Grenade pickup
		result["new_state"] = _apply_grenade_pickup(peer_id, 2)
		result["effect_applied"] = true
	elif pickup_type >= 8 and pickup_type <= 13:
		# Power-up pickup
		result["new_state"] = _apply_powerup_pickup(peer_id, pickup_type)
		result["effect_applied"] = true
	
	return result


# PHASE 4: Apply weapon pickup effect
func _apply_weapon_pickup(peer_id: int, weapon_id: int, player_node: Node) -> Dictionary:
	var weapons: Array = _player_weapons.get(peer_id, [0, 5]) # Rifle + pistol default
	var dropped_weapon := -1
	
	# Check if weapon already owned
	if weapon_id not in weapons:
		# Check if need to drop weapon (max 2: rifle + 1 extra)
		if weapons.size() >= 3: # Rifle, extra, pistol
			# Drop the extra (not rifle or pistol)
			for w in weapons:
				if w != 0 and w != 5:
					dropped_weapon = w
					weapons.erase(w)
					break
		
		weapons.append(weapon_id)
	
	_player_weapons[peer_id] = weapons
	
	# Set full magazine and reserve
	var mag_cap := int(WeaponData.get_weapon(weapon_id).get("mag", 0))
	var reserve_cap := int(WeaponData.get_weapon(weapon_id).get("reserve", 0))
	
	if not _player_ammo.has(peer_id):
		_player_ammo[peer_id] = {}
	_player_ammo[peer_id][weapon_id] = mag_cap
	
	if not _player_reserve.has(peer_id):
		_player_reserve[peer_id] = {}
	_player_reserve[peer_id][weapon_id] = reserve_cap
	
	return {
		"weapons": weapons.duplicate(),
		"current_weapon": weapon_id,
		"magazine": mag_cap,
		"reserve": reserve_cap,
		"dropped_weapon": dropped_weapon,
	}


# PHASE 4: Apply health pickup effect
func _apply_health_pickup(peer_id: int, amount: int) -> Dictionary:
	var current := int(_player_health.get(peer_id, 100))
	var new_health := mini(100, current + amount)
	_player_health[peer_id] = new_health
	
	return {
		"health": new_health,
		"gained": new_health - current,
	}


# PHASE 4: Apply grenade pickup effect
func _apply_grenade_pickup(peer_id: int, amount: int) -> Dictionary:
	var current := int(_player_grenades.get(peer_id, 0))
	var new_count := mini(4, current + amount)
	_player_grenades[peer_id] = new_count
	
	return {
		"grenades": new_count,
		"gained": new_count - current,
	}


# PHASE 4: Apply power-up pickup effect
func _apply_powerup_pickup(peer_id: int, powerup_kind: int) -> Dictionary:
	var current: Array = _player_powerups.get(peer_id, [])
	
	if powerup_kind not in current and current.size() < PickupKinds.MAX_STORED:
		current.append(powerup_kind)
	
	_player_powerups[peer_id] = current
	
	return {
		"powerups": current.duplicate(),
		"added": powerup_kind,
	}


# PHASE 4: Check if weapon can be added to inventory
func _can_add_weapon(peer_id: int, weapon_id: int) -> bool:
	var weapons: Array = _player_weapons.get(peer_id, [0, 5])
	
	# Already owned
	if weapon_id in weapons:
		return true
	
	# Can add if not at capacity (rifle + 1 extra + pistol = 3 max)
	return weapons.size() < 3


# PHASE 4: Unregister pickup (collected or expired)
func unregister_pickup(pickup_id: int) -> void:
	_pickups.erase(pickup_id)


# PHASE 4: Update pickup position (for dropped weapons)
func update_pickup_position(pickup_id: int, new_position: Vector2) -> void:
	if _pickups.has(pickup_id):
		_pickups[pickup_id]["position"] = new_position


# PHASE 4: Set player inventory state (respawn, round reset)
func set_player_state(peer_id: int, weapons: Array, ammo: Dictionary, reserve: Dictionary, grenades: int, health: int, powerups: Array) -> void:
	_player_weapons[peer_id] = weapons.duplicate()
	_player_ammo[peer_id] = ammo.duplicate()
	_player_reserve[peer_id] = reserve.duplicate()
	_player_grenades[peer_id] = grenades
	_player_health[peer_id] = health
	_player_powerups[peer_id] = powerups.duplicate()


# PHASE 4: Clear player state (disconnect)
func clear_player(peer_id: int) -> void:
	_last_pickup_request.erase(peer_id)
	_pickup_requests.erase(peer_id)
	_player_weapons.erase(peer_id)
	_player_ammo.erase(peer_id)
	_player_reserve.erase(peer_id)
	_player_grenades.erase(peer_id)
	_player_health.erase(peer_id)
	_player_powerups.erase(peer_id)


# PHASE 4: Clear all state (round reset)
func clear_all() -> void:
	_pickups.clear()
	_consumed_pickups.clear()
	_last_pickup_request.clear()
	_pickup_requests.clear()
	_player_weapons.clear()
	_player_ammo.clear()
	_player_reserve.clear()
	_player_grenades.clear()
	_player_health.clear()
	_player_powerups.clear()


# PHASE 4: Get statistics
func get_stats() -> Dictionary:
	return {
		"active_pickups": _pickups.size(),
		"consumed_pickups": _consumed_pickups.size(),
		"tracked_players": _player_weapons.size(),
	}


# PHASE 4: Get pickup info
func get_pickup_info(pickup_id: int) -> Dictionary:
	if not _pickups.has(pickup_id):
		return {}
	
	var pickup: Dictionary = _pickups[pickup_id]
	return {
		"id": pickup_id,
		"type": pickup["type"],
		"position": pickup["position"],
		"available": pickup["available"],
		"spot_index": pickup["spot_index"],
	}
