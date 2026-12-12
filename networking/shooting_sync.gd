class_name ShootingSync
extends RefCounted

# PHASE 3: Host-authoritative shooting synchronization
# - Per-player shot sequences
# - Per-weapon state tracking
# - Explicit shot acceptance/rejection
# - Bounded event history
# - Proper disconnect cleanup

# Per-player weapon state tracking
var _last_shot_at: Dictionary = {} # "{peer_id}:{weapon}" -> timestamp
var _ammo_mirror: Dictionary = {} # "{peer_id}:{weapon}" -> magazine count
var _reload_active: Dictionary = {} # "{peer_id}:{weapon}" -> bool
var _reload_started_at: Dictionary = {} # "{peer_id}:{weapon}" -> start time
var _reload_deadline: Dictionary = {} # "{peer_id}:{weapon}" -> completion time

# Shot sequence tracking (Phase 3)
var _accepted_triggers: Dictionary = {} # peer_id -> Array[trigger_key]
var _accepted_shots: Dictionary = {} # peer_id -> Array[exact_key]
var _shot_sequence: Dictionary = {} # peer_id -> last_sequence

# Grenade tracking
var _last_grenade_at: Dictionary = {} # peer_id -> timestamp
var _grenade_count: Dictionary = {} # peer_id -> count

# Bounded history limits
const MAX_TRIGGER_HISTORY := 64
const MAX_SHOT_HISTORY := 64
const MAX_DAMAGE_EVENTS := 64

# Validation thresholds
const FIRE_RATE_TOLERANCE := 0.95 # Accept shots at 95% of rated interval
const RELOAD_COMPLETION_TOLERANCE := 0.85 # Must complete 85% of reload time


func _ledger_key(peer_id: int, kind: int) -> String:
	return "%d:%d" % [peer_id, kind]


# PHASE 3: Observe player snapshot for ammunition and reload state
func observe_player_snapshot(peer_id: int, kind: int, replicated_mag: int, reloading: bool) -> void:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return
	
	var key := _ledger_key(peer_id, kind)
	var now := Time.get_ticks_msec() / 1000.0
	var was_reloading := bool(_reload_active.get(key, false))
	
	# Track reload start
	if reloading and not was_reloading:
		_reload_started_at[key] = now
		var w: Dictionary = WeaponData.get_weapon(kind)
		var reload_time := float(w.get("reload", 0.0))
		_reload_deadline[key] = now + reload_time
	
	_reload_active[key] = reloading
	
	# Clamp replicated magazine to weapon capacity
	var cap := int(WeaponData.get_weapon(kind).get("mag", 0))
	var safe_mag := clampi(replicated_mag, 0, cap)
	
	# PHASE 3: Complete reload validation
	if was_reloading and not reloading:
		var reload_time := float(WeaponData.get_weapon(kind).get("reload", 0.0))
		var elapsed := now - float(_reload_started_at.get(key, now))
		
		# Only accept magazine refill if reload was held long enough
		if elapsed >= reload_time * RELOAD_COMPLETION_TOLERANCE:
			_ammo_mirror[key] = safe_mag
		
		_reload_started_at.erase(key)
		_reload_deadline.erase(key)
	elif not _ammo_mirror.has(key):
		# Initial sync
		_ammo_mirror[key] = safe_mag
	elif safe_mag < int(_ammo_mirror[key]):
		# Client-reported lower ammo is always accepted (can't refill via snapshot)
		_ammo_mirror[key] = safe_mag


