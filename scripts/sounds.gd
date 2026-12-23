## Original synthesised effects (tools/build_sounds.py) played at a point in the world.
extends RefCounted

const Settings = preload("res://scripts/settings.gd")
const FOLDER := "res://assets/audio/fx/"
static var _cache: Dictionary = {}

static func get_stream(kind: String) -> AudioStream:
	if not _cache.has(kind):
		var path := FOLDER + kind + ".ogg"
		_cache[kind] = load(path) if ResourceLoader.exists(path) else null
	return _cache[kind]

static func play_at(parent: Node, position: Vector3, kind: String, volume_db := 0.0, pitch := 1.0, reach := 24.0) -> AudioStreamPlayer3D:
	var stream := get_stream(kind)
	if stream == null or not parent.is_inside_tree():
		return null
	Settings.ensure()
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "Effects"
	player.volume_db = volume_db - 6.0
	player.pitch_scale = pitch
	player.unit_size = 5.0
	player.max_distance = reach
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play()
	return player

## Not tied to a place: stingers, interface sounds.
static func play(parent: Node, kind: String, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	var stream := get_stream(kind)
	if stream == null or not parent.is_inside_tree():
		return null
	Settings.ensure()
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "Effects"
	player.volume_db = volume_db - 6.0
	player.pitch_scale = pitch
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	return player
