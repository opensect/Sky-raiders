class_name PowerupFx
extends RefCounted


# Power-up FX layers (SOLID: PlayerVisuals mixed these with the
# sprite/anim construction, gun/muzzle/flame, camera and sight
# line, all inside one giant _update_visuals). This module owns
# the shield ring + the 5 effect sprites from
# assets/powerups_effects/: creating them, and their per-frame
# visibility / pulse / rotation / fade. The invisibility body
# modulate stays in PlayerVisuals — it fades the whole body
# (sprite, gun, ring, label, HP bar), not just an FX layer.
#
# Layers (QA-119, v3.11): shield dome (Vijay's generated art,
# 1440 px, scale 0.11 -> ~154 px on screen), wind vortex (0.34,
# spins fast, faded), thunder bolt (1024x1280 art, scale 0.10 ->
# ~102x128 px), invisibility shimmer (0.30). Speed has NO static
# layer any more: the old static speed picture was replaced by
# the animated X-Men system in speed_afterimages.gd (Vijay
# 2026-12-05) — afterimage ghosts + speed-line streaks, driven by
# the same speed_timer. Jetpack Boost has NO effect image in the
# pack — it keeps the jetpack flame.


var p # the owning player
var speed_fx: SpeedAfterimages # X-Men speed effect (ghosts + streaks)


func _init(owner) -> void:
	p = owner
	speed_fx = SpeedAfterimages.new(owner)


func build() -> void:
	# QA-112: blue shield ring, shown while the shield boost is up.
	# A Polygon2D circle outline (outer 50 px, inner 45 px), drawn
	# as one ring band; update() toggles it. No flag sprite
	# here - game.gd draws the carried flag above the carrier, so a
	# second flag from this file would show two flags.
	p._shield_ring = Polygon2D.new()
	p._shield_ring.name = "ShieldRing"
	var shield_pts := PackedVector2Array()
	for i in 32:
		var a := TAU * float(i) / 32.0
		shield_pts.append(Vector2(cos(a) * 50.0, sin(a) * 50.0))
		shield_pts.append(Vector2(cos(a) * 45.0, sin(a) * 45.0))
	p._shield_ring.polygon = shield_pts
	p._shield_ring.color = Color(0.3, 0.6, 1.0, 0.3)
	p._shield_ring.z_index = 2
	p._shield_ring.visible = false
	p.add_child(p._shield_ring)
	# QA-119 (v3.11): active power-up effect layers - the 512x512
	# effect images from assets/powerups_effects/, layered on the
	# player while the power-up is active (animated in-engine:
	# rotation / pulse / fade in update()). Jetpack Boost has
	# NO effect image in the pack - it keeps the jetpack flame.
	# The wind whirlpool is a flat solid disc, so it is drawn small
	# and faded and spins fast; if it ever looks wrong in-game it is
	# replaced by the code-drawn wind effect.
	# QA-137: the shield dome is Vijay's generated art
	# (assets/powerups_effects/shield_dome.png, 1440 px wide), so
	# the scale drops from 0.30 (512 px art) to 0.11 to keep the
	# same ~154 px on-screen size. Same for the thunder bolt below.
	p._fx_shield = _make_fx_sprite("res://assets/powerups_effects/shield_dome.png", 0.11)
	# Speed: no static picture any more — the X-Men system owns the
	# whole speed look (see speed_afterimages.gd); build its streak
	# emitter here with the other FX layers.
	speed_fx.build()
	p._fx_wind = _make_fx_sprite("res://assets/powerups_effects/wind_vortex.png", 0.34)
	# Keep the large bolt art readable without obscuring the player.
	p._fx_thunder = _make_fx_sprite("res://assets/powerups_effects/thunder_bolt.png", 0.10)
	p._fx_invis = _make_fx_sprite("res://assets/powerups_effects/invisibility_shimmer.png", 0.30)


func update() -> void:
	# QA-112: the shield ring shows while the shield boost is up
	# (local player and remote copies alike - the timer is synced).
	if p._shield_ring != null:
		p._shield_ring.visible = p.alive and p.shield_timer > 0.0
	# QA-119: active power-up effect layers (assets/powerups_effects/).
	# Timed boosts show while their timer runs; instant kinds flash
	# for 0.8 s after activation. The wind whirlpool is a flat disc,
	# so it spins fast and stays faded (0.55 alpha).
	if p._fx_shield != null:
		p._fx_shield.visible = p.alive and p.shield_timer > 0.0
		# Vijay 2026-12-05: shield dome only 30% visible.
		p._fx_shield.modulate = Color(1, 1, 1, 0.3)
		var pulse := 1.0 + 0.06 * sin(Time.get_ticks_msec() / 180.0)
		p._fx_shield.scale = Vector2(0.11 * pulse, 0.11 * pulse) # QA-137: 1440 px dome art, was 0.30 for 512 px
	# Speed: the X-Men system (ghosts + streaks) replaces the old
	# static trails sprite entirely — see speed_afterimages.gd.
	speed_fx.update()
	if p._fx_wind != null:
		p._fx_wind.visible = p.alive and p._fx_flash_kind == 11 and p._fx_flash_timer > 0.0
		p._fx_wind.rotation = Time.get_ticks_msec() / 1000.0 * 6.0
		p._fx_wind.modulate = Color(1, 1, 1, 0.55 * clampf(p._fx_flash_timer / 0.8, 0.0, 1.0))
	if p._fx_thunder != null:
		p._fx_thunder.visible = p.alive and p._fx_flash_kind == 12 and p._fx_flash_timer > 0.0
		p._fx_thunder.modulate = Color(1, 1, 1, clampf(p._fx_flash_timer / 0.8, 0.0, 1.0))
	if p._fx_invis != null:
		p._fx_invis.visible = p.alive and p.invisibility_timer > 0.0
		p._fx_invis.modulate = Color(1, 1, 1, 0.6 + 0.4 * sin(Time.get_ticks_msec() / 300.0))


# QA-119: one power-up effect layer. The image is 512x512; scale
# shrinks it to ~150 px on the player. Hidden until its power-up
# is active. A missing file (pack not imported) must not crash the
# game - load() returns null and the sprite simply stays empty.
func _make_fx_sprite(path: String, scale: float) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load(path)
	sp.scale = Vector2(scale, scale)
	sp.z_index = 4
	sp.visible = false
	p.add_child(sp)
	return sp
