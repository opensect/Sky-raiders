class_name MenuMultiplayer
extends RefCounted


# QA-140 (v3.15): extracted from main.gd. This module owns no
# state of its own except the vars listed below: every other
# field it reads or writes lives on the owner and is reached
# through `m` (dependency injection).


var m # the owner (main.gd)

# The two form boxes (set in _build_multiplayer): _pin_lan_text
# walks only these, so text outside the frames is never touched.
var _create_box: VBoxContainer
var _join_box: VBoxContainer

# Private-room password prompt (simplified join, Vijay): the
# overlay, its input and labels, and the room the prompt is for.
# _pending_join_room is cleared when the join succeeds
# (_on_connected) or the prompt is cancelled — it is what lets a
# wrong password re-open the prompt with "Wrong password" instead
# of dropping the player back to the list with nothing to tap.
var _pw_overlay: Control
var _pw_input: LineEdit
var _pw_room_lbl: Label
var _pw_err_lbl: Label
var _pending_join_room: Dictionary = {}


# LAN Play rebuild (v4.3, Vijay's frames + layout mockup).
# The screen is built from his three images, not from code-drawn
# panels: the landscape is the background (lan_bg.png, 1280x720,
# no distortion — the source is 16:9), the frames/buttons are
# sliced out of his frames image (checker removed by border
# flood-fill, same technique as the home-page logo) and the layout
# follows his mockup — title top-left with the Wi-Fi note under
# it, your-IP bar top-centre, REFRESH top-right, CREATE A ROOM
# left, JOIN A ROOM right, the AVAILABLE ROOMS list inside the
# join panel, BACK / CANCEL / Online pill along the bottom. The
# big blue JOIN ROOM button from the frames image is NOT used
# (the mockup has no such button — joining is JOIN / JOIN CODE /
# tapping a room / QUICK LAN MATCH); it was erased from the
# join-panel texture. Look/layout only: every control below is
# the same node with the same handler as before, so the
# create/join/refresh/quick-match flows and the back behaviour
# are unchanged.
const LAN_BG_TEX: Texture2D = preload("res://assets/ui/lan/lan_bg.png")
const LAN_TITLE_TEX: Texture2D = preload("res://assets/ui/lan/lan_title.png")
const LAN_PANEL_CREATE_TEX: Texture2D = preload("res://assets/ui/lan/lan_panel_create.png")
const LAN_PANEL_JOIN_TEX: Texture2D = preload("res://assets/ui/lan/lan_panel_join.png")
const LAN_BTN_CREATE_TEX: Texture2D = preload("res://assets/ui/lan/lan_btn_create.png")
const LAN_BTN_REFRESH_TEX: Texture2D = preload("res://assets/ui/lan/lan_btn_refresh.png")
const LAN_BTN_BACK_TEX: Texture2D = preload("res://assets/ui/lan/lan_btn_back.png")
const LAN_BTN_CANCEL_TEX: Texture2D = preload("res://assets/ui/lan/lan_btn_cancel.png")
const LAN_PILL_ONLINE_TEX: Texture2D = preload("res://assets/ui/lan/lan_pill_online.png")
const LAN_TAB_ROOMS_TEX: Texture2D = preload("res://assets/ui/lan/lan_tab_rooms.png")
const LAN_WIFI_TEX: Texture2D = preload("res://assets/ui/lan/wifi.svg")

