class_name ArenaBuilder
extends RefCounted


# QA-139 (v3.15): extracted from game.gd. This module owns no
# state of its own: every field it reads or writes lives on the
# game node and is reached through `g` (dependency injection).
# game.gd keeps a thin delegating wrapper for each function the
# rest of the game calls, so no call site had to change.


var g # the game node (game.gd)


func _init(game) -> void:
	g = game


func _build_background(map: Dictionary) -> void:
	var grad := Gradient.new()
	grad.set_color(0, map["sky_top"])
	grad.set_color(1, map["sky_bottom"])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 4
	gtex.height = 512
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	var sky := Sprite2D.new()
	sky.texture = gtex
	sky.position = g.map_size * 0.5
	sky.scale = Vector2(g.map_size.x / 4.0, g.map_size.y / 512.0)
	sky.z_index = -10
	g.add_child(sky)
	# Stars for dark-sky maps (Neon City, Volcanic, Skyfall, Ironfall).
	var sky_top: Color = map["sky_top"]
	var is_dark_sky := sky_top.get_luminance() < 0.18
	if is_dark_sky:
		var rng := RandomNumberGenerator.new()
		rng.seed = g.map_id * 31337 + 7
		var stars := Node2D.new()
		stars.z_index = -9
		g.add_child(stars)
		for _i in 120:
			var dot := Polygon2D.new()
			var r := rng.randf_range(1.0, 2.5)
			var pts := PackedVector2Array()
			for j in 6:
				var a := TAU * float(j) / 6.0
				pts.append(Vector2(cos(a), sin(a)) * r)
			dot.polygon = pts
			var brightness := rng.randf_range(0.55, 1.0)
			dot.color = Color(brightness, brightness, brightness + rng.randf_range(0.0, 0.15), rng.randf_range(0.5, 0.9))
			dot.position = Vector2(
				rng.randf_range(0.0, g.map_size.x),
				rng.randf_range(0.0, g.map_size.y * 0.55)
			)
			stars.add_child(dot)
	# Far parallax image layer.
	var bg_idx := int(map.get("bg", -1))
	if bg_idx >= 0 and bg_idx < GameAssets.BG_TEX.size():
		sky.modulate = Color(1, 1, 1, 0.5)
		var pb := ParallaxBackground.new()
		pb.layer = -100
		g.add_child(pb)
		var player_layer := ParallaxLayer.new()
		player_layer.motion_scale = Vector2(0.25, 0.0)
		player_layer.motion_mirroring = Vector2(1286, 0)
		pb.add_child(player_layer)
		var bg_spr := Sprite2D.new()
		bg_spr.texture = GameAssets.BG_TEX[bg_idx]
		bg_spr.scale = Vector2(1286.0 / 960.0, 723.0 / 540.0)
		bg_spr.position = Vector2(643, 362)
		player_layer.add_child(bg_spr)
	# Sun / moon with a soft glow halo.
	var sun_col := Color(map["sun"].r, map["sun"].g, map["sun"].b, 0.9)
	var sun_pos := Vector2(g.map_size.x * 0.8, 180)
	# Glow halo behind the sun.
	var halo := Polygon2D.new()
	var hpts := PackedVector2Array()
	for i in 32:
		var a := TAU * float(i) / 32.0
		hpts.append(Vector2(cos(a), sin(a)) * 130.0)
	halo.polygon = hpts
	halo.color = Color(sun_col.r, sun_col.g, sun_col.b, 0.18)
	halo.position = sun_pos
	halo.z_index = -9
	g.add_child(halo)
	var sun := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 32:
		var a := TAU * float(i) / 32.0
		pts.append(Vector2(cos(a), sin(a)) * 70.0)
	sun.polygon = pts
	sun.color = sun_col
	sun.position = sun_pos
	sun.z_index = -9
	g.add_child(sun)
	# Ironfall helicopter silhouette.
	if g.map_id == 0:
		var heli := Node2D.new()
		heli.position = Vector2(g.map_size.x * 0.7, 130)
		heli.z_index = -9
		g.add_child(heli)
		var hcol := Color(0.08, 0.10, 0.18, 0.85)
		var hbody := Polygon2D.new()
		hbody.polygon = PackedVector2Array([Vector2(-32, -4), Vector2(-22, -10), Vector2(8, -10), Vector2(24, -4), Vector2(30, 0), Vector2(24, 6), Vector2(0, 9), Vector2(-24, 8), Vector2(-32, 2)])
		hbody.color = hcol
		heli.add_child(hbody)
		var htail := Polygon2D.new()
		htail.polygon = PackedVector2Array([Vector2(24, -3), Vector2(56, -5), Vector2(56, 1), Vector2(24, 3)])
		htail.color = hcol
		heli.add_child(htail)
		var hrotor := Polygon2D.new()
		hrotor.polygon = PackedVector2Array([Vector2(-46, -17), Vector2(46, -17), Vector2(46, -14), Vector2(-46, -14)])
		hrotor.color = hcol
		heli.add_child(hrotor)
		var hmast := Polygon2D.new()
		hmast.polygon = PackedVector2Array([Vector2(-2, -14), Vector2(2, -14), Vector2(2, -8), Vector2(-2, -8)])
		hmast.color = hcol
		heli.add_child(hmast)
		var htailrotor := Polygon2D.new()
		htailrotor.polygon = PackedVector2Array([Vector2(54, -12), Vector2(57, -12), Vector2(57, 2), Vector2(54, 2)])
		htailrotor.color = hcol
		heli.add_child(htailrotor)
		var hskid := Polygon2D.new()
		hskid.polygon = PackedVector2Array([Vector2(-24, 13), Vector2(24, 13), Vector2(24, 15), Vector2(-24, 15)])
		hskid.color = hcol
		heli.add_child(hskid)
	# Three distant hill layers (was two) for more depth.
	for h in 3:
		var hill := Polygon2D.new()
		var hp := PackedVector2Array()
		var base_y = g.map_size.y - 100.0 - h * 70.0
		hp.append(Vector2(0, g.map_size.y))
		var steps := 32
		for i in steps + 1:
			var x = g.map_size.x * float(i) / steps
			var y = base_y - sin(float(i) * 0.9 + h * 2.0) * (80.0 - h * 10.0) - sin(float(i) * 0.37 + h) * (50.0 - h * 8.0)
			hp.append(Vector2(x, y))
		hp.append(Vector2(g.map_size.x, g.map_size.y))
		hill.polygon = hp
		hill.color = Color(map["hill"].r, map["hill"].g, map["hill"].b, 0.80 - h * 0.18)
		hill.z_index = -8 + h
		g.add_child(hill)
	# Midground silhouette — map-themed building shapes.
	var sil := Polygon2D.new()
	var sp := PackedVector2Array()
	var sil_base = g.map_size.y - 50.0
	sp.append(Vector2(0, g.map_size.y))
	var seed = 12345 + g.map_id * 7919
	var sx := 0.0
	while sx < g.map_size.x:
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var sw = 100.0 + float(seed % 160)
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var sh = 80.0 + float(seed % 220)
		# Map-specific silhouette shape variation.
		match g.map_id:
			0: # Ironfall: industrial towers with antenna spikes
				sp.append(Vector2(sx, sil_base - sh))
				sp.append(Vector2(sx + sw * 0.45, sil_base - sh))
				sp.append(Vector2(sx + sw * 0.5, sil_base - sh - 30.0)) # antenna
				sp.append(Vector2(sx + sw * 0.55, sil_base - sh))
				sp.append(Vector2(minf(sx + sw, g.map_size.x), sil_base - sh))
			1: # Neon City: stepped skyscrapers
				sp.append(Vector2(sx, sil_base - sh * 0.6))
				sp.append(Vector2(sx + sw * 0.3, sil_base - sh * 0.6))
				sp.append(Vector2(sx + sw * 0.3, sil_base - sh))
				sp.append(Vector2(minf(sx + sw, g.map_size.x), sil_base - sh))
			2: # Volcanic: jagged rock spires
				sp.append(Vector2(sx, sil_base - sh * 0.5))
				sp.append(Vector2(sx + sw * 0.5, sil_base - sh))
				sp.append(Vector2(minf(sx + sw, g.map_size.x), sil_base - sh * 0.4))
			3: # Pirate Island: palm-tree humps
				sp.append(Vector2(sx, sil_base - sh * 0.3))
				sp.append(Vector2(sx + sw * 0.5, sil_base - sh))
				sp.append(Vector2(minf(sx + sw, g.map_size.x), sil_base - sh * 0.3))
			_: # Skyfall: flat cliff ledges
				sp.append(Vector2(sx, sil_base - sh))
				sp.append(Vector2(minf(sx + sw, g.map_size.x), sil_base - sh))
		sx += sw + 20.0 + float(seed % 50)
	sp.append(Vector2(g.map_size.x, g.map_size.y))
	sil.polygon = sp
	var hc: Color = map["hill"]
	sil.color = Color(hc.r * 0.55, hc.g * 0.55, hc.b * 0.55, 0.60)
	sil.z_index = -7
	g.add_child(sil)


