class_name HudBuilder
extends RefCounted


# QA-139 (v3.15): extracted from game.gd. This module owns no
# state of its own: every field it reads or writes lives on the
# game node and is reached through `g` (dependency injection).
# game.gd keeps a thin delegating wrapper for each function the
# rest of the game calls, so no call site had to change.


var g # the game node (game.gd)


func _init(game) -> void:
	g = game


# QA-145 (Worker F): UI-frames art cut from the user's UI frames
# sheet (assets/user_assets_v3/ui_frames/). Preloaded here, NOT in
# game.gd (do-not-touch for this worker). hud_screens.gd and the
# feed / power-up chips reach them via g.hud_builder.
const TEX_UI_BAR_HEALTH_FRAME: Texture2D = preload("res://assets/user_assets_v3/ui_frames/bar_health_frame.png")
const TEX_UI_BAR_HEALTH_FILL: Texture2D = preload("res://assets/user_assets_v3/ui_frames/bar_health_fill.png")
const TEX_UI_BAR_ENERGY_FRAME: Texture2D = preload("res://assets/user_assets_v3/ui_frames/bar_energy_frame.png")
const TEX_UI_BAR_ENERGY_FILL: Texture2D = preload("res://assets/user_assets_v3/ui_frames/bar_energy_fill.png")
const TEX_UI_PANEL_MESSAGE_MED: Texture2D = preload("res://assets/user_assets_v3/ui_frames/panel_message_med.png")
const TEX_UI_BUTTON_PILL_BLUE: Texture2D = preload("res://assets/user_assets_v3/ui_frames/button_pill_blue.png")
const TEX_UI_DIVIDER_THIN: Texture2D = preload("res://assets/user_assets_v3/ui_frames/divider_thin.png")
const TEX_UI_PANEL_LARGE_BLUE: Texture2D = preload("res://assets/ui_polish/panel_large_blue.svg")
const TEX_UI_PANEL_BIG_RED: Texture2D = preload("res://assets/user_assets_v3/ui_frames/panel_big_red.png")
const TEX_UI_EMBLEM: Texture2D = preload("res://assets/user_assets_v3/ui_frames/emblem_winged_shield.png")
const TEX_UI_BAR_BLUE_MED: Texture2D = preload("res://assets/user_assets_v3/ui_frames/bar_blue_med.png")
# QA-145: strip_red.png turned out to be the BLUE strip (phase 1
# misread the sheet — the first left strip is blue, the red ones
# are the 2nd/3rd), so the warning chip uses bar_red_med instead
# (the PLAN's own fallback for this chip).
const TEX_UI_BAR_RED_MED: Texture2D = preload("res://assets/user_assets_v3/ui_frames/bar_red_med.png")
# HUD rework (2026-12-06): top-right icons cropped from the user's
# gameplay mockup + weapon frames from the user's frames sheet.
const TEX_HUD_BTN_STATS: Texture2D = preload("res://assets/ui/hud/hud_btn_stats.png")
const TEX_HUD_BTN_PAUSE: Texture2D = preload("res://assets/ui/hud/hud_btn_pause.png")
const TEX_HUD_WEAPON_PANEL: Texture2D = preload("res://assets/ui/hud/hud_weapon_panel.png")

# HUD layout constants for consistent positioning
const HUD_BARS_PANEL_WIDTH := 288.0  # Width for HP/Jetpack panel
const HUD_BAR_HEIGHT := 34.0  # Individual bar height
const HUD_BAR_WIDTH := 220.0  # Individual bar width
const HUD_BARS_SEPARATION := 6.0  # Vertical spacing between bars
const HUD_TOP_MARGIN := 8.0  # Top margin for panels
const HUD_LEFT_MARGIN := 12.0  # Left margin


# QA-145: one 9-slice StyleBoxTexture from a UI-frames PNG, with
# the given content margins. The texture margins keep the frame's
# corners/borders intact while the box stretches to its rect.
func _ui_frame_stylebox(tex: Texture2D, tex_margin: int, cm_left: int, cm_right: int, cm_top: int, cm_bottom: int) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = tex_margin
	sb.texture_margin_right = tex_margin
	sb.texture_margin_top = tex_margin
	sb.texture_margin_bottom = tex_margin
	sb.content_margin_left = cm_left
	sb.content_margin_right = cm_right
	sb.content_margin_top = cm_top
	sb.content_margin_bottom = cm_bottom
	return sb


# v2.5: dark outline for HUD text so it stays readable over bright
# map skies (bright day ones as well as dark ones).
func _outline_label(l: Label) -> void:
	# v3.2 NEON ARENA: HUD numbers in Rajdhani Bold ice, with a dark
	# outline so they stay readable over bright and dark maps alike.
	l.add_theme_font_override("font", g.FONT_BODY_BOLD)
	l.add_theme_color_override("font_color", g.UI_FONT)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)


# HUD rework (2026-12-06): an icon button whose art IS the button —
# the cropped texture (own border, own icon) fills the whole rect,
# so every stylebox is empty and there is no extra frame or fill.
# Same type as every other HUD button (Button), so the existing
# score/pause variables and touch routing keep working.
func _hud_art_button(tex: Texture2D) -> Button:
	var b := Button.new()
	b.text = ""
	b.icon = tex
	b.expand_icon = true
	b.focus_mode = Control.FOCUS_NONE
	for kind in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


