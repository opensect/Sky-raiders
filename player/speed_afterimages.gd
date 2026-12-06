class_name SpeedAfterimages
extends RefCounted


# X-Men (Quicksilver) speed effect — afterimage ghosts + speed-line
# streaks while the Speed Boost runs. Replaces the old static
# speed picture (Vijay 2026-12-05: "instead of these
# static assets, how to add animated effects for speed like in
# xmen"). NO slow-motion: Engine.time_scale is never touched — this
# is a multiplayer game, slowing time would slow the whole match
# for everyone.
#
# Two parts, both driven by the same speed_timer PowerupFx already
# reads:
# (1) AFTERIMAGES: every GHOST_SPACING px the player travels while
#     boosting, a ghost copy of the current body frame is left
#     behind at the player's position — same texture / frame / scale
#     / facing flip, tinted pale cyan, starting at 0.35 alpha and
#     fading to 0 over 0.3 s, then freed. The ghost is a child of
#     the game's transient-FX node (never players_node — game code
#     iterates that node's children expecting players), so it stays
#     where it was left instead of following the player. Capped at
#     12 live ghosts. Standing still while boosting spawns nothing
#     (no stack of ghosts on one spot).
# (2) SPEED LINES: one GPUParticles2D on the player, emitting only
#     while boosting, local_coords=false so the streaks stay in the
#     world and rush backwards past the player. The stream direction
#     follows the player's movement (falls back to facing when the
#     player is nearly still). The particles fade out over their
#     short life via a colour ramp, so they read as dashes, not dots.
#
# The effect is local-visual only: it runs in _update_visuals for
# every player node (local and remote copies alike — the timers are
# synced), so opponents boosting past you leave ghosts too.


const GHOST_SPACING := 28.0
const GHOST_FADE := 0.3
const GHOST_START_ALPHA := 0.35
const GHOST_TINT := Color(0.65, 0.85, 1.0)
const MAX_GHOSTS := 12
const STREAK_AMOUNT := 24
const STREAK_LIFETIME := 0.35
const STREAK_SPEED_MIN := 450.0
const STREAK_SPEED_MAX := 750.0


var p # the owning player
var _streaks: GPUParticles2D = null
var _streak_mat: ParticleProcessMaterial = null
var _last_ghost_pos := Vector2.INF
var _ghosts: Array = [] # live ghost nodes (freed ones drop out on prune)
var dbg_spawned: int = 0 # probe counter (ghosts actually created)
var dbg_updates: int = 0 # probe counter (update() ticks — measures the render-frame rate the effect sees)


func _init(owner) -> void:
	p = owner


func build() -> void:
	# Speed-line streaks (part 2). Built once; update() only
	# toggles emitting and steers the direction.
	_streaks = GPUParticles2D.new()
	_streaks.name = "SpeedStreaks"
	_streaks.amount = STREAK_AMOUNT
	_streaks.lifetime = STREAK_LIFETIME
	_streaks.one_shot = false
	_streaks.explosiveness = 0.0
	_streaks.local_coords = false
	_streaks.emitting = false
	_streaks.z_index = 3
	_streaks.visibility_rect = Rect2(-800, -800, 1600, 1600)
	var dot: Texture2D = load("res://assets/effects/particle_dot.png")
	if dot != null:
		_streaks.texture = dot
	_streak_mat = ParticleProcessMaterial.new()
	_streak_mat.direction = Vector3(-1, 0, 0)
	_streak_mat.spread = 14.0
	_streak_mat.initial_velocity_min = STREAK_SPEED_MIN
	_streak_mat.initial_velocity_max = STREAK_SPEED_MAX
	_streak_mat.gravity = Vector3.ZERO
	_streak_mat.damping_min = 0.0
	_streak_mat.damping_max = 0.0
	_streak_mat.scale_min = 0.35
	_streak_mat.scale_max = 0.8
	_streak_mat.color = Color(0.75, 0.9, 1.0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.9))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	# 4.7: color_ramp takes a GradientTexture1D, not the Gradient.
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	_streak_mat.color_ramp = ramp_tex
	_streaks.process_material = _streak_mat
	p.add_child(_streaks)


