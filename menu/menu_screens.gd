class_name MenuScreens
extends RefCounted


# QA-140 (v3.15): extracted from main.gd. This module owns no
# state of its own except the vars listed below: every other
# field it reads or writes lives on the owner and is reached
# through `m` (dependency injection).


var m # the owner (main.gd)

# Homepage v2 (v4.3): Vijay rejected the v1 mockup home page — it is
# GONE, completely. The background is his scene image only (soldier,
# mountains, base — assets/ui/homepage_bg.png, rebuilt 1280x720 from
# his 1870x841 scene: fit to 1280x576, centred, top/bottom 72 px
# filled by extending the image's own sky/ground edge rows, same
# technique as v1 — no black bars, no distortion, nothing important
# cropped). On top of it sit REAL controls: the four buttons sliced
# out of his buttons image (white background removed) as
# TextureButtons on the right, the SKY RAIDERS logo cropped from his
# UI sheet (checker background removed) top-left, a real profile
# panel bottom-left, and real gohud-icon buttons top-right. Nothing
# from v1 remains — no mockup background, no drawn buttons, no baked
# card numbers, no old logo.
const HOMEPAGE_BG: Texture2D = preload("res://assets/ui/homepage_bg.png")
const LOGO_TEX: Texture2D = preload("res://assets/ui/logo_sky_raiders.png")
const BTN_PRACTICE_TEX: Texture2D = preload("res://assets/ui/btn_practice.png")
const BTN_LAN_TEX: Texture2D = preload("res://assets/ui/btn_lan.png")
const BTN_CUSTOM_TEX: Texture2D = preload("res://assets/ui/btn_custom.png")
const BTN_SETTINGS_TEX: Texture2D = preload("res://assets/ui/btn_settings.png")
# Layout rects (1280x720 screen). Button slices are 1192 px wide; at
# 360 px wide each keeps its own aspect: practice 234->71, lan
# 224->68, custom 217->66, settings 195->59. Stacked on the right,
# 12 px gaps, vertically centred (210..510). The buttons are
# RIGHT-ANCHORED (see DESIGN_W): at 1280 their right edge is 1276,
# a 4 px margin, and the same 4 px margin holds at any wider screen
# (at 1600 the edge is 1596). Logo 619x241 at 380 wide -> 148
# tall, top-left (16,14). Profile card (32,454,391,199) — 15%
# smaller than the v2 (16,470,460,234) and shifted right 16 / up 16;
# its contents are scaled by PROFILE_SCALE below. Icons 56x56 at
# y=26: gear 1090, stats 1154, power 1218 (8 px gaps, 6 px margin
# to the right edge — also right-anchored, so at 1600 the power
# button's right edge is 1594).
const DESIGN_W := 1280.0 # home page layout is designed at 1280x720.
# The four buttons and the three top-right icons are RIGHT-ANCHORED
# (anchor_left/right = 1.0, negative offsets from the right edge —
# see _texture_button / _icon_button): their right edges keep the
# design margins (buttons 4 px, icons 6 px) at ANY screen width, so
# on a wider phone they sit at the right edge instead of floating
# inside with a gap. At 1280x720 the rects are unchanged. The logo
# and profile card stay left-anchored.
const LOGO_RECT := Rect2(20, 16, 400, 156)  # Enlarged and repositioned for better prominence
const BTN_PRACTICE_RECT := Rect2(916, 215, 360, 71)
const BTN_LAN_RECT := Rect2(916, 298, 360, 68)
const BTN_CUSTOM_RECT := Rect2(916, 378, 360, 66)
const BTN_SETTINGS_RECT := Rect2(916, 456, 360, 59)
const PROFILE_RECT := Rect2(20, 450, 420, 215)  # Enlarged and repositioned profile card
const ICON_GEAR_RECT := Rect2(1090, 26, 56, 56)
const ICON_STATS_RECT := Rect2(1154, 26, 56, 56)
const ICON_POWER_RECT := Rect2(1218, 26, 56, 56)
const PROFILE_SCALE := 0.92  # Increased from 0.85 for better readability
const XP_TRACK_W := 175.0  # Increased from 162.0 for profile card XP bar track width
const HOME_BTN_GAP := 12 # Consistent gap between home screen buttons


# Live profile card values (created in _build_profile_card).
var _card_portrait: TextureRect
var _ov_name_lbl: Label
var _ov_level_lbl: Label
var _ov_xp_lbl: Label
var _ov_xp_fill: ColorRect
var _ov_kills_lbl: Label
var _ov_wins_lbl: Label
var _ov_kd_lbl: Label

