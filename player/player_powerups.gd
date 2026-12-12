class_name PlayerPowerups
extends RefCounted


# QA-140 (v3.15): extracted from player/player.gd. This module owns no
# state of its own except the vars listed below: every other
# field it reads or writes lives on the owner and is reached
# through `p` (dependency injection).


# QA-140: mirrors player/player.gd (same order/values); enum values are not reachable through an instance.
enum WeaponState { READY, FIRING, RELOADING }


var p # the owner (player/player.gd)
var effects: PowerupEffects # instant wind/thunder execution (see powerup_effects.gd)
var _activation_pending := false
var _activation_pending_left := 0.0

# QA-119 (v3.11 power-up set, REPLACE - user 2026-11-20 ~20:51):
# QA-143 (v4.0): Health Potion (7) REMOVED entirely (user
# 2026-11-21) - 6 kinds, 8-13. 8 Shield, 9 Speed Boost,
# 10 Jetpack Boost, 11 Wind Blast, 12 Thunder Strike,
# 13 Invisibility. Old Ammo Crate (10), Grenade Pack (11),
# Jetpack Boost (12) and Radar (13) are GONE - Radar is removed
# entirely, Double Damage was never implemented (user replaced it
# with Jetpack Boost, 2026-11-20 ~20:52).
# NO AUTO-ACTIVATION (user rule, 2026-11-20 ~21:00, IMMEDIATE):
# every picked-up power-up goes into one of the 3 slot buttons
# and WAITS - it does nothing until the player taps its slot.
# Timed kinds (8, 9, 10, 13): ONE active at a time; tapping a
# timed slot while a boost is active does nothing. Instant kinds
# (11 wind, 12 thunder) fire at once on tap, even while
# a timed boost is active. A carrier CANNOT activate a timed
# boost while carrying the flag (the carrier rule wins) - instant
# kinds are still allowed for carriers. Same kind twice, or full
# slots, consumes the pickup with no effect.
# carrying_flag is set by game.gd (Vertical CTF): 0 none, 1 RED
# flag, 2 BLUE flag. wind_force is set by game.gd every frame on
# Skyfall wind zones (Vector2.ZERO on every other map).
# Kind data (names, timed kinds, durations, max stored) lives in
# PickupKinds; the wind/thunder constants and execution live in
# PowerupEffects. This module keeps only the rules.
# QA-143: reference gun slots - the rifle plus at most ONE extra gun
# (SLC::addWeapon 0x8e6934: primary + secondary, then the pistol
# sidearm). A second extra drops the first one as a world pickup.
const MAX_SLOT_EXTRAS := 1



func _init(owner) -> void:
	p = owner
	effects = PowerupEffects.new(owner)


func give_pickup(kind: int, play_pickup_sound: bool = true) -> void:
	# Only the host hands out pickups (pickup.gd enforces this); a
	# client calling this directly is ignored.
	var sender = p.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if kind not in PickupKinds.VALID_KINDS:
		return
	# 1 SMG, 2 Shotgun, 3 Sniper, 4 Rocket, 5 Health, 6 Grenades
	if kind >= 1 and kind <= 4:
		# QA-143: reference weapon slots (SLC::addWeapon 0x8e6934). Two
		# gun slots - the rifle (0, the spawn gun) plus ONE extra -
		# and the pistol (5) as the permanent sidearm outside the
		# slots. _owned_extra holds the extra (at most one). The
		# rifle is never dropped: it is Frag Arena's respawn
		# fallback and the fire test assumes it is always owned
		# (the reference has no permanent weapon - recorded difference, see
		# the QA-143 notes). Pickup routing, reference order:
		# - already owned: refill + equip, no slot change (Frag
		#   Arena keeps one instance per kind; reference would hold a
		#   second copy, which our id-based mag memory cannot).
		# - secondary slot free: add + auto-equip (reference adds as
		#   secondary, then switchWeapons, so the new gun is in
		#   hand at once - the old code already auto-equipped).
		# - both slots full: drop the old extra as a world pickup
		#   (reference removePrimaryWeapon 0x8eade4) and the new gun
		#   takes its place. The dropped gun is the extra, never
		#   the rifle: when the rifle is in hand reference would drop
		#   the primary (the rifle), but the rifle is protected
		#   here, so the secondary goes instead.
		if not p._owned_extra.has(kind) and p._owned_extra.size() >= MAX_SLOT_EXTRAS:
			var drop_kind: int = int(p._owned_extra[0])
			p._owned_extra.erase(drop_kind)
			_drop_weapon_pickup(drop_kind)
		if not p._owned_extra.has(kind):
			p._owned_extra.append(kind)
		# QA-075: picking up a weapon while reloading the old one
		# must not eat the pending reload's ammo (same refund as
		# switch_weapon - the transfer is returned to the reserve).
		p.player_weapons._refund_reload()
		p.weapon = kind
		p.mag_ammo = int(p.WEAPONS[kind]["mag"])
		p._mag_memory[kind] = p.mag_ammo
		p._reserve[kind] = int(p.RESERVE_DEFAULT.get(kind, 0))
		p.reloading = false
		p.weapon_state = WeaponState.READY
		var game = p.get_game_node()
		if p.multiplayer.is_server() and game != null and game.shooting_sync != null:
			game.shooting_sync.set_authoritative_magazine(p.peer_id, kind, p.mag_ammo)
		# QA-143: reference sets the view's weapon-angle offset when a
		# primary is equipped (SLC::addPrimaryWeapon 0x8e6ebc).
		p._weapon_angle_offset = float(p.player_visuals.WEAPON_ARM_ANGLE.get(kind, 0.0))
		p._update_gun_texture()
	elif kind == 5:
		p.health = mini(100, p.health + 50)
	elif kind == 6:
		p.grenades = mini(4, p.grenades + 2)
	elif kind >= 8 and kind <= 13:
		# QA-112: Skyfall power-ups (8-13) - kinds 1-6 above are unchanged.
		apply_powerup(kind)
	if play_pickup_sound:
		p._play_sound("pickup")