func live_ghost_count() -> int:
	# Probe helper: how many ghosts are actually alive right now
	# (pruned — the raw array holds freed ones until the next spawn).
	_ghosts = _ghosts.filter(func(g): return is_instance_valid(g))
	return _ghosts.size()


func update() -> void:
	dbg_updates += 1
	var boosting: bool = p.alive and p.speed_timer > 0.0
	if _streaks != null:
		_streaks.emitting = boosting
		if boosting and _streak_mat != null:
			# Streaks rush opposite to the movement; when the
			# player is nearly still they stream backwards from
			# the facing direction instead.
			var v: Vector2 = p.velocity
			var dir := Vector2(-float(p.facing), 0.0) if v.length() < 50.0 else -v.normalized()
			_streak_mat.direction = Vector3(dir.x, dir.y, 0.0)
	if not boosting:
		_last_ghost_pos = Vector2.INF
		return
	if _last_ghost_pos == Vector2.INF:
		_last_ghost_pos = p.global_position
		return
	# Bank the distance: one ghost per GHOST_SPACING px travelled,
	# placed along the path just run — not just one ghost per
	# _process tick. A slow render frame (headless, or a busy phone)
	# can otherwise cover 80+ px in one tick and drop most of the
	# trail; the loop keeps the trail continuous at any frame rate.
	# At 60 fps this is almost always exactly one ghost, as before.
	var to_player: Vector2 = p.global_position - _last_ghost_pos
	var dist := to_player.length()
	if dist < GHOST_SPACING:
		return
	var dir := to_player / dist
	var steps := mini(int(dist / GHOST_SPACING), 6)
	for i in steps:
		var at: Vector2 = _last_ghost_pos + dir * GHOST_SPACING * float(i + 1)
		_spawn_ghost_at(at)
		_last_ghost_pos = at
		if _ghosts.size() >= MAX_GHOSTS:
			# Too many live ghosts (teleport / hitch): drop the
			# backlog instead of flooding the scene.
			_last_ghost_pos = p.global_position
			break


func _spawn_ghost_at(at: Vector2) -> void:
	# Prune ghosts that already faded and freed themselves; cap
	# the live count so a lag spike can never flood the scene.
	_ghosts = _ghosts.filter(func(g): return is_instance_valid(g))
	if _ghosts.size() >= MAX_GHOSTS:
		return
	if p._sprite == null or p._sprite.sprite_frames == null:
		return
	var tex: Texture2D = p._sprite.sprite_frames.get_frame_texture(p._sprite.animation, p._sprite.frame)
	if tex == null:
		return
	var parent: Node = null
	# Ghosts live on the game's transient-FX node (where impact
	# sparkles and explosion debris go) — NEVER under players_node:
	# game code iterates players_node.get_children() expecting
	# players, and a Sprite2D ghost there throws "Invalid access
	# to property 'peer_id'" errors every frame. fx_node is static
	# (at the world origin), so the ghost keeps its position with
	# no top_level flag needed.
	var game = p.get_game_node()
	if game != null and game.get("fx_node") != null:
		parent = game.fx_node
	if parent == null:
		parent = p.get_parent()
	if parent == null:
		return
	var ghost := Sprite2D.new()
	ghost.name = "SpeedGhost"
	ghost.texture = tex
	# Same scale as the body sprite — it carries the facing flip
	# (scale.x sign) and the 1.20x size.
	ghost.scale = p._sprite.scale
	ghost.centered = true
	# z -1: behind the player body.
	ghost.z_index = -1
	var c := GHOST_TINT
	c.a = GHOST_START_ALPHA
	ghost.modulate = c
	parent.add_child(ghost)
	ghost.global_position = at
	_ghosts.append(ghost)
	dbg_spawned += 1
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, GHOST_FADE)
	tw.tween_callback(ghost.queue_free)
