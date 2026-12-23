extends Node
## Two looping ambience beds. The whisper bed follows tension with slow volume ramps.
var wind: AudioStreamPlayer
var designed: AudioStreamPlayer
var elapsed := 0.0
var danger := 0.0
var haunting := false
var sfx_duck_db := 0.0
var rng := RandomNumberGenerator.new()
var pulse_period := 11.0
var phase := 0.0
func _ready() -> void:
	wind = AudioStreamPlayer.new()
	designed = AudioStreamPlayer.new()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.randomize()
	pulse_period = rng.randf_range(9, 16)
	phase = rng.randf_range(0, TAU)
	_load_track(wind, "wind", -22)
	_load_track(designed, "designed", -48)
func _load_track(player: AudioStreamPlayer, id: String, volume: float) -> void:
	preload("res://scripts/settings.gd").ensure()
	player.bus = "Music"
	player.name = id.capitalize()
	player.volume_db = volume
	var path := "res://assets/audio/" + id + ".ogg"
	if ResourceLoader.exists(path):
		var stream: AudioStreamOggVorbis = load(path)
		stream.loop = true
		player.stream = stream
	add_child(player)
func start() -> void:
	for track in [wind, designed]:
		if track.stream != null and not track.playing:
			track.play(rng.randf_range(0, minf(track.stream.get_length() * 0.5, 10)))
func levels() -> Vector2:
	var swell := (sin(elapsed * TAU / pulse_period + phase) + 1) * 0.5
	return Vector2((-28 if haunting else -22) - sfx_duck_db * 0.25, (-11 if haunting else lerpf(-46, -30, swell) + danger * 8.0) - sfx_duck_db)
func _process(delta: float) -> void:
	elapsed += delta
	var target := levels()
	wind.volume_db = move_toward(wind.volume_db, target.x, delta * 2.5)
	designed.volume_db = move_toward(designed.volume_db, target.y, delta * (7.0 if haunting else 3.0))
func _notification(what: int) -> void:
	if (what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED) and wind != null:
		wind.stream_paused = what == NOTIFICATION_PAUSED
		designed.stream_paused = what == NOTIFICATION_PAUSED

func _exit_tree() -> void:
	for track in [wind, designed]:
		if is_instance_valid(track):
			track.stop()
			track.stream = null
