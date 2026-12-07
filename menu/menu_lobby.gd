class_name MenuLobby
extends RefCounted


# QA-140 (v3.15): extracted from main.gd. This module owns no
# state of its own except the vars listed below: every other
# field it reads or writes lives on the owner and is reached
# through `m` (dependency injection).


var m # the owner (main.gd)

# QA-095 (v3.7): the lobby map cards show the map's REAL art —
# the in-game far-parallax background for the 3 maps that have
# one (Ironfall, Neon City, Volcanic Cavern — same files
# game.gd uses as the far parallax layer), the
# existing thumb for the 1 map that keeps the procedural
# gradient (Pirate Island). The 960×540 backgrounds are cropped
# to the card thumbnail (COVERED), never stretched.
# Current map order: Ironfall, Neon City, Volcanic Cavern, Pirate Island, Skyfall.
const MAP_CARD_ART := {
	0: preload("res://assets/skybrawl/maps/bg_ironfall.png"),
	1: preload("res://assets/skybrawl/maps/bg_neon.png"),
	2: preload("res://assets/skybrawl/maps/bg_volcanic.png"),
	3: preload("res://assets/thumbs/thumb_pirate.png"),
	4: preload("res://assets/thumbs/thumb_skyfall.png"),
}
const TEAM_BANNER_RED: Texture2D = preload("res://assets/skyfall/SKYFALL_assets/ui/team_banner_red.png")
const TEAM_BANNER_BLUE: Texture2D = preload("res://assets/skyfall/SKYFALL_assets/ui/team_banner_blue.png")
const FONT_BODY_BOLD: Font = preload("res://assets/fonts/rajdhani/Rajdhani-Bold.ttf")

# Compact lobby (2026-12-06): Vijay's cropped UI-kit sheet
# (assets/ui/lobby/) + the LAN background, same fit as the LAN
# screen. Layout is designed at 1280x720 and centred as a group
# (menu_multiplayer._place_group), like the LAN screen.
const LOBBY_BG_TEX: Texture2D = preload("res://assets/ui/lan/lan_bg.png")
const TITLE_BAR_TEX: Texture2D = preload("res://assets/ui/lobby/title_bar_big.png")
const PANEL_LEFT_TEX: Texture2D = preload("res://assets/ui/lobby/panel_left.png")
const BAR_LONG_TEX: Texture2D = preload("res://assets/ui/lobby/bar_row2_1.png")
const BAR_MED_TEX: Texture2D = preload("res://assets/ui/lobby/bar_row2_2.png")
const MAPS_STRIP_TEX: Texture2D = preload("res://assets/ui/lobby/maps_strip.png")
const STRIP_ARROW_TEX: Texture2D = preload("res://assets/ui/lobby/strip_arrow.png")
const SEG_BAR_TEX: Texture2D = preload("res://assets/ui/lobby/seg_bar.png")
const TOGGLE_OFF_TEX: Texture2D = preload("res://assets/ui/lobby/toggle_off.png")
const TOGGLE_ON_TEX: Texture2D = preload("res://assets/ui/lobby/toggle_on.png")
const BTN_YELLOW_TEX: Texture2D = preload("res://assets/ui/lobby/btn_yellow.png")
const BTN_BLUE_TEX: Texture2D = preload("res://assets/ui/lobby/btn_blue.png")
const BTN_RED_TEX: Texture2D = preload("res://assets/ui/lobby/btn_red.png")
const LIST_ROW_TEX: Texture2D = preload("res://assets/ui/lobby/list_row.png")
const CHECK_GREEN_TEX: Texture2D = preload("res://assets/ui/lobby/check_green.png")
const CROWN_TEX: Texture2D = preload("res://assets/ui/lobby/crown.png")
const AVATAR_CARD_TEX: Texture2D = preload("res://assets/ui/lobby/avatar_card.png")
const DIVIDER_TEX: Texture2D = preload("res://assets/ui/lobby/divider.png")
const WIFI_ICON_TEX: Texture2D = preload("res://assets/ui/lobby/wifi_icon.png")
const PEOPLE_ICON_TEX: Texture2D = preload("res://assets/ui/lobby/people_icon.png")
const LOCATION_ICON_TEX: Texture2D = preload("res://assets/ui/lobby/location_icon.png")
const CLOCK_ICON_TEX: Texture2D = preload("res://assets/ui/lobby/clock_icon.png")
const FLAG_ICON_TEX: Texture2D = preload("res://assets/ui/lobby/flag_icon.png")
# Colour dots, in GameData.COLOR_NAMES order (Red, Blue, Green,
# Yellow, Purple, Orange — verified from the sheet).
const DOT_TEX := {
	0: preload("res://assets/ui/lobby/dot_red.png"),
	1: preload("res://assets/ui/lobby/dot_blue.png"),
	2: preload("res://assets/ui/lobby/dot_green.png"),
	3: preload("res://assets/ui/lobby/dot_yellow.png"),
	4: preload("res://assets/ui/lobby/dot_purple.png"),
	5: preload("res://assets/ui/lobby/dot_orange.png"),
}

# Lobby layout constants for consistent positioning
const LOBBY_TITLE_RECT := Rect2(16, 8, 480, 56)
const LOBBY_LEFT_RECT := Rect2(16, 96, 460, 552)
const LOBBY_MID_RECT := Rect2(492, 96, 448, 552)
const LOBBY_RIGHT_RECT := Rect2(956, 96, 308, 552)
# MAPS strip geometry (2026-12-06, equal padding): one inset on
# all four sides — the 30 px arrows fit inside the side padding
# (3 px clear each side) — and every card the same size, so two
# cards fit the viewport whole: 2 x 182 + 12 = 376 = 448 - 2x36.
# Strip height 210 = card 138 + 2x36; the mid column still fits
# even with the Skyfall CTF banners shown (548 of 552).
const MAPS_PAD := 36.0
const MAPS_GAP := 12.0
const MAP_CARD_W := 182.0
const MAP_CARD_H := 138.0
const MAPS_STRIP_H := 210.0
const LOBBY_READY_RECT := Rect2(16, 656, 180, 56)
const LOBBY_START_RECT := Rect2(204, 656, 640, 56)
const LOBBY_PRACTICE_RECT := Rect2(852, 656, 200, 56)
const LOBBY_LEAVE_RECT := Rect2(1060, 656, 204, 56)
const LOBBY_COL_GAP := 16.0  # Consistent gap between columns
const LOBBY_SECTION_SEP := 10.0  # Separation between sections
const LOBBY_ROW_SEP := 8.0  # Separation between rows in settings



func _init(owner) -> void:
	m = owner