# HUD rework (2026-12-06): a fully transparent tap zone (the
# weapon panel's baked arrows) — no text, no icon, no visuals.
func _hud_flat_button() -> Button:
	var b := Button.new()
	b.text = ""
	b.focus_mode = Control.FOCUS_NONE
	for kind in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _build_hud() -> void:
	g.hud = CanvasLayer.new()
	g.hud.name = "HUD"
	g.hud.layer = 10
	g.hud.process_mode = Node.PROCESS_MODE_ALWAYS
	g.add_child(g.hud)
	g.game_hud.install_damage_indicator(g.hud)

	# QA-057: the top bar is three anchored sections, not one HBox —
	# the right side is a real panel (its content is ~230 px tall,
	# far taller than a 52 px bar), and the timer must stay centred
	# on the screen, not centred in the space left over by the sides.
	# QA-122 (v3.11): health + jetpack bars redesigned — one clean
	# dark panel behind both bars (same gohud pill style as the
	# top-right), thicker bars, bigger numbers, so they read at a
	# glance and never fight the message area.
	var bars_panel := PanelContainer.new()
	bars_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bars_panel.offset_left = HUD_LEFT_MARGIN
	bars_panel.offset_right = HUD_LEFT_MARGIN + HUD_BARS_PANEL_WIDTH
	bars_panel.offset_top = HUD_TOP_MARGIN
	bars_panel.offset_bottom = HUD_TOP_MARGIN + (HUD_BAR_HEIGHT * 2) + HUD_BARS_SEPARATION + 20  # 20 for padding
	bars_panel.theme = GoUi.theme()
	# QA-145 (Worker F): the bars backing panel wears the UI-frames
	# message panel now (same rect, same content margins as before).
	bars_panel.add_theme_stylebox_override("panel", _ui_frame_stylebox(TEX_UI_PANEL_MESSAGE_MED, 24, 10, 10, 8, 8))
	g.hud.add_child(bars_panel)

	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left.offset_left = HUD_LEFT_MARGIN + 10
	left.offset_top = HUD_TOP_MARGIN + 8
	left.offset_right = HUD_LEFT_MARGIN + HUD_BARS_PANEL_WIDTH - 10
	left.offset_bottom = HUD_TOP_MARGIN + (HUD_BAR_HEIGHT * 2) + HUD_BARS_SEPARATION + 12
	left.add_theme_constant_override("separation", HUD_BARS_SEPARATION)
	g.hud.add_child(left)

	# v3.2: health and jetpack fuel as gohud GoBars — the bar shows
	# its own label + number (readout VALUE, set explicitly so the
	# demo's "1 / 1" fraction can never appear), and the value is
	# set instantly (ease_seconds 0) so hits read at a glance.
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	left.add_child(hp_row)

	# QA-137 (v3.14): health and jetpack bars are the user's HUD kit
	# art now (HudBar: kit frame + kit fill clipped to the value).
	# The kit bar is 628x97 (aspect 6.5), so at 220 px wide it is
	# 34 px tall; the panel grows to fit (was 72 px for the 26/18
	# px gohud bars). Label + number ride centred on the bar.
	# QA-145 (Worker F): the bars wear the UI-frames art now
	# (health frame + red fill, energy frame + yellow fill), same
	# 220x34 size and positions. Fill tracks measured from the new
	# art: health x 19.9%..89.9%, y 29.1%..78.2%; energy
	# x 18.9%..90.1%, y 25.0%..75.0%.
	g.hp_bar = HudBar.new()
	g.hp_bar.setup(TEX_UI_BAR_HEALTH_FRAME, TEX_UI_BAR_HEALTH_FILL, Vector4(0.199, 0.291, 0.899, 0.782))
	g.hp_bar.label_text = "HP"
	g.hp_bar.custom_minimum_size = Vector2(HUD_BAR_WIDTH, HUD_BAR_HEIGHT)
	g.hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.hp_bar.set_values(100, 100, false)
	hp_row.add_child(g.hp_bar)

	var fuel_row := HBoxContainer.new()
	fuel_row.add_theme_constant_override("separation", 8)
	left.add_child(fuel_row)

	g.fuel_bar = HudBar.new()
	g.fuel_bar.setup(TEX_UI_BAR_ENERGY_FRAME, TEX_UI_BAR_ENERGY_FILL, Vector4(0.189, 0.25, 0.901, 0.75))
	g.fuel_bar.label_text = "JETPACK"
	g.fuel_bar.custom_minimum_size = Vector2(HUD_BAR_WIDTH, HUD_BAR_HEIGHT)
	g.fuel_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.fuel_bar.set_values(PhysicsConfig.FUEL_MAX, PhysicsConfig.FUEL_MAX, false) # QA-132: full 405 tank
	fuel_row.add_child(g.fuel_bar)

	var mid := VBoxContainer.new()
	mid.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mid.offset_left = -200
	mid.offset_right = 200
	mid.offset_top = 12
	mid.offset_bottom = 120
	mid.add_theme_constant_override("separation", 4)  # Add consistent separation
	g.hud.add_child(mid)
	
	g.timer_label = Label.new()
	g.timer_label.text = "5:00"
	g.timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.timer_label.add_theme_font_size_override("font_size", 34)  # Slightly larger for better readability
	_outline_label(g.timer_label)
	mid.add_child(g.timer_label)
	
	g.score_label = Label.new()
	g.score_label.text = ""
	g.score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.score_label.add_theme_font_size_override("font_size", 22)  # Increased from 20
	_outline_label(g.score_label)
	mid.add_child(g.score_label)
	
	# QA-079: slim K/D line, always visible under the score — the
	# v3.6 compact corner hid kills/deaths behind SCORE, so a
	# player could not glance at them mid-fight. One short line,
	# centred, no panel, no extra footprint.
	g._kd_label = Label.new()
	g._kd_label.text = "K 0 • D 0"
	g._kd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._kd_label.add_theme_font_size_override("font_size", 18)
	_outline_label(g._kd_label)
	mid.add_child(g._kd_label)
	# Phase 5 — visible centre-weapon timer (pinned Sniper/Rocket).
	g._centre_label = Label.new()
	g._centre_label.text = ""
	g._centre_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._centre_label.add_theme_font_size_override("font_size", 16)
	_outline_label(g._centre_label)
	mid.add_child(g._centre_label)
	# QA-112 (v3.9): CTF flag status lines (Skyfall only — hidden
	# on every other map/mode). "⚑ RED: home / carried / dropped".
	for team in [0, 1]:
		var fl := Label.new()
		fl.text = ""
		fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		fl.add_theme_font_size_override("font_size", 16)
		fl.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25) if team == 0 else Color(0.25, 0.55, 0.95))
		_outline_label(fl)
		fl.visible = false
		mid.add_child(fl)
		g._ctf_flag_labels.append(fl)
	# QA-119 (v3.11): power-up slots live in the TOP-RIGHT panel
	# (built below, under the ammo chip) — not in the centre-top
	# mid column any more. Tap a filled slot to activate it; the
	# active boost + time left shows under the row.
	# QA-114 (v3.9): comeback + random-event lines (Skyfall CTF).
	# Both teams see the same lines, so the catch-up help is never
	# a hidden buff and an event is never a surprise.
	g._sf_comeback_label = Label.new()
	g._sf_comeback_label.text = ""
	g._sf_comeback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._sf_comeback_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	g._sf_comeback_label.add_theme_font_size_override("font_size", 16)
	g._sf_comeback_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	_outline_label(g._sf_comeback_label)
	g._sf_comeback_label.visible = false
	mid.add_child(g._sf_comeback_label)
	g._sf_event_label = Label.new()
	g._sf_event_label.text = ""
	g._sf_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._sf_event_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	g._sf_event_label.add_theme_font_size_override("font_size", 16)
	g._sf_event_label.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	_outline_label(g._sf_event_label)
	g._sf_event_label.visible = false
	mid.add_child(g._sf_event_label)

	# HUD rework (2026-12-06): the top-right corner is the user's
	# mockup icons now — stats (chart), pause (II) — two standalone
	# buttons, no shared pill backing. (The green + was removed:
	# it had no action in the game.) Stats opens the scoreboard
	# and pause opens the pause menu, exactly as the old SCORE/pause
	# buttons did (same handlers, same variables, so
	# is_hud_control_pos and the layout tests need no changes).
	# Both are 59 px tall at y12, right edge 12 px from the screen
	# edge, 8 px apart.
	g.score_button = _hud_art_button(TEX_HUD_BTN_STATS)
	g.score_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	g.score_button.offset_left = -138
	g.score_button.offset_right = -80
	g.score_button.offset_top = 12
	g.score_button.offset_bottom = 71
	g.score_button.tooltip_text = "Scoreboard"
	g.score_button.pressed.connect(g._on_score_pressed)
	g.hud.add_child(g.score_button)

	g.pause_button = _hud_art_button(TEX_HUD_BTN_PAUSE)
	g.pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	g.pause_button.offset_left = -72
	g.pause_button.offset_right = -12
	g.pause_button.offset_top = 12
	g.pause_button.offset_bottom = 71
	g.pause_button.tooltip_text = "Pause"
	g.pause_button.pressed.connect(g._toggle_pause)
	g.hud.add_child(g.pause_button)

	# HUD rework (2026-12-06): the slim ammo line is the user's
	# frames-sheet long panel now (400x74, same right edge as the
	# icons above it): the current weapon's art + live ammo + the
	# grenade count. The panel IS the switcher now — it is a flat
	# Button, so a tap anywhere on it cycles to the next weapon
	# (same select_next path as the old arrow). The frame's baked
	# left/right arrows are decoration only, and the three slot
	# frames below it were removed. Same live values as the old
	# ammo line (icon, mag/reserve, grenade count, reload state).
	# The row's children all ignore mouse input so the tap always
	# reaches the panel Button itself.
	var wpanel := _hud_flat_button()
	wpanel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	wpanel.offset_left = -412
	wpanel.offset_right = -12
	wpanel.offset_top = 79
	wpanel.offset_bottom = 153
	wpanel.tooltip_text = "Tap to switch weapon"
	wpanel.pressed.connect(g._on_weapon_next_pressed)
	g.hud.add_child(wpanel)
	g._hud_weapon_panel = wpanel
	var wbg := TextureRect.new()
	wbg.texture = TEX_HUD_WEAPON_PANEL
	wbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	wbg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wbg.stretch_mode = TextureRect.STRETCH_SCALE
	wbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wpanel.add_child(wbg)
	var wrow := HBoxContainer.new()
	wrow.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Fix (2026-12-06): the row used to span the panel's full rect,
	# so the EXPAND_FILL weapon icon pushed the ammo label and the
	# grenade count right up to the panel's outer edge — under the
	# baked right arrow the grenade count spilled half outside the
	# frame ("7 / 90" + grenade "2"). The row now insets 48 px on
	# each side, clearing the baked 44 px arrows, so all content
	# lives inside the frame's visible interior (916..1220 @1280).
	wrow.offset_left = 48
	wrow.offset_right = -48
	wrow.offset_top = 8  # Vertical centering for better alignment
	wrow.offset_bottom = -8
	wrow.add_theme_constant_override("separation", 8)  # Increased from 4 for better spacing
	wrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wpanel.add_child(wrow)

	# QA-119 (v3.11) + QA-130: power-up slots — TOP-RIGHT, a bit
	# down from the top edge (below the ammo chip, y114), so they
	# clear the SCORE/pause pill, the ammo chip, the message area,
	# the health/jetpack bars and the height bar at both
	# resolutions. Same gohud pill style as the top-right pill:
	# dark navy, rounded, translucent. 3 plain 56 px buttons —
	# empty shows the numbered slot background, filled shows the
	# power-up icon; tap to activate. The active boost + time left
	# shows under the row.
	g._sf_slot_panel = PanelContainer.new()
	g._sf_slot_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	g._sf_slot_panel.offset_left = -252
	g._sf_slot_panel.offset_right = -12
	# HUD rework (2026-12-06): enlarged to fit the powerups
	# (was 212x92, now 240x100). Icons are 64 px so the 64 px
	# power-up art draws 1:1; the row is 208 px wide (3x64 + 2x8
	# gaps) inside a 224 px content width, so the icons sit 16 px
	# from the frame's left/right edges; vertically the row +
	# label block is centred, so the icons sit ~16-18 px from the
	# top/bottom edges. Moved UP 2026-12-06 (was y286-386): the
	# panel now sits in the band between the weapon panel (bottom
	# y153) and the message label — the message label moved down
	# 36 px (y230->266) to make room, so the panel fits at y158
	# with 5 px clear above and 8 px clear below, icons still
	# 64 px. Same behaviour otherwise — only the position changed.
	g._sf_slot_panel.offset_top = 158
	g._sf_slot_panel.offset_bottom = 258
	g._sf_slot_panel.theme = GoUi.theme()
	# QA-145 (Worker F): the slot panel wears the UI-frames message
	# panel now (same rect, same content margins; the 56 px slot
	# buttons inside are unchanged).
	g._sf_slot_panel.add_theme_stylebox_override("panel", _ui_frame_stylebox(TEX_UI_PANEL_MESSAGE_MED, 24, 10, 10, 8, 8))
	g._sf_slot_panel.visible = false
	g.hud.add_child(g._sf_slot_panel)
	var slot_box := VBoxContainer.new()
	slot_box.alignment = BoxContainer.ALIGNMENT_CENTER
	slot_box.add_theme_constant_override("separation", 6)  # Increased from 4 for better spacing
	g._sf_slot_panel.add_child(slot_box)
	var slot_row := HBoxContainer.new()
	slot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slot_row.add_theme_constant_override("separation", 10)  # Increased from 8 for better icon spacing
	slot_box.add_child(slot_row)
	g._sf_slot_row = slot_row
	for i in 3:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(64, 64)
		btn.expand_icon = true
		btn.icon = GameAssets.SF_TEX_SLOT[i]
		_style_hud_button(btn)
		btn.pressed.connect(g._on_slot_pressed.bind(i))
		slot_row.add_child(btn)
		g._sf_slot_buttons.append(btn)
	g._sf_active_boost_label = Label.new()
	g._sf_active_boost_label.text = ""
	g._sf_active_boost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._sf_active_boost_label.add_theme_font_size_override("font_size", 16)
	g._sf_active_boost_label.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0))
	_outline_label(g._sf_active_boost_label)
	g._sf_active_boost_label.visible = false
	slot_box.add_child(g._sf_active_boost_label)

	# Kills / Deaths / Players are HIDDEN behind SCORE in v3.6 —
	# the labels stay alive (_update_hud still writes them every
	# frame, and the scoreboard reads the same player data) but
	# their container is invisible, so nothing draws on screen.
	var hidden_stats := VBoxContainer.new()
	hidden_stats.visible = false
	g.hud.add_child(hidden_stats)

	g.kills_label = Label.new()
	g.kills_label.text = "Kills: 0"
	g.kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	g.kills_label.add_theme_font_size_override("font_size", 24)
	_outline_label(g.kills_label)
	hidden_stats.add_child(g.kills_label)

	g.deaths_label = Label.new()
	g.deaths_label.text = "Deaths: 0"
	g.deaths_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	g.deaths_label.add_theme_font_size_override("font_size", 18)
	_outline_label(g.deaths_label)
	hidden_stats.add_child(g.deaths_label)

	g.players_label = Label.new()
	g.players_label.text = "Players: 1/%d" % g.max_players # v3.4: room max, not the 12-player cap — the HUD must agree with the lobby ("1/4" in a 4-player room, "2/8" in the default 8-player room)
	g.players_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	g.players_label.add_theme_font_size_override("font_size", 20)
	_outline_label(g.players_label)
	hidden_stats.add_child(g.players_label)

	# HUD rework (2026-12-06): the same live readouts now live
	# inside the weapon panel's row: weapon icon, mag/reserve,
	# grenade glyph + count. Same variables, same update code.
	# The icon is EXPAND_FILL with a 100 px minimum: it absorbs
	# the row's slack, so the ammo label and grenade count keep
	# their places even when the ammo label grows during reload
	# ("Reloading 47%" is wider than "35 / 90" — the icon shrinks
	# instead of pushing the grenade count off the panel). The
	# row's 48 px side margins (see above) are what actually keep
	# the grenade count inside the frame; the icon minimum only
	# bounds how small the icon itself gets. The labels ignore
	# mouse input so a tap anywhere on the row reaches the panel
	# Button and switches weapon.
	g.weapon_icon = TextureRect.new()
	g.weapon_icon.custom_minimum_size = Vector2(100, 56)
	g.weapon_icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g.weapon_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	g.weapon_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.weapon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrow.add_child(g.weapon_icon)
	
	g.weapon_label = Label.new()
	g.weapon_label.text = "35 / 90"
	g.weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	g.weapon_label.add_theme_font_size_override("font_size", 20)  # Increased from 18 for better readability
	g.weapon_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.weapon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.weapon_label.custom_minimum_size = Vector2(72, 0)  # Fixed width to prevent jumping during reload
	_outline_label(g.weapon_label)
	wrow.add_child(g.weapon_label)

	g._hud_grenade_icon = TextureRect.new()
	g._hud_grenade_icon.texture = g.HUD_TEX_BTN_GRENADE
	g._hud_grenade_icon.custom_minimum_size = Vector2(22, 22)  # Slightly larger for better visibility
	g._hud_grenade_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g._hud_grenade_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	g._hud_grenade_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g._hud_grenade_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrow.add_child(g._hud_grenade_icon)

	g.grenade_label = Label.new()
	g.grenade_label.text = "2"
	g.grenade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	g.grenade_label.add_theme_font_size_override("font_size", 18)  # Increased from 16
	g.grenade_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.grenade_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.grenade_label.custom_minimum_size = Vector2(20, 0)  # Fixed width for single-digit consistency
	_outline_label(g.grenade_label)
	wrow.add_child(g.grenade_label)

	# Phase 4: FPS counter (settings toggle, off by default) —
	# v3.6: it sits under the ammo line, not inside a panel, and
	# _update_hud still turns it on/off from GameData.show_fps.
	g.fps_label = Label.new()
	g.fps_label.text = "FPS: --"
	g.fps_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g.fps_label.offset_left = 16
	g.fps_label.offset_right = 296
	g.fps_label.offset_top = 98
	g.fps_label.offset_bottom = 118 # tightened from 122 to keep it within the bars panel area
	g.fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	g.fps_label.add_theme_font_size_override("font_size", 16)
	_outline_label(g.fps_label)
	g.fps_label.visible = GameData.show_fps
	g.hud.add_child(g.fps_label)

	# QA-073: dev-only network-stats panel (spec §7). Hidden by
	# default — _update_net_stats fills it 4x/s only while visible,
	# and nothing in normal play ever turns it on. Top-left under
	# the kill feed (y 208), small text, no panel, no touch target.
	g._net_stats_label = Label.new()
	g._net_stats_label.text = "NET (dev)"
	g._net_stats_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g._net_stats_label.position = Vector2(16, 220) # was 208 — shifted down to clear the kill feed chips
	g._net_stats_label.size = Vector2(460, 120)
	g._net_stats_label.add_theme_font_size_override("font_size", 14)
	_outline_label(g._net_stats_label)
	g._net_stats_label.visible = g._net_stats_visible
	g.hud.add_child(g._net_stats_label)

	# HUD rework (2026-12-06): the centre message box frame was
	# removed — the message label below is plain text now, with no
	# backing panel behind it. Only the frame went; the label and
	# everything that writes to it are unchanged.
	g.message_label = Label.new()
	g.message_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	# Skyfall's CTF status can show two flags plus comeback and event
	# rows; keep the two-line notification band below that full stack.
	# Moved down 36 px 2026-12-06 (was 230-278) so the power-up
	# frame fits in the band above it (weapon panel bottom y153 to
	# message top y266); the panel sits at y158-258. The message is
	# transient centre text — 36 px lower is still well above the
	# play area and clears the countdown/intro labels below it.
	g.message_label.offset_top = 266
	g.message_label.offset_bottom = 314
	g.message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	g.message_label.max_lines_visible = 2
	g.message_label.add_theme_font_size_override("font_size", 24)
	_outline_label(g.message_label)
	g.hud.add_child(g.message_label)

	g.host_ip_label = Label.new()
	g.host_ip_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	# Bottom-anchored labels need BOTH offsets: offset_bottom alone
	# leaves a negative-height rect and the text draws off-screen
	# (the v3.2 HUD shot proved the hint was invisible this way).
	g.host_ip_label.offset_top = -32
	g.host_ip_label.offset_bottom = -8
	g.host_ip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.host_ip_label.add_theme_font_size_override("font_size", 20)
	_outline_label(g.host_ip_label)
	g.host_ip_label.visible = false
	g.hud.add_child(g.host_ip_label)

	# v3.2 controls: left stick moves (push up = jump/fly), right
	# stick aims and shoots. Say so for the first seconds.
	g.hint_label = Label.new()
	g.hint_label.text = "Left stick: move  •  Push up: jump / fly  •  Right stick: aim and shoot"
	g.hint_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	# Both offsets (see host_ip_label above): offset_bottom alone
	# gives a negative-height rect and the text draws off-screen.
	g.hint_label.offset_top = -68
	g.hint_label.offset_bottom = -44 # was -64/-40 — moved up 4 px to avoid overlap with host IP on short screens
	g.hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.hint_label.add_theme_font_override("font", g.FONT_BODY_MEDIUM)
	g.hint_label.add_theme_font_size_override("font_size", 18)
	g.hint_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	g.hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	g.hint_label.add_theme_constant_override("outline_size", 4)
	g.hud.add_child(g.hint_label)

	# Phase 4 — kill feed: top-left, under the HP/fuel bars, newest
	# on top, 4 lines max, each line fades after 5 s.
	g._kill_feed_list = VBoxContainer.new()
	g._kill_feed_list.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g._kill_feed_list.position = Vector2(16, 100) # was 132 — moved up so it clears the FPS label at y98
	g._kill_feed_list.offset_right = minf(460.0, maxf(200.0, g.get_viewport_rect().size.x - 32.0))
	g._kill_feed_list.add_theme_constant_override("separation", 4)
	g.hud.add_child(g._kill_feed_list)

	# Phase 4 — match countdown: huge centre number, with the match
	# goal ("First to 10 kills") under it.
	g._countdown_label = Label.new()
	g._countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	g._countdown_label.position = Vector2(-80, -140)
	g._countdown_label.size = Vector2(160, 140)
	g._countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._countdown_label.add_theme_font_size_override("font_size", 96)
	_outline_label(g._countdown_label)
	g._countdown_label.visible = false
	g.hud.add_child(g._countdown_label)
	g._countdown_sub = Label.new()
	g._countdown_sub.set_anchors_preset(Control.PRESET_CENTER)
	g._countdown_sub.position = Vector2(-300, 10)
	g._countdown_sub.size = Vector2(600, 40)
	g._countdown_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._countdown_sub.add_theme_font_size_override("font_size", 26)
	_outline_label(g._countdown_sub)
	g._countdown_sub.visible = false
	g.hud.add_child(g._countdown_sub)

	# Phase 4 — hitmarker: a cross at screen centre, shown briefly
	# on every confirmed hit (red when the hit was lethal).
	g._hitmarker_label = Label.new()
	g._hitmarker_label.text = "✕"
	g._hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	g._hitmarker_label.position = Vector2(-30, -30)
	g._hitmarker_label.size = Vector2(60, 60)
	g._hitmarker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._hitmarker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g._hitmarker_label.add_theme_font_size_override("font_size", 44)
	g._hitmarker_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_outline_label(g._hitmarker_label)
	g._hitmarker_label.visible = false
	g.hud.add_child(g._hitmarker_label)

	# Phase 4 — spectator mode (Survival/LMS): label + NEXT button,
	# only visible while spectating a living player.
	g._spectate_label = Label.new()
	g._spectate_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	g._spectate_label.offset_top = 140
	g._spectate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g._spectate_label.add_theme_font_size_override("font_size", 24)
	_outline_label(g._spectate_label)
	g._spectate_label.visible = false
	g.hud.add_child(g._spectate_label)
	g._spectate_next_btn = Button.new()
	g._spectate_next_btn.text = "NEXT PLAYER >"
	_style_hud_button(g._spectate_next_btn)
	g._spectate_next_btn.custom_minimum_size = Vector2(200, 56)
	g._spectate_next_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	g._spectate_next_btn.position = Vector2(-100, -90)
	g._spectate_next_btn.visible = false
	g._spectate_next_btn.pressed.connect(g.game_feed._on_spectate_next_pressed)
	g.hud.add_child(g._spectate_next_btn)

	# QA-114 (v3.9): vertical HUD — the height bar (Skyfall only).
	# A live tower map on the left edge: every player's height as
	# a dot, team pings as gold diamonds, level ticks, route legend.
	_build_height_bar()
	g.hud_screens._build_scoreboard()
	g.hud_screens._build_pause_menu()
	g.hud_screens._build_end_screen()
	g.hud_screens._build_error_panel()
	g.hud_screens._build_weapon_panel()


