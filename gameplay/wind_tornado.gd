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
var _vortex: Sprite2D = null # Wind vortex overlay effect


func setup(game: Node, dir_x: float, activator_peer: int, activator_team: int) -> void:
	_game = game
	_dir_x = 1.0 if dir_x >= 0.0 else -1.0
	_activator_peer = activator_peer
	_activator_team = activator_team
	print("[WindTornado] Setup complete - dir_x: ", _dir_x, " at pos: ", position)


func _ready() -> void:
	z_index = 6
	print("[WindTornado] _ready called at position: ", position, " with dir: ", _dir_x)
	
	# Main tornado animation (fire frames)
	var frames := SpriteFrames.new()
	frames.add_animation("spin")
	frames.set_animation_speed("spin", 12.0) # Faster animation for better tornado effect
	frames.set_animation_loop("spin", true)
	for ftex in GameAssets.FX_TEX_FIRE_TORNADO:
		frames.add_frame("spin", ftex)
	_spin = AnimatedSprite2D.new()
	_spin.sprite_frames = frames
	_spin.animation = "spin"
	_spin.scale = Vector2(1.2, 1.2) # Larger for better visibility
	_spin.position = Vector2(0, -90)
	_spin.modulate = Color(0.6, 0.85, 1.0, 0.95) # Cyan tint for wind effect
	_spin.play()
	add_child(_spin)
	
	# Wind vortex overlay for extra tornado effect
	var vortex_tex = preload("res://assets/powerups_effects/wind_vortex.png")
	_vortex = Sprite2D.new()
	_vortex.texture = vortex_tex
	_vortex.scale = Vector2(0.4, 0.4)
	_vortex.position = Vector2(0, -90)
	_vortex.modulate = Color(0.4, 0.75, 1.0, 0.6)
	add_child(_vortex)
	
	_check_hits()


func _physics_process(delta: float) -> void:
	_age += delta
	var step: float = SPEED * delta
	var old_x := position.x
	position.x += _dir_x * step
	_travelled += step
	
	# Debug: Log position change every 0.3 seconds
	if int(_age / 0.3) != int((_age - delta) / 0.3):
		print("[WindTornado] age: ", snappedf(_age, 0.01), "s pos: ", position, " moved: ", position.x - old_x, " dir: ", _dir_x)
	
	# Animate tornado: scale pulsing + rotation for dynamic movement feel
	if _spin != null:
		# Continuous rotation for spinning effect
		_spin.rotation += delta * 15.0 * _dir_x
		
		# Scale pulsing - breathe effect for the tornado
		var pulse := 1.0 + sin(_age * 8.0) * 0.15
		_spin.scale = Vector2(1.2 * pulse, 1.2 * pulse)
		
		# Slight vertical wobble to make it feel more alive
		_spin.position.y = -90 + sin(_age * 10.0) * 8.0
	
	# Animate wind vortex overlay - rotate opposite direction for double-helix effect
	if _vortex != null:
		_vortex.rotation -= delta * 20.0 * _dir_x
		
		# Independent scale pulsing
		var vortex_pulse := 1.0 + cos(_age * 6.0) * 0.2
		_vortex.scale = Vector2(0.4 * vortex_pulse, 0.4 * vortex_pulse)
		
		# Sync vertical position with main tornado
		_vortex.position.y = -90 + sin(_age * 10.0) * 8.0
	
	# Fade out in the last 0.3 seconds
	if _age >= LIFETIME - 0.3:
		var fade_alpha := clampf((LIFETIME - _age) / 0.3, 0.0, 1.0)
		modulate.a = fade_alpha
		if _vortex != null:
			_vortex.modulate.a = 0.6 * fade_alpha
	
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