# Lifetime stats panel labels (created in _build_stats).
var _st_level_lbl: Label
var _st_progress_lbl: Label
var _st_kills_lbl: Label
var _st_deaths_lbl: Label
var _st_kd_lbl: Label
var _st_wins_lbl: Label
var _st_matches_lbl: Label
var _st_winrate_lbl: Label

# Quit confirm overlay (created in _build_quit_overlay, child of the
# menu root; hidden until the power icon is tapped).
var _quit_overlay: Control



func _init(owner) -> void:
	m = owner


func _build_menu() -> void:
	# The panel is transparent and full-rect (offsets zeroed — the
	# default _panel() insets 16/12, which would shift every rect).
	# One plain Control root holds the background, the logo, the
	# buttons, the profile card and the icon buttons; a plain
	# Control does not rearrange its children, so the absolute
	# rects below stay exactly where they are put.
	m._menu_panel = m.menu_ui._panel(Color(0.07, 0.11, 0.18, 0.96), true)
	m._menu_panel.offset_left = 0
	m._menu_panel.offset_top = 0
	m._menu_panel.offset_right = 0
	m._menu_panel.offset_bottom = 0
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m._menu_panel.add_child(root)
	var bg := TextureRect.new()
	bg.texture = HOMEPAGE_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	# Logo top-left (cropped from Vijay's UI sheet).
	var logo := TextureRect.new()
	logo.texture = LOGO_TEX
	logo.set_anchors_preset(Control.PRESET_TOP_LEFT)
	logo.offset_left = LOGO_RECT.position.x
	logo.offset_top = LOGO_RECT.position.y
	logo.offset_right = LOGO_RECT.position.x + LOGO_RECT.size.x
	logo.offset_bottom = LOGO_RECT.position.y + LOGO_RECT.size.y
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(logo)
	# Four buttons on the right (sliced from Vijay's buttons image,
	# white background removed) — real TextureButtons wired to the
	# same handlers the old text buttons used.
	var practice_btn := _texture_button(BTN_PRACTICE_RECT, BTN_PRACTICE_TEX, true)
	practice_btn.pressed.connect(_start_solo_practice)
	root.add_child(practice_btn)
	var lan_btn := _texture_button(BTN_LAN_RECT, BTN_LAN_TEX, true)
	lan_btn.pressed.connect(_on_lan_pressed)
	root.add_child(lan_btn)
	var custom_btn := _texture_button(BTN_CUSTOM_RECT, BTN_CUSTOM_TEX, true)
	custom_btn.pressed.connect(_on_custom_pressed)
	root.add_child(custom_btn)
	var settings_btn := _texture_button(BTN_SETTINGS_RECT, BTN_SETTINGS_TEX, true)
	settings_btn.pressed.connect(_on_settings_pressed)
	root.add_child(settings_btn)
	# Real profile card bottom-left (live values; tap opens the
	# customization panel, where the name/portrait edit lives).
	_build_profile_card(root)
	# Top-right icon buttons (real gohud icons, not drawn art).
	var gear_btn := _icon_button(ICON_GEAR_RECT, "settings", true)
	gear_btn.pressed.connect(_on_settings_pressed)
	root.add_child(gear_btn)
	var stats_btn := _icon_button(ICON_STATS_RECT, "chart", true)
	stats_btn.pressed.connect(_on_stats_pressed)
	root.add_child(stats_btn)
	var power_btn := _icon_button(ICON_POWER_RECT, "power", true)
	power_btn.pressed.connect(_on_power_pressed)
	root.add_child(power_btn)
	_build_quit_overlay(root)
	_refresh_profile_card()


# Press animation (home page buttons): a quick scale-down to 0.95
# with a slight darken while pressed, springing back on release —
# purely visual feedback, it never delays or blocks the action
# (the action still fires on `pressed`, the animation only listens
# to button_down / button_up). One tween per button, killed and
# replaced if a new press starts mid-animation, so rapid taps never
# fight each other. Pivot is the button centre, set in the helpers.
var _press_tweens: Dictionary = {}


func _press_anim(b: Control, pressed: bool) -> void:
	var old: Tween = _press_tweens.get(b)
	if old != null and old.is_valid():
		old.kill()
	var tw := b.create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if pressed:
		tw.tween_property(b, "scale", Vector2(0.95, 0.95), 0.09)
		tw.tween_property(b, "modulate", Color(0.75, 0.75, 0.75), 0.09)
	else:
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "scale", Vector2.ONE, 0.12)
		tw.tween_property(b, "modulate", Color.WHITE, 0.12)
	_press_tweens[b] = tw