# QA-119 (v3.11): 6 kinds, 8-13 - Shield (8),
# Speed Boost (9), Jetpack Boost (10), Wind Blast (11), Thunder
# Strike (12), Invisibility (13). QA-143 (v4.0): Health Potion (7)
# REMOVED. Pickup STORES the power-up in a slot - it NEVER
# activates on pickup (user rule, 2026-11-20 ~21:00, IMMEDIATE).
# Every kind goes to a free slot (max 3, distinct kinds); a
# duplicate kind, or full slots, consumes the pickup with no
# effect. The player activates by tapping the slot button (see
# activate_slot). Timed kinds (8, 9, 10, 13): ONE active at a time;
# a carrier cannot activate one while carrying the flag. Instant
# kinds (11, 12) fire at once on tap.
# The old auto-activate / instant-on-pickup behaviour is GONE.
func apply_powerup(kind: int, show_feedback: bool = true) -> void:
	if kind < 8 or kind > 13:
		return
	if p.stored_boosts.has(kind):
		if show_feedback:
			_pu_feed("Already carrying %s" % PickupKinds.kind_name(kind))
		return # same kind already held: consumed, no extra effect
	if p.stored_boosts.size() >= PickupKinds.MAX_STORED:
		if show_feedback:
			_pu_feed("Slots full — power-up lost")
		return # slots full: consumed, no effect
	p.stored_boosts.append(kind)


func sync_powerup_pickup(kind: int, stored: Array) -> void:
	if p.multiplayer.get_remote_sender_id() != 1 or not p.is_local_player():
		return
	if kind not in [8, 9, 10, 11, 12, 13] or stored.size() > PickupKinds.MAX_STORED:
		return
	var validated: Array[int] = []
	for value in stored:
		if typeof(value) != TYPE_INT or value not in [8, 9, 10, 11, 12, 13] or validated.has(value):
			return
		validated.append(value)
	var was_held: bool = p.stored_boosts.has(kind)
	var had_room: bool = p.stored_boosts.size() < PickupKinds.MAX_STORED
	p.stored_boosts = validated
	if was_held:
		_pu_feed("Already carrying %s" % PickupKinds.kind_name(kind))
	elif not had_room and not validated.has(kind):
		_pu_feed("Slots full — power-up lost")
	p._play_sound("pickup")


# QA-132: power-up feedback — a lost pickup or a fired instant
# used to fail silently (no message, no visible effect). The feed
# goes through the game scene, into the same top-left message area
# as every other notice. No game node (menu / unit test) = silent.
func _pu_feed(text: String) -> void:
	var game = p.get_game_node()
	if game != null and game.has_method("_ctf_feed"):
		game._ctf_feed(text, Color(1.0, 0.8, 0.2))