func _build_arena(map: Dictionary) -> void:
	var arena := StaticBody2D.new()
	arena.name = "Arena"
	arena.collision_layer = 1
	arena.collision_mask = 0
	g.add_child(arena)
	var platforms: Array = map["platforms"]
	for rect in platforms:
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = rect.size
		shape.shape = box
		shape.position = rect.get_center()
		arena.add_child(shape)
	g._draw_tiles(map, platforms)
	# Platform top-edge highlight lines for readability.
	var edge_col := Color(1.0, 1.0, 1.0, 0.12)
	for rect in platforms:
		var r: Rect2 = rect
		var line := Line2D.new()
		line.add_point(Vector2(r.position.x + 2, r.position.y + 2))
		line.add_point(Vector2(r.position.x + r.size.x - 2, r.position.y + 2))
		line.width = 2.0
		line.default_color = edge_col
		line.z_index = 0
		g.add_child(line)
	# Walls + ceiling (collision only, no visual).
	var bounds := [
		Rect2(0, 0, 24, g.map_size.y), Rect2(g.map_size.x - 24, 0, 24, g.map_size.y),
		Rect2(0, 0, g.map_size.x, 24),
	]
	for rect in bounds:
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = rect.size
		shape.shape = box
		shape.position = rect.get_center()
		arena.add_child(shape)
	# Decorations (visual only, behind the players).
	var decor: Array = map["decor"]
	for d in decor:
		var tex: Texture2D = GameAssets.DECOR_TEX[d[0]]
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.position = Vector2(float(d[1]), float(d[2]) - tex.get_height() * 0.5)
		spr.z_index = -1
		g.add_child(spr)
		# QA-030: solid decor gets real collision on layer 1 (same
		# layer as platforms/walls, so the bullet raycast and the
		# player both hit it). The rectangle matches the sprite's
		# visible size and is centred on the sprite, so it covers
		# exactly what the player sees. Non-solid dressing (trees,
		# palms, bushes, bridges, arches) gets no shape and stays
		# pass-through, as before.
		if String(d[0]) in g.SOLID_DECOR_KINDS:
			var shape := CollisionShape2D.new()
			var box := RectangleShape2D.new()
			var inset = float(GameAssets.DECOR_INSETS.get(String(d[0]), 6))
			# Sides and top are inset (transparent sprite edges);
			# the bottom sits ON the ground point. An inset bottom
			# floats 6-10 px above the floor and the capsule's
			# rounded bottom rides up over low cover (crate, etc).
			box.size = Vector2(maxf(8.0, tex.get_width() - inset * 2.0), maxf(8.0, tex.get_height() - inset))
			shape.shape = box
			shape.position = Vector2(spr.position.x, spr.position.y + inset * 0.5)
			arena.add_child(shape)
			if String(d[0]) == "barrels":
				# Explosive barrel (GAP-64): the art is already on
				# every map and already solid cover; this registers
				# it as damageable (100 HP, explodes on death).
				g._barrels.append({"rect": Rect2(shape.position - box.size * 0.5, box.size),
					"sprite": spr, "shape": shape, "hp": PhysicsConfig.BARREL_HEALTH, "alive": true})
		elif String(d[0]) in g.BRIDGE_DECOR_KINDS:
			# Walkable-looking bridge/arch: thin top plank only.
			var shape2 := CollisionShape2D.new()
			var box2 := RectangleShape2D.new()
			box2.size = Vector2(tex.get_width(), 24.0)
			shape2.shape = box2
			shape2.position = Vector2(spr.position.x, spr.position.y - tex.get_height() * 0.5 + 12.0)
			arena.add_child(shape2)
	# QA-111 (v3.8): Ironfall's red flag on the bunker roof — the
	# concept's central fortress flies a red flag beside the dish.
	# Code-drawn (no flag sprite in the sliced pack): a thin dark
	# pole + red pennant, placed above the if_bunker decor entry.
	# The pole starts 6 px below the sprite's top edge so it sits
	# into the roof instead of floating on transparent padding.
	if g.map_id == 0:
		for d in decor:
			if String(d[0]) == "if_bunker":
				var bx := float(d[1])
				var btop = float(d[2]) - float(GameAssets.DECOR_IF_BUNKER.get_height())
				var pole := Polygon2D.new()
				pole.polygon = PackedVector2Array([Vector2(bx - 2, btop + 6), Vector2(bx + 2, btop + 6), Vector2(bx + 2, btop - 32), Vector2(bx - 2, btop - 32)])
				pole.color = Color(0.15, 0.15, 0.18)
				pole.z_index = -1
				g.add_child(pole)
				var flag := Polygon2D.new()
				flag.polygon = PackedVector2Array([Vector2(bx + 2, btop - 32), Vector2(bx + 30, btop - 25), Vector2(bx + 2, btop - 18)])
				flag.color = Color(0.85, 0.12, 0.12)
				flag.z_index = -1
				g.add_child(flag)
				break


