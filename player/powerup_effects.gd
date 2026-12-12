class_name PowerupEffects
extends RefCounted


# Instant power-up effect EXECUTION (SOLID: PlayerPowerups mixed
# this with storage/activation rules and weapon granting). This
# module owns the two instant effects — Wind Blast (kind 11) and
# Thunder Strike (kind 12) — their targeting, the sweep/damage
# application and the host-side re-validation of client requests.
# Timed boosts (Shield / Speed / Jetpack / Invisibility) stay in
# PlayerPowerups: they are state, not execution.
#
# Wind Blast (Vijay 2026-12-05): a tornado PROJECTILE — it shoots
# out in the activator's facing direction (520 px/s, 1.6 s,
# ~830 px) and sweeps up every enemy it passes through (pull into
# the funnel 0.7 s, then throw in the travel direction + down).
# No damage; a shield does not stop the push (movement, not
# damage). It ALWAYS fires on tap — the old version only fired
# when an enemy stood on the same platform at the same height, so
# most taps did nothing at all. The sweep itself runs on the
# victim's owning peer (see apply_wind_sweep) so it works for
# remote victims too.
# Thunder Strike (QA-119, QA-135): a single target, same pick
# rules as the old wind — it halves the target's CURRENT health
# (maxi 1). Shield absorbs the strike. The bolt visual is drawn by
# the game (show_thunder_strike_fx).
# Thunder returns whether it fired; on failure the caller refunds
# the slot (QA-143) — a power-up must never be lost with no effect.
# Wind always fires, so it never needs a refund.


const WIND_SWEEP_TIME := 0.7 # QA-135: tornado pulls the victim in for 0.7 s, then throws them down
const WIND_THROW_DOWN := 700.0 # was 950 — 950 was too punishing; 700 still clears the platform edge
const WIND_THROW_SIDE := 700.0 # QA-135: throw sideways velocity — toward the NEAREST platform edge, so the victim actually leaves the platform (a downward velocity alone is blocked by the floor)


var p # the owning player


func _init(owner) -> void:
	p = owner


# Fire an instant power-up. Wind Blast shoots a tornado in the
# activator's facing direction (always fires on tap — no target
# needed); Thunder Strike halves the target enemy's current
# health (needs an enemy on the same platform, picked at tap time
# and re-validated here). In network play the client requests
# activation by slot; the host fires it.
# QA-132: wind + thunder announce themselves in the feed, so the
# player sees the activation even when no enemy is in range.
# QA-143 (v4.0): apply_instant returns whether the blast actually
# fired. Thunder can still fail (target moved off the platform),
# and then the slot is REFUNDED (see below) — the power-up must
# never be lost with no effect. Wind always fires.
func apply_instant(kind: int, target: Node2D = null) -> bool:
	match kind:
		11:
			p._fx_flash_kind = 11
			p._fx_flash_timer = 0.8
			# The wind sound plays once per peer inside
			# spawn_wind_tornado (the host RPCs it to everyone) —
			# playing it here too made the activator hear it twice.
			p._pu_feed("Wind Blast!")
			if p.multiplayer.is_server():
				return _shoot_wind_tornado()
			p.rpc_id(1, "request_wind_blast")
			return true
		12:
			p._fx_flash_kind = 12
			p._fx_flash_timer = 0.8
			# Sound plays inside show_thunder_strike_fx (once per
			# peer, via the host RPC) — not here, or the activator
			# would hear the crack twice.
			p._pu_feed("Thunder Strike!")
			if p.multiplayer.is_server():
				if _do_thunder_strike(target):
					return true
				return false
			elif target != null:
				p.rpc_id(1, "request_thunder_strike", int(target.peer_id))
				return true
			return false
	return false


func request_wind_blast() -> void:
	# Only the host runs it, and only for the player that asked
	# (the sender must be this node's owner). No target is needed
	# any more — the tornado shoots in the activator's facing
	# direction and always fires.
	if not p.multiplayer.is_server():
		return
	var sender = p.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != p.get_multiplayer_authority():
		return
	_shoot_wind_tornado()


