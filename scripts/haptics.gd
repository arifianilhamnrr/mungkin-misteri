extends Node
## Standard rumble; does not claim DualSense adaptive-trigger effects.
signal pulse_requested(pattern: String)
var device_id := -1
var current_pattern := ""
var pulses: Array = []
var pulse_index := 0
var remaining := 0.0
var priority := -1

func play(pattern: String) -> void:
	var priorities := {"strike": 0, "ignite": 1, "ghost": 2, "overheat": 3}
	var next_priority: int = priorities.get(pattern, 0)
	if not pulses.is_empty() and next_priority < priority:
		return
	stop()
	current_pattern = pattern
	priority = next_priority
	pulse_requested.emit(pattern)
	match pattern:
		"overheat": pulses = [[0.55, 0.8, 0.20], [0.0, 0.0, 0.09], [0.75, 0.9, 0.27]]
		"ghost": pulses = [[0.35, 0.55, 0.17], [0.0, 0.0, 0.12], [0.7, 0.35, 0.22], [0.0, 0.0, 0.12], [0.35, 0.7, 0.24]]
		"ignite": pulses = [[0.18, 0.08, 0.07]]
		_: pulses = [[0.10, 0.02, 0.045]]
	pulse_index = 0
	_start_pulse()

func _process(delta: float) -> void:
	if pulses.is_empty():
		return
	remaining -= delta
	if remaining <= 0:
		pulse_index += 1
		if pulse_index >= pulses.size():
			stop()
		else:
			_start_pulse()

func _start_pulse() -> void:
	var pulse: Array = pulses[pulse_index]
	remaining = pulse[2]
	if device_id in Input.get_connected_joypads() and Input.has_joy_vibration(device_id):
		Input.start_joy_vibration(device_id, pulse[0], pulse[1], pulse[2])

func stop() -> void:
	if device_id in Input.get_connected_joypads():
		Input.stop_joy_vibration(device_id)
	pulses.clear()
	current_pattern = ""
	priority = -1
	remaining = 0.0

func _exit_tree() -> void:
	stop()