# Activate the power-up waiting in slot `idx` (HUD slot-button tap).
# Timed kinds (8, 9, 10, 13): ONE active at a time, and a carrier
# CANNOT activate one while carrying the flag (the carrier rule
# wins - the tap does nothing and the power-up stays in its slot).
# Instant kinds (11 wind, 12 thunder) fire at once and work even
# while a timed boost is active or the flag is carried.
# QA-135 (v3.13): Thunder (12) needs a live enemy on the SAME
# PLATFORM at the SAME HEIGHT — no target, no fire, and the
# power-up STAYS in its slot (never wasted on thin air). Wind (11)
# used to have the same rule, but it made most taps do nothing —
# since 2026-12-05 Wind Blast is a tornado projectile that always
# fires in the facing direction, no target needed.
func activate_slot(idx: int) -> bool:
	print("[PowerupActivation] activate_slot called - idx: ", idx, " alive: ", p.alive, " stored: ", p.stored_boosts)
	# Slot input can arrive during the death/respawn transition.
	# Never consume a stored boost unless its owner is alive in the match.
	if not p.alive:
		return false
	if idx < 0 or idx >= p.stored_boosts.size():
		print("[PowerupActivation] Invalid slot index")
		return false
	var kind: int = p.stored_boosts[idx]
	print("[PowerupActivation] Kind: ", kind, " is_server: ", p.multiplayer.is_server())
	if p.multiplayer.has_multiplayer_peer() and not p.multiplayer.is_server():
		if _activation_pending:
			print("[PowerupActivation] Activation already pending")
			return false
		_activation_pending = true
		_activation_pending_left = 2.5 # was 1.5 — extra time for laggy LAN hosts to respond
		print("[PowerupActivation] Sending RPC to server - idx: ", idx, " kind: ", kind)
		p.rpc_id(1, "request_powerup_activation", idx, kind)
		return true
	var result: Array = _try_activate_slot(idx, kind)
	if not bool(result[0]):
		_pu_feed(str(result[1]))
		print("[PowerupActivation] Activation failed: ", result[1])
		return false
	print("[PowerupActivation] Activation succeeded")
	return true


func _try_activate_slot(idx: int, expected_kind: int) -> Array:
	if not p.alive:
		return [false, "Cannot activate while eliminated"]
	var game = p.get_game_node()
	if game != null and (bool(game.get("match_over")) or bool(game.get("_countdown_active"))):
		return [false, "Power-ups are unavailable right now"]
	if idx < 0 or idx >= p.stored_boosts.size() or int(p.stored_boosts[idx]) != expected_kind:
		return [false, "Power-up slot changed"]
	var kind := expected_kind
	if kind in PickupKinds.TIMED_KINDS:
		if p.active_boost_kind != 0:
			return [false, "Boost already active"]
		if p.carrying_flag != 0:
			return [false, "Cannot use while carrying the flag"]
		p.stored_boosts.remove_at(idx)
		_activate_boost(kind)
		return [true, ""]
	if kind == 11:
		# Wind Blast is a tornado projectile — it always fires in
		# the facing direction, no enemy needed (see
		# PowerupEffects._shoot_wind_tornado).
		p.stored_boosts.remove_at(idx)
		if _apply_instant(kind, null):
			return [true, ""]
		p.stored_boosts.insert(idx, kind)
		return [false, "Could not fire Wind Blast"]
	if kind == 12:
		var game0 = p.get_game_node()
		var tgt: Node2D = null
		if game0 != null and game0.has_method("_sf_find_powerup_target"):
			tgt = game0._sf_find_powerup_target(p, kind)
		print("[Thunder Strike] Target search result: ", tgt)
		if tgt == null:
			print("[Thunder Strike] No target found - returning 'No enemy on your platform'")
			return [false, "No enemy on your platform"]
		p.stored_boosts.remove_at(idx)
		if _apply_instant(kind, tgt):
			print("[Thunder Strike] Successfully fired at target: ", tgt.name if tgt else "none")
			return [true, ""]
		p.stored_boosts.insert(idx, kind)
		print("[Thunder Strike] _apply_instant failed - refunding slot")
		return [false, "Target moved out of range"]
	return [false, "Unknown power-up"]