func _build_lobby() -> void:
	# Compact lobby (2026-12-06, Vijay): three columns on the LAN
	# background (lan_bg.png, same fit as the LAN screen).
	#   LEFT (static, never scrolls): room info (Room / Host IP /
	#       Room code / Mode) + the player list (kit rows, crown
	#       for the host, green check in the row circle = ready).
	#   MIDDLE: MAPS as a horizontal side-scrolling strip (kit
	#       band + arrow buttons) + the map vote underneath.
	#   RIGHT (vertical scroll): match settings — steppers
	#       (max players / kill limit / match time), toggles
	#       (private / friendly fire), popup rows (mode / team /
	#       role / colour).
	#   BOTTOM (fixed): I'M READY / START (yellow kit button) /
	#       PRACTICE MAP (blue) / Leave (red).
	# Art is Vijay's cropped UI-kit sheet (assets/ui/lobby/);
	# every control keeps its exact old behaviour (same pressed
	# handlers, same refresh paths, same GameData fields) — only
	# the arrangement, the scrolling and the art changed. The
	# removed pieces (stat strip, IP chip, players pill, controls
	# hint, "scroll for more maps" hint, section labels) are
	# listed in the build report, not here.
	m._lobby_panel = m.menu_ui._panel(Color(0.07, 0.11, 0.18, 0.96), true)
	m._lobby_panel.offset_left = 0
	m._lobby_panel.offset_top = 0
	m._lobby_panel.offset_right = 0
	m._lobby_panel.offset_bottom = 0
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m._lobby_panel.add_child(root)
	# Background: the LAN screen's landscape, full-screen, no
	# distortion, no black bars (same fit as the LAN screen).
	var bg := TextureRect.new()
	bg.texture = LOBBY_BG_TEX
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	# ---- Header: kit title bar + GAME LOBBY, status line under ----
	root.add_child(m.menu_multiplayer._tex_rect(TITLE_BAR_TEX, LOBBY_TITLE_RECT, true))
	var lobby_title := Label.new()
	lobby_title.text = "GAME LOBBY"
	lobby_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lobby_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lobby_title.add_theme_font_override("font", m.FONT_TITLE)
	lobby_title.add_theme_font_size_override("font_size", 34)
	lobby_title.add_theme_color_override("font_color", m.UI_FONT)
	m.menu_multiplayer._place_group(lobby_title, Rect2(40, 8, 440, 56))
	root.add_child(lobby_title)
	m._lobby_status = Label.new()
	m._lobby_status.text = ""
	m._lobby_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	m._lobby_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m._lobby_status.add_theme_font_size_override("font_size", 20)
	m._lobby_status.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	m.menu_multiplayer._place_group(m._lobby_status, Rect2(16, 70, 1248, 24))
	root.add_child(m._lobby_status)
	# ================= LEFT column: static room info + players ====
	var left_col := Control.new()
	m.menu_multiplayer._place_group(left_col, LOBBY_LEFT_RECT)
	root.add_child(left_col)
	var left_art := TextureRect.new()
	left_art.texture = PANEL_LEFT_TEX
	left_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	left_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_art.stretch_mode = TextureRect.STRETCH_SCALE
	left_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(left_art)
	# ROOM INFO header, on the panel art's cyan tab: the tab names
	# the section (the room-info rows below), never a value. The
	# old layout put the "Room" caption on the tab, so the room
	# name read as a second tab — and a frame that looked titled
	# "Room" silently held the PLAYERS list too. The frame's two
	# sections now each own a tab: ROOM INFO here on tab 1,
	# PLAYERS + live count on tab 2 below. Dark text on the
	# bright cyan tab (white on cyan barely reads); 20 px like
	# the other section headers.
	var room_head := Label.new()
	room_head.text = "ROOM INFO"
	room_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_head.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	room_head.add_theme_font_size_override("font_size", 20)
	room_head.add_theme_color_override("font_color", Color(0.02, 0.12, 0.22))
	room_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	room_head.set_anchors_preset(Control.PRESET_TOP_LEFT)
	room_head.offset_left = 30
	room_head.offset_top = 18
	room_head.offset_right = 150
	room_head.offset_bottom = 62
	left_col.add_child(room_head)
	# PLAYERS title on the panel art's second tab (tab 2: panel
	# x 162-286, y 13-81), with the live count — the tab IS the
	# header now, so the old in-panel PLAYERS header (icon +
	# PLAYERS + count) is gone: no repeated title, and the list
	# gains 32 px. White reads on the dark tab.
	var players_tab := Label.new()
	players_tab.text = "PLAYERS 0/8"
	players_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	players_tab.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	players_tab.add_theme_font_size_override("font_size", 20)
	players_tab.add_theme_color_override("font_color", m.UI_FONT)
	players_tab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	players_tab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	players_tab.set_anchors_preset(Control.PRESET_TOP_LEFT)
	players_tab.offset_left = 166
	players_tab.offset_top = 18
	players_tab.offset_right = 284
	players_tab.offset_bottom = 62
	left_col.add_child(players_tab)
	m._players_section_label = players_tab
	m._room_info_values["Players"] = players_tab
	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 6)
	left_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	left_vb.offset_left = 30
	# 86, not 50: the info rows start below the tab (tab bottom
	# ~81 in panel coords), so no row caption sits on the cyan.
	# Separation 6 + slimmer divider/bottom inset pay back most
	# of the 36 px, so the player list keeps 7 visible rows.
	left_vb.offset_top = 86
	left_vb.offset_right = -16
	left_vb.offset_bottom = -6
	left_col.add_child(left_vb)
	# Room info: Room / Host IP / Room code / Mode. The Players
	# count lives in the PLAYERS tab above (not a second row).
	m._room_info_values["Room"] = _lobby_info_row(left_vb, "Room")
	m._host_ip_label = Label.new()
	m._host_ip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m._host_ip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	m._host_ip_label.clip_contents = true
	m._host_ip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m._host_ip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m._host_ip_label.add_theme_font_override("font", FONT_BODY_BOLD)
	m._host_ip_label.add_theme_font_size_override("font_size", 18)
	m._host_ip_label.add_theme_color_override("font_color", m.UI_ACCENT)
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	ip_row.custom_minimum_size = Vector2(0, 24)
	left_vb.add_child(ip_row)
	var ip_lead := Control.new()
	ip_lead.custom_minimum_size = Vector2(14, 0)
	ip_lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ip_row.add_child(ip_lead)
	var ip_cap := Label.new()
	ip_cap.text = "Host IP"
	ip_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ip_cap.custom_minimum_size = Vector2(90, 0)
	ip_cap.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	ip_cap.add_theme_font_size_override("font_size", 16)
	ip_cap.add_theme_color_override("font_color", m.UI_FONT)
	ip_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ip_row.add_child(ip_cap)
	var ip_icon := TextureRect.new()
	ip_icon.texture = WIFI_ICON_TEX
	ip_icon.custom_minimum_size = Vector2(20, 20)
	ip_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ip_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ip_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ip_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ip_row.add_child(ip_icon)
	ip_row.add_child(m._host_ip_label)
	m._room_info_values["Code"] = _lobby_info_row(left_vb, "Room code")
	m._room_info_values["Mode"] = _lobby_info_row(left_vb, "Mode")
	# Divider between the info and the player list.
	var div := TextureRect.new()
	div.texture = DIVIDER_TEX
	div.custom_minimum_size = Vector2(0, 4)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	div.stretch_mode = TextureRect.STRETCH_SCALE
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_vb.add_child(div)
	# Player list: kit rows, scrolls internally only when the
	# slots outnumber the space (max 12). The viewport itself
	# never moves — the list is always visible. Its title is the
	# PLAYERS tab above (tab 2), not a header row here.
	var list_scroll := ScrollContainer.new()
	m._lobby_left_scroll = list_scroll
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vb.add_child(list_scroll)
	m._lobby_list = VBoxContainer.new()
	m._lobby_list.add_theme_constant_override("separation", 3)
	m._lobby_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(m._lobby_list)
	# =============== MIDDLE column: maps strip + vote =============
	var mid_col := VBoxContainer.new()
	mid_col.add_theme_constant_override("separation", 10)
	m.menu_multiplayer._place_group(mid_col, LOBBY_MID_RECT)
	root.add_child(mid_col)
	# MAPS header: kit bar + location icon + MAPS.
	var maps_head := Control.new()
	maps_head.custom_minimum_size = Vector2(0, 44)
	maps_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_col.add_child(maps_head)
	var maps_bar := TextureRect.new()
	maps_bar.texture = BAR_MED_TEX
	maps_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	maps_bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	maps_bar.stretch_mode = TextureRect.STRETCH_SCALE
	maps_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	maps_head.add_child(maps_bar)
	var maps_head_row := HBoxContainer.new()
	maps_head_row.add_theme_constant_override("separation", 8)
	maps_head_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	maps_head_row.offset_left = 16
	maps_head_row.offset_right = -16
	maps_head.add_child(maps_head_row)
	var loc_icon := TextureRect.new()
	loc_icon.texture = LOCATION_ICON_TEX
	loc_icon.custom_minimum_size = Vector2(24, 24)
	loc_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	loc_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	loc_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loc_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	maps_head_row.add_child(loc_icon)
	m._map_section_label = Label.new()
	m._map_section_label.text = "MAPS"
	m._map_section_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m._map_section_label.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	m._map_section_label.add_theme_font_size_override("font_size", 20)
	m._map_section_label.add_theme_color_override("font_color", m.UI_FONT)
	m._map_section_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	maps_head_row.add_child(m._map_section_label)
	var maps_hint := Label.new()
	maps_hint.text = "tap a card to select"
	maps_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	maps_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	maps_hint.add_theme_font_size_override("font_size", 16)
	maps_hint.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	maps_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	maps_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	maps_head_row.add_child(maps_hint)
	# Maps strip: kit band, baked thumbs hidden behind a navy
	# cover (the real cards sit on top), arrows at both ends.
	# Equal padding (2026-12-06): the strip content is inset by
	# MAPS_PAD on all four sides — the arrows (30 px) sit inside
	# the side padding, never on a card — and the cards are all
	# MAP_CARD_W x MAP_CARD_H with MAPS_GAP between them, so two
	# cards always fit the viewport whole (no cut-off card at
	# scroll 0). The horizontal scrollbar is never shown
	# (SCROLL_MODE_SHOW_NEVER); drag + arrows still scroll.
	var strip := Control.new()
	strip.custom_minimum_size = Vector2(0, MAPS_STRIP_H)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_col.add_child(strip)
	var strip_art := TextureRect.new()
	strip_art.texture = MAPS_STRIP_TEX
	strip_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	strip_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip_art.stretch_mode = TextureRect.STRETCH_SCALE
	strip_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(strip_art)
	var strip_cover := ColorRect.new()
	strip_cover.color = Color(0.008, 0.137, 0.259)
	strip_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	strip_cover.offset_left = 6
	strip_cover.offset_top = 6
	strip_cover.offset_right = -6
	strip_cover.offset_bottom = -6
	strip_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(strip_cover)
	var strip_scroll := ScrollContainer.new()
	m._lobby_scroll = strip_scroll
	strip_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	strip_scroll.offset_left = MAPS_PAD
	strip_scroll.offset_top = MAPS_PAD
	strip_scroll.offset_right = -MAPS_PAD
	strip_scroll.offset_bottom = -MAPS_PAD
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Never show the horizontal bar: in AUTO mode it takes 14 px of
	# the viewport height (breaking the top/bottom padding), and
	# hide() does not stick — the bar re-appears when the content
	# overflows. With SHOW_NEVER the viewport is exactly the anchor
	# rect; drag + arrows still scroll, and the bar's value_changed
	# still drives the arrow visibility below.
	strip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	strip.add_child(strip_scroll)
	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", MAPS_GAP)
	strip_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_scroll.add_child(strip_row)
	for i in GameData.MAP_NAMES.size():
		strip_row.add_child(_build_map_card(i))
	# Arrow buttons (kit chevron). The left arrow is the same art
	# flipped horizontally at build time: a TextureButton with
	# rotation = PI renders shifted by its own size in Godot 4.7
	# (verified: measured rect = offsets + 30 x +60), so rotation
	# cannot be used for it.
	var arrow_img := STRIP_ARROW_TEX.get_image()
	arrow_img.flip_x()
	var arrow_left_tex := ImageTexture.create_from_image(arrow_img)
	m._lobby_map_arrow_left = TextureButton.new()
	m._lobby_map_arrow_left.texture_normal = arrow_left_tex
	m._lobby_map_arrow_left.ignore_texture_size = true
	m._lobby_map_arrow_left.stretch_mode = TextureButton.STRETCH_SCALE
	m._lobby_map_arrow_left.focus_mode = Control.FOCUS_NONE
	m._lobby_map_arrow_left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	m._lobby_map_arrow_left.offset_left = 3
	m._lobby_map_arrow_left.offset_top = 75
	m._lobby_map_arrow_left.offset_right = 33
	m._lobby_map_arrow_left.offset_bottom = 135
	m._lobby_map_arrow_left.pressed.connect(_on_lobby_map_arrow_pressed.bind(-1))
	strip.add_child(m._lobby_map_arrow_left)
	m._lobby_map_arrow_right = TextureButton.new()
	m._lobby_map_arrow_right.texture_normal = STRIP_ARROW_TEX
	m._lobby_map_arrow_right.ignore_texture_size = true
	m._lobby_map_arrow_right.stretch_mode = TextureButton.STRETCH_SCALE
	m._lobby_map_arrow_right.focus_mode = Control.FOCUS_NONE
	m._lobby_map_arrow_right.set_anchors_preset(Control.PRESET_TOP_LEFT)
	m._lobby_map_arrow_right.offset_left = 415
	m._lobby_map_arrow_right.offset_top = 75
	m._lobby_map_arrow_right.offset_right = 445
	m._lobby_map_arrow_right.offset_bottom = 135
	m._lobby_map_arrow_right.pressed.connect(_on_lobby_map_arrow_pressed.bind(1))
	strip.add_child(m._lobby_map_arrow_right)
	strip_scroll.get_h_scroll_bar().value_changed.connect(_update_lobby_map_arrows)
	_update_lobby_map_arrows()
	# Map vote (under the strip, same as before).
	mid_col.add_child(m.menu_ui._section_label("Map vote — pick the next map:"))
	m._vote_box = VBoxContainer.new()
	m._vote_box.add_theme_constant_override("separation", 8)
	mid_col.add_child(m._vote_box)
	for k in 3:
		var vb := Button.new()
		vb.text = ""
		vb.custom_minimum_size = Vector2(0, 36)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		m.menu_ui._style_button(vb, 18, 36)
		_tighten_vote_button(vb)
		vb.pressed.connect(_on_vote_pressed.bind(k))
		m._vote_box.add_child(vb)
		m._vote_buttons.append(vb)
	var vote_hint := Label.new()
	vote_hint.text = "Most votes wins — otherwise the host's map is played."
	vote_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vote_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vote_hint.add_theme_font_size_override("font_size", 16)
	vote_hint.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	mid_col.add_child(vote_hint)
	# Skyfall CTF team banners (hidden unless Skyfall + CTF).
	m._skyfall_banner_row = HBoxContainer.new()
	m._skyfall_banner_row.add_theme_constant_override("separation", 16)
	m._skyfall_banner_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_col.add_child(m._skyfall_banner_row)
	for banner_tex in [TEAM_BANNER_RED, TEAM_BANNER_BLUE]:
		var banner := TextureRect.new()
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.texture = banner_tex
		banner.custom_minimum_size = Vector2(220, 55)
		banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		m._skyfall_banner_row.add_child(banner)
	m._skyfall_banner_row.visible = false
	# ============ RIGHT column: settings (vertical scroll) ========
	# Backing panel (2026-12-06 audit): the settings rows used to
	# sit straight on the bright LAN background — "Private room"
	# and "Friendly fire" washed out against the sky and tower.
	# The panel gives the column the same framed dark surface as
	# the left panel; the content sits 12 px inside it, like the
	# left column's insets.
	var right_bg := PanelContainer.new()
	var right_sb := StyleBoxFlat.new()
	right_sb.bg_color = Color(0.07, 0.11, 0.18, 0.96)
	right_sb.border_color = Color(0.24, 0.56, 0.71, 0.7)
	right_sb.set_border_width_all(1)
	right_sb.corner_radius_top_left = 12
	right_sb.corner_radius_top_right = 4
	right_sb.corner_radius_bottom_left = 4
	right_sb.corner_radius_bottom_right = 12
	right_bg.add_theme_stylebox_override("panel", right_sb)
	right_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.menu_multiplayer._place_group(right_bg, LOBBY_RIGHT_RECT)
	root.add_child(right_bg)
	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 8)
	# Inset 10 px left/right, 12 px top/bottom. The settings content
	# needs 288 px (widest stepper/popup rows) and the vertical
	# scrollbar is never shown (see below), so 288 fits the 308 px
	# frame with equal 10 px side insets. A 12 px inset (284) is
	# below the content minimum — the VBox grows to 302 and pokes
	# 6 px past the frame's right edge.
	m.menu_multiplayer._place_group(right_col, Rect2(
		LOBBY_RIGHT_RECT.position + Vector2(10, 12),
		Vector2(LOBBY_RIGHT_RECT.size.x - 20, LOBBY_RIGHT_RECT.size.y - 24)))
	root.add_child(right_col)
	# MATCH SETTINGS header: kit bar.
	var set_head := Control.new()
	set_head.custom_minimum_size = Vector2(0, 44)
	set_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_child(set_head)
	var set_bar := TextureRect.new()
	set_bar.texture = BAR_LONG_TEX
	set_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	set_bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	set_bar.stretch_mode = TextureRect.STRETCH_SCALE
	set_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_head.add_child(set_bar)
	var set_head_lbl := Label.new()
	set_head_lbl.text = "MATCH SETTINGS"
	set_head_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_head_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	set_head_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	set_head_lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	set_head_lbl.add_theme_font_size_override("font_size", 20)
	set_head_lbl.add_theme_color_override("font_color", m.UI_FONT)
	set_head_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	set_head.add_child(set_head_lbl)
	var settings_scroll := ScrollContainer.new()
	m._lobby_settings_scroll = settings_scroll
	settings_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Never show the vertical bar: it takes 14 px of width, which
	# the VBox adds to the content minimum (288 + 14 = 302) and
	# then grows past the frame. Drag scrolling still works.
	settings_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	right_col.add_child(settings_scroll)
	var settings_vb := VBoxContainer.new()
	settings_vb.add_theme_constant_override("separation", 8)
	settings_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_scroll.add_child(settings_vb)
	# Max players stepper (host only).
	var max_seg := _lobby_stepper_row(settings_vb, "Max players", null)
	m._lobby_max_value_label = max_seg["value"]
	m._lobby_max_minus_btn = max_seg["minus"]
	m._lobby_max_plus_btn = max_seg["plus"]
	m._lobby_max_minus_btn.pressed.connect(m.menu_lobby_setup._on_lobby_max_stepped.bind(-1))
	m._lobby_max_plus_btn.pressed.connect(m.menu_lobby_setup._on_lobby_max_stepped.bind(1))
	m.menu_ui._connect_scroll_button(m._lobby_max_minus_btn, settings_scroll)
	m.menu_ui._connect_scroll_button(m._lobby_max_plus_btn, settings_scroll)
	# Private toggle (host only).
	var priv_row := HBoxContainer.new()
	priv_row.add_theme_constant_override("separation", 8)
	priv_row.custom_minimum_size = Vector2(0, 56)
	settings_vb.add_child(priv_row)
	var priv_lbl := Label.new()
	priv_lbl.text = "Private room"
	priv_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	priv_lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	priv_lbl.add_theme_font_size_override("font_size", 18)
	priv_lbl.add_theme_color_override("font_color", m.UI_FONT)
	priv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	priv_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	priv_row.add_child(priv_lbl)
	m._lobby_private_btn = _lobby_toggle(priv_row, GameData.room_private, _on_lobby_private_toggled)
	m.menu_ui._connect_scroll_button(m._lobby_private_btn, settings_scroll)
	# Friendly fire toggle (host only) + its qualifier hint.
	var ff_row := HBoxContainer.new()
	ff_row.add_theme_constant_override("separation", 8)
	ff_row.custom_minimum_size = Vector2(0, 56)
	settings_vb.add_child(ff_row)
	var ff_lbl := Label.new()
	ff_lbl.text = "Friendly fire"
	ff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ff_lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	ff_lbl.add_theme_font_size_override("font_size", 18)
	ff_lbl.add_theme_color_override("font_color", m.UI_FONT)
	ff_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ff_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ff_row.add_child(ff_lbl)
	m._ff_check = _lobby_toggle(ff_row, GameData.friendly_fire, _on_lobby_ff_toggled)
	m.menu_ui._connect_scroll_button(m._ff_check, settings_scroll)
	var ff_hint := Label.new()
	ff_hint.text = "Team Deathmatch only"
	ff_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ff_hint.add_theme_font_size_override("font_size", 15)
	ff_hint.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	settings_vb.add_child(ff_hint)
	# Kill limit stepper (host only).
	var limit_seg := _lobby_stepper_row(settings_vb, "Kill limit", null)
	m._limit_label = limit_seg["label"]
	m._lobby_limit_value_lbl = limit_seg["value"]
	m._lobby_limit_minus_btn = limit_seg["minus"]
	m._lobby_limit_plus_btn = limit_seg["plus"]
	m._lobby_limit_minus_btn.pressed.connect(_on_lobby_limit_stepped.bind(-1))
	m._lobby_limit_plus_btn.pressed.connect(_on_lobby_limit_stepped.bind(1))
	m.menu_ui._connect_scroll_button(m._lobby_limit_minus_btn, settings_scroll)
	m.menu_ui._connect_scroll_button(m._lobby_limit_plus_btn, settings_scroll)
	# Match time stepper (host only).
	var time_seg := _lobby_stepper_row(settings_vb, "Match time", CLOCK_ICON_TEX)
	m._lobby_time_value_lbl = time_seg["value"]
	m._lobby_time_minus_btn = time_seg["minus"]
	m._lobby_time_plus_btn = time_seg["plus"]
	m._lobby_time_minus_btn.pressed.connect(_on_lobby_time_stepped.bind(-1))
	m._lobby_time_plus_btn.pressed.connect(_on_lobby_time_stepped.bind(1))
	m.menu_ui._connect_scroll_button(m._lobby_time_minus_btn, settings_scroll)
	m.menu_ui._connect_scroll_button(m._lobby_time_plus_btn, settings_scroll)
	# Popup rows: mode (host only), team (team modes), role
	# (Skyfall), colour (everyone). Each shows only the current
	# value; tapping opens the picker popup.
	m._lobby_mode_row = _lobby_popup_row(settings_vb, "Game mode", FLAG_ICON_TEX)
	m._lobby_mode_value_lbl = _lobby_popup_row_value(m._lobby_mode_row)
	m._lobby_mode_hit = _lobby_popup_row_hit(m._lobby_mode_row)
	m._lobby_mode_hit.pressed.connect(_on_lobby_mode_row_pressed)
	m.menu_ui._connect_scroll_button(m._lobby_mode_hit, settings_scroll)
	# YOUR SETUP sub-header: team / role / colour are the player's
	# own setup, not match settings — they get their own titled
	# section inside the column, like PLAYERS in the left column.
	var setup_head := Label.new()
	setup_head.text = "YOUR SETUP"
	setup_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_head.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	setup_head.add_theme_font_size_override("font_size", 16)
	setup_head.add_theme_color_override("font_color", m.UI_ACCENT)
	settings_vb.add_child(setup_head)
	m._lobby_team_row = _lobby_popup_row(settings_vb, "Your team", null)
	m._lobby_team_value_lbl = _lobby_popup_row_value(m._lobby_team_row)
	m._lobby_team_dot = _lobby_popup_row_dot(m._lobby_team_row)
	_lobby_popup_row_hit(m._lobby_team_row).pressed.connect(_on_lobby_team_row_pressed)
	m.menu_ui._connect_scroll_button(_lobby_popup_row_hit(m._lobby_team_row), settings_scroll)
	# _team_section_label is the row itself (a Control) —
	# _refresh_lobby_buttons only sets .visible on it.
	m._team_section_label = m._lobby_team_row
	m._lobby_role_row = _lobby_popup_row(settings_vb, "Your role", null)
	m._lobby_role_value_lbl = _lobby_popup_row_value(m._lobby_role_row)
	m._lobby_role_icon = _lobby_popup_row_icon(m._lobby_role_row)
	_lobby_popup_row_hit(m._lobby_role_row).pressed.connect(_on_lobby_role_row_pressed)
	m.menu_ui._connect_scroll_button(_lobby_popup_row_hit(m._lobby_role_row), settings_scroll)
	m._role_section_label = m._lobby_role_row
	m._role_row = m._lobby_role_row
	m._lobby_color_row = _lobby_popup_row(settings_vb, "Your colour", null)
	m._lobby_color_value_lbl = _lobby_popup_row_value(m._lobby_color_row)
	m._lobby_color_dot = _lobby_popup_row_dot(m._lobby_color_row)
	_lobby_popup_row_hit(m._lobby_color_row).pressed.connect(_on_lobby_color_row_pressed)
	m.menu_ui._connect_scroll_button(_lobby_popup_row_hit(m._lobby_color_row), settings_scroll)
	# ---- Bottom bar (fixed): READY / START / PRACTICE / Leave ----
	m._ready_btn = Button.new()
	m._ready_btn.text = "I'M READY"
	m.menu_ui._style_button(m._ready_btn, 22, 56)
	m._ready_btn.pressed.connect(m._on_ready_pressed)
	m.menu_multiplayer._place_group(m._ready_btn, LOBBY_READY_RECT)
	root.add_child(m._ready_btn)
	var start_parts := _lobby_art_button(root, LOBBY_START_RECT, BTN_YELLOW_TEX, "START MATCH", 24, Color(0.1, 0.1, 0.08), Color(0.8, 0.8, 0.78))
	m._lobby_start_box = start_parts["box"]
	m._lobby_start_art = start_parts["art"]
	m._lobby_start_btn = start_parts["btn"]
	m._lobby_start_btn.pressed.connect(m._on_start_pressed)
	var practice_parts := _lobby_art_button(root, LOBBY_PRACTICE_RECT, BTN_BLUE_TEX, "PRACTICE MAP", 18)
	m._lobby_practice_box = practice_parts["box"]
	m._lobby_practice_art = practice_parts["art"]
	m._lobby_practice_btn = practice_parts["btn"]
	m._lobby_practice_btn.pressed.connect(m._on_lobby_practice_pressed)
	var leave_parts := _lobby_art_button(root, LOBBY_LEAVE_RECT, BTN_RED_TEX, "Leave", 20)
	leave_parts["btn"].pressed.connect(m._on_lobby_leave_pressed)
	# Picker popup (one reusable overlay, password-prompt pattern).
	_build_lobby_popup(root)
	m._refresh_lobby_buttons()
	m._refresh_lobby_list()


