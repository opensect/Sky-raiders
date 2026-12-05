class_name PickupView
extends RefCounted


# Pickup visuals only (SOLID: pickup.gd used to build its own
# crate/glyph/label or glow/icon children inline in _ready, mixing
# presentation with the claim/grant/despawn rules). Given the
# pickup node and its kind, builds the visual children. The pickup
# keeps collision, lifetime, bob and grant logic.
#
# Two shapes, unchanged from the old inline code: weapon kinds
# (1-4) show the ammo crate, tinted with the kind colour, with the
# rifle glyph on it and the name label below; kinds 5+ show the
# kind icon over a faint colour glow (health / grenades / Skyfall
# power-ups, all ~52 px so they read at combat speed).


# QA-088 (v3.7): drawn pickup icons — the three files already in
# the folder (ammobox / grenade / healthkit) were NEVER used
# anywhere; they are redrawn bigger/clearer and wired in here,
# plus a new weapon glyph for the weapon kinds.
const HEALTH_TEX: Texture2D = preload("res://assets/generated/v4_supply_pack/field_medkit.svg")
const GRENADE_TEX: Texture2D = preload("res://assets/generated/v4_supply_pack/frag_grenade.svg")
const WEAPON_TEX: Texture2D = preload("res://assets/items/weapon.png")
const AMMOBOX_TEX: Texture2D = preload("res://assets/generated/v4_supply_pack/ammo_cache.svg")


static func build(pickup: Area2D, kind: int) -> void:
	if kind >= 5:
		_build_icon(pickup, kind)
	else:
		_build_weapon_crate(pickup, kind)


static func _build_icon(pickup: Area2D, kind: int) -> void:
	# Circular glow disc behind the icon. It used to be a 52x36
	# rectangle — its straight edges showed as a translucent box
	# around the icon, and the old 512 px art's transparent padding
	# let it show through the icon's corners. The icon art is now
	# trimmed to its content (assets/powerups/), so the disc sits
	# behind the emblem as a halo, not around a transparent frame.
	var glow := Polygon2D.new()
	var glow_pts := PackedVector2Array()
	for i in 32:
		var a := TAU * float(i) / 32.0
		glow_pts.append(Vector2(cos(a) * 26.0, sin(a) * 26.0))
	glow.polygon = glow_pts
	glow.color = Color(PickupKinds.COLORS.get(kind, Color(0.5, 0.9, 1.0)), 0.35)
	pickup.add_child(glow)
	var icon := Sprite2D.new()
	var icon_tex: Texture2D = HEALTH_TEX
	if kind == 6:
		icon_tex = GRENADE_TEX
	elif kind >= 8:
		icon_tex = PickupKinds.SKYFALL_TEX.get(kind, HEALTH_TEX)
	icon.texture = icon_tex
	# Fit into a 52 px square without stretching portrait or landscape
	# artwork (the power-up pack includes mixed source aspect ratios).
	var target := 52.0
	var icon_scale := target / float(maxi(icon.texture.get_width(), icon.texture.get_height()))
	icon.scale = Vector2(icon_scale, icon_scale)
	pickup.add_child(icon)


static func _build_weapon_crate(pickup: Area2D, kind: int) -> void:
	var crate := Sprite2D.new()
	crate.texture = AMMOBOX_TEX
	crate.scale = Vector2(58.0 / AMMOBOX_TEX.get_width(), 58.0 / AMMOBOX_TEX.get_width())
	crate.modulate = PickupKinds.COLORS.get(kind, Color(0.5, 0.9, 1.0))
	pickup.add_child(crate)
	var glyph := Sprite2D.new()
	glyph.texture = WEAPON_TEX
	glyph.scale = Vector2(38.0 / WEAPON_TEX.get_width(), 38.0 / WEAPON_TEX.get_width())
	glyph.position = Vector2(0, -2)
	pickup.add_child(glyph)
	var label := Label.new()
	label.text = PickupKinds.LABELS.get(kind, "?")
	label.position = Vector2(-29, 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(58, 22)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	pickup.add_child(label)