# A real button showing Vijay's sliced button art: the texture IS
# the button (text, icon and frame are drawn in it), so no text and
# no stylebox — the TextureButton's own rect is the hit area.
# right_anchor: anchor the button to the screen's right edge instead
# of the left — the right margin is taken from the design rect
# (DESIGN_W - rect.end.x), so the 1280x720 rect is unchanged and the
# button follows the right edge on wider screens. The LAN screen
# buttons use the default (left-anchored) and are unaffected.
# pivot_offset is size-relative, so the press animation still pivots
# on the button's centre either way.
func _texture_button(rect: Rect2, tex: Texture2D, right_anchor: bool = false) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = tex
	b.focus_mode = Control.FOCUS_NONE
	if right_anchor:
		var margin := DESIGN_W - rect.end.x
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		b.offset_left = -(rect.size.x + margin)
		b.offset_top = rect.position.y
		b.offset_right = -margin
		b.offset_bottom = rect.position.y + rect.size.y
	else:
		b.set_anchors_preset(Control.PRESET_TOP_LEFT)
		b.offset_left = rect.position.x
		b.offset_top = rect.position.y
		b.offset_right = rect.position.x + rect.size.x
		b.offset_bottom = rect.position.y + rect.size.y
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.pivot_offset = rect.size * 0.5
	b.button_down.connect(_press_anim.bind(b, true))
	b.button_up.connect(_press_anim.bind(b, false))
	return b


# A small square button with a gohud icon (settings / chart /
# power). Own minimal stylebox (6 px margins) so the icon fills the
# button — the shared _style_button has 20 px side margins, which
# would shrink a 56 px icon to a sliver. right_anchor works as in
# _texture_button (design margin from the rect).
func _icon_button(rect: Rect2, icon_name: String, right_anchor: bool = false) -> Button:
	var b := Button.new()
	b.text = ""
	b.icon = m._gohud_icon(icon_name)
	b.expand_icon = true
	b.focus_mode = Control.FOCUS_NONE
	if right_anchor:
		var margin := DESIGN_W - rect.end.x
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		b.offset_left = -(rect.size.x + margin)
		b.offset_top = rect.position.y
		b.offset_right = -margin
		b.offset_bottom = rect.position.y + rect.size.y
	else:
		b.set_anchors_preset(Control.PRESET_TOP_LEFT)
		b.offset_left = rect.position.x
		b.offset_top = rect.position.y
		b.offset_right = rect.position.x + rect.size.x
		b.offset_bottom = rect.position.y + rect.size.y
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.07, 0.12, 0.20, 0.95)
	normal.border_color = Color(0.24, 0.56, 0.71, 0.8)
	normal.set_border_width_all(1)
	normal.corner_radius_top_left = 8
	normal.corner_radius_bottom_right = 8
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.10, 0.18, 0.28, 0.98)
	hover.border_color = m.UI_ACCENT
	hover.set_border_width_all(2)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.04, 0.08, 0.14)
	pressed.border_color = m.UI_ACCENT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pivot_offset = rect.size * 0.5
	b.button_down.connect(_press_anim.bind(b, true))
	b.button_up.connect(_press_anim.bind(b, false))
	return b


# An invisible, flat button over a control drawn into the homepage
# art: no text, no visible style in any state, and no keyboard focus
# (the menu is touch-first; an invisible focus ring would be worse
# than none). It still takes taps — a Button receives gui_input on
# its rect whatever its stylebox is.
func _invisible_button(rect: Rect2) -> Button:
	var b := Button.new()
	b.text = ""
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(Control.PRESET_TOP_LEFT)
	b.offset_left = rect.position.x
	b.offset_top = rect.position.y
	b.offset_right = rect.position.x + rect.size.x
	b.offset_bottom = rect.position.y + rect.size.y
	for kind in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _on_lan_pressed() -> void:
	m.menu_ui._click()
	GameData.solo_practice = false
	# LAN screen (v4.3): show the current Wi-Fi IP and Online
	# state fresh every time the screen is opened, not just the
	# values from startup — and populate the room list right away
	# (it otherwise stays empty until a room appears or REFRESH
	# is tapped, because the _process refresh only fires when the
	# room signature changes).
	m._update_my_ip_label()
	m.menu_multiplayer._refresh_online_pill()
	m._refresh_room_list()
	m.menu_multiplayer._pin_lan_text()
	# A password prompt left open from an earlier join attempt
	# must not reappear with the panel — it is a child of it.
	m.menu_multiplayer._hide_password_prompt()
	m.menu_ui._show_only(m._mp_panel)


func _on_custom_pressed() -> void:
	m.menu_ui._click()
	m.menu_ui._show_only(m._custom_panel)


func _on_settings_pressed() -> void:
	m.menu_ui._click()
	m.menu_ui._show_only(m._settings_panel)


