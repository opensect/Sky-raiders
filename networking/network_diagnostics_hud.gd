class_name NetworkDiagnosticsHUD
extends CanvasLayer

## Phase 6: Developer network diagnostics overlay.
##
## Displays real-time network performance metrics in an overlay panel.
## Hidden by default, toggled with F3 key or --net-stats command line flag.
##
## Features:
## - Ping, jitter, packet loss visualization
## - Connection quality indicator
## - Snapshot rate and delivery stats
## - Server FPS and peer count
## - Reconciliation and extrapolation counters
## - Color-coded quality indicators
##
## Security:
## - Does NOT expose session tokens or authentication data
## - Only shows network performance metrics
## - Developer-only feature (not in production builds)

var network_stats: NetworkStats
var game_node: Node

## UI Elements
var panel: PanelContainer
var content: VBoxContainer
var title_label: Label
var stats_grid: GridContainer
var quality_indicator: Panel
var quality_label: Label
var fps_label: Label

## Update rate
var update_timer: float = 0.0
const UPDATE_INTERVAL: float = 0.25  # 4 times per second

## Visibility
var is_visible: bool = false

## Style constants
const BG_COLOR := Color(0.07, 0.11, 0.18, 0.95)
const TITLE_COLOR := Color(0.0, 0.898, 1.0)  # Cyan
const LABEL_COLOR := Color(0.847, 0.957, 1.0)  # Ice
const VALUE_COLOR := Color(0.847, 0.957, 1.0)
const MUTED_COLOR := Color(0.522, 0.655, 0.741)  # Muted


func _init(net_stats: NetworkStats, game: Node) -> void:
	network_stats = net_stats
	game_node = game


func _ready() -> void:
	name = "NetworkDiagnosticsHUD"
	layer = 100  # Top layer
	
	_build_ui()
	
	# Start hidden
	visible = is_visible
	
	print("NetworkDiagnosticsHUD: Ready (press F3 to toggle)")


func _build_ui() -> void:
	"""Build the diagnostics overlay UI."""
	
	# Main panel (top-left corner)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(400, 0)
	add_child(panel)
	
	# Style panel
	var style := StyleBoxFlat.new()
	style.bg_color = BG_COLOR
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = TITLE_COLOR
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 12
	style.content_margin_top = 8
	style.content_margin_right = 12
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	
	# Content container
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	
	# Title
	title_label = Label.new()
	title_label.text = "NETWORK DIAGNOSTICS"
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.add_theme_color_override("font_color", TITLE_COLOR)
	content.add_child(title_label)
	
	# Quality indicator row
	var quality_row := HBoxContainer.new()
	quality_row.add_theme_constant_override("separation", 8)
	content.add_child(quality_row)
	
	var quality_title := Label.new()
	quality_title.text = "Connection:"
	quality_title.add_theme_font_size_override("font_size", 14)
	quality_title.add_theme_color_override("font_color", LABEL_COLOR)
	quality_title.custom_minimum_size = Vector2(100, 0)
	quality_row.add_child(quality_title)
	
	quality_indicator = Panel.new()
	quality_indicator.custom_minimum_size = Vector2(16, 16)
	quality_row.add_child(quality_indicator)
	
	var indicator_style := StyleBoxFlat.new()
	indicator_style.bg_color = Color.GREEN
	indicator_style.corner_radius_top_left = 8
	indicator_style.corner_radius_top_right = 8
	indicator_style.corner_radius_bottom_left = 8
	indicator_style.corner_radius_bottom_right = 8
	quality_indicator.add_theme_stylebox_override("panel", indicator_style)
	
	quality_label = Label.new()
	quality_label.text = "Unknown"
	quality_label.add_theme_font_size_override("font_size", 14)
	quality_label.add_theme_color_override("font_color", VALUE_COLOR)
	quality_row.add_child(quality_label)
	
	# Separator
	var sep1 := HSeparator.new()
	sep1.add_theme_constant_override("separation", 4)
	content.add_child(sep1)
	
	# Stats grid (2 columns: label, value)
	stats_grid = GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 16)
	stats_grid.add_theme_constant_override("v_separation", 4)
	content.add_child(stats_grid)
	
	# Add stat rows
	_add_stat_row("Ping (avg):", "ping_avg")
	_add_stat_row("Ping (min):", "ping_min")
	_add_stat_row("Ping (max):", "ping_max")
	_add_stat_row("Jitter:", "jitter")
	_add_stat_row("Packet Loss:", "packet_loss")
	_add_stat_row("Snapshot Rate:", "snapshot_rate")
	_add_stat_row("Snapshot Gap:", "snapshot_gap")
	_add_stat_row("Connected Peers:", "peer_count")
	
	# Separator
	var sep2 := HSeparator.new()
	sep2.add_theme_constant_override("separation", 4)
	content.add_child(sep2)
	
	# Advanced stats
	_add_stat_row("Reconciliations:", "reconciliations")
	_add_stat_row("Extrapolations:", "extrapolations")
	_add_stat_row("Stale Snapshots:", "stale_snapshots")
	_add_stat_row("RPC Rejections:", "rpc_rejections")
	
	# Separator
	var sep3 := HSeparator.new()
	sep3.add_theme_constant_override("separation", 4)
	content.add_child(sep3)
	
	# FPS (from game)
	fps_label = Label.new()
	fps_label.add_theme_font_size_override("font_size", 12)
	fps_label.add_theme_color_override("font_color", MUTED_COLOR)
	content.add_child(fps_label)
	
	# Footer hint
	var hint := Label.new()
	hint.text = "Press F3 to hide • F4 to reset stats"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", MUTED_COLOR)
	content.add_child(hint)