func request_thunder_strike(target_peer: int) -> void:
	if not p.multiplayer.is_server():
		return
	var sender = p.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != p.get_multiplayer_authority():
		return
	var game = p.get_game_node()
	if game == null:
		return
	var target: Node2D = game.players_node.get_node_or_null(str(target_peer))
	if _do_thunder_strike(target):
		return
	var activator: Node2D = game.players_node.get_node_or_null(str(sender))
	if activator != null and activator.alive:
		activator.rpc_id(sender, "give_pickup", 12)


# Host only: shoot the Wind Blast tornado. It leaves from just in
# front of the activator and travels in their facing direction
# (see WindTornado — 520 px/s, 1.6 s, ~830 px), sweeping up every
# enemy it passes through. The game RPC spawns the same moving
# tornado on every peer, so everyone sees it in the same place;
# only the host runs the hit checks. Returns false only when
# there is no game node to spawn it in (the caller refunds the
# slot then — QA-143).
func _shoot_wind_tornado() -> bool:
	var game = p.get_game_node()
	if game == null or not game.has_method("spawn_wind_tornado"):
		return false
	var dir_x := 1.0 if p.facing >= 0 else -1.0
	var origin: Vector2 = p.global_position + Vector2(dir_x * 40.0, 0.0)
	game.rpc("spawn_wind_tornado", origin, dir_x, int(p.peer_id), int(p.team))
	return true


func apply_wind_sweep(centre: Vector2, throw_vec: Vector2) -> void:
	# Host-triggered tornado sweep (see _shoot_wind_tornado and
	# WindTornado). Only the host (id 1, or 0 in a local sim) may
	# start it. The victim's own physics pulls them into the
	# funnel for WIND_SWEEP_TIME, then throws them down (see
	# _apply_movement).
	var sender = p.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if not p.alive:
		return
	p._wind_sweep_timer = WIND_SWEEP_TIME
	p._wind_sweep_center = centre
	p._wind_throw = throw_vec


# Host only: Thunder Strike halves the target's CURRENT health
# (QA-135: was flat 40 damage) — a single target, no area damage.
# The target is the enemy on the activator's platform at the same
# height (picked at tap time, re-validated here). Shield absorbs
# the strike (take_hit -> _apply_damage zeroes it); the bolt
# visual is drawn by the game (show_thunder_strike_fx).
# Returns true when the strike fired, false when the target failed
# re-validation (the caller refunds the slot — QA-143).
func _do_thunder_strike(target: Node2D) -> bool:
	print("[Thunder Strike] _do_thunder_strike called with target: ", target)
	var game = p.get_game_node()
	if game == null or target == null or not is_instance_valid(target):
		print("[Thunder Strike] Failed - game or target invalid")
		return false
	if game.has_method("_sf_validate_powerup_target") and not game._sf_validate_powerup_target(p, target, 12):
		print("[Thunder Strike] Failed - target validation failed")
		return false
	if game.has_method("show_thunder_strike_fx"):
		game.rpc("show_thunder_strike_fx", target.global_position)
	var dmg := maxi(1, int(ceil(float(target.health) * 0.5)))
	print("[Thunder Strike] Dealing ", dmg, " damage to target")
	var dir: Vector2 = (target.global_position - p.global_position).normalized()
	# Bullet routing (bullet.gd): direct when the victim is
	# locally owned, RPC to the owning peer otherwise — and a
	# test bot (fake peer, no live connection) is driven on the
	# host copy, or the strike never lands in the sim.
	var auth := int(target.get_multiplayer_authority())
	if auth == p.multiplayer.get_unique_id() or not p.multiplayer.get_peers().has(auth):
		target.take_hit(dmg, p.peer_id, dir, 250.0, game.next_damage_event_id())
	else:
		target.rpc_id(auth, "take_hit", dmg, p.peer_id, dir, 250.0, game.next_damage_event_id()) # was 150 — too weak to feel impactful
	print("[Thunder Strike] Strike completed successfully")
	return true