func _build_ice_zone(map: Dictionary) -> void:
	# Ice zone visual (GAP-51): the old ice map is deleted in v3.7
	# (QA-095), so there is no ice floor to draw a sheen on.
	return
	var sheen := Polygon2D.new()
	sheen.polygon = PackedVector2Array([
		Vector2(450, 1352), Vector2(1750, 1352),
		Vector2(1750, 1400), Vector2(450, 1400)])
	sheen.color = Color(0.65, 0.85, 1.0, 0.35)
	sheen.z_index = -1
	g.add_child(sheen)


func _build_bounce_pads(map: Dictionary) -> void:
	# Bounce pads (GAP-66, spec §22.E): two per map on the floor,
	# velocity.y = BOUNCE_VELOCITY on touch, one launch per contact (0.3 s
	# per-player cooldown). Visual: a yellow spring pad.
	var floor_top := 1352.0
	var plats: Array = map["platforms"]
	if not plats.is_empty():
		floor_top = float((plats[0] as Rect2).position.y)
	for fx in [0.3, 0.7]:
		var cx: float = g.map_size.x * float(fx)
		var pad := Area2D.new()
		pad.name = "BouncePad_%d" % int(cx)
		pad.collision_layer = 8 # trigger (spec §24.D, GAP-71)
		pad.collision_mask = 2 # players only
		pad.position = Vector2(cx, floor_top - 8.0)
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(90, 16)
		shape.shape = rect
		pad.add_child(shape)
		var vis := Polygon2D.new()
		vis.polygon = PackedVector2Array([
			Vector2(-45, -8), Vector2(45, -8), Vector2(45, 8), Vector2(-45, 8)])
		vis.color = Color(1.0, 0.85, 0.2, 0.95)
		pad.add_child(vis)
		# Chevron arrow on the pad surface.
		var arrow := Line2D.new()
		arrow.add_point(Vector2(-16, 2))
		arrow.add_point(Vector2(0, -6))
		arrow.add_point(Vector2(16, 2))
		arrow.width = 3.0
		arrow.default_color = Color(0.1, 0.08, 0.0, 0.9)
		pad.add_child(arrow)
		var arrow2 := Line2D.new()
		arrow2.add_point(Vector2(-10, 6))
		arrow2.add_point(Vector2(0, -2))
		arrow2.add_point(Vector2(10, 6))
		arrow2.width = 2.0
		arrow2.default_color = Color(0.1, 0.08, 0.0, 0.6)
		pad.add_child(arrow2)
		g.add_child(pad)
		g._bounce_pads.append({"rect": Rect2(cx - 45, floor_top - 16, 90, 16),
			"area": pad, "cooldowns": {}})
		pad.body_entered.connect(_on_bounce_pad_body.bind(pad))