# One labelled info row in the left panel: caption + value label.
# Returns the value label so the refresh can write into it.
func _lobby_info_row(parent: Control, caption: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = Vector2(0, 24)
	parent.add_child(row)
	# Leading spacer: the panel art's top-left tab protrudes
	# into the first rows, so the captions start clear of it.
	var lead := Control.new()
	lead.custom_minimum_size = Vector2(14, 0)
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lead)
	var cap := Label.new()
	cap.text = caption
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.custom_minimum_size = Vector2(90, 0)
	cap.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	cap.add_theme_font_size_override("font_size", 16)
	# White, not muted: white reads on the dark panel (the ROOM
	# INFO header sits on the bright cyan tab instead).
	cap.add_theme_color_override("font_color", m.UI_FONT)
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(cap)
	var val := Label.new()
	val.text = "—"
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	val.add_theme_font_size_override("font_size", 20)
	val.add_theme_color_override("font_color", m.UI_FONT)
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.clip_contents = true
	row.add_child(val)
	return val


# A stepper row: label (+ optional icon) left, kit segmented bar
# right with transparent − / + buttons over its outer segments
# and the value centred on the cyan middle segment.
# Returns {"value": Label, "minus": Button, "plus": Button}.
func _lobby_stepper_row(parent: Control, label_text: String, icon_tex: Texture2D) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = Vector2(0, 56)
	parent.add_child(row)
	if icon_tex != null:
		var icon := TextureRect.new()
		icon.texture = icon_tex
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", m.UI_FONT)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	var seg := Control.new()
	seg.custom_minimum_size = Vector2(165, 44)
	seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(seg)
	var art := TextureRect.new()
	art.texture = SEG_BAR_TEX
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seg.add_child(art)
	var minus := Button.new()
	minus.text = "-"
	minus.focus_mode = Control.FOCUS_NONE
	minus.set_anchors_preset(Control.PRESET_TOP_LEFT)
	minus.offset_left = 0
	minus.offset_top = 0
	minus.offset_right = 55
	minus.offset_bottom = 44
	_lobby_clear_button(minus, 24)
	seg.add_child(minus)
	var plus := Button.new()
	plus.text = "+"
	plus.focus_mode = Control.FOCUS_NONE
	plus.set_anchors_preset(Control.PRESET_TOP_LEFT)
	plus.offset_left = 110
	plus.offset_top = 0
	plus.offset_right = 165
	plus.offset_bottom = 44
	_lobby_clear_button(plus, 24)
	seg.add_child(plus)
	var value := Label.new()
	value.text = ""
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	value.add_theme_font_size_override("font_size", 20)
	value.add_theme_color_override("font_color", Color(1, 1, 1))
	value.set_anchors_preset(Control.PRESET_FULL_RECT)
	seg.add_child(value)
	return {"value": value, "minus": minus, "plus": plus, "label": lbl}