# v2.3: dialogs are centred by a full-rect CenterContainer, not by manual
# offsets. The menu lobby had the same PRESET_CENTER pattern and it broke:
# a panel sized from a transiently wrong minimum (2877 px) was centred for
# that height and never shrank back, so every button sat off-screen. A
# CenterContainer centres from the live minimum size every frame, so the
# bug cannot recur. The wrapper ignores mouse input; the panel itself
# still receives clicks for its buttons.
func _dialog_wrap() -> CenterContainer:
	var w := CenterContainer.new()
	w.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.hud.add_child(w)
	return w


func _cut_accent_stylebox() -> GoStyleBoxCut:
	var sb := GoStyleBoxCut.new()
	sb.bg_color = g.UI_ACCENT
	sb.border_color = Color(0.6, 1.0, 1.0)
	sb.border_width = 2.0
	sb.cut = 12.0
	sb.cut_corners = GoStyleBoxCut.ALL
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _panel_style() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.09, 0.16, 0.97)
	sb.border_color = Color(0.24, 0.56, 0.71, 0.75)
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 14
	sb.shadow_color = Color(0.0, 0.898, 1.0, 0.12)
	sb.shadow_size = 10
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


func _panel_style_red() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.04, 0.06, 0.97)
	sb.border_color = Color(1.0, 0.302, 0.427, 0.8)
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 14
	sb.shadow_color = Color(1.0, 0.302, 0.427, 0.15)
	sb.shadow_size = 10
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


