## Player preferences and the two mixer buses. Static, so menus and gameplay share it.
extends RefCounted

const PATH := "user://settings.cfg"
## Extra gain on top of each clip's own level. The first builds were mixed far too
## quietly for a room with people in it; the limiter keeps loud moments clean.
const EFFECTS_GAIN_DB := 9.0
const MUSIC_GAIN_DB := 7.0

static var values := {"master": 1.0, "music": 0.8, "effects": 1.0, "rumble": true, "flicker": true,
	"minimap": true,
	# Test builds carry the "uji" feature and show the meter from the start.
	"graphics": 0, "show_fps": OS.has_feature("uji")}
static var ready := false

static func ensure() -> void:
	if ready:
		return
	ready = true
	for bus in ["Music", "Effects"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	limiter.release = 0.12
	AudioServer.add_bus_effect(0, limiter)
	if _persistent():
		var file := ConfigFile.new()
		if file.load(PATH) == OK:
			for key in values:
				var saved: Variant = file.get_value("settings", key, values[key])
				if typeof(saved) == typeof(values[key]):
					values[key] = clampf(saved, 0.0, 1.5) if saved is float else saved
	apply()

## Test and capture scripts must not touch the player's own preferences.
static func _persistent() -> bool:
	return not ("--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args())

static func set_value(key: String, value: Variant) -> void:
	values[key] = value
	apply()

static func apply() -> void:
	_level(0, values.master, 0.0)
	_level(AudioServer.get_bus_index("Music"), values.music, MUSIC_GAIN_DB)
	_level(AudioServer.get_bus_index("Effects"), values.effects, EFFECTS_GAIN_DB)

static func _level(bus: int, amount: float, gain: float) -> void:
	AudioServer.set_bus_mute(bus, amount < 0.01)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(amount, 0.01)) + gain)

static func save() -> void:
	if not _persistent():
		return
	var file := ConfigFile.new()
	for key in values:
		file.set_value("settings", key, values[key])
	file.save(PATH)