func _on_bounce_pad_body(body: Node2D, pad: Area2D) -> void:
	# One launch per contact: the per-player cooldown stops the pad
	# retriggering every physics frame while the player overlaps it.
	if not body.is_in_group("players"):
		return
	var p = body
	if not p.alive:
		return
	for entry in g._bounce_pads:
		if entry["area"] == pad:
			var cds: Dictionary = entry["cooldowns"]
			var now := Time.get_ticks_msec() / 1000.0
			if float(cds.get(p.peer_id, -10.0)) + PhysicsConfig.BOUNCE_COOLDOWN > now:
				return
			cds[p.peer_id] = now
			p.velocity.y = PhysicsConfig.BOUNCE_VELOCITY
			if p.has_method("_play_sound"):
				p._play_sound("jump")
			return


func try_barrel_hit(hit_pos: Vector2, dmg: int, owner_id: int) -> bool:
	# Bullet vs explosive barrel (GAP-64). Host-authorised: only the
	# server damages barrels; clients return false (just the spark).
	# Returns true when a barrel was hit (bullet is consumed).
	if not g.multiplayer.is_server():
		return false
	for b in g._barrels:
		if not bool(b["alive"]):
			continue
		var r: Rect2 = b["rect"]
		if r.grow(6.0).has_point(hit_pos):
			b["hp"] = float(b["hp"]) - dmg
			if float(b["hp"]) <= 0.0:
				b["alive"] = false
				(b["sprite"] as Node2D).visible = false
				(b["shape"] as CollisionShape2D).set_deferred("disabled", true)
				g.rpc("barrel_destroyed_remote", g._barrels.find(b))
				g.request_explosion(r.get_center(), PhysicsConfig.BARREL_BLAST_RADIUS,
					int(PhysicsConfig.EXPLOSION_DAMAGE_MAX), owner_id)
			return true
	return false