func _on_stats_pressed() -> void:
	m.menu_ui._click()
	_refresh_stats()
	m.menu_ui._show_only(m._stats_panel)


func _on_power_pressed() -> void:
	m.menu_ui._click()
	_quit_overlay.visible = true


func _on_quit_yes() -> void:
	m.menu_ui._click()
	m.get_tree().quit()


func _on_quit_no() -> void:
	m.menu_ui._click()
	_quit_overlay.visible = false


# Quit confirm: a small centred dialog over the menu art. The menu
# panel stays behind it, dimmed, and the dim blocks taps to the
# buttons underneath while the dialog is open. Yes quits the game,
# No dismisses and stays on the menu.
func _build_quit_overlay(root: Control) -> void:
	_quit_overlay = Control.new()
	_quit_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.visible = false
	root.add_child(_quit_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.add_child(center)
	var dialog := PanelContainer.new()
	dialog.theme = GoUi.theme()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.11, 0.18, 0.98)
	sb.border_color = Color(0.24, 0.56, 0.71, 0.7)
	sb.set_border_width_all(1)
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	dialog.add_theme_stylebox_override("panel", sb)
	center.add_child(dialog)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	dialog.add_child(vb)
	vb.add_child(m.menu_ui._title_label("QUIT GAME?", 30))
	var q := Label.new()
	q.text = "Are you sure you want to quit Sky Raiders?"
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.add_theme_font_override("font", m.FONT_BODY)
	q.add_theme_font_size_override("font_size", 20)
	vb.add_child(q)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var yes_btn := Button.new()
	yes_btn.text = "Yes, quit"
	yes_btn.custom_minimum_size = Vector2(220, 56)
	yes_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.menu_ui._style_button(yes_btn, 22, 56)
	yes_btn.pressed.connect(_on_quit_yes)
	row.add_child(yes_btn)
	var no_btn := Button.new()
	no_btn.text = "No"
	no_btn.custom_minimum_size = Vector2(220, 56)
	no_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.menu_ui._style_button(no_btn, 22, 56)
	no_btn.pressed.connect(_on_quit_no)
	row.add_child(no_btn)


# Lifetime stats panel (same style/pattern as settings and
# customization): label/value rows fed only from GameData, so every
# number is real — nothing invented, and no online leaderboard
# (this is a LAN game; there are no other players to rank against).
# Level IS the rank (1 + kills/50). Refreshed every time the panel
# is shown (_show_only calls _refresh_stats).
func _build_stats() -> void:
	m._stats_panel = m.menu_ui._panel()
	var box = m.menu_ui._vbox(m._stats_panel, 12)
	box.add_child(m.menu_ui._title_label("STATS", 30))
	box.add_child(m.menu_ui._section_label("Your lifetime stats"))
	_st_level_lbl = _stat_row(box, "Level (rank)")
	_st_progress_lbl = _stat_row(box, "Kills to next level")
	_st_kills_lbl = _stat_row(box, "Kills")
	_st_deaths_lbl = _stat_row(box, "Deaths")
	_st_kd_lbl = _stat_row(box, "K/D")
	_st_wins_lbl = _stat_row(box, "Wins")
	_st_matches_lbl = _stat_row(box, "Matches played")
	_st_winrate_lbl = _stat_row(box, "Win rate")
	var note := Label.new()
	note.text = "Stats come from your matches on this phone. There is no online leaderboard — Sky Raiders is LAN only."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_override("font", m.FONT_BODY)
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	box.add_child(note)
	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.custom_minimum_size = Vector2(0, 56)
	m.menu_ui._style_button(back_btn, 22, 56)
	back_btn.pressed.connect(func() -> void: m.menu_ui._click(); m.menu_ui._show_only(m._menu_panel))
	box.add_child(back_btn)


