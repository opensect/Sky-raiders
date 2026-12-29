extends Control

# Screen-space feedback for incoming damage. Each direction fades independently.
const DURATION := 0.7
const MAX_PULSES := 4
var _pulses: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)


func pulse(direction: Vector2) -> void:
	if _pulses.size() >= MAX_PULSES:
		_pulses.pop_front()
	_pulses.append({"direction": direction.normalized(), "time": DURATION})
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	for i in range(_pulses.size() - 1, -1, -1):
		_pulses[i]["time"] = float(_pulses[i]["time"]) - delta
		if float(_pulses[i]["time"]) <= 0.0:
			_pulses.remove_at(i)
	queue_redraw()
	if _pulses.is_empty():
		set_process(false)


func _draw() -> void:
	var center := size * 0.5
	var radius := clampf(minf(size.x, size.y) * 0.15, 65.0, 125.0)
	for item in _pulses:
		var direction: Vector2 = item["direction"]
		var alpha := clampf(float(item["time"]) / DURATION, 0.0, 1.0)
		var ink := Color(1.0, 0.22, 0.13, alpha * 0.85)
		if direction.is_zero_approx():
			# Environmental damage has no known direction.
			draw_arc(center, radius + 12.0, 0.0, TAU, 64, ink, 3.0, true)
		else:
			var angle := direction.angle()
			draw_arc(center, radius, angle - 0.38, angle + 0.38, 24, Color(0.1, 0.02, 0.02, alpha * 0.7), 10.0, true)
			draw_arc(center, radius, angle - 0.34, angle + 0.34, 24, ink, 6.0, true)
