class_name MenuLobbySetup
extends RefCounted


# QA-140 (v3.15): extracted from main.gd. This module owns no
# state of its own except the vars listed below: every other
# field it reads or writes lives on the owner and is reached
# through `m` (dependency injection).


var m # the owner (main.gd)

# QA-112 (v3.9 Skyfall lobby: CTF gating + roles + team banners).
# Capture the Flag (mode 4) is back, but ONLY on the Skyfall map
# (map 4) — see _ctf_available() below. The role picker shows only
# on Skyfall, and the team banners show only for Skyfall CTF.
# Roles are LABELS ONLY — no gameplay effect, just an icon in the
# lobby player list. Role icons come from the Skyfall asset pack,
# one set per team colour (red = team 0, blue = team 1).
const ROLE_ICONS_RED := {
	0: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_red_attacker.png"),
	1: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_red_defender.png"),
	2: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_red_sniper.png"),
	3: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_red_support.png"),
}
const ROLE_ICONS_BLUE := {
	0: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_blue_attacker.png"),
	1: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_blue_defender.png"),
	2: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_blue_sniper.png"),
	3: preload("res://assets/skyfall/SKYFALL_assets/ui/role_icon_blue_support.png"),
}



func _init(owner) -> void:
	m = owner


# QA-078: team pick (team modes only). Stored per player in the
# lobby dict, so every phone sees it; the host reads it at spawn
# time (game.gd _do_spawn honours it unless the team is full).
func _on_team_pressed(t: int) -> void:
	m.menu_ui._click()
	m._my_team = clampi(t, -1, 1)
	GameData.team_pref = m._my_team
	var my_id = m.multiplayer.get_unique_id()
	if m._is_host:
		if m._lobby_players.has(my_id):
			m._lobby_players[my_id]["team"] = m._my_team
		m._broadcast_lobby()
	else:
		m.rpc_id(1, "set_team", m._my_team)
	_refresh_lobby_buttons()


func set_team(t: int) -> void:
	if not m.multiplayer.is_server():
		return
	var sender = m.multiplayer.get_remote_sender_id()
	if m._lobby_players.has(sender):
		m._lobby_players[sender]["team"] = clampi(t, -1, 1)
		m._broadcast_lobby()


# QA-112 (v3.9): Skyfall role icon for a team + role. Team 1 is
# blue, team 0 and AUTO (-1 / unset) fall back to the red icons.
# Roles are LABELS ONLY — no gameplay effect.
func _role_icon(team: int, role: int) -> Texture2D:
	var r: int = clampi(role, 0, GameData.ROLE_NAMES.size() - 1)
	if team == 1:
		return ROLE_ICONS_BLUE[r]
	return ROLE_ICONS_RED[r]


# QA-112: role pick (Skyfall only). Same sync pattern as the team
# pick: the host writes my lobby entry and broadcasts; a joiner
# sends set_role to the host, which clamps it to 0-3 and broadcasts.
func _on_role_pressed(i: int) -> void:
	m.menu_ui._click()
	GameData.role = clampi(i, 0, GameData.ROLE_NAMES.size() - 1)
	var my_id = m.multiplayer.get_unique_id()
	if m._is_host:
		if m._lobby_players.has(my_id):
			m._lobby_players[my_id]["role"] = GameData.role
		m._broadcast_lobby()
	else:
		m.rpc_id(1, "set_role", GameData.role)
	_refresh_lobby_buttons()
	_refresh_lobby_list()


func set_role(r: int) -> void:
	if not m.multiplayer.is_server():
		return
	var sender = m.multiplayer.get_remote_sender_id()
	if m._lobby_players.has(sender):
		m._lobby_players[sender]["role"] = clampi(r, 0, GameData.ROLE_NAMES.size() - 1)
		m._broadcast_lobby()


# QA-078: in-lobby appearance change. Updates my saved settings
# AND my lobby entry, then syncs to the whole room at once.
func _on_lobby_color_pressed(i: int) -> void:
	m.menu_ui._click()
	GameData.color_index = i
	GameData.save_settings()
	m.menu_screens._refresh_customize_buttons()
	_sync_my_appearance()


func _sync_my_appearance() -> void:
	var my_id = m.multiplayer.get_unique_id()
	if m._is_host:
		if m._lobby_players.has(my_id):
			m._lobby_players[my_id]["color"] = GameData.color_index
		m._broadcast_lobby()
	else:
		m.rpc_id(1, "update_appearance", GameData.color_index)
	_refresh_lobby_buttons()
	_refresh_lobby_list()