# A Button with no stylebox at all (transparent) so the kit art
# behind it shows through; only the text is drawn.
func _lobby_clear_button(b: Button, font_size: int) -> void:
	for kind in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", m.UI_ACCENT)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.65, 0.7))


# A kit toggle (off/on art): one TextureButton in toggle mode.
# The connected handler swaps the texture (see
# _sync_lobby_toggle) — the refresh sets button_pressed and the
# toggled signal does the swap, so the art always matches.
func _lobby_toggle(parent: Control, on: bool, on_toggled: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.toggle_mode = true
	b.button_pressed = on
	b.texture_normal = TOGGLE_ON_TEX if on else TOGGLE_OFF_TEX
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(72, 40)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.toggled.connect(on_toggled)
	parent.add_child(b)
	return b


func _sync_lobby_toggle(b: TextureButton, on: bool) -> void:
	if b != null:
		b.texture_normal = TOGGLE_ON_TEX if on else TOGGLE_OFF_TEX


# A bottom-bar button made of kit art: the pill texture behind a
# transparent Button (the Button keeps .text/.disabled, which the
# flow test reads). Press animation runs on the art.
func _lobby_art_button(parent: Control, rect: Rect2, art_tex: Texture2D, text: String, font_size: int, font_color: Color = Color(1, 1, 1), font_disabled_color: Color = Color(0.85, 0.85, 0.85)) -> Dictionary:
	var box := Control.new()
	m.menu_multiplayer._place_group(box, rect)
	parent.add_child(box)
	var art := TextureRect.new()
	art.texture = art_tex
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.pivot_offset = rect.size * 0.5
	box.add_child(art)
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_clear_button(btn, font_size)
	btn.add_theme_color_override("font_color", font_color)
	btn.add_theme_color_override("font_hover_color", font_color)
	btn.add_theme_color_override("font_disabled_color", font_disabled_color)
	btn.button_down.connect(m.menu_screens._press_anim.bind(art, true))
	btn.button_up.connect(m.menu_screens._press_anim.bind(art, false))
	box.add_child(btn)
	return {"box": box, "art": art, "btn": btn}


# A popup row: kit panel + icon/dot + label + value + chevron,
# with a transparent hit Button on top (drag-forwarded to the
# settings scroll so a drag scrolls instead of opening).
# The row stores its parts as metadata for the refresh + openers.
func _lobby_popup_row(parent: Control, label_text: String, icon_tex: Texture2D) -> Control:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(0, 56)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.16, 0.25, 0.92)
	sb.border_color = Color(0.25, 0.38, 0.52)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", sb)
	parent.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var dot := TextureRect.new()
	dot.custom_minimum_size = Vector2(16, 16)
	dot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.visible = false
	row.add_child(dot)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(24, 24)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if icon_tex != null:
		icon.texture = icon_tex
	else:
		icon.visible = false
	row.add_child(icon)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", m.UI_FONT)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	var value := Label.new()
	value.text = ""
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	value.add_theme_font_size_override("font_size", 16)
	value.add_theme_color_override("font_color", m.UI_ACCENT)
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value)
	var chev := Label.new()
	chev.text = "›"
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chev.add_theme_font_size_override("font_size", 24)
	chev.add_theme_color_override("font_color", m.UI_ACCENT)
	chev.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(chev)
	var hit := Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.text = ""
	hit.focus_mode = Control.FOCUS_NONE
	for kind in ["normal", "hover", "pressed", "disabled"]:
		hit.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	box.add_child(hit)
	box.set_meta("dot", dot)
	box.set_meta("icon", icon)
	box.set_meta("value", value)
	box.set_meta("hit", hit)
	return box