func barrel_destroyed_remote(idx: int) -> void:
	if idx < 0 or idx >= g._barrels.size():
		return
	var b: Dictionary = g._barrels[idx]
	b["alive"] = false
	(b["sprite"] as Node2D).visible = false
	(b["shape"] as CollisionShape2D).set_deferred("disabled", true)


func _build_lava(map: Dictionary) -> void:
	var pools: Array = map.get("lava", [])
	for r in pools:
		var rect: Rect2 = r
		# Dark base fill.
		var base := Polygon2D.new()
		base.polygon = PackedVector2Array([
			rect.position, Vector2(rect.position.x + rect.size.x, rect.position.y),
			rect.position + rect.size, Vector2(rect.position.x, rect.position.y + rect.size.y)])
		base.color = Color(0.72, 0.14, 0.03, 0.98)
		base.z_index = -1
		g.add_child(base)
		# Bright molten top band.
		var top := Polygon2D.new()
		top.polygon = PackedVector2Array([
			rect.position, Vector2(rect.position.x + rect.size.x, rect.position.y),
			Vector2(rect.position.x + rect.size.x, rect.position.y + 14),
			Vector2(rect.position.x, rect.position.y + 14)])
		top.color = Color(1.0, 0.72, 0.08, 1.0)
		top.z_index = -1
		g.add_child(top)
		# Outer glow rim (Line2D around the pool edge).
		var rim := Line2D.new()
		rim.add_point(rect.position)
		rim.add_point(Vector2(rect.position.x + rect.size.x, rect.position.y))
		rim.add_point(rect.position + rect.size)
		rim.add_point(Vector2(rect.position.x, rect.position.y + rect.size.y))
		rim.add_point(rect.position)
		rim.width = 3.0
		rim.default_color = Color(1.0, 0.55, 0.1, 0.7)
		rim.z_index = 0
		g.add_child(rim)
		var flame := Sprite2D.new()
		flame.texture = GameAssets.FX_TEX_GROUND_FIRE[0]
		var fscale := rect.size.x / 269.0
		flame.scale = Vector2(fscale, fscale)
		flame.position = Vector2(rect.get_center().x, 1452.0 - 134.0 * fscale * 0.5)
		flame.modulate = Color(1, 1, 1, 0.95)
		flame.z_index = 0
		g.add_child(flame)
		g._fire_trap_fx.append({"kind": "lava_pool", "rect": rect, "flame": flame, "base_scale": Vector2(fscale, fscale), "cycle": 0.0})