func update_appearance(color_idx: int) -> void:
	if not m.multiplayer.is_server():
		return
	var sender = m.multiplayer.get_remote_sender_id()
	if m._lobby_players.has(sender):
		m._lobby_players[sender]["color"] = clampi(color_idx, 0, GameData.COLOR_NAMES.size() - 1)
		m._broadcast_lobby()


# QA-112 (v3.9): minimum to start a match — a match starts with
# whoever is in the room, NEVER a full team (5v5 = 10). At least 2
# players total; in team modes (TDM mode 1, CTF mode 4) at least 1
# player on EACH team (RED 0 / BLUE 1). AUTO (-1) counts as able to
# fill either side: the minimum is met when (red + auto) >= 1 AND
# (blue + auto) >= 1 AND total >= 2. No maximum / full-team check.
func _start_minimum_reason() -> String:
	var total = m._lobby_players.size()
	if total < 2:
		return "NEED 2 PLAYERS"
	if GameData.game_mode == 1 or GameData.game_mode == 4:
		var red := 0
		var blue := 0
		var auto := 0
		for id in m._lobby_players.keys():
			match int((m._lobby_players[id] as Dictionary).get("team", -1)):
				0:
					red += 1
				1:
					blue += 1
				_:
					auto += 1
		if red + auto < 1 or blue + auto < 1:
			return "NEED RED + BLUE"
	return ""


func _start_minimum_met() -> bool:
	return _start_minimum_reason() == ""


