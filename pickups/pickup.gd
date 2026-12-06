extends Area2D

# Weapon / health / grenade pickup. Only the server (host) hands it out,
# so two players can't grab it at once.
#
# Kind data (names, labels, colours, icon textures, lifetimes)
# lives in PickupKinds; the visual children are built by
# PickupView. This file keeps collision, lifetime, bob, the
# host-side claim lock, the grant routing and the despawn RPC.
#
# kind: 1 = SMG, 2 = Shotgun, 3 = Sniper, 4 = Rocket Launcher,
#       5 = Health (+50), 6 = Grenades (+2)
#       8-13 = Skyfall power-ups (QA-119, v3.11, Skyfall map only -
#       the set was REPLACED, user 2026-11-20 ~20:51/20:52;
#       QA-143, v4.0: Health Potion (7) REMOVED, user 2026-11-21):
#       8 = Shield 7s, 9 = Speed 8s (QA-132:
#       was 7s, x1.5 — see player.gd), 10 = Jetpack Boost 15s,
#       11 = Wind Blast, 12 = Thunder Strike, 13 = Invisibility
#       10s (90%). Old Ammo Crate, Grenade Pack and Radar are
#       GONE; Double Damage was never implemented (replaced by
#       Jetpack Boost).
# The effect of kinds 8-13 lives in player.gd (give_pickup) - this
# file only shows the pickup picture. Bob and radius are the same
# for every kind; lifetime is 20 s for kinds 1-6, 30 s for 8-13
# (QA-132 — power-ups need longer to be reached on the tower).
var kind: int = 1
var spot_index: int = -1 # per-spot respawn tracking (GAP-37); -1 = untracked
var _claimed: bool = false # host-side claim lock; Area callbacks can overlap before queue_free runs
var _drop_grace_timer: float = 0.0

var _life: float = PickupKinds.WEAPON_LIFETIME # weapon/health/grenade pickups despawn after 20 s
# QA-132: Skyfall power-ups (kinds 8-13) live 30 s instead — on a
# 10800 px tower a 20 s lifetime usually expired before anyone
# climbed to the spot. Set in _ready (kind is assigned before the
# node enters the tree, see spawn_pickup_remote).
var _bob_t: float = 0.0
var _base_y: float = 0.0


static func kind_name(kind: int) -> String:
	return PickupKinds.kind_name(kind)


func _ready() -> void:
	collision_layer = 7 # pickup (spec §24.D, GAP-71; was 16)
	collision_mask = 2
	monitoring = true
	monitorable = false
	if spot_index < 0 and kind >= 1 and kind <= 4:
		_drop_grace_timer = 0.8
	if kind >= 8:
		_life = PickupKinds.POWERUP_LIFETIME # QA-132: power-ups live 30 s (weapons stay 20 s)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 22.0
	shape.shape = circle
	add_child(shape)
	PickupView.build(self, kind)
	_base_y = position.y
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_bob_t += delta
	position.y = _base_y + sin(_bob_t * 3.0) * 6.0
	var grace_was := _drop_grace_timer
	_drop_grace_timer = maxf(0.0, _drop_grace_timer - delta)
	# Drop-grace re-check: body_entered fires once, when the overlap
	# begins. If a player ran onto the drop during its 0.8 s grace the
	# event was swallowed — and it never fires again while the bodies
	# stay overlapped, so the drop sat ungrabbable at the player's feet
	# for its whole 20 s life (and held a cap slot all that time).
	# When the grace just expired, re-check the overlap now.
	if multiplayer.is_server() and not _claimed and grace_was > 0.0 and _drop_grace_timer <= 0.0:
		for body in get_overlapping_bodies():
			if body.is_in_group("players"):
				_on_body_entered(body)
				break
	# Gentle sway (GAP-35, spec §15): rotation, not a full spin -
	# a full spin would make the label unreadable.
	rotation = 0.12 * sin(_bob_t * 1.5)
	if multiplayer.is_server():
		_life -= delta
		if _life <= 0.0:
			rpc("despawn")


func _on_body_entered(body: Node2D) -> void:
	if not multiplayer.is_server() or _claimed:
		return
	if body.is_in_group("players"):
		var p = body
		if _drop_grace_timer > 0.0:
			return
		if p.alive:
			# Lock before granting or sending RPCs. queue_free() is deferred,
			# so another overlapping body can otherwise receive this pickup too.
			_claimed = true
			if body.get_multiplayer_authority() == multiplayer.get_unique_id():
				body.give_pickup(kind)
			elif multiplayer.get_peers().has(body.get_multiplayer_authority()):
				# Apply every grant to the host's player copy first. Owner
				# snapshots only carry input, so remote weapon/ammo/grenade
				# inventory must be updated by the host as well.
				if kind >= 8 and kind <= 13:
					body.player_powerups.apply_powerup(kind, false)
					body.rpc_id(body.get_multiplayer_authority(), "sync_powerup_pickup", kind, body.stored_boosts.duplicate())
				else:
					body.player_powerups.give_pickup(kind, false)
					body.player_sync.send_authoritative_snapshot()
					body.rpc_id(body.get_multiplayer_authority(), "pickup_feedback", kind)
			# QA-092: the grab sparkles on every peer - despawn(true)
			# carries the grab through the same RPC as the expiry.
			rpc("despawn", true)


@rpc("any_peer", "call_local")
func despawn(grabbed: bool = false) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	# QA-092: a grabbed pickup sparkles where it was taken (every
	# peer sees it - despawn runs call_local). An expired pickup
	# (grabbed=false) just vanishes, as before.
	if grabbed:
		var game_fx = get_tree().get_first_node_in_group("game")
		if game_fx != null:
			game_fx.spawn_pickup_fx(global_position)
	# Tell the host the spot is free so its per-spot timer restarts
	# (GAP-37). Only the server tracks respawn timers. `grabbed`
	# matters: a grab restarts every empty spot's timer (the next
	# respawn anywhere is a full cooldown after the grab), while an
	# expiry restarts only its own spot — otherwise one pickup
	# expiring elsewhere kept pushing every other spot's respawn
	# back, so weapons/power-ups took far too long to come back.
	if multiplayer.is_server() and spot_index >= 0:
		var game = get_tree().get_first_node_in_group("game")
		if game != null:
			game.on_pickup_gone(spot_index, grabbed)
	queue_free()