func _build_fire_traps(map: Dictionary) -> void:
	# QA-145 (v4.1): Volcanic Cavern fire traps (map_data
	# "fire_traps"). QA-126 numbers — 10 HP per 1 s tick, ONLY
	# while HOT (2 s on / 2 s off per 4 s cycle), host-only damage
	# in _update_fire_traps. The flame IS the telegraph (visible =
	# HOT, hidden = safe); a dark scorch mark stays on the platform
	# so the trap spot still reads during the safe phase. Frames
	# are bottom-aligned canvases, so the sprite is anchored by
	# the rect bottom and never jumps as frames change.
	var traps: Array = map.get("fire_traps", [])
	for t in traps:
		var rect: Rect2 = t["rect"]
		var kind: String = str(t.get("kind", "fire_jet"))
		var base := Polygon2D.new()
		var bpts := PackedVector2Array()
		for i in 16:
			var a := TAU * float(i) / 16.0
			bpts.append(Vector2(cos(a) * rect.size.x * 0.5, sin(a) * 10.0))
		base.polygon = bpts
		base.color = Color(0.08, 0.05, 0.04, 0.65)
		base.position = Vector2(rect.get_center().x, rect.end.y - 4.0)
		base.z_index = 0
		g.add_child(base)
		# Ember rim around the scorch so the trap spot still reads
		# clearly during the safe phase (a flat dark ellipse alone
		# vanishes against the dark volcanic tiles).
		var rim := Line2D.new()
		var rpts := PackedVector2Array()
		for i in 17:
			var a2 := TAU * float(i) / 16.0
			rpts.append(Vector2(cos(a2) * rect.size.x * 0.5, sin(a2) * 10.0))
		rim.points = rpts
		rim.width = 3.0
		rim.default_color = Color(1.0, 0.45, 0.1, 0.8)
		rim.position = Vector2(rect.get_center().x, rect.end.y - 4.0)
		rim.z_index = 0
		g.add_child(rim)
		var flame := Sprite2D.new()
		var frames: Array[Texture2D] = GameAssets.FX_TEX_FLAME_JET
		var fscale := Vector2(0.7, 0.7)
		match kind:
			"fire_ring":
				frames = GameAssets.FX_TEX_FIRE_RING
				var s := rect.size.x / 254.0
				fscale = Vector2(s, s)
			"fire_tornado":
				frames = GameAssets.FX_TEX_FIRE_TORNADO
				var s2 := rect.size.x / 231.0
				fscale = Vector2(s2, s2)
		flame.texture = frames[0]
		flame.scale = fscale
		flame.position = Vector2(rect.get_center().x, rect.end.y - float(flame.texture.get_height()) * fscale.y * 0.5)
		flame.modulate = Color(1, 1, 1, 0.95)
		flame.z_index = 1
		g.add_child(flame)
		g._fire_trap_fx.append({"kind": kind, "rect": rect, "flame": flame, "base_scale": fscale, "cycle": 4.0})