# Uniform in-frame text (v4.3 tweaks, Vijay): every label, hint,
# field text and button text inside the two panels is one size —
# 18 px. Text OUTSIDE the frames (title, Wi-Fi note, IP bar,
# REFRESH, BACK/CANCEL, Online pill) keeps its own size.
# Fields are 36 px tall with a 16 px left inset so the text sits
# with clear padding and is never clipped at the left border.
# Buttons beside the fields are 36 px, the stepper − / + 28 px,
# QUICK LAN MATCH is 36 px. Form insets are 40 px on both panels
# so no control crowds the frame edges. Row separation inside the
# forms is 8 px.
# JOIN panel (simplified, Vijay): no Host IP field, no standalone
# password field — joining is tap a room, room code + JOIN CODE,
# or QUICK LAN MATCH. A private room asks for its password in a
# popup at join time (see _show_password_prompt). The rooms-list
# viewport takes the freed space: 240 px so exactly five 40 px
# room cards show (card pitch 48 px) — no half-cut card at the
# bottom of the list, and the empty-state label (55 px) fits.
const LAN_TEXT_SIZE := 18
const LAN_FIELD_H := 36
const LAN_BTN_H := 36
const LAN_STEPPER_H := 28
const LAN_FORM_INSET := 40
const LAN_ROW_SEP := 8
# the frames are never stretched: create 716x595 -> 602x500, join
# 641x592 -> 541x500, both 500 tall, tops aligned at y=136.
# CREATE ROOM is the sliced yellow button scaled down a little
# (500x104, centred on the old 548x116 spot) — the button baked
# into the create-panel art was erased from the texture first, so
# no baked art shows around it.
const LAN_TITLE_RECT := Rect2(12, 8, 445, 86)
const LAN_NOTE_RECT := Rect2(70, 100, 480, 36)
# IP bar: centred in the gap between the title (ends x=457) and
# REFRESH (starts 130 px from the right edge) — gap centre is
# 163.5 px right of the screen centre, so x=521 at 1280 (was 575,
# which sat 118 px off the title and only 10 px off REFRESH).
# Placed with _place_group, so it stays centred in that gap at
# any width instead of drifting to one side.
const LAN_IP_BAR_RECT := Rect2(521, 28, 565, 46)
const LAN_REFRESH_RECT := Rect2(1150, 24, 118, 47)
# The two panels form one centred group 1167 px wide (602 + 24 px
# gap + 541) — placed with _place_group, so the outer left/right
# margins stay equal at any width (56/57 at 1280, 216/217 at
# 1600) while the gap, the panel sizes and every inner rect stay
# exactly where they are relative to their panel. The bottom row
# (BACK / CANCEL / status / Online) is placed with the same group
# so it stays aligned under the panels.
const LAN_CREATE_PANEL_RECT := Rect2(56, 136, 602, 500)
const LAN_JOIN_PANEL_RECT := Rect2(682, 136, 541, 500)
const LAN_CREATE_FORM_RECT := Rect2(96, 228, 522, 268)
const LAN_JOIN_FORM_RECT := Rect2(722, 228, 461, 382)
const LAN_CREATE_BTN_RECT := Rect2(107, 510, 500, 104)
const LAN_BACK_RECT := Rect2(56, 648, 124, 46)
const LAN_CANCEL_RECT := Rect2(190, 648, 118, 45)
const LAN_ONLINE_RECT := Rect2(1085, 650, 140, 41)
const LAN_STATUS_RECT := Rect2(320, 650, 750, 42)
# Design screen centre (1280x720): _place_group anchors a rect
# to the screen centre, so its design offsets are measured from
# here and the rect is identical at 1280.
const GROUP_CENTRE_X := 640.0


func _init(owner) -> void:
	m = owner


# Absolute placement (same pattern as the home page): the root is
# a plain Control, so these rects stay exactly where they are put.
func _place(c: Control, rect: Rect2) -> void:
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.offset_left = rect.position.x
	c.offset_top = rect.position.y
	c.offset_right = rect.position.x + rect.size.x
	c.offset_bottom = rect.position.y + rect.size.y


# Centred-group placement (LAN symmetry, Vijay): anchor the
# control to the screen centre (anchor_left/right = 0.5) with
# offsets measured from the design centre (GROUP_CENTRE_X). At
# 1280 the rect is identical to the design value; on a wider
# screen the whole group shifts right by (W - 1280) / 2, so the
# outer margins stay equal and the gap never changes. Top and
# bottom are unchanged (anchor_top/bottom = 0).
func _place_group(c: Control, rect: Rect2) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = rect.position.x - GROUP_CENTRE_X
	c.offset_top = rect.position.y
	c.offset_right = rect.position.x - GROUP_CENTRE_X + rect.size.x
	c.offset_bottom = rect.position.y + rect.size.y