func _refresh_lobby_buttons() -> void:
	# QA-112 (v3.9): CTF (mode 4) only lives on Skyfall. If the map
	# is anything else and the mode is still 4 (stale save, old
	# host, vote tally), fall back to Free-for-All before any
	# button is drawn, so CTF never shows as the picked mode.
	if not m.menu_lobby._ctf_available() and GameData.game_mode == 4:
		GameData.game_mode = 0
	# Map cards: the selected state lives on the CARD (cyan
	# border + teal fill + ✓ badge), same as before — the cards
	# are strip cards now, the arrays are the same.
	for i in m._map_buttons.size():
		var mb: Button = m._map_buttons[i]
		var selected: bool = i == GameData.map_id
		mb.disabled = not m._is_host
		if i < m._map_cards.size():
			(m._map_cards[i] as PanelContainer).add_theme_stylebox_override("panel", m.menu_lobby._map_card_stylebox(selected))
			(m._map_cards[i] as Control).modulate = Color(1, 1, 1, 1) if m._is_host else Color(1, 1, 1, 0.6)
		if i < m._map_card_badges.size():
			(m._map_card_badges[i] as Control).visible = selected
	# Game-mode popup row: current value + host-only state.
	if m._lobby_mode_value_lbl != null:
		m._lobby_mode_value_lbl.text = GameData.MODE_NAMES[GameData.game_mode]
	if m._lobby_mode_row != null:
		m._lobby_mode_row.modulate = Color.WHITE if m._is_host else Color(0.55, 0.55, 0.55, 1)
	if m._lobby_mode_hit != null:
		m._lobby_mode_hit.disabled = not m._is_host
	# Kill-limit stepper (host only, steps 5 / 10 / 15).
	if m._lobby_limit_value_lbl != null:
		m._lobby_limit_value_lbl.text = str(GameData.kill_limit)
	if m._lobby_limit_minus_btn != null:
		m._lobby_limit_minus_btn.disabled = not m._is_host or GameData.kill_limit <= 5
	if m._lobby_limit_plus_btn != null:
		m._lobby_limit_plus_btn.disabled = not m._is_host or GameData.kill_limit >= 15
	# Match-time stepper (host only, steps 3 / 5 / 10 min).
	if m._lobby_time_value_lbl != null:
		m._lobby_time_value_lbl.text = "%d min" % GameData.match_minutes
	if m._lobby_time_minus_btn != null:
		m._lobby_time_minus_btn.disabled = not m._is_host or GameData.match_minutes <= 3
	if m._lobby_time_plus_btn != null:
		m._lobby_time_plus_btn.disabled = not m._is_host or GameData.match_minutes >= 10
	# Max-players stepper (LAN + lobby readouts, host only).
	_refresh_max_buttons()
	# START: the Button keeps .text/.disabled (the flow test
	# reads both); the yellow kit art behind it dims when the
	# button is disabled. PRACTICE MAP likewise (blue art).
	if m._lobby_start_btn != null:
		m._lobby_start_btn.visible = m._is_host
		# QA-112 (v3.9): minimum to start — never a full team. Below
		# the minimum the button is disabled and says why.
		var min_reason := _start_minimum_reason()
		if min_reason != "":
			m._lobby_start_btn.disabled = true
			m._lobby_start_btn.text = min_reason
		else:
			m._lobby_start_btn.disabled = false
			# Force-start is explicit: the host may start with players not
			# ready, but the button says so.
			var ready_count := 0
			for id in m._lobby_players.keys():
				if bool(m._lobby_players[id].get("ready", false)):
					ready_count += 1
			if ready_count < m._lobby_players.size():
				m._lobby_start_btn.text = "START ANYWAY (%d/%d ready)" % [ready_count, m._lobby_players.size()]
			else:
				m._lobby_start_btn.text = "START MATCH"
		if m._lobby_start_art != null:
			m._lobby_start_art.modulate = Color(0.45, 0.45, 0.45, 0.85) if m._lobby_start_btn.disabled else Color.WHITE
	if m._lobby_start_box != null:
		m._lobby_start_box.visible = m._is_host
	if m._lobby_practice_btn != null:
		m._lobby_practice_btn.visible = m._is_host
	if m._lobby_practice_box != null:
		m._lobby_practice_box.visible = m._is_host
	if m._ready_btn != null:
		var my_id = m.multiplayer.get_unique_id()
		var me_ready: bool = bool(m._lobby_players.get(my_id, {}).get("ready", false))
		m._ready_btn.text = "READY ✓" if me_ready else "I'M READY"
		m.menu_ui._style_selected(m._ready_btn, me_ready, 22)
	# Private toggle (kit art, host only): setting button_pressed
	# fires toggled, and the lobby wrapper swaps the texture, so
	# this only sets the state.
	if m._lobby_private_btn != null:
		m._lobby_private_btn.button_pressed = GameData.room_private
		m._lobby_private_btn.disabled = not m._is_host
		m._lobby_private_btn.modulate = Color.WHITE if m._is_host else Color(0.55, 0.55, 0.55, 1)
	# Friendly fire (kit art, host only): same pattern.
	if m._ff_check != null:
		m._ff_check.button_pressed = GameData.friendly_fire
		m._ff_check.disabled = not m._is_host
		m._ff_check.modulate = Color.WHITE if m._is_host else Color(0.55, 0.55, 0.55, 1)
	if m._lobby_status != null:
		# QA-145 (v4.1, Worker V): the host used to read "pick a
		# map and mode, then start!" even while START sat disabled
		# saying NEED 2 PLAYERS — the status contradicted the
		# button. When the minimum is not met, the status now says
		# what is missing, so a host alone in the room knows they
		# need another phone, not a different button.
		if m._is_host:
			var why := _start_minimum_reason()
			if why == "NEED 2 PLAYERS":
				m._lobby_status.text = "Waiting for another player to join — a match needs at least 2 players."
			elif why == "NEED RED + BLUE":
				m._lobby_status.text = "Team mode needs a player on RED and a player on BLUE — pick a team below."
			else:
				m._lobby_status.text = "You are the host - pick a map and mode, then start!"
		else:
			m._lobby_status.text = "Waiting for the host to start the match..."
	if m._host_ip_label != null:
		# The host IP is the Host IP row in the left info panel
		# (the flow test reads this label: visible + IP in text).
		# The value is the bare IP: the "Host IP" caption already
		# names it, so "HOST IP: <ip>" repeated the caption.
		var ip_visible := false
		var ip := ""
		if m._is_host:
			ip = LanDiscovery.lan_ip()
			if ip != "":
				m._host_ip_label.text = ip
			else:
				m._host_ip_label.text = "No Wi-Fi IP found"
			ip_visible = true
		elif GameData.host_ip != "":
			ip = GameData.host_ip
			m._host_ip_label.text = ip
			ip_visible = true
		m._host_ip_label.visible = ip_visible
		if m._host_ip_chip != null:
			m._host_ip_chip.visible = ip_visible
		if m._room_info_values.has("Code"):
			if ip != "":
				(m._room_info_values["Code"] as Label).text = GameData.room_code(ip, GameData.room_name)
			else:
				(m._room_info_values["Code"] as Label).text = "—"
	# Room info (only the keys the compact lobby shows — Map,
	# Kill limit, Time and Friendly fire live in the strip and
	# the settings column now, so their keys are absent).
	if not m._room_info_values.is_empty():
		var priv := "Private" if GameData.room_private else "Public"
		if m._room_info_values.has("Room"):
			(m._room_info_values["Room"] as Label).text = "%s • %s" % [GameData.room_name, priv]
		if m._room_info_values.has("Players"):
			(m._room_info_values["Players"] as Label).text = "PLAYERS %d/%d" % [m._lobby_players.size(), GameData.max_players]
		if m._room_info_values.has("Mode"):
			(m._room_info_values["Mode"] as Label).text = GameData.MODE_NAMES[GameData.game_mode]
	if m._lobby_players_badge != null:
		m._lobby_players_badge.label_text = "%d/%d PLAYERS" % [m._lobby_players.size(), GameData.max_players]
	# QA-107 (v3.8): the limit is always kills now — Capture the
	# Flag (whose limit was captures) was removed.
	if m._limit_label != null:
		m._limit_label.text = "Kill limit:"
	if m._strip_limit_cap != null:
		m._strip_limit_cap.text = "KILL LIMIT"
	# Team popup row (team modes only) + its value + team dot.
	var team_mode := GameData.game_mode == 1 or GameData.game_mode == 4
	if m._team_section_label != null:
		m._team_section_label.visible = team_mode
	if m._lobby_team_value_lbl != null:
		m._lobby_team_value_lbl.text = "AUTO" if m._my_team == -1 else ("RED" if m._my_team == 0 else "BLUE")
	if m._lobby_team_dot != null:
		if m._my_team == 0:
			m._lobby_team_dot.texture = m.menu_lobby.DOT_TEX[0]
			m._lobby_team_dot.visible = true
		elif m._my_team == 1:
			m._lobby_team_dot.texture = m.menu_lobby.DOT_TEX[1]
			m._lobby_team_dot.visible = true
		else:
			m._lobby_team_dot.visible = false
	# Role popup row (Skyfall only) + value + icon; the team
	# banners show only for Skyfall CTF. Roles are labels only.
	var on_skyfall := GameData.map_id == GameData.SKYFALL_MAP_ID
	if m._role_section_label != null:
		m._role_section_label.visible = on_skyfall
	if m._role_row != null:
		m._role_row.visible = on_skyfall
	if m._lobby_role_value_lbl != null:
		m._lobby_role_value_lbl.text = GameData.ROLE_NAMES[GameData.role]
	if m._lobby_role_icon != null:
		m._lobby_role_icon.texture = _role_icon(m._my_team, GameData.role)
		m._lobby_role_icon.visible = on_skyfall
	if m._skyfall_banner_row != null:
		m._skyfall_banner_row.visible = on_skyfall and GameData.game_mode == 4
	# Your colour popup row: colour dot + name.
	if m._lobby_color_value_lbl != null:
		m._lobby_color_value_lbl.text = GameData.COLOR_NAMES[GameData.color_index]
	if m._lobby_color_dot != null:
		m._lobby_color_dot.texture = m.menu_lobby.DOT_TEX[GameData.color_index]
		m._lobby_color_dot.visible = true
	m.menu_lobby._refresh_vote_buttons()
	m.menu_lobby._update_lobby_map_arrows()