func _update_fire_traps(delta: float) -> void:
	# QA-145 (v4.1): animate the Volcanic fire-trap flames + lava
	# pool flames (pure functions of _fire_trap_time, so every peer
	# sees the same telegraph) and deal the host-only QA-126 damage
	# (10 HP per 1 s tick, ONLY while HOT). Shield blocks it via
	# take_damage; 10 HP/tick is never a one-hit kill.
	if g._fire_trap_fx.is_empty():
		return
	if not g._countdown_active and not g.match_over:
		g._fire_trap_time += delta
	var t: float = g._fire_trap_time
	for entry in g._fire_trap_fx:
		var e: Dictionary = entry
		var flame: Sprite2D = e["flame"]
		if flame == null or not is_instance_valid(flame):
			continue
		var kind: String = str(e.get("kind", ""))
		if kind == "lava_pool":
			# Lava pools are always hot — the ground_fire frames
			# loop continuously. No damage here (_update_lava
			# owns the existing 20 HP/s lava rule).
			var lfi := int(t * 8.0) % GameAssets.FX_TEX_GROUND_FIRE.size()
			flame.texture = GameAssets.FX_TEX_GROUND_FIRE[lfi]
			continue
		var cycle := float(e.get("cycle", 4.0))
		var hot = fmod(t, cycle) < cycle * 0.5
		flame.visible = hot
		if hot:
			var fi := 0
			match kind:
				"fire_jet":
					# Growth sequence — ping-pong so the snap
					# back to the small frame never pops.
					var step := int(t * 8.0) % 16
					fi = step if step < 8 else 15 - step
					flame.texture = GameAssets.FX_TEX_FLAME_JET[fi]
				"fire_ring":
					fi = int(t * 8.0) % GameAssets.FX_TEX_FIRE_RING.size()
					flame.texture = GameAssets.FX_TEX_FIRE_RING[fi]
				"fire_tornado":
					fi = int(t * 8.0) % GameAssets.FX_TEX_FIRE_TORNADO.size()
					flame.texture = GameAssets.FX_TEX_FIRE_TORNADO[fi]
		if not hot:
			continue
		if not g.multiplayer.is_server() or g.match_over:
			continue
		var r: Rect2 = e["rect"]
		for child in g.players_node.get_children():
			if not child.alive:
				continue
			var box := Rect2(child.position - Vector2(20, 31), Vector2(40, 62))
			if not box.intersects(r):
				continue
			var pid := int(child.get_multiplayer_authority())
			var tick = float(g._fire_trap_tick.get(pid, 0.0)) - delta
			g._fire_trap_tick[pid] = tick
			if tick <= 0.0:
				g._fire_trap_tick[pid] = 1.0
				if child.get_multiplayer_authority() == g.multiplayer.get_unique_id():
					child.take_damage(10, 0)
				elif g.multiplayer.get_peers().has(child.get_multiplayer_authority()):
					child.rpc_id(child.get_multiplayer_authority(), "take_damage", 10, 0)


func _build_ambient_fx(map: Dictionary) -> void:
	# Per-theme ambient particles (snow, embers, dust, rain, sparks,
	# leaves). They sit BEHIND the players (z_index -2) and are faint
	# enough never to hide a player, a bullet or the HUD.
	var kind: String = str(map.get("fx", "none"))
	if kind == "none":
		return
	var p := CPUParticles2D.new()
	p.amount = 80
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = g.map_size * 0.5
	p.position = g.map_size * 0.5
	p.z_index = -2
	match kind:
		"snow":
			p.amount = 120
			p.lifetime = 6.0
			p.direction = Vector2(0.15, 1)
			p.spread = 15.0
			p.gravity = Vector2(0, 55)
			p.initial_velocity_min = 25.0
			p.initial_velocity_max = 55.0
			p.color = Color(0.92, 0.96, 1.0, 0.80)
			p.scale_amount_min = 2.0
			p.scale_amount_max = 5.0
		"embers":
			p.amount = 60
			p.lifetime = 3.0
			p.direction = Vector2(0, -1)
			p.spread = 40.0
			p.gravity = Vector2(0, -20)
			p.initial_velocity_min = 35.0
			p.initial_velocity_max = 80.0
			p.color = Color(1.0, 0.50, 0.10, 0.95)
			p.scale_amount_min = 1.5
			p.scale_amount_max = 3.5
		"dust":
			p.amount = 70
			p.lifetime = 7.0
			p.direction = Vector2(1, -0.1)
			p.spread = 25.0
			p.gravity = Vector2.ZERO
			p.initial_velocity_min = 8.0
			p.initial_velocity_max = 22.0
			p.color = Color(0.82, 0.76, 0.62, 0.28)
			p.scale_amount_min = 3.0
			p.scale_amount_max = 6.0
		"rain":
			p.amount = 160
			p.lifetime = 1.0
			p.direction = Vector2(0.08, 1)
			p.spread = 4.0
			p.gravity = Vector2(0, 320)
			p.initial_velocity_min = 420.0
			p.initial_velocity_max = 520.0
			p.color = Color(0.65, 0.78, 1.0, 0.40)
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.0
		"sparks":
			p.amount = 45
			p.lifetime = 1.8
			p.direction = Vector2(0, -1)
			p.spread = 50.0
			p.gravity = Vector2(0, 120)
			p.initial_velocity_min = 55.0
			p.initial_velocity_max = 110.0
			p.color = Color(1.0, 0.80, 0.25, 0.95)
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.5
		"leaves":
			p.amount = 55
			p.lifetime = 8.0
			p.direction = Vector2(0.4, 1)
			p.spread = 45.0
			p.gravity = Vector2(0, 20)
			p.initial_velocity_min = 15.0
			p.initial_velocity_max = 35.0
			p.color = Color(0.35, 0.68, 0.28, 0.75)
			p.scale_amount_min = 2.0
			p.scale_amount_max = 4.5
	g.add_child(p)