func _tex_rect(tex: Texture2D, rect: Rect2, group: bool = false) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if group:
		_place_group(t, rect)
	else:
		_place(t, rect)
	return t


func _abs_vbox(parent: Control, rect: Rect2, sep: int, group: bool = false) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	if group:
		_place_group(v, rect)
	else:
		_place(v, rect)
	parent.add_child(v)
	return v


# Compact button (v4.3 tweaks, Vijay): _style_button's
# styleboxes carry 10-12 px top/bottom content margins, so a
# plain styled button bottoms out at ~47-56 px even with a small
# min_h. The LAN fields are 36 px tall (LAN_FIELD_H), so the
# buttons that sit beside them (JOIN / JOIN CODE) and QUICK LAN
# MATCH get slimmed-down cut-accent styleboxes here (same look,
# small margins) at 36 px (LAN_BTN_H) — and the stepper − / +
# use the 28 px form (LAN_STEPPER_H) on the label row.
func _compact_button(b: Button, font_size: int, min_w: int, h: int = 36, vmargin: int = 5, hmargin: int = 14) -> void:
	m.menu_ui._style_button(b, font_size, h, true)
	for kind in ["normal", "hover", "pressed", "disabled"]:
		var sb: GoStyleBoxCut = m.menu_ui._cut_accent_stylebox()
		sb.content_margin_left = hmargin
		sb.content_margin_right = hmargin
		sb.content_margin_top = vmargin
		sb.content_margin_bottom = vmargin
		if kind == "hover":
			sb.bg_color = Color(0.2, 0.95, 1.0)
		elif kind == "pressed":
			sb.bg_color = Color(0.05, 0.6, 0.7)
		elif kind == "disabled":
			sb.bg_color = Color(0.06, 0.09, 0.14, 0.6)
			sb.border_color = Color(0.2, 0.3, 0.4, 0.4)
		b.add_theme_stylebox_override(kind, sb)
	b.custom_minimum_size = Vector2(min_w, h)


# Field face (v4.3 tweaks, Vijay): one uniform field size
# (LAN_FIELD_H tall) with proper padding on all sides — a 16 px
# left inset so the text starts with a clear margin from the
# left border and is never clipped, 16 px right, 5 px top/bottom
# so the text sits with breathing room vertically too.
# The theme's LineEdit face renders a 36 px minimum as 48 px tall
# with only a ~4 px left inset — too tall, too tight. Duplicate
# the theme face, pin the margins, apply to every state. (The
# face is the theme's own StyleBox subclass — margins are plain
# StyleBox properties, so this works for any face type.)
func _field_style(le: LineEdit) -> void:
	le.add_theme_font_size_override("font_size", LAN_TEXT_SIZE)
	for state in ["normal", "focus", "read_only"]:
		var base: StyleBox = le.get_theme_stylebox(state)
		var sb: StyleBox
		if base != null:
			sb = base.duplicate()
		else:
			var flat := StyleBoxFlat.new()
			flat.bg_color = Color(0.05, 0.09, 0.16, 0.95)
			flat.border_color = Color(0.24, 0.56, 0.71, 0.8)
			flat.set_border_width_all(1)
			sb = flat
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		le.add_theme_stylebox_override(state, sb)
	le.custom_minimum_size = Vector2(le.custom_minimum_size.x, LAN_FIELD_H)


# Uniform in-frame text (v4.3 tweaks, Vijay): walk the two form
# boxes and pin every label, hint, field and button to
# LAN_TEXT_SIZE. Called at the end of the build and on every open
# (_on_lan_pressed) so a theme refresh can never silently put the
# GoField labels/hints back to their small role sizes. Only the
# panels' forms are walked — nothing outside the frames changes.
func _pin_lan_text() -> void:
	for box in [_create_box, _join_box]:
		if box != null:
			_pin_lan_text_in(box)
	# Field faces too: an error-clear cycle strips the stylebox
	# overrides (GoField._paint_control), so re-pin them on open.
	for le in [m._room_name_input, m._room_password_input, m._room_code_input]:
		if le != null:
			_field_style(le)