func _refresh_lobby_list() -> void:
	for c in m._lobby_list.get_children():
		c.queue_free()
	var ids: Array = m._lobby_players.keys()
	ids.sort()
	for id in ids:
		var info: Dictionary = m._lobby_players[id]
		m._lobby_list.add_child(_lobby_player_row(info, int(id)))
	# Empty slots: the room's free places, clearly empty, so the
	# host can see at a glance how many more can join.
	for k in range(m._lobby_players.size(), GameData.max_players):
		m._lobby_list.add_child(_lobby_empty_row())


# One kit player row (39 px): row art + portrait slot (navy patch
# over the art's baked cityscape thumbnail, kit avatar card as
# the frame, real portrait on top) + name + role icon + team dot
# (team modes) + crown (host) / YOU chip + ready check in the
# row's right circle (empty circle = not ready) + KICK (host).
func _lobby_row_shell() -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(0, 39)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := TextureRect.new()
	art.texture = m.menu_lobby.LIST_ROW_TEX
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(art)
	var patch := ColorRect.new()
	patch.color = Color(0.008, 0.137, 0.259)
	patch.set_anchors_preset(Control.PRESET_TOP_LEFT)
	patch.offset_left = 5
	patch.offset_top = 4
	patch.offset_right = 101
	patch.offset_bottom = 35
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(patch)
	var frame := TextureRect.new()
	frame.texture = m.menu_lobby.AVATAR_CARD_TEX
	frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	frame.offset_left = 37
	frame.offset_top = 3
	frame.offset_right = 70
	frame.offset_bottom = 36
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	return root