func _lobby_popup_row_value(row: Control) -> Label:
	return row.get_meta("value") as Label


func _lobby_popup_row_dot(row: Control) -> TextureRect:
	return row.get_meta("dot") as TextureRect


func _lobby_popup_row_icon(row: Control) -> TextureRect:
	return row.get_meta("icon") as TextureRect


func _lobby_popup_row_hit(row: Control) -> Button:
	return row.get_meta("hit") as Button


# The picker popup (password-prompt pattern): dim overlay +
# centred dialog. One overlay is reused for mode / team / role /
# colour — one popup open at a time.
func _build_lobby_popup(root: Control) -> void:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	root.add_child(overlay)
	m._lobby_popup_overlay = overlay
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_lobby_popup_dim_input)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var dialog := PanelContainer.new()
	dialog.theme = GoUi.theme()
	dialog.custom_minimum_size = Vector2(460, 0)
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
	vb.add_theme_constant_override("separation", 12)
	dialog.add_child(vb)
	m._lobby_popup_title = m.menu_ui._title_label("", 26)
	vb.add_child(m._lobby_popup_title)
	m._lobby_popup_choices = VBoxContainer.new()
	m._lobby_popup_choices.add_theme_constant_override("separation", 8)
	vb.add_child(m._lobby_popup_choices)
	var cancel_btn := Button.new()
	cancel_btn.text = "CANCEL"
	cancel_btn.custom_minimum_size = Vector2(0, 48)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.menu_ui._style_button(cancel_btn, 20, 48)
	cancel_btn.pressed.connect(_hide_lobby_popup)
	vb.add_child(cancel_btn)