func _add_stat_row(label_text: String, value_id: String) -> void:
	"""Add a labeled stat row to the grid."""
	
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", LABEL_COLOR)
	label.custom_minimum_size = Vector2(140, 0)
	stats_grid.add_child(label)
	
	var value := Label.new()
	value.text = "---"
	value.add_theme_font_size_override("font_size", 12)
	value.add_theme_color_override("font_color", VALUE_COLOR)
	value.set_meta("value_id", value_id)
	stats_grid.add_child(value)


func _process(delta: float) -> void:
	# Check for toggle key
	if Input.is_action_just_pressed("ui_text_toggle_debug"):  # F3
		toggle_visibility()
	
	if Input.is_key_pressed(KEY_F4):
		if network_stats:
			network_stats.reset_session_stats()
	
	if not is_visible or not network_stats:
		return
	
	# Update at fixed interval
	update_timer += delta
	if update_timer >= UPDATE_INTERVAL:
		update_timer = 0.0
		_update_display()


func _update_display() -> void:
	"""Update all displayed statistics."""
	var stats := network_stats.get_stats_dict()
	
	# Update quality indicator
	var quality: int = stats["connection_quality"]
	var quality_str: String = stats["connection_quality_str"]
	var quality_color := network_stats.get_quality_color(quality)
	
	quality_label.text = quality_str
	
	var indicator_style: StyleBoxFlat = quality_indicator.get_theme_stylebox("panel")
	if indicator_style:
		indicator_style.bg_color = quality_color
	
	# Update stat values
	for child in stats_grid.get_children():
		if not child is Label:
			continue
		if not child.has_meta("value_id"):
			continue
		
		var value_id: String = child.get_meta("value_id")
		var value_text := _format_stat_value(value_id, stats)
		child.text = value_text
	
	# Update FPS
	if game_node and game_node.has_method("get_process_delta_time"):
		var fps := Engine.get_frames_per_second()
		var delta_ms := game_node.get_process_delta_time() * 1000.0
		fps_label.text = "FPS: %d (%.1f ms)" % [fps, delta_ms]
	else:
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second()


func _format_stat_value(value_id: String, stats: Dictionary) -> String:
	"""Format a stat value for display."""
	
	match value_id:
		"ping_avg":
			return "%.0f ms" % stats.get("ping_avg_ms", 0.0)
		"ping_min":
			return "%.0f ms" % stats.get("ping_min_ms", 0.0)
		"ping_max":
			return "%.0f ms" % stats.get("ping_max_ms", 0.0)
		"jitter":
			return "%.1f ms" % stats.get("jitter_avg_ms", 0.0)
		"packet_loss":
			var loss_pct: float = stats.get("packet_loss_pct", 0.0)
			if loss_pct < 0.1:
				return "%.2f%%" % loss_pct
			else:
				return "%.1f%%" % loss_pct
		"snapshot_rate":
			return "%.1f Hz" % stats.get("snapshot_rate_hz", 0.0)
		"snapshot_gap":
			return "%.0f ms" % stats.get("snapshot_interval_ms", 0.0)
		"peer_count":
			return str(stats.get("connected_peers", 0))
		"reconciliations":
			return str(stats.get("reconciliation_count", 0))
		"extrapolations":
			return str(stats.get("extrapolation_count", 0))
		"stale_snapshots":
			return str(stats.get("stale_snapshot_count", 0))
		"rpc_rejections":
			return str(stats.get("rpc_rejection_count", 0))
		_:
			return "---"


func toggle_visibility() -> void:
	"""Toggle diagnostics panel visibility."""
	is_visible = not is_visible
	visible = is_visible
	
	print("NetworkDiagnosticsHUD: %s" % ("shown" if is_visible else "hidden"))


func show_diagnostics() -> void:
	"""Show diagnostics panel."""
	is_visible = true
	visible = true


func hide_diagnostics() -> void:
	"""Hide diagnostics panel."""
	is_visible = false
	visible = false


func set_stats_manager(net_stats: NetworkStats) -> void:
	"""Update the network stats reference."""
	network_stats = net_stats