# v3.2 NEON ARENA HUD/dialog button: the gohud theme drives the look
# (cut corners, navy fill, steel border, ice text); accent buttons
# (Resume, Rematch, Retry, Close) get the cyan fill + dark text.
# No manual green styleboxes any more — the old v3.1 green is gone.
func _style_hud_button(b: Button, accent: bool = false) -> void:
	for kind in ["normal", "hover", "pressed", "disabled"]:
		b.remove_theme_stylebox_override(kind)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", g.FONT_BODY_SEMIBOLD)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", g.UI_FONT)
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_pressed_color", g.UI_ACCENT)
	if accent:
		var sb := _cut_accent_stylebox()
		var sb_hover := _cut_accent_stylebox()
		sb_hover.bg_color = Color(0.2, 0.95, 1.0)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb_hover)
		b.add_theme_color_override("font_color", g.UI_ACCENT_DARK)
		b.add_theme_color_override("font_hover_color", g.UI_ACCENT_DARK)
		b.add_theme_color_override("font_pressed_color", g.UI_ACCENT_DARK)
	else:
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.07, 0.12, 0.20, 0.95)
		normal.border_color = Color(0.24, 0.56, 0.71, 0.7)
		normal.set_border_width_all(1)
		normal.corner_radius_top_left = 8
		normal.corner_radius_bottom_right = 8
		normal.content_margin_left = 16
		normal.content_margin_right = 16
		normal.content_margin_top = 10
		normal.content_margin_bottom = 10
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.10, 0.18, 0.28, 0.98)
		hover.border_color = g.UI_ACCENT
		hover.set_border_width_all(2)
		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = Color(0.04, 0.08, 0.14)
		pressed.border_color = g.UI_ACCENT
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", pressed)