# items: Array of {label: String, value, icon: Texture2D or null}.
func _show_lobby_popup(kind: String, title: String, items: Array, current, apply: Callable) -> void:
	if m._lobby_popup_overlay == null:
		return
	m._lobby_popup_kind = kind
	m._lobby_popup_apply = apply
	m._lobby_popup_title.text = title
	for c in m._lobby_popup_choices.get_children():
		c.free()
	for item in items:
		var d: Dictionary = item
		var row := Control.new()
		row.custom_minimum_size = Vector2(0, 44)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var art := TextureRect.new()
		art.texture = LIST_ROW_TEX
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(art)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 12
		hb.offset_top = 2
		hb.offset_right = -44
		hb.offset_bottom = -2
		row.add_child(hb)
		var icon_tex: Texture2D = d.get("icon", null)
		if icon_tex != null:
			var icon := TextureRect.new()
			icon.texture = icon_tex
			icon.custom_minimum_size = Vector2(28, 28)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(icon)
		var name_lbl := Label.new()
		name_lbl.text = String(d.get("label", ""))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
		name_lbl.add_theme_font_size_override("font_size", 20)
		name_lbl.add_theme_color_override("font_color", m.UI_FONT)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(name_lbl)
		if d.get("value") == current:
			var check := TextureRect.new()
			check.texture = CHECK_GREEN_TEX
			check.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			check.offset_left = -35
			check.offset_top = 10
			check.offset_right = -11
			check.offset_bottom = 34
			check.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(check)
		var hit := Button.new()
		hit.set_anchors_preset(Control.PRESET_FULL_RECT)
		hit.text = ""
		hit.focus_mode = Control.FOCUS_NONE
		for k in ["normal", "hover", "pressed", "disabled"]:
			hit.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		hit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		hit.pressed.connect(_on_lobby_popup_choice_pressed.bind(d.get("value")))
		row.add_child(hit)
		m._lobby_popup_choices.add_child(row)
	m._lobby_popup_overlay.visible = true
	m.menu_ui._click()


func _hide_lobby_popup() -> void:
	m._lobby_popup_kind = ""
	m._lobby_popup_apply = Callable()
	if m._lobby_popup_overlay != null:
		m._lobby_popup_overlay.visible = false


func _on_lobby_popup_choice_pressed(value) -> void:
	var apply: Callable = m._lobby_popup_apply
	_hide_lobby_popup()
	if apply.is_valid():
		apply.call(value)


func _on_lobby_popup_dim_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_hide_lobby_popup()
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_hide_lobby_popup()


