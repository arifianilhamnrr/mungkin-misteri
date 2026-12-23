## Effects played at a point in the world: CC0 recordings (tools/build_recordings.py)
## and a few synthesised ones (tools/build_sounds.py).
extends RefCounted

const Settings = preload("res://scripts/settings.gd")
## A recording at volume 0 beside the player peaks just under the limiter.
const BASE := -10.0
const FOLDER := "res://assets/audio/fx/"
static var _cache: Dictionary = {}
static var _last: Dictionary = {}

static func get_stream(kind: String) -> AudioStream:
	if not _cache.has(kind):
		# "creak", "creak_2", "creak_3": takes of the same sound.
		var takes: Array = []
		for suffix in ["", "_2", "_3"]:
			var path: String = FOLDER + kind + suffix + ".ogg"
			if ResourceLoader.exists(path):
				takes.append(load(path))
		_cache[kind] = takes
	var found: Array = _cache[kind]
	if found.is_empty():
		return null
	var index := randi() % found.size()
	if found.size() > 1 and index == _last.get(kind, -1):
		index = (index + 1) % found.size()
	_last[kind] = index
	return found[index]

static func play_at(parent: Node, position: Vector3, kind: String, volume_db := 0.0, pitch := 1.0, reach := 24.0) -> AudioStreamPlayer3D:
	var stream := get_stream(kind)
	if stream == null or not parent.is_inside_tree():
		return null
	Settings.ensure()
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "Effects"
	player.volume_db = volume_db + BASE
	player.pitch_scale = pitch
	player.unit_size = 5.0
	# Godot dulls 3D sounds by default, which turns a lighter click into a thump.
	player.attenuation_filter_cutoff_hz = 20500.0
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
	player.volume_db = volume_db + BASE
	player.pitch_scale = pitch
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	return player
