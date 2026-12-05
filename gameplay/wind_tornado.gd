class_name WindTornado
extends Node2D


# Wind Blast tornado PROJECTILE (Vijay 2026-12-05: "when I click
# it it should shoot the tornado in the same direction as I am").
# The old version spawned the tornado at a chosen enemy's feet and
# only fired when an enemy stood on the same platform at the same
# height — most taps did nothing at all, which is the "not
# working" he reported. This version always fires on tap and
# travels horizontally in the activator's facing direction,
# sweeping up every enemy it passes through: pull into the funnel
# for 0.7 s, then throw in the travel direction + down, no damage
# (the same sweep as before — PowerupEffects.apply_wind_sweep).
# One tornado per tap; several can be in flight at once.
#
# Net: the host spawns it via game RPC (see
# SkyfallDynamics.spawn_wind_tornado) so every peer runs its own
# moving copy of the visual; only the host runs the hit checks,
# and victims are swept with the same direct/RPC routing the old
# targeted version used. A victim is swept at most once per
# tornado. Enemies standing right next to the player are caught
# at once (the hit check runs in _ready too — the seam test reads
# the sweep timer in the same frame as the tap).


const SPEED := 520.0 # px/s, horizontal
const LIFETIME := 1.6 # s — ~830 px range
const RANGE := 830.0
const HIT_RADIUS := 70.0 # px around the funnel centre


var _dir_x: float = 1.0
var _activator_peer: int = 0
var _activator_team: int = -1
var _game: Node = null
var _age: float = 0.0
var _travelled: float = 0.0
var _hit: Dictionary = {} # peer_id -> true, swept once per tornado
var _spin: AnimatedSprite2D = null


func setup(game: Node, dir_x: float, activator_peer: int, activator_team: int) -> void:
	_game = game
	_dir_x = 1.0 if dir_x >= 0.0 else -1.0
	_activator_peer = activator_peer
	_activator_team = activator_team


func _ready() -> void:
	z_index = 6
	var frames := SpriteFrames.new()
	frames.add_animation("spin")
	frames.set_animation_speed("spin", 8.0)
	frames.set_animation_loop("spin", true)
	for ftex in GameAssets.FX_TEX_FIRE_TORNADO:
		frames.add_frame("spin", ftex)
	_spin = AnimatedSprite2D.new()
	_spin.sprite_frames = frames
	_spin.animation = "spin"
	_spin.scale = Vector2(0.8, 0.8)
	_spin.position = Vector2(0, -90)
	_spin.play()
	add_child(_spin)
	_check_hits()


func _physics_process(delta: float) -> void:
	_age += delta
	var step: float = SPEED * delta
	position.x += _dir_x * step
	_travelled += step
	if _spin != null:
		_spin.rotation += delta * 10.0
	if _age >= LIFETIME - 0.2:
		modulate.a = clampf((LIFETIME - _age) / 0.2, 0.0, 1.0)
	if _age >= LIFETIME or _travelled >= RANGE:
		queue_free()
		return
	_check_hits()


func _check_hits() -> void:
	if not multiplayer.is_server():
		return
	if _game == null or not is_instance_valid(_game):
		return
	var players_node = _game.get("players_node")
	if players_node == null:
		return
	for other in players_node.get_children():
		var pid := int(other.get("peer_id"))
		if pid == _activator_peer or _hit.has(pid):
			continue
		if not bool(other.get("alive")):
			continue
		# Team -1 is free-for-all: every other player is an enemy.
		# Only skip players sharing an assigned RED/BLUE team
		# (same rule as the old _sf_find_powerup_target).
		if _activator_team >= 0 and int(other.get("team")) == _activator_team:
			continue
		if other.global_position.distance_to(global_position) > HIT_RADIUS:
			continue
		_hit[pid] = true
		var throw_vec := Vector2(_dir_x * PowerupEffects.WIND_THROW_SIDE, PowerupEffects.WIND_THROW_DOWN)
		var auth := int(other.get_multiplayer_authority())
		if auth == multiplayer.get_unique_id() or not multiplayer.get_peers().has(auth):
			other.apply_wind_sweep(global_position, throw_vec)
		else:
			other.rpc_id(auth, "apply_wind_sweep", global_position, throw_vec)