func _lobby_player_row(info: Dictionary, id: int) -> Control:
	var root := _lobby_row_shell()
	var portrait := TextureRect.new()
	portrait.texture = m.menu_screens._portrait_texture(int(info.get("portrait", 0)))
	portrait.set_anchors_preset(Control.PRESET_TOP_LEFT)
	portrait.offset_left = 37
	portrait.offset_top = 3
	portrait.offset_right = 70
	portrait.offset_bottom = 36
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(portrait)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 108
	row.offset_top = 2
	row.offset_right = -56
	row.offset_bottom = -2
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	# Name in a clipping wrapper: a long name's minimum width
	# (its full text) would push the role icon / dot / KICK out
	# of the row (a Label's clip_contents does NOT shrink its
	# minimum size in Godot 4.7). The wrapper's minimum width
	# is 0, so the name takes only the space left and truncates
	# with an ellipsis instead of shoving the KICK off the row.
	var name_wrap := Control.new()
	name_wrap.clip_contents = true
	name_wrap.custom_minimum_size = Vector2(0, 24)
	name_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_wrap)
	var lbl := Label.new()
	lbl.text = String(info.get("name", "Player"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_font_override("font", m.FONT_BODY_SEMIBOLD)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", GameData.PLAYER_COLORS[int(info.get("color", 0)) % GameData.PLAYER_COLORS.size()])
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_contents = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_wrap.add_child(lbl)
	# Each player's Skyfall role icon, small, next to their name.
	# The icon matches THAT player's team + role; team -1 / unset
	# falls back to red. Roles are labels only.
	var role_icon := TextureRect.new()
	role_icon.texture = _role_icon(int(info.get("team", -1)), int(info.get("role", 0)))
	role_icon.custom_minimum_size = Vector2(26, 26)
	role_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	role_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	role_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	role_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(role_icon)
	# Team dot in team modes (RED / BLUE; AUTO shows no dot).
	if GameData.game_mode == 1 or GameData.game_mode == 4:
		var pt: int = int(info.get("team", -1))
		if pt == 0 or pt == 1:
			var dot := TextureRect.new()
			dot.texture = m.menu_lobby.DOT_TEX[pt]
			dot.custom_minimum_size = Vector2(14, 14)
			dot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			dot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(dot)
	# Host = crown badge (kit); the HOST text chip is gone.
	if id == 1:
		var crown := TextureRect.new()
		crown.texture = m.menu_lobby.CROWN_TEX
		crown.custom_minimum_size = Vector2(30, 16)
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(crown)
	elif id == m.multiplayer.get_unique_id():
		row.add_child(m.menu_lobby._lobby_chip("YOU", m.UI_ACCENT))
	# Ready = green check in the row's right circle (the kit's
	# own selected-row language); not ready = the circle stays
	# empty and the name dims.
	var is_ready: bool = bool(info.get("ready", false))
	if is_ready:
		var check := TextureRect.new()
		check.texture = m.menu_lobby.CHECK_GREEN_TEX
		# IGNORE_SIZE: without it the check keeps the texture's
		# 69x74 minimum size and renders huge, spilling over the
		# row and the panel edge. Offsets centre the 24x24 check
		# on the row art's radio circle (art x~407 of 450).
		check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		check.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		check.offset_left = -52
		check.offset_top = 8
		check.offset_right = -28
		check.offset_bottom = 32
		check.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(check)
	else:
		lbl.modulate = Color(0.7, 0.7, 0.7, 1)
	# The host can remove a player from the room. Small on
	# purpose (2026-12-06): 52x26 at 14 px, centred in the row —
	# the old 64x32 button grew to 71x41 on its stylebox margins
	# and overflowed the 39 px row. The stylebox margins are
	# tightened here (the shared _style_button margins are 20/10
	# and would grow it again); the row ends 4 px clear of the
	# ready-check circle (HBox right inset -56 vs check at -52).
	if m._is_host and id != 1 and id != m.multiplayer.get_unique_id():
		var kick_btn := Button.new()
		kick_btn.text = "KICK"
		kick_btn.custom_minimum_size = Vector2(52, 26)
		m.menu_ui._style_button(kick_btn, 14, 26)
		for kind in ["normal", "hover", "pressed", "disabled"]:
			var sb := kick_btn.get_theme_stylebox(kind) as StyleBoxFlat
			if sb != null:
				sb.content_margin_left = 8
				sb.content_margin_right = 8
				sb.content_margin_top = 3
				sb.content_margin_bottom = 3
		kick_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		kick_btn.pressed.connect(m._on_kick_pressed.bind(id))
		row.add_child(kick_btn)
		m.menu_ui._connect_scroll_button(kick_btn, m._lobby_left_scroll)
	return root


func _lobby_empty_row() -> Control:
	var root := _lobby_row_shell()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 108
	row.offset_top = 2
	row.offset_right = -56
	row.offset_bottom = -2
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	var lbl := Label.new()
	lbl.text = "Waiting for player…"
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", m.FONT_BODY)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", m.UI_FONT_MUTED)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	return root


func _on_max_pressed(n: int) -> void:
	# Kept for compatibility: the old 2/4/6/8/10/12 selector called
	# this; the stepper (v4.3 tweaks) calls _on_max_stepped below.
	# Both write the same GameData.max_players.
	m.menu_ui._click()
	GameData.max_players = clampi(n, 2, 12)
	_refresh_max_buttons()


# Stepper (v4.3 tweaks, Vijay): − / + moves the max by 2,
# clamped to 2..12 — the same values the old selector offered.
func _on_max_stepped(delta: int) -> void:
	m.menu_ui._click()
	GameData.max_players = clampi(GameData.max_players + delta * 2, 2, 12)
	_refresh_max_buttons()


func _refresh_max_buttons() -> void:
	# Stepper readout (v4.3 tweaks): the number label shows the
	# current max; the − / + buttons disable at the ends (2 / 12).
	if m._max_value_label != null:
		m._max_value_label.text = str(GameData.max_players)
	if m._max_minus_btn != null:
		m._max_minus_btn.disabled = GameData.max_players <= 2
	if m._max_plus_btn != null:
		m._max_plus_btn.disabled = GameData.max_players >= 12
	# Compact lobby (2026-12-06): the same stepper lives in the
	# lobby's settings column (host only) — same values, same ends.
	if m._lobby_max_value_label != null:
		m._lobby_max_value_label.text = str(GameData.max_players)
	if m._lobby_max_minus_btn != null:
		m._lobby_max_minus_btn.disabled = not m._is_host or GameData.max_players <= 2
	if m._lobby_max_plus_btn != null:
		m._lobby_max_plus_btn.disabled = not m._is_host or GameData.max_players >= 12


# Lobby max-players stepper: same step/clamp as the LAN stepper,
# then broadcast so every phone in the room sees the new max.
func _on_lobby_max_stepped(delta: int) -> void:
	if not m._is_host:
		return
	_on_max_stepped(delta)
	m._broadcast_lobby()


func _on_private_toggled(on: bool) -> void:
	GameData.room_private = on
	# v3.6 QA-068: the password field greys out when Private is
	# off, so it is obvious it does nothing until Private is on.
	# The text is kept, not cleared — flip Private back on and
	# the password is still there.
	if m._room_password_input != null:
		m._room_password_input.editable = on


func _on_friendly_fire_toggled(on: bool) -> void:
	if not m._is_host:
		return
	GameData.friendly_fire = on
	m._broadcast_lobby()


func _update_my_ip_label() -> void:
	if m._my_ip_label == null:
		return
	var ip := LanDiscovery.lan_ip()
	if ip != "":
		# Short form (v4.3): the LAN screen's IP bar is one line.
		# Friends no longer type the IP to join (simplified join:
		# tap the room, or type its room code), so the tail says
		# that instead.
		m._my_ip_label.text = "Your IP on this Wi-Fi: " + ip + " — friends tap your room to join."
	else:
		m._my_ip_label.text = "No Wi-Fi IP found — connect to Wi-Fi or a hotspot first."


func _room_card() -> Dictionary:
	# The announcement other phones see in their room list.
	return {
		"room_name": GameData.room_name,
		"host_name": GameData.player_name,
		"players": m._lobby_players.size(),
		"max_players": GameData.max_players,
		"map_id": GameData.map_id,
		"mode": GameData.game_mode,
		"status": m._room_status,
		"port": m._server_port(),
		"private": GameData.room_private,
	}

