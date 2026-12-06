class_name LayoutTest
extends RefCounted


# Controller-layout acceptance test (--layout-test). Covers the
# controller-layout presets (Default / Left-handed / Compact) added
# for the settings option: changing the layout moves the sticks and
# the action buttons, the choice persists in settings.cfg, and an
# invalid layout falls back to Default. This is the ONLY test that
# changes GameData.controller_layout — the other suites only assert
# the fixed Default layout (features_test FIRE-LAYOUT, fire_test
# LAYOUT-1280 / LAYOUT-1920) or persist the other settings
# (features_test SETTINGS, which does not touch controller_layout).


var g # the owner (game.gd)

var _layout_test: bool = false
var _lt_steps: Array = []
var _lt_step: int = 0
var _lt_in_step: bool = false
var _lt_timer: float = 0.0
var _lt_passed: int = 0
var _lt_failed: int = 0
var _lt_done: bool = false
var _lt_saved_layout: int = 0


func _init(owner) -> void:
	g = owner


func _update_layouttest(delta: float) -> void:
	if _lt_done:
		return
	var lp = g._get_local_player()
	if lp == null:
		_lt_timer += delta
		if _lt_timer > 5.0:
			_lt_done = true
			print("LAYOUTTEST DONE: 0/0 passed — no local player spawned")
			g.get_tree().quit()
		return
	if _lt_steps.is_empty():
		_layouttest_build_steps()
		_lt_step = 0
		_lt_in_step = false
		_lt_timer = 0.0
	if _lt_step >= _lt_steps.size():
		_lt_done = true
		print("LAYOUTTEST DONE: %d/%d passed" % [_lt_passed, _lt_passed + _lt_failed])
		g.get_tree().quit()
		return
	var step: Dictionary = _lt_steps[_lt_step]
	if not _lt_in_step:
		(step["setup"] as Callable).call()
		_lt_in_step = true
		_lt_timer = float(step["wait"])
	_lt_timer -= delta
	if _lt_timer <= 0.0:
		var result: Array = (step["check"] as Callable).call()
		var ok: bool = bool(result[0])
		if ok:
			_lt_passed += 1
		else:
			_lt_failed += 1
		print("LAYOUTTEST %s: %s — %s" % [String(step["name"]), "PASS" if ok else "FAIL", String(result[1])])
		_lt_step += 1
		_lt_in_step = false
		_lt_timer = 0.0


func _layouttest_build_steps() -> void:
	_lt_steps = [
		{"name": "DEFAULT-POSITIONS", "wait": 0.3, "setup": _lt_s_default, "check": _lt_c_default},
		{"name": "LEFT-HANDED-MOVES", "wait": 0.3, "setup": _lt_s_left_handed, "check": _lt_c_left_handed},
		{"name": "LEFT-HANDED-ROUTING", "wait": 0.3, "setup": _lt_s_left_routing, "check": _lt_c_left_routing},
		{"name": "COMPACT-MOVES", "wait": 0.3, "setup": _lt_s_compact, "check": _lt_c_compact},
		{"name": "NO-OVERLAP-ALL-LAYOUTS", "wait": 0.3, "setup": _lt_s_noop, "check": _lt_c_no_overlap_all},
		{"name": "PERSISTS", "wait": 0.3, "setup": _lt_s_persists, "check": _lt_c_persists},
		{"name": "INVALID-FALLS-BACK", "wait": 0.3, "setup": _lt_s_invalid, "check": _lt_c_invalid},
		{"name": "RESTORE-DEFAULT", "wait": 0.3, "setup": _lt_s_restore, "check": _lt_c_default},
	]


# The six controls the layout table positions, in table order.
func _lt_controls() -> Dictionary:
	return {
		"move": g.move_stick, "aim": g.aim_stick,
		"grenade": g.grenade_button, "switch": g.switch_button,
		"reload": g.reload_button, "ping": g.ping_button,
	}