# One label/value row in the stats panel; returns the value label.
func _stat_row(parent: VBoxContainer, label_text: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_override("font", m.FONT_BODY)
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var val := Label.new()
	val.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	val.add_theme_font_size_override("font_size", 22)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	parent.add_child(row)
	return val


func _refresh_stats() -> void:
	if _st_kills_lbl == null:
		return
	var lvl := GameData.level_for_kills(GameData.stat_kills)
	_st_level_lbl.text = "Level %d" % lvl
	var into := GameData.kills_into_level(GameData.stat_kills)
	_st_progress_lbl.text = "%d / 50" % into
	_st_kills_lbl.text = str(GameData.stat_kills)
	_st_deaths_lbl.text = str(GameData.stat_deaths)
	var kd := float(GameData.stat_kills) / float(maxi(GameData.stat_deaths, 1))
	_st_kd_lbl.text = "%.2f" % kd
	_st_wins_lbl.text = str(GameData.stat_wins)
	_st_matches_lbl.text = str(GameData.stat_matches)
	if GameData.stat_matches > 0:
		_st_winrate_lbl.text = "%.0f%%" % (100.0 * float(GameData.stat_wins) / float(GameData.stat_matches))
	else:
		_st_winrate_lbl.text = "—"


# Real profile card (bottom-left): a panel in the existing menu
# style — portrait, name, level, kills-progress bar and Kills /
# Wins / K-D, all live from GameData. A small logo sits in the
# header row on its own (it never overlaps any text). The whole card
# is tappable (transparent button on top, added last) and opens the
# customization panel, where the name/portrait edit lives. All card
# children ignore the mouse so taps pass through to that button.
func _build_profile_card(root: Control) -> void:
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = PROFILE_RECT.position.x
	card.offset_top = PROFILE_RECT.position.y
	card.offset_right = PROFILE_RECT.position.x + PROFILE_RECT.size.x
	card.offset_bottom = PROFILE_RECT.position.y + PROFILE_RECT.size.y
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.11, 0.18, 0.96)
	sb.border_color = Color(0.24, 0.56, 0.71, 0.7)
	sb.set_border_width_all(1)
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 12
	# Card contents are scaled by PROFILE_SCALE (0.92) — every
	# margin, separation, font size and texture below is the v2
	# value times PROFILE_SCALE, so nothing overflows the card
	# and the text stays readable. Increased from 0.85 to 0.92
	# for better readability and more prominent display.
	sb.content_margin_left = roundi(22 * PROFILE_SCALE)
	sb.content_margin_right = roundi(22 * PROFILE_SCALE)
	sb.content_margin_top = roundi(16 * PROFILE_SCALE)
	sb.content_margin_bottom = roundi(16 * PROFILE_SCALE)
	card.add_theme_stylebox_override("panel", sb)
	root.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", roundi(10 * PROFILE_SCALE))  # Increased from 8 for better spacing
	card.add_child(vb)
	# Header: PLAYER caption left, small logo right (own row, no overlap).
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", roundi(10 * PROFILE_SCALE))  # Increased from 8
	vb.add_child(header)
	var cap := Label.new()
	cap.text = "PLAYER"
	cap.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	cap.add_theme_font_size_override("font_size", roundi(22 * PROFILE_SCALE))  # Increased from 20
	cap.add_theme_color_override("font_color", m.UI_ACCENT)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(cap)
	var mini_logo := TextureRect.new()
	mini_logo.texture = LOGO_TEX
	mini_logo.custom_minimum_size = Vector2(roundi(140 * PROFILE_SCALE), roundi(55 * PROFILE_SCALE))  # Increased for better visibility
	mini_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mini_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mini_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(mini_logo)
	# Middle: portrait + name / level / XP bar.
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", roundi(14 * PROFILE_SCALE))  # Increased from 12
	vb.add_child(mid)
	_card_portrait = TextureRect.new()
	_card_portrait.texture = _portrait_texture(GameData.portrait)
	_card_portrait.custom_minimum_size = Vector2(roundi(70 * PROFILE_SCALE), roundi(92 * PROFILE_SCALE))  # Enlarged from 64x84
	_card_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(_card_portrait)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", roundi(3 * PROFILE_SCALE))  # Increased from 2
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(col)
	_ov_name_lbl = _card_label(col, roundi(26 * PROFILE_SCALE), Color(1, 1, 1))  # Increased from 24
	_ov_level_lbl = _card_label(col, roundi(21 * PROFILE_SCALE), Color(1.0, 0.85, 0.25))  # Increased from 19
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", roundi(10 * PROFILE_SCALE))  # Increased from 8
	col.add_child(xp_row)
	var track := Control.new()
	track.custom_minimum_size = Vector2(XP_TRACK_W, roundi(18 * PROFILE_SCALE))  # Taller from 16
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_row.add_child(track)
	var track_bg := ColorRect.new()
	track_bg.color = Color(0.02, 0.04, 0.10)
	track_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(track_bg)
	_ov_xp_fill = ColorRect.new()
	_ov_xp_fill.color = Color(1.0, 0.8, 0.15)
	_ov_xp_fill.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_ov_xp_fill.offset_left = 0
	_ov_xp_fill.offset_top = 0
	_ov_xp_fill.offset_right = 0
	_ov_xp_fill.offset_bottom = roundi(18 * PROFILE_SCALE)  # Match track height
	_ov_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_ov_xp_fill)
	_ov_xp_lbl = _card_label(xp_row, roundi(19 * PROFILE_SCALE), Color(1, 1, 1))  # Increased from 18
	# Stats row: Kills / Wins / K-D.
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", roundi(32 * PROFILE_SCALE))  # Increased from 28
	vb.add_child(stats)
	_ov_kills_lbl = _card_stat(stats, "Kills")
	_ov_wins_lbl = _card_stat(stats, "Wins")
	_ov_kd_lbl = _card_stat(stats, "K/D")
	# Whole card opens customization (name/portrait edit).
	var tap := _invisible_button(PROFILE_RECT)
	tap.pressed.connect(_on_custom_pressed)
	root.add_child(tap)