func request_powerup_activation(idx: int, kind: int) -> void:
	if not p.multiplayer.is_server():
		return
	var sender: int = p.multiplayer.get_remote_sender_id()
	if sender <= 1 or sender != p.get_multiplayer_authority():
		return
	var game = p.get_game_node()
	var reason := ""
	if game == null or bool(game.get("match_over")) or bool(game.get("_countdown_active")):
		reason = "Power-ups are unavailable right now"
	elif idx < 0 or idx >= p.stored_boosts.size() or int(p.stored_boosts[idx]) != kind:
		reason = "Power-up slot changed"
	elif kind not in [8, 9, 10, 11, 12, 13]:
		reason = "Unknown power-up"
	else:
		var result: Array = _try_activate_slot(idx, kind)
		if not bool(result[0]):
			reason = str(result[1])
		else:
			p.player_sync.send_authoritative_snapshot()
			_send_activation_result(sender, true, kind, "")
			return
	_send_activation_result(sender, false, kind, reason)


func _send_activation_result(peer_id: int, accepted: bool, kind: int, reason: String) -> void:
	p.rpc_id(peer_id, "powerup_activation_result", accepted, kind, reason, {
		"sb": p.stored_boosts.duplicate(),
		"ab": p.active_boost_kind,
		"shd": p.shield_timer,
		"spd": p.speed_timer,
		"jb": p.jetpack_boost_timer,
		"inv": p.invisibility_timer,
		"fuel": p.fuel,
	})


func powerup_activation_result(accepted: bool, kind: int, reason: String, state: Dictionary) -> void:
	if p.multiplayer.get_remote_sender_id() != 1 or not p.is_local_player():
		return
	if state.size() != 7 or reason.length() > 96:
		return
	for key in ["sb", "ab", "shd", "spd", "jb", "inv", "fuel"]:
		if not state.has(key):
			return
	var boosts_value = state.get("sb")
	if typeof(boosts_value) != TYPE_ARRAY or boosts_value.size() > PickupKinds.MAX_STORED:
		return
	var boosts: Array[int] = []
	for value in boosts_value:
		if typeof(value) != TYPE_INT:
			return
		var boost_kind := int(value)
		if boost_kind not in [8, 9, 10, 11, 12, 13] or boosts.has(boost_kind):
			return
		boosts.append(boost_kind)
	for key in ["ab", "shd", "spd", "jb", "inv", "fuel"]:
		if typeof(state[key]) not in [TYPE_INT, TYPE_FLOAT]:
			return
	var active := int(state["ab"])
	var shield := float(state["shd"])
	var speed := float(state["spd"])
	var jetpack := float(state["jb"])
	var invisibility := float(state["inv"])
	var fuel := float(state["fuel"])
	if active not in [0, 8, 9, 10, 13]:
		return
	for timer in [shield, speed, jetpack, invisibility, fuel]:
		if not is_finite(timer) or timer < 0.0:
			return
	if shield > PickupKinds.DURATIONS[8] or speed > PickupKinds.DURATIONS[9] or jetpack > PickupKinds.DURATIONS[10] or invisibility > PickupKinds.DURATIONS[13] or fuel > p.FUEL_MAX:
		return
	if accepted and kind not in [8, 9, 10, 11, 12, 13]:
		return
	_activation_pending = false
	_activation_pending_left = 0.0
	p.stored_boosts = boosts
	p.active_boost_kind = active
	p.shield_timer = shield
	p.speed_timer = speed
	p.jetpack_boost_timer = jetpack
	p.invisibility_timer = invisibility
	p.fuel = fuel
	if accepted:
		match kind:
			8:
				p._play_sound("shield")
			9:
				p._play_sound("speed")
			10:
				p._play_sound("jetpack_boost")
			11:
				p._fx_flash_kind = 11
				p._fx_flash_timer = 0.8
				# No wind sound here — spawn_wind_tornado plays it
				# once per peer (playing it here too made the
				# activator hear it twice).
				_pu_feed("Wind Blast!")
			12:
				p._fx_flash_kind = 12
				p._fx_flash_timer = 0.8
				_pu_feed("Thunder Strike!")
			13:
				p._play_sound("invis")
	else:
		_pu_feed(reason)


# Fire an instant power-up. Wind Blast sweeps the
# enemy on the activator's platform into a tornado and throws them
# down (no damage); Thunder Strike halves that enemy's current
# health. In network play the client requests activation by slot;
# the host selects and validates the target before applying it.
# QA-132: wind + thunder announce themselves in the feed, so the
# player sees the activation even when no enemy is in range.
# QA-143 (v4.0): _apply_instant returns whether the blast actually
# fired. If the host re-validates the target and it moved off the
# platform in the meantime, the slot is REFUNDED (see below) — the
# power-up must never be lost with no effect.
func _apply_instant(kind: int, target: Node2D = null) -> bool:
	# Delegate — the instant wind/thunder execution lives in
	# PowerupEffects. Kept on this module because player.gd
	# delegates to it (and _try_activate_slot calls it).
	return effects.apply_instant(kind, target)