func _pin_lan_text_in(node: Node) -> void:
	for c in node.get_children():
		if c is Label or c is Button or c is LineEdit:
			(c as Control).add_theme_font_size_override("font_size", LAN_TEXT_SIZE)
		_pin_lan_text_in(c)


func _lan_pill_stylebox() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.12, 0.20, 0.95)
	sb.border_color = Color(0.24, 0.56, 0.71, 0.8)
	sb.set_border_width_all(1)
	sb.corner_radius_top_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


# The Online pill is bright when this phone has a Wi-Fi IP and
# dimmed when it does not (no Wi-Fi, no LAN). Refreshed at build
# and every time the LAN screen is opened (_on_lan_pressed).
func _refresh_online_pill() -> void:
	if m._mp_online == null:
		return
	var online: bool = LanDiscovery.lan_ip() != ""
	m._mp_online.modulate = Color.WHITE if online else Color(0.45, 0.45, 0.45, 0.9)


func _build_multiplayer() -> void:
	# The panel is transparent and full-rect (offsets zeroed — the
	# default _panel() insets 16/12, which would shift every rect).
	# One plain Control root holds the background, the panels and
	# every control; a plain Control does not rearrange its
	# children, so the absolute rects below stay exactly where
	# they are put.
	m._mp_panel = m.menu_ui._panel(Color(0.07, 0.11, 0.18, 0.96), true)
	m._mp_panel.offset_left = 0
	m._mp_panel.offset_top = 0
	m._mp_panel.offset_right = 0
	m._mp_panel.offset_bottom = 0
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m._mp_panel.add_child(root)

	# Background: Vijay's landscape, 1280x720, no distortion.
	var bg := TextureRect.new()
	bg.texture = LAN_BG_TEX
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)

	# Title banner top-left (sliced "LAN PLAY" art).
	root.add_child(_tex_rect(LAN_TITLE_TEX, LAN_TITLE_RECT))

	# Wi-Fi note pill under the title (same words as before).
	var note := PanelContainer.new()
	note.add_theme_stylebox_override("panel", _lan_pill_stylebox())
	_place(note, LAN_NOTE_RECT)
	var note_lbl := Label.new()
	note_lbl.text = "All phones must be on the same Wi-Fi network (or one phone's hotspot)."
	note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note_lbl.add_theme_font_override("font", m.FONT_BODY)
	note_lbl.add_theme_font_size_override("font_size", 16)
	note_lbl.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	note.add_child(note_lbl)
	root.add_child(note)

	# Your-IP bar top-centre (wifi icon + the live IP label).
	# Centred in the gap between the title and REFRESH (see
	# LAN_IP_BAR_RECT) — _place_group keeps it there at any width.
	# The text is set by _update_my_ip_label (real current Wi-Fi
	# IP from LanDiscovery — never a hardcoded address).
	var ip_bar := PanelContainer.new()
	ip_bar.add_theme_stylebox_override("panel", _lan_pill_stylebox())
	_place_group(ip_bar, LAN_IP_BAR_RECT)
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	ip_bar.add_child(ip_row)
	var wifi_icon := TextureRect.new()
	wifi_icon.texture = LAN_WIFI_TEX
	wifi_icon.custom_minimum_size = Vector2(26, 26)
	wifi_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wifi_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wifi_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ip_row.add_child(wifi_icon)
	m._my_ip_label = Label.new()
	m._my_ip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m._my_ip_label.clip_contents = true
	m._my_ip_label.add_theme_font_override("font", m.FONT_BODY)
	m._my_ip_label.add_theme_font_size_override("font_size", 16)
	m._my_ip_label.add_theme_color_override("font_color", m.UI_FONT)
	m._my_ip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(m._my_ip_label)
	root.add_child(ip_bar)

	# REFRESH top-right (sliced art) — re-scans for rooms.
	# Right-anchored (12 px margin, same as the title's left
	# margin) so it stays at the right edge at any width.
	var refresh_btn: TextureButton = m.menu_screens._texture_button(LAN_REFRESH_RECT, LAN_BTN_REFRESH_TEX, true)
	refresh_btn.pressed.connect(m._on_refresh_pressed)
	root.add_child(refresh_btn)

	# --- CREATE A ROOM panel (left) ---
	root.add_child(_tex_rect(LAN_PANEL_CREATE_TEX, LAN_CREATE_PANEL_RECT, true))
	var create_box := _abs_vbox(root, LAN_CREATE_FORM_RECT, LAN_ROW_SEP, true)
	_create_box = create_box
	# (No sub-line under the header tab: the tab art already says
	# "CREATE A ROOM", and the form must start below the tab's
	# bottom edge at y~219 — there is no room for an extra line
	# before the CREATE ROOM button.)
	m._room_name_input = LineEdit.new()
	m._room_name_input.placeholder_text = "Room name, e.g. Tharun's Room"
	m._room_name_input.text = GameData.room_name
	# QA-145 (v4.1, Worker V): the saved default is just "Room",
	# so every room in the list looked identical until you read
	# the host name. If the name was never changed from the
	# default and the player has a real name, prefill "<name>'s
	# Room" instead — zero extra taps, rooms tell apart at a
	# glance. The saved value only changes when the room is
	# created (the create handler reads this field).
	if GameData.room_name == "Room" and GameData.player_name != "" and GameData.player_name != "Player":
		m._room_name_input.text = GameData.player_name + "'s Room"
	# (Field face is pinned at the end of the build — GoField's
	# error painter strips stylebox overrides when the field is
	# wrapped / enters the tree, so an early call would be wiped.)
	var name_field = GoField.make("Room name", m._room_name_input, "Friends see this name")
	name_field.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_field.hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	create_box.add_child(name_field)
	# MAX PLAYERS stepper (v4.3 tweaks, Vijay): − / value / + on
	# the same row as the label, stepping by 2 between 2 and 12.
	# It writes GameData.max_players exactly like the old
	# 2/4/6/8/10/12 selector did, so hosting and the lobby
	# display are unchanged.
	var max_row := HBoxContainer.new()
	max_row.add_theme_constant_override("separation", 10)
	create_box.add_child(max_row)
	var max_cap := Label.new()
	max_cap.text = "MAX PLAYERS"
	max_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	max_cap.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	max_cap.add_theme_font_size_override("font_size", 18)
	max_cap.add_theme_color_override("font_color", m.UI_FONT)
	max_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	max_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	max_row.add_child(max_cap)
	m._max_minus_btn = Button.new()
	m._max_minus_btn.text = "-"
	_compact_button(m._max_minus_btn, LAN_TEXT_SIZE, 28, LAN_STEPPER_H, 2, 6)
	m._max_minus_btn.pressed.connect(m._on_max_stepped.bind(-1))
	max_row.add_child(m._max_minus_btn)
	m._max_value_label = Label.new()
	m._max_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m._max_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m._max_value_label.custom_minimum_size = Vector2(28, LAN_STEPPER_H)
	m._max_value_label.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	m._max_value_label.add_theme_font_size_override("font_size", LAN_TEXT_SIZE)
	m._max_value_label.add_theme_color_override("font_color", m.UI_FONT)
	max_row.add_child(m._max_value_label)
	m._max_plus_btn = Button.new()
	m._max_plus_btn.text = "+"
	_compact_button(m._max_plus_btn, LAN_TEXT_SIZE, 28, LAN_STEPPER_H, 2, 6)
	m._max_plus_btn.pressed.connect(m._on_max_stepped.bind(1))
	max_row.add_child(m._max_plus_btn)
	# QA-098 (v3.7): the create form picks the mode up front in
	# the lobby, not here. QA-102 (v3.8): the map pick was
	# REMOVED from the create form (user: "remove map selection
	# while creating room") — the host picks the map in the lobby.
	# GameData.map_id keeps its default (0 = Ironfall) until the
	# host changes it on a lobby map card.
	# The password input is created BEFORE the Private switch:
	# flipping the switch calls _on_private_toggled, which greys
	# the password field out when Private is off — and the field
	# must already exist when that runs at build time.
	m._room_password_input = LineEdit.new()
	m._room_password_input.placeholder_text = "Room password (if private)"
	m._room_password_input.text = GameData.room_password
	m._room_password_input.secret = true # v3.6: a password field masks what you type (was plain text)
	m._room_password_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var priv_row := HBoxContainer.new()
	priv_row.add_theme_constant_override("separation", 10)
	create_box.add_child(priv_row)
	var priv_lbl := Label.new()
	priv_lbl.text = "Private room"
	priv_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	priv_lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	priv_lbl.add_theme_font_size_override("font_size", LAN_TEXT_SIZE)
	priv_lbl.add_theme_color_override("font_color", m.UI_FONT)
	priv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	priv_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	priv_row.add_child(priv_lbl)
	m._private_check = GoSwitch.new()
	m._private_check.custom_minimum_size = Vector2(56, 36)
	m._private_check.button_pressed = GameData.room_private
	m._private_check.toggled.connect(m._on_private_toggled)
	priv_row.add_child(m._private_check)
	var pw_field = GoField.make("Password", m._room_password_input, "")
	pw_field.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pw_field.hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	create_box.add_child(pw_field)
	# CREATE ROOM (sliced yellow art, scaled down a little from the
	# old 548x116 and centred on the same spot) — the button baked
	# into the create-panel art was erased from the texture, so no
	# baked art shows around the smaller button. Press animation
	# gives tap feedback.
	var create_btn: TextureButton = m.menu_screens._texture_button(LAN_CREATE_BTN_RECT, LAN_BTN_CREATE_TEX)
	create_btn.pressed.connect(m._on_create_room_pressed)
	_place_group(create_btn, LAN_CREATE_BTN_RECT)
	root.add_child(create_btn)
	m._on_private_toggled(GameData.room_private) # grey the password field out when Private starts off

	# --- JOIN A ROOM panel (right) ---
	# Simplified (Vijay): NO Host IP field, NO JOIN button, NO
	# standalone password field — nobody types an IP or a password
	# up front. Joining is: tap a room in the list, room code +
	# JOIN CODE, or QUICK LAN MATCH. A private room asks for its
	# password in a popup at join time (see _show_password_prompt
	# below and _request_join_room in menu_net — the host still
	# validates the password in register_lobby_player, so no new
	# auth flow was invented). With the two rows gone the code row
	# is first in the form, so it lines up with the create form's
	# first field (both forms start at y=224) and the rooms list
	# takes the freed space.
	root.add_child(_tex_rect(LAN_PANEL_JOIN_TEX, LAN_JOIN_PANEL_RECT, true))
	var join_box := _abs_vbox(root, LAN_JOIN_FORM_RECT, LAN_ROW_SEP, true)
	_join_box = join_box
	# QA-078: join by room code — the host reads the code out
	# (it is on the lobby's host-IP chip) and a friend types it
	# here instead of the IP. LAN-local only: the code is looked
	# up in the discovered-room list on this Wi-Fi, no server.
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	join_box.add_child(code_row)
	m._room_code_input = LineEdit.new()
	m._room_code_input.placeholder_text = "Room code, e.g. FRAG-1234"
	m._room_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var code_field = GoField.make("Room code", m._room_code_input, "")
	code_field.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	code_field.hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	code_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(code_field)
	var code_btn := Button.new()
	code_btn.text = "JOIN CODE"
	code_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	_compact_button(code_btn, LAN_TEXT_SIZE, 112, LAN_BTN_H)
	code_btn.pressed.connect(m._on_join_code_pressed)
	code_row.add_child(code_btn)
	# AVAILABLE ROOMS header (sliced tab art) above the live list.
	var rooms_tab := TextureRect.new()
	rooms_tab.texture = LAN_TAB_ROOMS_TEX
	rooms_tab.custom_minimum_size = Vector2(260, 40)
	rooms_tab.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rooms_tab.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rooms_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	join_box.add_child(rooms_tab)
	# Room list: the list scrolls inside the join panel when
	# discovery finds more rooms than fit (the page itself never
	# scrolls). _mp_scroll is the list scroll — the scroll test
	# and _refresh_room_list both drive it, so the name stays.
	m._mp_scroll = ScrollContainer.new()
	m._mp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	m._mp_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	m._mp_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m._mp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_box.add_child(m._mp_scroll)
	m._host_buttons = VBoxContainer.new()
	m._host_buttons.add_theme_constant_override("separation", 8)
	m._host_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m._mp_scroll.add_child(m._host_buttons)
	# QUICK LAN MATCH at the bottom of the join panel, below the
	# rooms list — the flow already exists (menu_net.
	# _on_quick_match_pressed: joins the first open lobby room),
	# so this wires straight to it; nothing new was invented.
	# (The mockup shows it as a tab at the panel's top-right, but
	# the sliced join panel is narrower than the mockup's, so the
	# tab would cover the "JOIN A ROOM" header text there — it
	# sits at the bottom of the panel instead, where it was in
	# the previous layout.)
	# Small and centred (Vijay): a modest secondary action, not a
	# full-width hero — SHRINK_CENTER puts it in the middle of the
	# form column, on the same 36 px grid as everything else.
	var quick_btn := Button.new()
	quick_btn.text = "QUICK LAN MATCH"
	quick_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_compact_button(quick_btn, LAN_TEXT_SIZE, 260, LAN_BTN_H)
	quick_btn.pressed.connect(m._on_quick_match_pressed)
	join_box.add_child(quick_btn)

	# --- Bottom row: BACK / CANCEL / status / Online ---
	# Placed with the panel group so they stay aligned under the
	# panels at any width (BACK/CANCEL under the create panel's
	# left edge, Online under the join panel's right edge).
	# BACK and CANCEL both return to the main menu (the same
	# behaviour the old Back button had).
	var back_btn: TextureButton = m.menu_screens._texture_button(LAN_BACK_RECT, LAN_BTN_BACK_TEX)
	back_btn.pressed.connect(func() -> void: m.menu_ui._click(); m.menu_ui._show_only(m._menu_panel))
	_place_group(back_btn, LAN_BACK_RECT)
	root.add_child(back_btn)
	var cancel_btn: TextureButton = m.menu_screens._texture_button(LAN_CANCEL_RECT, LAN_BTN_CANCEL_TEX)
	cancel_btn.pressed.connect(func() -> void: m.menu_ui._click(); m.menu_ui._show_only(m._menu_panel))
	_place_group(cancel_btn, LAN_CANCEL_RECT)
	root.add_child(cancel_btn)
	m._status = Label.new()
	m._status.text = ""
	m._status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m._status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m._status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m._status.add_theme_font_override("font", m.FONT_BODY)
	m._status.add_theme_font_size_override("font_size", 18)
	m._status.add_theme_color_override("font_color", m.UI_FONT)
	_place_group(m._status, LAN_STATUS_RECT)
	root.add_child(m._status)
	# Online pill (sliced art); dimmed when this phone has no
	# Wi-Fi IP. Refreshed here and on every open (see above).
	m._mp_online = _tex_rect(LAN_PILL_ONLINE_TEX, LAN_ONLINE_RECT, true)
	root.add_child(m._mp_online)
	# Private-room password prompt (hidden until a private room is
	# joined — built last so it sits above everything else).
	_build_password_prompt(root)
	_refresh_online_pill()
	m._refresh_max_buttons()
	# Field faces + uniform text, pinned here at the end of the
	# build: GoField's error painter strips stylebox overrides
	# when a field is wrapped / enters the tree, and its
	# typography pass resets label/hint sizes — so both are pinned
	# only once every control is in the tree. _pin_lan_text()
	# re-pins them on every open for the same reason.
	_field_style(m._room_name_input)
	_field_style(m._room_password_input)
	_field_style(m._room_code_input)
	_field_style(_pw_input)
	_pin_lan_text()