# One live value label inside the profile card.
func _card_label(parent: Control, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


# One caption + value pair in the profile card stats row; returns
# the value label.
func _card_stat(parent: Control, caption: String) -> Label:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)  # Tight spacing between caption and value
	parent.add_child(vb)
	var c := Label.new()
	c.text = caption
	c.add_theme_font_override("font", m.FONT_BODY)
	c.add_theme_font_size_override("font_size", roundi(17 * PROFILE_SCALE))  # Increased from 16
	c.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(c)
	var v := Label.new()
	v.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	v.add_theme_font_size_override("font_size", roundi(22 * PROFILE_SCALE))  # Increased from 20
	v.add_theme_color_override("font_color", Color(1, 1, 1))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(v)
	return v


func _start_solo_practice() -> void:
	m.menu_ui._click()
	GameData.solo_practice = true
	GameData.game_mode = 0
	m.get_tree().change_scene_to_file(m.GAME_SCENE)


# QA-078: fill the main-menu profile card from the saved lifetime
# stats. The card is a real panel now (v2), so this updates its
# labels, the XP fill width and the portrait texture. Called at
# build time and every time the menu is shown (a match just played
# may have changed the numbers). Level IS the rank in this game
# (1 + kills/50, 50 kills per level); there is no separate rank system.
func _refresh_profile_card() -> void:
	if _ov_name_lbl == null:
		return
	_ov_name_lbl.text = GameData.player_name
	if _card_portrait != null:
		_card_portrait.texture = _portrait_texture(GameData.portrait)
	var lvl := GameData.level_for_kills(GameData.stat_kills)
	_ov_level_lbl.text = "Level %d" % lvl
	var into := GameData.kills_into_level(GameData.stat_kills)
	_ov_xp_lbl.text = "%d / 50" % into
	_ov_xp_fill.offset_right = XP_TRACK_W * float(into) / 50.0
	_ov_kills_lbl.text = str(GameData.stat_kills)
	_ov_wins_lbl.text = str(GameData.stat_wins)
	var kd := float(GameData.stat_kills) / float(maxi(GameData.stat_deaths, 1))
	_ov_kd_lbl.text = "%.2f" % kd


func _build_customize() -> void:
	m._custom_panel = m.menu_ui._panel()
	var box = m.menu_ui._vbox(m._custom_panel, 12)
	box.add_child(m.menu_ui._title_label("CUSTOMIZATION", 30))
	# Portrait preview + name.
	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 14)
	box.add_child(preview_row)
	m._portrait_tex = TextureRect.new()
	m._portrait_tex.custom_minimum_size = Vector2(96, 128)
	m._portrait_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	m._portrait_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_row.add_child(m._portrait_tex)
	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(56, 56)
	m.menu_ui._style_button(prev_btn, 24, 56)
	prev_btn.pressed.connect(_on_portrait_prev)
	preview_row.add_child(prev_btn)
	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(56, 56)
	m.menu_ui._style_button(next_btn, 24, 56)
	next_btn.pressed.connect(_on_portrait_next)
	preview_row.add_child(next_btn)
	m._name_input = LineEdit.new()
	m._name_input.placeholder_text = "Your name"
	m._name_input.text = GameData.player_name
	m._name_input.max_length = 12
	m._name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m._name_input.custom_minimum_size = Vector2(0, 56)
	m._name_input.add_theme_font_size_override("font_size", 22)
	m._name_input.text_changed.connect(_on_name_changed)
	preview_row.add_child(m._name_input)
	_update_portrait()
	# Colour choice.
	box.add_child(m.menu_ui._section_label("Colour"))
	var color_row := HBoxContainer.new()
	color_row.add_theme_constant_override("separation", 8)
	box.add_child(color_row)
	for i in GameData.COLOR_NAMES.size():
		var b := Button.new()
		b.text = GameData.COLOR_NAMES[i]
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m.menu_ui._style_button(b, 20, 56)
		b.pressed.connect(_on_color_pressed.bind(i))
		color_row.add_child(b)
		m._color_buttons.append(b)
	_refresh_customize_buttons()
	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.custom_minimum_size = Vector2(0, 56)
	m.menu_ui._style_button(back_btn, 22, 56)
	back_btn.pressed.connect(func() -> void: m.menu_ui._click(); m.menu_ui._show_only(m._menu_panel))
	box.add_child(back_btn)