func _update_lava(delta: float) -> void:
	# Server-side only: standing in lava hurts (20 hp per second, no kill
	# credit). Spawn protection covers fresh spawns; pools are shallow and
	# flanked by safe platforms, so a player can always jetpack out.
	if not g.multiplayer.is_server() or g.match_over:
		return
	var pools: Array = g.MAPS[g.map_id].get("lava", [])
	if pools.is_empty():
		return
	for child in g.players_node.get_children():
		if not child.alive:
			continue
		var feet: Vector2 = child.position + Vector2(0, 24) # QA-071b: was 20, taller player (24 = 20 * 1.20)
		var in_lava := false
		for r in pools:
			var rect: Rect2 = r
			if rect.has_point(feet):
				in_lava = true
				break
		if not in_lava:
			continue
		var cd: float = float(g._lava_cd.get(child.peer_id, 0.0))
		cd -= delta
		if cd <= 0.0:
			g._lava_cd[child.peer_id] = 0.7 # was 0.5 — slightly longer tick interval (14 HP/s) since reference gravity makes players fall faster into lava
			# v2.4 BUG FIX: lava damage used to call take_damage()
			# directly on the server's copy of a remote player — the
			# owner's synchronizer then overwrote the health, so lava
			# only ever hurt the host. Route it to the victim's owning
			# peer like bullet damage.
			if child.get_multiplayer_authority() == g.multiplayer.get_unique_id():
				child.take_damage(10, 0)
			elif g.multiplayer.get_peers().has(child.get_multiplayer_authority()):
				child.rpc_id(child.get_multiplayer_authority(), "take_damage", 10, 0)
		else:
			g._lava_cd[child.peer_id] = cd


func _build_nodes() -> void:
	# The game root is PROCESS_MODE_ALWAYS (so Esc / HUD input works while
	# paused); these gameplay containers are explicitly pausable so the
	# match itself freezes on pause.
	g.players_node = Node2D.new()
	g.players_node.name = "Players"
	g.players_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	g.add_child(g.players_node)

	g.bullets_node = Node2D.new()
	g.bullets_node.name = "Bullets"
	g.bullets_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	g.bullets_node.add_to_group("bullets_container")
	g.add_child(g.bullets_node)

	g.pickups_node = Node2D.new()
	g.pickups_node.name = "Pickups"
	g.pickups_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	g.add_child(g.pickups_node)

	g.grenades_node = Node2D.new()
	g.grenades_node.name = "Grenades"
	g.grenades_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	g.add_child(g.grenades_node)

	g.fx_node = Node2D.new()
	g.fx_node.name = "FX"
	g.fx_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	g.add_child(g.fx_node)

	g.spawner = MultiplayerSpawner.new()
	g.spawner.spawn_path = NodePath("../Players")
	g.spawner.spawn_function = g.game_spawn._spawn_player_node
	g.add_child(g.spawner)