func _on_lobby_mode_row_pressed() -> void:
	if m._lobby_mode_hit != null and bool(m._lobby_mode_hit.get_meta("sc_dragged", false)):
		m._lobby_mode_hit.set_meta("sc_dragged", false)
		return
	if not m._is_host:
		return
	var items: Array = []
	for i in GameData.MODE_NAMES.size():
		if i == 4 and not _ctf_available():
			continue
		items.append({"label": GameData.MODE_NAMES[i], "value": i, "icon": FLAG_ICON_TEX})
	_show_lobby_popup("mode", "GAME MODE", items, GameData.game_mode, Callable(self, "_on_mode_pressed"))


func _on_lobby_team_row_pressed() -> void:
	var hit := _lobby_popup_row_hit(m._lobby_team_row)
	if hit != null and bool(hit.get_meta("sc_dragged", false)):
		hit.set_meta("sc_dragged", false)
		return
	var items: Array = [
		{"label": "AUTO", "value": -1, "icon": null},
		{"label": "RED", "value": 0, "icon": DOT_TEX[0]},
		{"label": "BLUE", "value": 1, "icon": DOT_TEX[1]},
	]
	_show_lobby_popup("team", "YOUR TEAM", items, m._my_team, Callable(m.menu_lobby_setup, "_on_team_pressed"))


func _on_lobby_role_row_pressed() -> void:
	var hit := _lobby_popup_row_hit(m._lobby_role_row)
	if hit != null and bool(hit.get_meta("sc_dragged", false)):
		hit.set_meta("sc_dragged", false)
		return
	var items: Array = []
	for i in GameData.ROLE_NAMES.size():
		items.append({"label": GameData.ROLE_NAMES[i], "value": i, "icon": m.menu_lobby_setup._role_icon(m._my_team, i)})
	_show_lobby_popup("role", "YOUR ROLE", items, GameData.role, Callable(m.menu_lobby_setup, "_on_role_pressed"))


func _on_lobby_color_row_pressed() -> void:
	var hit := _lobby_popup_row_hit(m._lobby_color_row)
	if hit != null and bool(hit.get_meta("sc_dragged", false)):
		hit.set_meta("sc_dragged", false)
		return
	var items: Array = []
	for i in GameData.COLOR_NAMES.size():
		items.append({"label": GameData.COLOR_NAMES[i], "value": i, "icon": DOT_TEX[i]})
	_show_lobby_popup("colour", "YOUR COLOUR", items, GameData.color_index, Callable(m.menu_lobby_setup, "_on_lobby_color_pressed"))


# Kill limit steps through [5, 10, 15]; match time through [3, 5, 10].
func _on_lobby_limit_stepped(delta: int) -> void:
	var vals := [5, 10, 15]
	var idx: int = vals.find(GameData.kill_limit)
	if idx < 0:
		idx = 1
	idx = clampi(idx + delta, 0, vals.size() - 1)
	_on_limit_pressed(vals[idx])


func _on_lobby_time_stepped(delta: int) -> void:
	var vals := [3, 5, 10]
	var idx: int = vals.find(GameData.match_minutes)
	if idx < 0:
		idx = 1
	idx = clampi(idx + delta, 0, vals.size() - 1)
	_on_time_pressed(vals[idx])


# Private toggle (lobby): a private room needs a password (set on
# the create page). Flipping it on with no password would lock
# everyone out — a joiner can never type an empty password — so
# revert the toggle and say why instead.
func _on_lobby_private_toggled(on: bool) -> void:
	_sync_lobby_toggle(m._lobby_private_btn, on)
	if on and GameData.room_password == "":
		m._lobby_private_btn.button_pressed = false
		if m._lobby_status != null:
			m._lobby_status.text = "Private needs a password — set one on the create page before hosting."
		return
	m.menu_lobby_setup._on_private_toggled(on)
	m._broadcast_lobby()


func _on_lobby_ff_toggled(on: bool) -> void:
	_sync_lobby_toggle(m._ff_check, on)
	m.menu_lobby_setup._on_friendly_fire_toggled(on)


func _on_lobby_map_arrow_pressed(dir: int) -> void:
	if m._lobby_scroll == null:
		return
	m.menu_ui._click()
	var maxv: float = m._lobby_scroll.get_h_scroll_bar().max_value
	m._lobby_scroll.scroll_horizontal = clampf(m._lobby_scroll.scroll_horizontal + float(dir) * 212.0, 0.0, maxv)
	_update_lobby_map_arrows()


func _update_lobby_map_arrows(_value: float = 0.0) -> void:
	# _value is the scrollbar's value_changed payload (ignored);
	# the function also runs directly with no argument.
	if m._lobby_scroll == null:
		return
	var maxv: float = m._lobby_scroll.get_h_scroll_bar().max_value
	var v: float = m._lobby_scroll.scroll_horizontal
	if m._lobby_map_arrow_left != null:
		var at_left: bool = v <= 0.5
		m._lobby_map_arrow_left.disabled = at_left
		m._lobby_map_arrow_left.modulate = Color(0.4, 0.4, 0.4, 0.9) if at_left else Color.WHITE
	if m._lobby_map_arrow_right != null:
		var at_right: bool = v >= maxv - 0.5
		m._lobby_map_arrow_right.disabled = at_right
		m._lobby_map_arrow_right.modulate = Color(0.4, 0.4, 0.4, 0.9) if at_right else Color.WHITE


