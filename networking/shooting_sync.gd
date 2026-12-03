class_name ShootingSync
extends RefCounted

# MultiplayerShootingController (server-side validation): the host is
# the only peer that may reject a shot. Every shot arrives at the host
# as a spawn_bullet RPC; the host checks the sender's fire rate and
# ammunition before the bullet is simulated on the host (the server is
# the only peer whose simulation can deal damage, so a rejected shot
# can never hurt anyone — the shooter's local copy is visual only).
#
# Rate is enforced per player and weapon. The host owns each magazine
# ledger; reloads, pickups, and respawns are the only refill events.

var _last_shot_at: Dictionary = {} # peer id -> seconds (msec clock)
var _ammo_mirror: Dictionary = {} # peer id -> mirrored magazine
var _reload_active: Dictionary = {} # peer id -> observed reload state
var _reload_started_at: Dictionary = {} # peer id -> server receipt time
var _accepted_triggers: Dictionary = {} # peer id -> Array of trigger ids
var _accepted_shots: Dictionary = {} # peer id -> Array of exact shot/pellet ids


func _ledger_key(peer_id: int, kind: int) -> String:
	return "%d:%d" % [peer_id, kind]


func observe_player_snapshot(peer_id: int, kind: int, replicated_mag: int, reloading: bool) -> void:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return
	var key := _ledger_key(peer_id, kind)
	var now := Time.get_ticks_msec() / 1000.0
	var was_reloading := bool(_reload_active.get(key, false))
	if reloading and not was_reloading:
		_reload_started_at[key] = now
	_reload_active[key] = reloading
	var cap := int(WeaponData.get_weapon(kind).get("mag", 0))
	var safe_mag := clampi(replicated_mag, 0, cap)
	if was_reloading and not reloading:
		var reload_time := float(WeaponData.get_weapon(kind).get("reload", 0.0))
		var elapsed := now - float(_reload_started_at.get(key, now))
		if elapsed >= reload_time * 0.85:
			_ammo_mirror[key] = safe_mag
		_reload_started_at.erase(key)
	elif not _ammo_mirror.has(key):
		_ammo_mirror[key] = safe_mag
	elif safe_mag < int(_ammo_mirror[key]):
		# Lower owner-reported ammo may only make the client less capable;
		# it can never refill the server's magazine ledger.
		_ammo_mirror[key] = safe_mag


func validate_shot(sender_id: int, kind: int, replicated_mag: int, shot_no: int = -1) -> bool:
	if sender_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return false
	if shot_no < 0:
		return false
	var trigger_id := shot_no / 10
	var trigger_key := "%d:%d:%d" % [sender_id, kind, trigger_id]
	var exact_key := "%d:%d:%d" % [sender_id, kind, shot_no]
	var seen_exact: Array = _accepted_shots.get(sender_id, [])
	if exact_key in seen_exact:
		return false
	var seen_triggers: Array = _accepted_triggers.get(sender_id, [])
	if trigger_key in seen_triggers:
		var pellet_index := shot_no - trigger_id * 10
		var w: Dictionary = WeaponData.get_weapon(kind)
		var max_pellet: int = int(w.get("pellets", 1)) - 1
		if pellet_index < 0 or pellet_index > max_pellet:
			return false
		seen_exact.append(exact_key)
		while seen_exact.size() > 64:
			seen_exact.pop_front()
		_accepted_shots[sender_id] = seen_exact
		return true
	var key := _ledger_key(sender_id, kind)
	if bool(_reload_active.get(key, false)):
		return false
	var w: Dictionary = WeaponData.get_weapon(kind)
	var rate: float = float(w["rate"])
	var now := Time.get_ticks_msec() / 1000.0
	var last: float = float(_last_shot_at.get(key, -100.0))
	if now - last < rate * 0.95:
		return false
	# The host's magazine value can reduce the mirror, but cannot refill it
	# outside the reload transition observed by observe_player_snapshot().
	var mirror: int = mini(int(_ammo_mirror.get(key, replicated_mag)), int(w.get("mag", 0)))
	if replicated_mag < mirror:
		mirror = replicated_mag
	if mirror <= 0:
		return false
	_last_shot_at[key] = now
	_ammo_mirror[key] = mirror - 1
	seen_triggers.append(trigger_key)
	while seen_triggers.size() > 64:
		seen_triggers.pop_front()
	_accepted_triggers[sender_id] = seen_triggers
	seen_exact.append(exact_key)
	while seen_exact.size() > 64:
		seen_exact.pop_front()
	_accepted_shots[sender_id] = seen_exact
	return true


func magazine_remaining(peer_id: int, kind: int) -> int:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return 0
	return maxi(0, int(_ammo_mirror.get(_ledger_key(peer_id, kind), 0)))


func cancel_reload(peer_id: int, kind: int) -> void:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return
	var key := _ledger_key(peer_id, kind)
	_reload_active[key] = false
	_reload_started_at.erase(key)


func set_authoritative_magazine(peer_id: int, kind: int, magazine: int) -> void:
	if peer_id <= 0 or kind < 0 or kind >= WeaponData.TABLE.size():
		return
	var key := _ledger_key(peer_id, kind)
	var cap := int(WeaponData.get_weapon(kind).get("mag", 0))
	_ammo_mirror[key] = clampi(magazine, 0, cap)
	_reload_active[key] = false
	_reload_started_at.erase(key)


func reset_peer(peer_id: int) -> void:
	var prefix := "%d:" % peer_id
	for ledger in [_last_shot_at, _ammo_mirror, _reload_active, _reload_started_at]:
		for key in ledger.keys():
			if String(key).begins_with(prefix):
				ledger.erase(key)
	_accepted_triggers.erase(peer_id)
	_accepted_shots.erase(peer_id)


func reset_all() -> void:
	_last_shot_at.clear()
	_ammo_mirror.clear()
	_reload_active.clear()
	_reload_started_at.clear()
	_accepted_triggers.clear()
	_accepted_shots.clear()