func _on_name_changed(text: String) -> void:
	GameData.player_name = text.strip_edges() if text.strip_edges() != "" else "Player"
	GameData.save_settings()


func _on_color_pressed(i: int) -> void:
	m.menu_ui._click()
	GameData.color_index = i
	GameData.save_settings()
	_refresh_customize_buttons()


func _refresh_customize_buttons() -> void:
	for i in m._color_buttons.size():
		var b: Button = m._color_buttons[i]
		b.text = ("✓ " if i == GameData.color_index else "") + GameData.COLOR_NAMES[i]
		m.menu_ui._style_selected(b, i == GameData.color_index, 20)


func _on_portrait_prev() -> void:
	m.menu_ui._click()
	GameData.portrait = (GameData.portrait + 19) % 20
	GameData.save_settings()
	_update_portrait()


func _on_portrait_next() -> void:
	m.menu_ui._click()
	GameData.portrait = (GameData.portrait + 1) % 20
	GameData.save_settings()
	_update_portrait()


# Phase 4 — portraits 0-14 are the original soldier variants;
# 15-19 are the Sky Brawl robot colour variants (lobby select only —
# single static frames, never the in-game sprite).
func _portrait_texture(i: int) -> Texture2D:
	var idx := clampi(i, 0, 19)
	if idx < 15:
		return load("res://assets/characters/alt_%02d.png" % idx)
	return load("res://assets/skybrawl/characters/character_%03d.png" % (idx - 14))


func _update_portrait() -> void:
	if m._portrait_tex == null:
		return
	m._portrait_tex.texture = _portrait_texture(GameData.portrait)