# v3.5 QA-059 (v3.6 QA-069): one map card — real map art
# thumbnail + name + size info + a gohud GoBadge ("✓ SELECTED")
# when selected. The visible card is a PanelContainer; a
# transparent full-rect Button on top is the input, so
# _map_buttons stays an Array of Buttons: the QA-048 scroll
# test, taps and drag-forwarding all work exactly as before.
func _map_card_stylebox(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	if selected:
		sb.bg_color = Color(0.05, 0.35, 0.42, 0.98)
		sb.border_color = m.UI_ACCENT
		sb.set_border_width_all(3)
	else:
		sb.bg_color = Color(0.10, 0.16, 0.25, 0.92)
		sb.border_color = Color(0.25, 0.38, 0.52)
		sb.set_border_width_all(1)
	return sb


func _build_map_card(i: int) -> Control:
	# Compact lobby (2026-12-06): a strip card, not a grid card —
	# 182x138 (see MAPS_PAD / MAP_CARD_W / MAP_CARD_H): two cards
	# fit the strip viewport whole with equal padding. Real map
	# art + name + size info + the GoBadge ("✓ SELECTED") when
	# selected. The badge overlays the thumb's top-right corner
	# (it used to sit in the name row, where it stole ~74 px and
	# clipped long names like "Volcanic Cavern" when selected).
	# The visible card is a PanelContainer; a transparent
	# full-rect Button on top is the input, so _map_buttons stays
	# an Array of Buttons and the drag flag still stops a
	# scroll-drag from selecting a card (now forwarded
	# HORIZONTALLY to the strip scroll).
	var root := Control.new()
	root.custom_minimum_size = Vector2(MAP_CARD_W, MAP_CARD_H)
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", _map_card_stylebox(false))
	root.add_child(panel)
	m._map_cards.append(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	panel.add_child(vb)
	var thumb := TextureRect.new()
	thumb.texture = MAP_CARD_ART[i]
	thumb.custom_minimum_size = Vector2(0, 72)
	thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	vb.add_child(thumb)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	vb.add_child(name_row)
	var name_lbl := Label.new()
	name_lbl.text = GameData.MAP_NAMES[i]
	name_lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	name_lbl.add_theme_font_size_override("font_size", 20)
	name_lbl.add_theme_color_override("font_color", m.UI_FONT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_contents = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(name_lbl)
	var info_lbl := Label.new()
	info_lbl.text = GameData.MAP_CARD_INFO[i]
	info_lbl.add_theme_font_override("font", m.FONT_BODY)
	info_lbl.add_theme_font_size_override("font_size", 14)
	info_lbl.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	info_lbl.clip_contents = true
	vb.add_child(info_lbl)
	var hit := Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.text = ""
	hit.focus_mode = Control.FOCUS_NONE
	for kind in ["normal", "hover", "pressed", "disabled"]:
		hit.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	hit.pressed.connect(_on_map_pressed.bind(i))
	root.add_child(hit)
	m._map_buttons.append(hit)
	m.menu_ui._connect_h_scroll_button(hit, m._lobby_scroll)
	# SELECTED badge: pinned to the thumb's top-right corner
	# (over the art, clear of the name row). GoBadge is mouse
	# transparent, so taps still reach the hit button below it.
	var badge = GoBadge.make(0, "✓ SELECTED", false, m.UI_SUCCESS)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = false
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -86
	badge.offset_top = 8
	badge.offset_right = -8
	badge.offset_bottom = 32
	root.add_child(badge)
	m._map_card_badges.append(badge)
	return root


# v3.6 QA-069: one lobby chip — a gohud GoBadge with words
# (HOST / YOU / READY ✓ / NOT READY). Replaces the hand-rolled
# _badge_chip PanelContainer (v3.5). Display-only: mouse-transparent
# so a drag starting on a chip scrolls the left column.
func _lobby_chip(text: String, ink: Color) -> GoBadge:
	var b = GoBadge.make(0, text, false, ink)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _on_map_pressed(i: int) -> void:
	# v3.5 QA-059: a scroll-drag ending on a card must not select
	# it — the drag flag is set by _on_scrolled_button_gui_input
	# (see QA-048). A real tap has no drag, so it still selects.
	if i < m._map_buttons.size() and bool((m._map_buttons[i] as Button).get_meta("sc_dragged", false)):
		(m._map_buttons[i] as Button).set_meta("sc_dragged", false)
		return
	if not m._is_host:
		return
	m.menu_ui._click()
	# QA-112 (v3.9): leaving Skyfall drops Capture the Flag. The
	# mode reset itself happens in _refresh_lobby_buttons (called
	# by _broadcast_lobby below); this only adds the short hint.
	# Set AFTER the broadcast: the refresh rewrites the status
	# line, so setting it before would be overwritten at once.
	var was_ctf: bool = GameData.game_mode == 4
	GameData.map_id = i
	GameData.save_settings()
	m._broadcast_lobby()
	if was_ctf and not _ctf_available() and m._lobby_status != null:
		m._lobby_status.text = "CTF is only on Skyfall"


# Phase 4 — map vote: the ballot is the host's pick + the next two
# maps. Everyone may vote; the host tallies at match start.
func _vote_candidates_now() -> Array:
	return [GameData.map_id, (GameData.map_id + 1) % GameData.MAP_NAMES.size(), (GameData.map_id + 2) % GameData.MAP_NAMES.size()]


func _on_vote_pressed(slot: int) -> void:
	m.menu_ui._click()
	var cands := _vote_candidates_now()
	if slot < 0 or slot >= cands.size():
		return
	var map_choice: int = cands[slot]
	m._my_vote = map_choice
	var my_id = m.multiplayer.get_unique_id()
	if m._is_host:
		if m._lobby_players.has(my_id):
			m._lobby_players[my_id]["vote"] = map_choice
		m._broadcast_lobby()
	else:
		m.rpc_id(1, "set_vote", map_choice)
	_refresh_vote_buttons()


func set_vote(map_choice: int) -> void:
	if not m.multiplayer.is_server():
		return
	var sender = m.multiplayer.get_remote_sender_id()
	if m._lobby_players.has(sender):
		m._lobby_players[sender]["vote"] = clampi(map_choice, 0, GameData.MAP_NAMES.size() - 1)
		m._broadcast_lobby()


# Vote buttons are 36 px tall (2026-12-06): _style_button /
# _style_selected give them 10 px top/bottom content margins,
# which with the 20 px font floors them at 46 px. Tighten the
# margins to 4 px so the button is really 36 tall — this saves
# 18 px in the mid column so the Skyfall + CTF banners fit above
# the bottom buttons. Must run after EVERY _style_selected call:
# _refresh_vote_buttons re-styles the buttons (and re-creates the
# styleboxes) on every refresh, which would wipe a build-time
# tightening out.
func _tighten_vote_button(b: Button) -> void:
	for kind in ["normal", "hover", "pressed", "disabled"]:
		var sb := b.get_theme_stylebox(kind) as StyleBoxFlat
		if sb != null:
			sb.content_margin_top = 4
			sb.content_margin_bottom = 4


func _refresh_vote_buttons() -> void:
	if m._vote_buttons.is_empty():
		return
	m._vote_candidates = _vote_candidates_now()
	var counts := {}
	for c in m._vote_candidates:
		counts[int(c)] = 0
	for id in m._lobby_players.keys():
		var v: int = int((m._lobby_players[id] as Dictionary).get("vote", -1))
		if counts.has(v):
			counts[v] = int(counts[v]) + 1
	for k in m._vote_buttons.size():
		var mid: int = m._vote_candidates[k]
		var b: Button = m._vote_buttons[k]
		var mine: bool = m._my_vote == mid
		var n: int = int(counts[mid])
		b.text = "%s%s  —  %d vote%s" % ["✓ " if mine else "", GameData.MAP_NAMES[mid], n, "" if n == 1 else "s"]
		m.menu_ui._style_selected(b, mine, 20)
		_tighten_vote_button(b)


func _on_mode_pressed(i: int) -> void:
	if not m._is_host:
		return
	if i == 4 and not _ctf_available():
		return
	m.menu_ui._click()
	GameData.game_mode = i
	GameData.save_settings()
	m._broadcast_lobby()


func _on_limit_pressed(kl: int) -> void:
	if not m._is_host:
		return
	m.menu_ui._click()
	GameData.kill_limit = kl
	GameData.save_settings()
	m._broadcast_lobby()


func _on_time_pressed(mins: int) -> void:
	if not m._is_host:
		return
	m.menu_ui._click()
	GameData.match_minutes = mins
	GameData.save_settings()
	m._broadcast_lobby()


# QA-112 (v3.9): Capture the Flag (mode 4) is only on Skyfall.
# Every mode refresh and mode press goes through this check, so
# CTF can never be picked — or stay picked — on the other 4 maps.
func _ctf_available() -> bool:
	return GameData.map_id == GameData.SKYFALL_MAP_ID


func _refresh_create_mode_buttons() -> void:
	# QA-112: a saved mode 4 on a non-Skyfall map falls back to
	# Free-for-All (the create page has no map pick — the map is
	# still Ironfall by default here, so this only fires on a
	# stale saved setting).
	if not _ctf_available() and GameData.game_mode == 4:
		GameData.game_mode = 0
	for i in m._create_mode_buttons.size():
		var b: Button = m._create_mode_buttons[i]
		b.visible = _ctf_available() or i != 4
		b.text = ("✓ " if i == GameData.game_mode else "") + GameData.MODE_NAMES[i]
		m.menu_ui._style_selected(b, i == GameData.game_mode, 20)


func _on_create_mode_pressed(i: int) -> void:
	m.menu_ui._click()
	if i == 4 and not _ctf_available():
		return
	GameData.game_mode = i
	_refresh_create_mode_buttons()