# PHASE 3: Validate shot with comprehensive checks
func validate_shot(sender_id: int, kind: int, replicated_mag: int, shot_no: int = -1) -> Dictionary:
	var result := {
		"accepted": false,
		"reason": "",
		"remaining_ammo": 0
	}
	
	# PHASE 3: Identity validation
	if sender_id <= 0:
		result["reason"] = "invalid_sender"
		return result
	
	# Weapon validation
	if kind < 0 or kind >= WeaponData.TABLE.size():
		result["reason"] = "invalid_weapon"
		return result
	
	# Sequence validation
	if shot_no < 0:
		result["reason"] = "invalid_sequence"
		return result
	
	var trigger_id := shot_no / 10
	var pellet_index := shot_no - trigger_id * 10
	var trigger_key := "%d:%d:%d" % [sender_id, kind, trigger_id]
	var exact_key := "%d:%d:%d" % [sender_id, kind, shot_no]
	
	# PHASE 3: Duplicate shot protection
	var seen_exact: Array = _accepted_shots.get(sender_id, [])
	if exact_key in seen_exact:
		result["reason"] = "duplicate_shot"
		return result
	
	var seen_triggers: Array = _accepted_triggers.get(sender_id, [])
	
	# Multi-pellet weapon handling
	if trigger_key in seen_triggers:
		var w: Dictionary = WeaponData.get_weapon(kind)
		var max_pellet: int = int(w.get("pellets", 1)) - 1
		
		if pellet_index < 0 or pellet_index > max_pellet:
			result["reason"] = "invalid_pellet_index"
			return result
		
		# Valid additional pellet from same trigger
		seen_exact.append(exact_key)
		while seen_exact.size() > MAX_SHOT_HISTORY:
			seen_exact.pop_front()
		_accepted_shots[sender_id] = seen_exact
		
		result["accepted"] = true
		result["remaining_ammo"] = int(_ammo_mirror.get(_ledger_key(sender_id, kind), 0))
		return result
	
	var key := _ledger_key(sender_id, kind)
	
	# PHASE 3: Reload state validation
	if bool(_reload_active.get(key, false)):
		result["reason"] = "reloading"
		return result
	
	# PHASE 3: Fire rate validation
	var w: Dictionary = WeaponData.get_weapon(kind)
	var rate: float = float(w["rate"])
	var now := Time.get_ticks_msec() / 1000.0
	var last: float = float(_last_shot_at.get(key, -100.0))
	
	if now - last < rate * FIRE_RATE_TOLERANCE:
		result["reason"] = "fire_rate_exceeded"
		return result
	
	# PHASE 3: Ammunition validation
	var mirror: int = mini(int(_ammo_mirror.get(key, replicated_mag)), int(w.get("mag", 0)))
	if replicated_mag < mirror:
		mirror = replicated_mag
	
	if mirror <= 0:
		result["reason"] = "empty_magazine"
		return result
	
	# Shot accepted
	_last_shot_at[key] = now
	_ammo_mirror[key] = mirror - 1
	
	seen_triggers.append(trigger_key)
	while seen_triggers.size() > MAX_TRIGGER_HISTORY:
		seen_triggers.pop_front()
	_accepted_triggers[sender_id] = seen_triggers
	
	seen_exact.append(exact_key)
	while seen_exact.size() > MAX_SHOT_HISTORY:
		seen_exact.pop_front()
	_accepted_shots[sender_id] = seen_exact
	
	result["accepted"] = true
	result["remaining_ammo"] = _ammo_mirror[key]
	return result


# PHASE 3: Validate grenade throw
func validate_grenade(sender_id: int, grenade_count: int) -> Dictionary:
	var result := {
		"accepted": false,
		"reason": "",
		"remaining": 0
	}
	
	if sender_id <= 0:
		result["reason"] = "invalid_sender"
		return result
	
	var now := Time.get_ticks_msec() / 1000.0
	var last := float(_last_grenade_at.get(sender_id, -100.0))
	
	# Grenade cooldown (from player.gd)
	const GRENADE_COOLDOWN := 0.5
	if now - last < GRENADE_COOLDOWN * FIRE_RATE_TOLERANCE:
		result["reason"] = "cooldown"
		return result
	
	# Validate inventory
	var count := int(_grenade_count.get(sender_id, grenade_count))
	if grenade_count < count:
		count = grenade_count
	
	if count <= 0:
		result["reason"] = "empty_inventory"
		return result
	
	_last_grenade_at[sender_id] = now
	_grenade_count[sender_id] = count - 1
	
	result["accepted"] = true
	result["remaining"] = _grenade_count[sender_id]
	return result