# QA-145 (Worker F): bounded try — the pause menu's Resume button
# wears the UI-frames blue pill (same texture for all four states;
# the pressed state still reads via the font-colour change). Light
# text on the dark blue pill, so it stays readable. Revert if the
# 520 px stretch looks wrong; the other dialog buttons stay gohud.
func _style_pill_button(b: Button) -> void:
	var sb := _ui_frame_stylebox(TEX_UI_BUTTON_PILL_BLUE, 20, 8, 8, 0, 0)
	for kind in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(kind, sb)
	b.add_theme_color_override("font_color", g.UI_FONT)
	b.add_theme_color_override("font_hover_color", g.UI_FONT)
	b.add_theme_color_override("font_pressed_color", g.UI_ACCENT)


func _build_height_bar() -> void:
	# QA-114 (v3.9): VERTICAL HUD — a live tower map on the left
	# edge (Skyfall only, hidden elsewhere). 360 px tall for the
	# 10800 px tower (QA-123): bar y = 360 * world_y / 10800
	# (summit at the top, base at the bottom). Dots: white = you,
	# red/blue = teams, gold diamonds = team pings. Level ticks
	# L1-L6 + the colour-coded route legend underneath.
	# Top-anchored BELOW the kill feed (the feed sits at y108 and
	# stacks up to 4 chips, bottom ~y228) — the old centre anchor
	# put the bar at y~100 at 720p, so feed chips drew over it.
	g._sf_height_bar = Control.new()
	g._sf_height_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g._sf_height_bar.position = Vector2(12, 264)
	g._sf_height_bar.size = Vector2(100, 444)
	g._sf_height_bar.visible = false
	# QA-118 (v3.9 fix round): the bar is THINNER — the bg panel
	# was 56 px wide, now 34 px (~60%), the user asked for it.
	# Dots re-centred (34/2 - 6 = 11), level ticks moved to x40.
	g.hud.add_child(g._sf_height_bar)
	var title := Label.new()
	title.text = "HEIGHT"
	title.position = Vector2(0, -24)
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.62, 0.66, 0.72))
	g._sf_height_bar.add_child(title)
	var bg := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.12, 0.75)
	sb.border_color = Color(0.35, 0.4, 0.5, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	bg.add_theme_stylebox_override("panel", sb)
	bg.position = Vector2(0, 0)
	bg.size = Vector2(34, 360)
	g._sf_height_bar.add_child(bg)
	# Level ticks: L1-L6 at their level centres (QA-123: 1800 px levels).
	for lvl in [1, 2, 3, 4, 5, 6]:
		var cy := 10800.0 - (float(lvl) - 0.5) * 1800.0 # centre y of the level
		var tl := Label.new()
		tl.text = "L%d" % lvl
		tl.position = Vector2(40, 360.0 * cy / 10800.0 - 10.0)
		tl.add_theme_font_size_override("font_size", 16)
		tl.add_theme_color_override("font_color", Color(0.62, 0.66, 0.72))
		g._sf_height_bar.add_child(tl)
	# Player dots (12 = room max) + ping dots (4).
	for i in 12:
		var dot := ColorRect.new()
		dot.size = Vector2(12, 12)
		dot.position = Vector2(11, 0)
		dot.visible = false
		g._sf_height_bar.add_child(dot)
		g._sf_height_dots.append(dot)
	for i in 4:
		var pdot := ColorRect.new()
		pdot.size = Vector2(12, 12)
		pdot.position = Vector2(11, 0)
		pdot.pivot_offset = Vector2(6, 6)
		pdot.rotation = PI / 4.0
		pdot.color = Color(1.0, 0.8, 0.2)
		pdot.visible = false
		g._sf_height_bar.add_child(pdot)
		g._sf_height_ping_dots.append(pdot)
	# Route legend: same colours as the platform strips.
	var legend := VBoxContainer.new()
	legend.position = Vector2(0, 372) # below the 360 px bar
	legend.add_theme_constant_override("separation", 4)
	g._sf_height_bar.add_child(legend)
	for ri in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var sw := ColorRect.new()
		sw.color = g.SF_ROUTE_COLORS[ri]
		sw.custom_minimum_size = Vector2(14, 14)
		row.add_child(sw)
		var rl := Label.new()
		rl.text = g.SF_ROUTE_NAMES[ri]
		rl.add_theme_font_size_override("font_size", 15)
		rl.add_theme_color_override("font_color", g.SF_ROUTE_COLORS[ri])
		row.add_child(rl)
		legend.add_child(row)
	# QA-117 (v3.9 fix round): the bar is display-only — it must
	# NEVER eat touches. Its old 170 px-wide rect overlapped the
	# move stick (x90-240) and swallowed every press on the stick's
	# left/centre, so pushing LEFT on Skyfall did nothing on a real
	# phone (the sim calls _on_touch_press directly and never saw
	# it). A parent's IGNORE does NOT cascade to children — every
	# Control in the subtree (Panel, Labels, ColorRects, legend
	# containers) defaults to STOP, so set IGNORE on all of them.
	var _hb_stack: Array = [g._sf_height_bar]
	while not _hb_stack.is_empty():
		var _hb_n: Node = _hb_stack.pop_back()
		if _hb_n is Control:
			(_hb_n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		for _hb_ch in _hb_n.get_children():
			_hb_stack.append(_hb_ch)














# Controller layout presets (GameData.controller_layout). Each entry maps
# a control to [anchor preset, position, size] at the 1280x720 reference
# (anchor offsets, so it scales with the stretch). Default = the v3.2
# fixed layout. Left-handed mirrors it: the move stick goes right, the
# aim stick goes left, and the grenade/switch/reload/ping column moves to
# the left of the aim stick (touch routing swaps halves in game_touch.gd).
# Compact pulls the sticks inward/up and tucks the button column closer
# to the aim stick so less of the screen edge is covered. The score/pause
# buttons stay in the top-right pill in every layout (they are menu
# buttons, not controllers). Positions were mirrored/checked by hand so
# no two controls overlap in any preset.
# Aim stick moved right 2026-12-06 (Vijay): +40 px in Default and
# Compact, +30 px in Left-handed — in Left-handed the button column
# sits 39 px to the stick's right, so +40 would overlap it by 1 px;
# +30 keeps a 9 px gap. The move stick is untouched in all layouts.
const CONTROLLER_LAYOUTS := {
	GameData.LAYOUT_DEFAULT: {
		"move": [Control.PRESET_BOTTOM_LEFT, Vector2(90, -240), Vector2(150, 150)],
		"aim": [Control.PRESET_BOTTOM_RIGHT, Vector2(-300, -240), Vector2(150, 150)],
		"grenade": [Control.PRESET_BOTTOM_RIGHT, Vector2(-451, -260), Vector2(72, 72)],
		"switch": [Control.PRESET_BOTTOM_RIGHT, Vector2(-451, -180), Vector2(72, 72)],
		"reload": [Control.PRESET_BOTTOM_RIGHT, Vector2(-451, -340), Vector2(72, 72)],
		"ping": [Control.PRESET_BOTTOM_RIGHT, Vector2(-535, -340), Vector2(72, 72)],
	},
	GameData.LAYOUT_LEFT_HANDED: {
		"move": [Control.PRESET_BOTTOM_RIGHT, Vector2(-240, -240), Vector2(150, 150)],
		"aim": [Control.PRESET_BOTTOM_LEFT, Vector2(220, -240), Vector2(150, 150)],
		"grenade": [Control.PRESET_BOTTOM_LEFT, Vector2(379, -260), Vector2(72, 72)],
		"switch": [Control.PRESET_BOTTOM_LEFT, Vector2(379, -180), Vector2(72, 72)],
		"reload": [Control.PRESET_BOTTOM_LEFT, Vector2(379, -340), Vector2(72, 72)],
		"ping": [Control.PRESET_BOTTOM_LEFT, Vector2(463, -340), Vector2(72, 72)],
	},
	GameData.LAYOUT_COMPACT: {
		"move": [Control.PRESET_BOTTOM_LEFT, Vector2(150, -210), Vector2(150, 150)],
		"aim": [Control.PRESET_BOTTOM_RIGHT, Vector2(-360, -210), Vector2(150, 150)],
		"grenade": [Control.PRESET_BOTTOM_RIGHT, Vector2(-490, -230), Vector2(72, 72)],
		"switch": [Control.PRESET_BOTTOM_RIGHT, Vector2(-490, -150), Vector2(72, 72)],
		"reload": [Control.PRESET_BOTTOM_RIGHT, Vector2(-490, -310), Vector2(72, 72)],
		"ping": [Control.PRESET_BOTTOM_RIGHT, Vector2(-570, -310), Vector2(72, 72)],
	},
}


# Repositions the sticks and the action buttons from the layout table
# for the current GameData.controller_layout. Called at the end of
# _build_touch_controls and whenever the layout changes, so the setting
# applies without rebuilding the HUD. An unknown layout falls back to
# Default (GameData.normalize_controller_layout).
func apply_controller_layout() -> void:
	var layout: int = GameData.normalize_controller_layout(GameData.controller_layout)
	var table: Dictionary = CONTROLLER_LAYOUTS.get(layout, CONTROLLER_LAYOUTS[GameData.LAYOUT_DEFAULT])
	_position_control(g.move_stick, table.get("move"))
	_position_control(g.aim_stick, table.get("aim"))
	_position_control(g.grenade_button, table.get("grenade"))
	_position_control(g.switch_button, table.get("switch"))
	_position_control(g.reload_button, table.get("reload"))
	_position_control(g.ping_button, table.get("ping"))


func _position_control(c: Control, spec) -> void:
	if c == null or spec == null:
		return
	var arr: Array = spec
	c.set_anchors_preset(int(arr[0]))
	# Set the OFFSETS directly, not position/size: position/size are
	# interpreted against the parent size when the control is already
	# in the tree, which mis-computes them for anchored controls
	# (the stick ended up at y=-240, off-screen, instead of y=480).
	# Offsets are always anchor-relative, so they are correct
	# whenever the control is (re)positioned.
	var pos: Vector2 = arr[1]
	var sz: Vector2 = arr[2]
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + sz.x
	c.offset_bottom = pos.y + sz.y
	if c is Button:
		(c as Button).custom_minimum_size = sz


func _build_touch_controls() -> void:
	# v3.2 (CONTROLS_CHANGE.md): fixed layout, no left-handed mirror
	# any more — the FIRE button it mirrored with is gone. Move stick
	# bottom-left, aim stick bottom-right, RELOAD / GRENADE / WEAPON
	# column above the aim stick on the right.
	# v3.3 QA-052: sticks moved inward from the bottom corners —
	# move stick up/right, aim stick up/left, 50 px each way at
	# 1280x720 (anchor offsets, so it scales with the stretch).
	# Was move (40, -190), aim (-290, -190). Aim stick still clears
	# the RELOAD/GRENADE/WEAPON column (x 810-920) by 20 px.
	g.move_stick = g.JOYSTICK_SCRIPT.new()
	g.move_stick.name = "MoveStick"
	# Position comes from apply_controller_layout() (layout table).
	g.hud.add_child(g.move_stick)

	# v3.2: the aim stick is back at the bottom-right (it moved left in
	# v2.4 to make room for the FIRE button) — and it is also the fire
	# control now: pushing it aims and shoots (reference style).
	# is_aim draws the cyan ring + crosshair cue (joystick.gd).
	g.aim_stick = g.JOYSTICK_SCRIPT.new()
	g.aim_stick.name = "AimStick"
	g.aim_stick.is_aim = true
	# Position comes from apply_controller_layout() (layout table).
	g.hud.add_child(g.aim_stick)

	# v2.2: no JUMP button. Pushing the left stick up jumps; holding it up
	# while airborne is the jetpack (see player.gd). The hint label in the
	# HUD and the lobby explain the new control.
	# QA-070 (v3.6): SIMPLE buttons, not fancy (user, 2026-11-19
	# ~18:13 — extends the v3.5 "just have plain buttons" rule from
	# grenade/reload to the weapon-switch button too). Plain flat
	# buttons with a clear text label, no gohud styling, no rings,
	# no badges, no icons, no effects, no decorations. Same column,
	# same positions, same 72 px touch targets, same handlers —
	# only the look changed. Throw behaviour unchanged.
	# QA-137 (v3.14): the button wears the user's HUD kit art now
	# (the kit's flat square grenade button). Icon-only - the
	# grenade icon IS the label; the count lives in the top-right
	# ammo line (grenades_label), so the button text is empty.
	# Plain and simple per the standing rule: 72 px, no rings,
	# no badges, no progress effects. Same handler, same position.
	g.grenade_button = Button.new()
	g.grenade_button.text = ""
	_style_simple_button(g.grenade_button)
	g.grenade_button.icon = g.HUD_TEX_BTN_GRENADE
	g.grenade_button.expand_icon = true
	g.grenade_button.custom_minimum_size = Vector2(72, 72)
	# Position comes from apply_controller_layout() (layout table).
	g.grenade_button.pressed.connect(g._on_grenade_pressed)
	g.hud.add_child(g.grenade_button)

	g.switch_button = Button.new()
	# QA-137: kit weapon-switch button (the kit's SMG icon).
	# Icon-only like grenade; the current weapon already shows
	# (icon + name) in the top-right HUD panel. Behaviour unchanged.
	g.switch_button.text = ""
	_style_simple_button(g.switch_button)
	g.switch_button.icon = g.HUD_TEX_BTN_WEAPON_SWITCH
	g.switch_button.expand_icon = true
	g.switch_button.custom_minimum_size = Vector2(72, 72)
	# Position comes from apply_controller_layout() (layout table).
	g.switch_button.pressed.connect(g._on_switch_pressed)
	g.hud.add_child(g.switch_button)

	# QA-137: kit reload button (the kit's circular-arrows icon).
	# Icon-only; ammo count stays in the weapon label. Behaviour unchanged.
	g.reload_button = Button.new()
	g.reload_button.text = ""
	_style_simple_button(g.reload_button)
	g.reload_button.icon = g.HUD_TEX_BTN_RELOAD
	g.reload_button.expand_icon = true
	g.reload_button.custom_minimum_size = Vector2(72, 72)
	# Position comes from apply_controller_layout() (layout table).
	g.reload_button.pressed.connect(g._on_reload_pressed)
	g.hud.add_child(g.reload_button)

	# QA-114 (v3.9): PING is a Skyfall team callout in TDM and CTF.
	# It sits beside RELOAD so it stays within reach on shorter screens.
	# It marks the local
	# player's position for their TEAM (a gold diamond marker in
	# the world + a dot on the height bar + a feed line), 3 s
	# cooldown so it cannot be spammed. Skyfall only — hidden on
	# other maps (see _update_ping_button, updated in _update_hud).
	g.ping_button = Button.new()
	g.ping_button.text = "PING"
	_style_simple_button(g.ping_button)
	g.ping_button.custom_minimum_size = Vector2(72, 72)
	# Position comes from apply_controller_layout() (layout table).
	g.ping_button.pressed.connect(g._on_ping_pressed)
	g.hud.add_child(g.ping_button)

	# HUD rework (2026-12-06): the SCORE (stats) and pause buttons
	# are built in _build_hud now, as the mockup's own icon art —
	# nothing is created here any more. (The old code built two
	# GoIconButtons into g._topright_btn_row, which no longer
	# exists.) apply_controller_layout() below still runs, since
	# the move stick, aim stick and grenade/switch/reload buttons
	# still obey the layout setting.
	# Position the sticks + action buttons from the controller-layout
	# table (GameData.controller_layout) — Default on a fresh build.
	apply_controller_layout()


# QA-070 (v3.6): SIMPLE button style — plain flat buttons, not
# fancy. One flat dark fill, no border, no accent colour, no
# hover glow, no pressed effect beyond a slightly lighter fill,
# no focus ring. The label (set at creation) is the whole button:
# clear text, readable at a glance. Replaces the v3.5 round style
# (_style_round_button, deleted with its code-drawn icons) at the
# user's 2026-11-19 ~18:13 request.
func _style_simple_button(b: Button) -> void:
	for kind in ["normal", "hover", "pressed", "disabled"]:
		b.remove_theme_stylebox_override(kind)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", g.FONT_BODY_SEMIBOLD)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", g.UI_FONT)
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_pressed_color", g.UI_ACCENT)
	b.add_theme_color_override("font_disabled_color", Color(0.55, 0.6, 0.68))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.06, 0.10, 0.17, 0.92)
	normal.border_color = Color(0.24, 0.56, 0.71, 0.6)
	normal.set_border_width_all(1)
	normal.corner_radius_top_left = 8
	normal.corner_radius_bottom_right = 8
	b.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.10, 0.17, 0.26, 0.97)
	hover.border_color = g.UI_ACCENT
	hover.set_border_width_all(2)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.04, 0.08, 0.14)
	pressed.border_color = g.UI_ACCENT
	b.add_theme_stylebox_override("pressed", pressed)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.06, 0.09, 0.14, 0.5)
	disabled.border_color = Color(0.2, 0.3, 0.4, 0.3)
	b.add_theme_stylebox_override("disabled", disabled)