# True when every control sits exactly where the given layout's table
# says it should (anchor preset + offset + size). The table values are
# what apply_controller_layout() writes, so this is independent of the
# window size / stretch.
func _lt_layout_matches(layout: int) -> Array:
	var table: Dictionary = HudBuilder.CONTROLLER_LAYOUTS.get(layout, {})
	var ctrls: Dictionary = _lt_controls()
	for key in table.keys():
		var spec: Array = table[key]
		var c: Control = ctrls.get(key)
		if c == null:
			return [false, "%s control is null" % key]
		# Anchor preset: Control has no get_anchors_preset() here, so
		# compare the four anchor values (BOTTOM_LEFT = 0,1,0,1;
		# BOTTOM_RIGHT = 1,1,1,1 — the only presets the table uses).
		var want_anchors := Vector4(0, 1, 0, 1) if int(spec[0]) == Control.PRESET_BOTTOM_LEFT else Vector4(1, 1, 1, 1)
		var got_anchors := Vector4(c.anchor_left, c.anchor_top, c.anchor_right, c.anchor_bottom)
		if got_anchors != want_anchors:
			return [false, "%s anchors %s (want %s)" % [key, got_anchors, want_anchors]]
		# Control.position is the ABSOLUTE position (anchor-resolved),
		# so the expected position is the table offset resolved
		# against the current viewport size.
		var vp = g.get_viewport().get_visible_rect().size
		var spec_pos: Vector2 = spec[1]
		var want_pos := Vector2(spec_pos.x, vp.y + spec_pos.y) if int(spec[0]) == Control.PRESET_BOTTOM_LEFT else Vector2(vp.x + spec_pos.x, vp.y + spec_pos.y)
		if c.position != want_pos:
			return [false, "%s position %s (want %s)" % [key, c.position, want_pos]]
		if c.size != spec[2]:
			return [false, "%s size %s (want %s)" % [key, c.size, spec[2]]]
	return [true, "all 6 controls match the %s table" % GameData.LAYOUT_NAMES[layout]]


func _lt_s_noop() -> void:
	pass


func _lt_s_default() -> void:
	_lt_saved_layout = GameData.controller_layout
	GameData.controller_layout = GameData.LAYOUT_DEFAULT
	g.apply_controller_layout()


func _lt_c_default() -> Array:
	return _lt_layout_matches(GameData.LAYOUT_DEFAULT)


func _lt_s_left_handed() -> void:
	GameData.controller_layout = GameData.LAYOUT_LEFT_HANDED
	g.apply_controller_layout()


func _lt_c_left_handed() -> Array:
	var res: Array = _lt_layout_matches(GameData.LAYOUT_LEFT_HANDED)
	if not bool(res[0]):
		return res
	# The mirror must actually swap sides: move stick on the right
	# half, aim stick on the left half.
	var vp_x: float = g.get_viewport().get_visible_rect().size.x
	var move_right: bool = g.move_stick.get_global_rect().get_center().x > vp_x * 0.5
	var aim_left: bool = g.aim_stick.get_global_rect().get_center().x < vp_x * 0.5
	var ok: bool = move_right and aim_left
	return [ok, "move on right=%s aim on left=%s (%s)" % [move_right, aim_left, String(res[1])]]


func _lt_s_left_routing() -> void:
	GameData.controller_layout = GameData.LAYOUT_LEFT_HANDED
	g.apply_controller_layout()
	# Press the left half (where the aim stick now sits) and the right
	# half (where the move stick now sits), at the sticks' centres.
	g._on_touch_press(930, g.aim_stick.get_global_rect().get_center())
	g._on_touch_press(931, g.move_stick.get_global_rect().get_center())
	g._update_touch_state()


func _lt_c_left_routing() -> Array:
	var aim_ok: bool = g.aim_stick.is_active()
	var move_ok: bool = g.move_stick.is_active()
	g._on_touch_release(930)
	g._on_touch_release(931)
	g._update_touch_state()
	var ok: bool = aim_ok and move_ok
	return [ok, "left-half press -> aim=%s, right-half press -> move=%s (halves swapped)" % [aim_ok, move_ok]]


func _lt_s_compact() -> void:
	GameData.controller_layout = GameData.LAYOUT_COMPACT
	g.apply_controller_layout()


