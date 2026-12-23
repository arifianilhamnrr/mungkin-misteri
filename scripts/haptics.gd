extends Node
## Standard rumble; does not claim DualSense adaptive-trigger effects.
signal pulse_requested(pattern: String)
const Settings = preload("res://scripts/settings.gd")
## Bluetooth pads drop or swallow pulses shorter than a couple of radio frames, so
## very short ticks are stretched and lifted to something the motors can answer.
const SHORTEST_PULSE := 0.09
const WEAKEST_PULSE := 0.22
var device_id := -1
var current_pattern := ""
var pulses: Array = []
var pulse_index := 0
var remaining := 0.0
var priority := -1
var hold_wait := 0.0

func play(pattern: String) -> void:
	var priorities := {"strike": 0, "ignite": 1, "door": 2, "ghost": 2, "overheat": 3, "slam": 4, "lunge": 5}
	var next_priority: int = priorities.get(pattern, 0)
	if not pulses.is_empty() and next_priority < priority:
		return
	# No cancel here: over Bluetooth a cancel right before a pulse can swallow both.
	pulses.clear()
	current_pattern = pattern
	priority = next_priority
	pulse_requested.emit(pattern)
	match pattern:
		"overheat": pulses = [[0.55, 0.8, 0.20], [0.0, 0.0, 0.09], [0.75, 0.9, 0.27]]
		"ghost": pulses = [[0.35, 0.55, 0.17], [0.0, 0.0, 0.12], [0.7, 0.35, 0.22], [0.0, 0.0, 0.12], [0.35, 0.7, 0.24]]
		"slam": pulses = [[1.0, 1.0, 0.26], [0.0, 0.0, 0.07], [0.3, 0.5, 0.16]]
		"lunge": pulses = [[1.0, 1.0, 0.7], [0.4, 0.7, 0.3]]
		"door": pulses = [[0.25, 0.3, 0.12]]
		"ignite": pulses = [[0.35, 0.2, 0.10]]
		_: pulses = [[0.25, 0.1, 0.09]]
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
	if not Settings.values.rumble:
		return
	var silent: bool = pulse[0] <= 0.0 and pulse[1] <= 0.0
	if not silent:
		_send(maxf(pulse[0], WEAKEST_PULSE), pulse[1], maxf(pulse[2], SHORTEST_PULSE))

## The wheel turning under the thumb: a purr that grows until the spark.
func hold(progress: float, delta: float) -> void:
	hold_wait -= delta
	if hold_wait > 0.0 or priority > 0 or not Settings.values.rumble:
		return
	hold_wait = 0.1
	_send(lerpf(0.24, 0.7, progress), lerpf(0.08, 0.4, progress), 0.11)

func _send(weak: float, strong: float, seconds: float) -> void:
	if device_id < 0:
		# Playing by touch: the phone itself is the pad.
		if OS.has_feature("mobile"):
			Input.vibrate_handheld(int(seconds * 1000.0), clampf(maxf(weak, strong), 0.1, 1.0))
		return
	for pad in _targets():
		Input.start_joy_vibration(pad, weak, strong, seconds)
	_android_pad(weak, strong, seconds)

## Normally just the pad in use. Over Bluetooth one physical pad can show up twice
## (its own driver plus an XInput or Steam copy) and the copy that sends the buttons
## may not be the one with motors, so then every pad that can rumble gets the pulse.
func _targets() -> Array:
	var pads := Input.get_connected_joypads()
	if device_id in pads and Input.has_joy_vibration(device_id):
		return [device_id]
	var capable: Array = []
	for pad in pads:
		if Input.has_joy_vibration(pad):
			capable.append(pad)
	return capable

## Godot has no controller rumble on Android; the game's own plugin supplies it.
func _android_pad(weak: float, strong: float, seconds: float) -> void:
	var plugin := _plugin("vibrateController")
	if plugin == null:
		return
	var reached: int = plugin.vibrateController(weak, strong, int(seconds * 1000.0))
	# Android gives no access to this pad's motors, so the device in the hands answers.
	if reached == 0 and seconds > 0.0:
		Input.vibrate_handheld(int(seconds * 1000.0), clampf(maxf(weak, strong), 0.1, 1.0))

func _plugin(method: String) -> Object:
	if OS.get_name() != "Android" or not Engine.has_singleton("RumahUpdateInstaller"):
		return null
	var plugin := Engine.get_singleton("RumahUpdateInstaller")
	return plugin if plugin.has_java_method(method) else null

## One long pulse on every pad, and a plain account of what the system answered.
func test() -> String:
	play("lunge")
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return "Belum ada stik yang tersambung."
	if OS.get_name() == "Android":
		var plugin := _plugin("describeControllers")
		return plugin.describeControllers() if plugin != null else "Pemeriksa getaran tidak ada di versi ini."
	var lines: Array = []
	for pad in pads:
		lines.append("%s: %s" % [Input.get_joy_name(pad), "motor ditemukan, getaran dikirim." if Input.has_joy_vibration(pad) else "sistem tidak menemukan motor getar."])
	return "\n".join(lines)

func stop() -> void:
	for pad in _targets():
		Input.stop_joy_vibration(pad)
	if not pulses.is_empty():
		_android_pad(0.0, 0.0, 0.0)
	pulses.clear()
	current_pattern = ""
	priority = -1
	remaining = 0.0

func _exit_tree() -> void:
	stop()