func _drop_weapon_pickup(drop_kind: int) -> void:
	var drop_pos: Vector2 = p.global_position - Vector2(cos(p.aim_angle), sin(p.aim_angle)) * 110.0
	if p.multiplayer.is_server():
		var game = p.get_game_node()
		if game != null:
			# Deferred: this runs from the pickup's body_entered
			# signal (physics flush), and spawn_dropped_pickup adds
			# the new pickup node — setting its collision state
			# during the flush logs "Function blocked during in/out
			# signal" / "Can't change this state while flushing
			# queries" errors. One idle frame later is identical
			# for the player (the 0.8 s drop grace still applies).
			game.game_pickups.spawn_dropped_pickup.call_deferred(drop_pos, drop_kind, p.global_position)
	else:
		p.rpc_id(1, "request_weapon_drop", drop_kind, drop_pos)


func request_weapon_drop(kind: int, pos: Vector2) -> void:
	# Only the host runs it, and only for the player that asked
	# (the sender must be this node's owner). The kind is
	# re-validated: a dropped pickup is a gun only (0-4).
	if not p.multiplayer.is_server():
		return
	var sender = p.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != p.get_multiplayer_authority():
		return
	if kind < 0 or kind > 4:
		return
	if not is_finite(pos.x) or not is_finite(pos.y) or pos.distance_to(p.global_position) > 250.0:
		return
	var game = p.get_game_node()
	if game == null:
		return
	game.game_pickups.spawn_dropped_pickup(pos, kind, p.global_position)


func request_wind_blast() -> void:
	# Delegate — host-side wind execution lives in PowerupEffects.
	# Kept here because player.gd delegates to it.
	effects.request_wind_blast()


func request_thunder_strike(target_peer: int) -> void:
	# Delegate — host-side thunder re-validation + execution live
	# in PowerupEffects. Kept here because player.gd delegates to it.
	effects.request_thunder_strike(target_peer)


func apply_wind_sweep(centre: Vector2, throw_vec: Vector2) -> void:
	# Delegate — the sweep application lives in PowerupEffects.
	# Kept here because player.gd delegates to it.
	effects.apply_wind_sweep(centre, throw_vec)


func _do_thunder_strike(target: Node2D) -> bool:
	# Delegate — the strike execution lives in PowerupEffects.
	# Kept here because player.gd delegates to it.
	return effects._do_thunder_strike(target)


func _activate_boost(kind: int) -> void:
	p.active_boost_kind = kind
	match kind:
		8:
			p.shield_timer = PickupKinds.DURATIONS[8]
			p._play_sound("shield")
		9:
			p.speed_timer = PickupKinds.DURATIONS[9]
			p._play_sound("speed")
		10:
			p.jetpack_boost_timer = PickupKinds.DURATIONS[10]
			p.fuel = p.FUEL_MAX
			p._jetpack_empty_locked = false
			p._play_sound("jetpack_boost")
		13:
			p.invisibility_timer = PickupKinds.DURATIONS[13]
			p._play_sound("invis")


# Tick the boost timers every physics frame. When the active boost
# runs out it just ends - stored power-ups NEVER start by
# themselves (tap-to-activate only, QA-119). A carrier's stored
# boost waits in its slot until the player taps it after the drop.
func _tick_boost_timers(delta: float) -> void:
	if _activation_pending:
		_activation_pending_left = maxf(0.0, _activation_pending_left - delta)
		if _activation_pending_left <= 0.0:
			_activation_pending = false
	p.shield_timer = maxf(0.0, p.shield_timer - delta)
	p.speed_timer = maxf(0.0, p.speed_timer - delta)
	p.jetpack_boost_timer = maxf(0.0, p.jetpack_boost_timer - delta)
	p.invisibility_timer = maxf(0.0, p.invisibility_timer - delta)
	if p._fx_flash_timer > 0.0:
		p._fx_flash_timer = maxf(0.0, p._fx_flash_timer - delta)
		if p._fx_flash_timer <= 0.0:
			p._fx_flash_kind = 0
	if p.active_boost_kind == 0:
		return
	var t := 0.0
	match p.active_boost_kind:
		8:
			t = p.shield_timer
		9:
			t = p.speed_timer
		10:
			t = p.jetpack_boost_timer
		13:
			t = p.invisibility_timer
	if t <= 0.0:
		p.active_boost_kind = 0