func _lt_c_compact() -> Array:
	var res: Array = _lt_layout_matches(GameData.LAYOUT_COMPACT)
	if not bool(res[0]):
		return res
	# Compact pulls both sticks inward from the Default corners.
	# Positions are absolute (anchor-resolved), so the Default aim
	# x is the viewport width plus its (negative) table offset.
	var vp_x: float = g.get_viewport().get_visible_rect().size.x
	var def_table: Dictionary = HudBuilder.CONTROLLER_LAYOUTS[GameData.LAYOUT_DEFAULT]
	var def_move_x: float = (def_table["move"] as Array)[1].x
	var def_aim_x: float = vp_x + (def_table["aim"] as Array)[1].x
	var move_in: bool = g.move_stick.position.x > def_move_x
	var aim_in: bool = g.aim_stick.position.x < def_aim_x
	var ok: bool = move_in and aim_in
	return [ok, "move pulled in=%s aim pulled in=%s (%s)" % [move_in, aim_in, String(res[1])]]


func _lt_c_no_overlap_all() -> Array:
	# Every layout must keep all HUD controls inside the viewport
	# with no two overlapping (same rule as fire_test LAYOUT-1280,
	# extended here to the Left-handed and Compact presets and to
	# the ping button).
	var ctrls: Array = [g.move_stick, g.aim_stick, g.grenade_button, g.switch_button, g.reload_button, g.ping_button, g.pause_button, g.score_button]
	var vp = g.get_viewport().get_visible_rect().size
	for layout in GameData.LAYOUT_NAMES.size():
		GameData.controller_layout = layout
		g.apply_controller_layout()
		for i in ctrls.size():
			var r1: Rect2 = (ctrls[i] as Control).get_global_rect()
			if not Rect2(Vector2.ZERO, vp).encloses(r1):
				return [false, "%s: %s rect %s outside viewport %s" % [GameData.LAYOUT_NAMES[layout], (ctrls[i] as Control).name, r1, vp]]
			for j in range(i + 1, ctrls.size()):
				var r2: Rect2 = (ctrls[j] as Control).get_global_rect()
				if r1.intersects(r2):
					return [false, "%s: %s overlaps %s (%s vs %s)" % [GameData.LAYOUT_NAMES[layout], (ctrls[i] as Control).name, (ctrls[j] as Control).name, r1, r2]]
	return [true, "8 controls, no overlaps, all inside viewport in all 3 layouts"]


func _lt_s_persists() -> void:
	_lt_saved_layout = GameData.controller_layout
	GameData.controller_layout = GameData.LAYOUT_LEFT_HANDED
	GameData.save_settings()


func _lt_c_persists() -> Array:
	# Wipe the value in memory, reload from disk, compare — then
	# restore the layout the test started with (same pattern as the
	# features_test SETTINGS check, but for controller_layout).
	GameData.controller_layout = GameData.LAYOUT_DEFAULT
	GameData.load_settings()
	var reloaded: int = GameData.controller_layout
	var ok: bool = reloaded == GameData.LAYOUT_LEFT_HANDED
	GameData.controller_layout = _lt_saved_layout
	GameData.save_settings()
	g.apply_controller_layout()
	return [ok, "layout after save+reload=%d (want %d Left-handed); restored %d" % [reloaded, GameData.LAYOUT_LEFT_HANDED, _lt_saved_layout]]


func _lt_s_invalid() -> void:
	GameData.controller_layout = 99
	g.apply_controller_layout()


func _lt_c_invalid() -> Array:
	# Out-of-range values (and -1) must normalise to Default, and
	# applying an invalid layout must leave the HUD on Default.
	var n99: int = GameData.normalize_controller_layout(99)
	var nneg: int = GameData.normalize_controller_layout(-1)
	var n2: int = GameData.normalize_controller_layout(2)
	var res: Array = _lt_layout_matches(GameData.LAYOUT_DEFAULT)
	var ok: bool = n99 == GameData.LAYOUT_DEFAULT and nneg == GameData.LAYOUT_DEFAULT and n2 == GameData.LAYOUT_COMPACT and bool(res[0])
	return [ok, "normalize(99)=%d normalize(-1)=%d normalize(2)=%d; HUD on Default=%s" % [n99, nneg, n2, bool(res[0])]]


func _lt_s_restore() -> void:
	GameData.controller_layout = GameData.LAYOUT_DEFAULT
	g.apply_controller_layout()