# PHASE 3: Query remaining ammunition
func magazine_remaining(peer_id: int, kind: int) -> int:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return 0
	return maxi(0, int(_ammo_mirror.get(_ledger_key(peer_id, kind), 0)))


# PHASE 3: Cancel reload (weapon switch)
func cancel_reload(peer_id: int, kind: int) -> void:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return
	var key := _ledger_key(peer_id, kind)
	_reload_active[key] = false
	_reload_started_at.erase(key)
	_reload_deadline.erase(key)


# PHASE 3: Set authoritative magazine (respawn, pickup)
func set_authoritative_magazine(peer_id: int, kind: int, magazine: int) -> void:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return
	var key := _ledger_key(peer_id, kind)
	var cap := int(WeaponData.get_weapon(kind).get("mag", 0))
	_ammo_mirror[key] = clampi(magazine, 0, cap)
	_reload_active[key] = false
	_reload_started_at.erase(key)
	_reload_deadline.erase(key)


# PHASE 3: Set grenade count
func set_grenade_count(peer_id: int, count: int) -> void:
	if peer_id <= 0:
		return
	_grenade_count[peer_id] = clampi(count, 0, 4)


# PHASE 3: Check if reload is complete
func is_reload_complete(peer_id: int, kind: int) -> bool:
	var key := _ledger_key(peer_id, kind)
	if not _reload_active.get(key, false):
		return false
	
	var now := Time.get_ticks_msec() / 1000.0
	var deadline := float(_reload_deadline.get(key, now + 999.0))
	return now >= deadline


# PHASE 3: Complete reload and refill magazine
func complete_reload(peer_id: int, kind: int, reserve_ammo: int) -> int:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return 0
	
	var key := _ledger_key(peer_id, kind)
	if not _reload_active.get(key, false):
		return 0
	
	var w: Dictionary = WeaponData.get_weapon(kind)
	var mag_cap := int(w.get("mag", 0))
	var current_mag := int(_ammo_mirror.get(key, 0))
	var needed := mag_cap - current_mag
	var transfer := mini(needed, reserve_ammo)
	
	_ammo_mirror[key] = current_mag + transfer
	_reload_active[key] = false
	_reload_started_at.erase(key)
	_reload_deadline.erase(key)
	
	return transfer


# PHASE 3: Reset peer state on disconnect
func reset_peer(peer_id: int) -> void:
	var prefix := "%d:" % peer_id
	
	# Clear all ledgers for this peer
	for ledger in [_last_shot_at, _ammo_mirror, _reload_active, _reload_started_at, _reload_deadline]:
		for key in ledger.keys():
			if String(key).begins_with(prefix):
				ledger.erase(key)
	
	# Clear sequence tracking
	_accepted_triggers.erase(peer_id)
	_accepted_shots.erase(peer_id)
	_shot_sequence.erase(peer_id)
	
	# Clear grenade tracking
	_last_grenade_at.erase(peer_id)
	_grenade_count.erase(peer_id)


# PHASE 3: Reset all state (round reset)
func reset_all() -> void:
	_last_shot_at.clear()
	_ammo_mirror.clear()
	_reload_active.clear()
	_reload_started_at.clear()
	_reload_deadline.clear()
	_accepted_triggers.clear()
	_accepted_shots.clear()
	_shot_sequence.clear()
	_last_grenade_at.clear()
	_grenade_count.clear()


# PHASE 3: Get validation statistics
func get_stats(peer_id: int) -> Dictionary:
	return {
		"accepted_triggers": _accepted_triggers.get(peer_id, []).size(),
		"accepted_shots": _accepted_shots.get(peer_id, []).size(),
		"active_reloads": _count_active_reloads(peer_id),
	}


func _count_active_reloads(peer_id: int) -> int:
	var count := 0
	var prefix := "%d:" % peer_id
	for key in _reload_active:
		if String(key).begins_with(prefix) and _reload_active[key]:
			count += 1
	return count