func _build_settings() -> void:
	m._settings_panel = m.menu_ui._panel()
	var box = m.menu_ui._vbox(m._settings_panel, 12)
	# Tall content scrolls (same pattern as the lobby).
	var scroll := ScrollContainer.new()
	m._settings_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 12)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	box = inner
	box.add_child(m.menu_ui._title_label("SETTINGS", 30))
	box.add_child(m.menu_ui._section_label("Audio"))
	box.add_child(_slider_row("Sound volume", GameData.sfx_volume, _on_sfx_changed))
	box.add_child(_slider_row("Music volume", GameData.music_volume, _on_music_changed))
	# Phase 6: music on/off (separate from volume — off stops the
	# track entirely; on resumes the menu track).
	m._music_check = CheckButton.new()
	m._music_check.text = "Music on"
	m._music_check.add_theme_font_size_override("font_size", 20)
	m._music_check.button_pressed = GameData.music_enabled
	m._music_check.toggled.connect(_on_music_enabled_toggled)
	box.add_child(m._music_check)
	# QA-128 (v3.11): SFX on/off (separate from volume — off mutes
	# every sound effect, music keeps playing).
	m._sfx_check = CheckButton.new()
	m._sfx_check.text = "Sound effects on"
	m._sfx_check.add_theme_font_size_override("font_size", 20)
	m._sfx_check.button_pressed = GameData.sfx_enabled
	m._sfx_check.toggled.connect(_on_sfx_enabled_toggled)
	box.add_child(m._sfx_check)
	box.add_child(m.menu_ui._section_label("Controls"))
	box.add_child(_slider_row("Control sensitivity", GameData.sensitivity, _on_sensitivity_changed, 0.5, 2.0))
	# Controller layout presets (Default / Left-handed / Compact) —
	# moves the sticks and the grenade / switch / reload / ping
	# buttons. Saved like the other controls settings and applied
	# when the next match builds its HUD.
	var layout_row := HBoxContainer.new()
	layout_row.add_theme_constant_override("separation", 10)
	var layout_lbl := Label.new()
	layout_lbl.text = "Controller layout"
	layout_lbl.custom_minimum_size = Vector2(190, 0)
	layout_row.add_child(layout_lbl)
	m._layout_option = OptionButton.new()
	for i in GameData.LAYOUT_NAMES.size():
		m._layout_option.add_item(GameData.LAYOUT_NAMES[i], i)
	m._layout_option.selected = GameData.normalize_controller_layout(GameData.controller_layout)
	m._layout_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m._layout_option.item_selected.connect(_on_layout_changed)
	layout_row.add_child(m._layout_option)
	box.add_child(layout_row)
	# v3.2: the FIRE button is gone — the right stick aims AND fires
	# (CONTROLS_CHANGE.md). No size/side setting remains.
	var controls_note := Label.new()
	controls_note.text = "Controls: left stick moves, push up to jump / fly, right stick aims and shoots."
	controls_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls_note.add_theme_font_override("font", m.FONT_BODY)
	controls_note.add_theme_font_size_override("font_size", 18)
	controls_note.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	box.add_child(controls_note)
	m._fps_check = CheckButton.new()
	m._fps_check.text = "Show FPS counter (in matches)"
	m._fps_check.add_theme_font_size_override("font_size", 20)
	m._fps_check.button_pressed = GameData.show_fps
	m._fps_check.toggled.connect(_on_fps_toggled)
	box.add_child(m._fps_check)
	m._invert_check = CheckButton.new()
	m._invert_check.text = "Invert aim (up = down)"
	m._invert_check.add_theme_font_size_override("font_size", 20)
	m._invert_check.button_pressed = GameData.invert_aim
	m._invert_check.toggled.connect(_on_invert_toggled)
	box.add_child(m._invert_check)
	# Phase 6: music attribution (CC BY 4.0 — must appear in-game).
	box.add_child(m.menu_ui._section_label("Music credits"))
	var credits := Label.new()
	credits.text = GameData.MUSIC_CREDITS
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits.add_theme_font_size_override("font_size", 18)
	credits.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	box.add_child(credits)
	var font_credit := Label.new()
	font_credit.text = "Orbitron © 2018 The Orbitron Project Authors, Rajdhani © 2014 Indian Type Foundry — SIL Open Font License 1.1"
	font_credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	font_credit.add_theme_font_override("font", m.FONT_BODY)
	font_credit.add_theme_font_size_override("font_size", 16)
	font_credit.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	box.add_child(font_credit)
	# v3.2 QA-047: privacy policy in-app (Play compliance). The full
	# policy is also in PRIVACY_POLICY.md in the project.
	box.add_child(m.menu_ui._section_label("Privacy"))
	var privacy_lbl := Label.new()
	privacy_lbl.text = "Sky Raiders collects no personal data. No accounts, no sign-in, no ads, no analytics, no tracking. Phones talk directly to each other over your Wi-Fi (LAN) only — nothing is sent to the internet or any server. Settings (name, controls, volume) stay on your phone."
	privacy_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	privacy_lbl.add_theme_font_override("font", m.FONT_BODY)
	privacy_lbl.add_theme_font_size_override("font_size", 18)
	privacy_lbl.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	box.add_child(privacy_lbl)
	var version_lbl := Label.new()
	version_lbl.text = "Sky Raiders v" + GameData.BUILD_VERSION + "  •  LAN only — no accounts, no servers" # v3.11: was hardcoded "v3.6" — now follows BUILD_VERSION so it can never go stale again
	version_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	version_lbl.add_theme_font_size_override("font_size", 18)
	version_lbl.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	box.add_child(version_lbl)
	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.custom_minimum_size = Vector2(0, 56)
	m.menu_ui._style_button(back_btn, 22, 56)
	back_btn.pressed.connect(func() -> void: m.menu_ui._click(); m.menu_ui._show_only(m._menu_panel))
	box.add_child(back_btn)
	m.menu_ui._connect_scroll_button(back_btn, m._settings_scroll)


func _slider_row(label_text: String, value: float, on_change: Callable, min_v: float = 0.0, max_v: float = 1.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(190, 0)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 0.05
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(on_change)
	row.add_child(slider)
	return row


func _on_sfx_changed(v: float) -> void:
	GameData.sfx_volume = v
	GameData.save_settings()
	if m._audio != null:
		m._audio.set_volumes(GameData.sfx_volume, GameData.music_volume)


func _on_music_changed(v: float) -> void:
	GameData.music_volume = v
	GameData.save_settings()
	if m._audio != null:
		m._audio.set_volumes(GameData.sfx_volume, GameData.music_volume)


func _on_sensitivity_changed(v: float) -> void:
	GameData.sensitivity = v
	GameData.save_settings()


func _on_layout_changed(idx: int) -> void:
	GameData.controller_layout = GameData.normalize_controller_layout(idx)
	GameData.save_settings()


func _on_music_enabled_toggled(on: bool) -> void:
	GameData.music_enabled = on
	GameData.save_settings()
	if m._audio != null:
		m._audio.set_music_enabled(on)


func _on_sfx_enabled_toggled(on: bool) -> void:
	# QA-128 (v3.11): SFX mute toggle — stops any playing SFX and
	# makes audio.play() a no-op until turned back on.
	GameData.sfx_enabled = on
	GameData.save_settings()
	if m._audio != null:
		m._audio.set_sfx_enabled(on)


func _on_fps_toggled(on: bool) -> void:
	GameData.show_fps = on
	GameData.save_settings()


func _on_invert_toggled(on: bool) -> void:
	GameData.invert_aim = on
	GameData.save_settings()