# Private-room password prompt (simplified join, Vijay): a small
# centred dialog over the LAN art, same pattern as the quit
# confirm in menu_screens — dim blocks taps to the panel
# underneath while it is open. Shown only when the room being
# joined is private; public rooms join straight away with no
# prompt. The password itself is still validated by the HOST in
# register_lobby_player (menu_net) — this dialog only collects
# it; a wrong password comes back as join_rejected, which
# re-opens the prompt with the error so the player can retry.
func _build_password_prompt(root: Control) -> void:
	_pw_overlay = Control.new()
	_pw_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pw_overlay.visible = false
	root.add_child(_pw_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pw_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pw_overlay.add_child(center)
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
	vb.add_theme_constant_override("separation", 14)
	dialog.add_child(vb)
	vb.add_child(m.menu_ui._title_label("PRIVATE ROOM", 26))
	_pw_room_lbl = Label.new()
	_pw_room_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pw_room_lbl.add_theme_font_override("font", m.FONT_BODY)
	_pw_room_lbl.add_theme_font_size_override("font_size", LAN_TEXT_SIZE)
	vb.add_child(_pw_room_lbl)
	_pw_input = LineEdit.new()
	_pw_input.placeholder_text = "Room password"
	_pw_input.secret = true
	_pw_input.custom_minimum_size = Vector2(360, LAN_FIELD_H)
	_pw_input.add_theme_font_size_override("font_size", LAN_TEXT_SIZE)
	_pw_input.text_submitted.connect(func(_t: String) -> void: _on_pw_join_pressed())
	vb.add_child(_pw_input)
	_pw_err_lbl = Label.new()
	_pw_err_lbl.text = "Wrong password — try again."
	_pw_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pw_err_lbl.add_theme_font_override("font", m.FONT_BODY)
	_pw_err_lbl.add_theme_font_size_override("font_size", LAN_TEXT_SIZE)
	_pw_err_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	_pw_err_lbl.visible = false
	vb.add_child(_pw_err_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var join_btn := Button.new()
	join_btn.text = "JOIN"
	join_btn.custom_minimum_size = Vector2(180, 48)
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.menu_ui._style_button(join_btn, 20, 48)
	join_btn.pressed.connect(_on_pw_join_pressed)
	row.add_child(join_btn)
	var cancel_btn := Button.new()
	cancel_btn.text = "CANCEL"
	cancel_btn.custom_minimum_size = Vector2(180, 48)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.menu_ui._style_button(cancel_btn, 20, 48)
	cancel_btn.pressed.connect(_on_pw_cancel_pressed)
	row.add_child(cancel_btn)


func _show_password_prompt(room: Dictionary, wrong: bool = false) -> void:
	if _pw_overlay == null:
		return
	_pending_join_room = room
	_pw_room_lbl.text = "“%s” is private — type its password to join." % String(room.get("room_name", "Room"))
	if wrong:
		_pw_err_lbl.text = "Wrong password — try again."
	_pw_err_lbl.visible = wrong
	_pw_input.text = ""
	_pw_overlay.visible = true
	_pw_input.grab_focus()


func _hide_password_prompt() -> void:
	_pending_join_room = {}
	if _pw_overlay != null:
		_pw_overlay.visible = false


func _on_pw_join_pressed() -> void:
	if _pending_join_room.is_empty():
		return
	if _pw_input.text.strip_edges() == "":
		_pw_err_lbl.text = "Type the password first."
		_pw_err_lbl.visible = true
		return
	var ip := String(_pending_join_room.get("ip", ""))
	var pw := _pw_input.text.strip_edges()
	_pw_overlay.visible = false
	# NOTE: the pending room stays set on purpose — if the host
	# rejects the password, join_rejected re-opens this prompt
	# with the error instead of dropping the player back to the
	# list. It is cleared on a successful connect or on cancel.
	m.menu_ui._click()
	m.join_game(ip, pw)


func _on_pw_cancel_pressed() -> void:
	m.menu_ui._click()
	_hide_password_prompt()
