extends Node3D
## One-shot foley. Cadence follows actual displacement, never held movement buttons.
signal cue_played(clip: String, side: int, pitch: float, volume_db: float)
const STEP_START_DISTANCE := 0.18
const WALK_STEP_DISTANCE := 0.73
const RUN_STEP_DISTANCE := 0.90
var left_foot: AudioStreamPlayer3D
var right_foot: AudioStreamPlayer3D
var lighter_player: AudioStreamPlayer3D
var ghost_player: AudioStreamPlayer3D
var rng := RandomNumberGenerator.new()
var clips: Dictionary = {}
var next_foot := -1
var distance_since_step := 0.0
var next_step_distance := STEP_START_DISTANCE
var previous_left := -1
var previous_right := -1
var previous_ghost := -1
var ghost_fade: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.randomize()
	for prefix in ["step_left_", "step_right_", "ghost_"]:
		for i in 3:
			_load_clip(prefix + str(i))
	_load_clip("lighter_click")
	left_foot = _make_player("LeftFoot", Vector3(-0.21, 0.08, 0), 2.0)
	right_foot = _make_player("RightFoot", Vector3(0.21, 0.08, 0), 2.0)
	lighter_player = _make_player("LighterClick", Vector3(0.15, 1.37, -0.44), 1.0)
	ghost_player = _make_player("ApparitionVoice", Vector3.ZERO, 1.2)
	ghost_player.top_level = true
	ghost_player.max_distance = 18
	ghost_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	ghost_player.unit_size = 4.0

func _load_clip(id: String) -> void:
	var path := "res://assets/audio/sfx/" + id + ".wav"
	if ResourceLoader.exists(path):
		var stream: AudioStreamWAV = load(path)
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		clips[id] = stream

func _make_player(id: String, position: Vector3, pan: float) -> AudioStreamPlayer3D:
	var speaker := AudioStreamPlayer3D.new()
	speaker.name = id
	speaker.position = position
	speaker.panning_strength = pan
	speaker.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	speaker.max_polyphony = 1
	add_child(speaker)
	return speaker

func _choose(previous: int) -> int:
	var index := rng.randi_range(0, 2)
	if index == previous:
		index = (index + rng.randi_range(1, 2)) % 3
	return index

func _play(speaker: AudioStreamPlayer3D, id: String, side: int, pitch: float, volume: float) -> void:
	speaker.pitch_scale = pitch
	speaker.volume_db = volume
	if clips.has(id):
		speaker.stream = clips[id]
		speaker.play()
	cue_played.emit(id, side, pitch, volume)

func reset_stride() -> void:
	distance_since_step = 0.0
	next_step_distance = STEP_START_DISTANCE

func advance_footsteps(delta: float, speed: float, grounded: bool, can_move: bool) -> void:
	if not can_move or not grounded or speed < 0.12:
		reset_stride()
		return
	# A long stalled frame must never create a burst of queued footsteps.
	distance_since_step += speed * minf(maxf(delta, 0.0), 0.1)
	if distance_since_step < next_step_distance:
		return
	var intensity := clampf((speed - 1.25) / (3.3 - 1.25), 0.0, 1.0)
	var side := next_foot
	var index := _choose(previous_left if side < 0 else previous_right)
	var clip := ("step_left_" if side < 0 else "step_right_") + str(index)
	if side < 0:
		previous_left = index
	else:
		previous_right = index
	var pitch := rng.randf_range(0.96, 1.03) + intensity * 0.05
	var volume := lerpf(-18, -12, intensity) + linear_to_db(clampf(speed / 1.25, 0.3, 1.0))
	_play(left_foot if side < 0 else right_foot, clip, side, pitch, volume)
	next_foot = -side
	next_step_distance = lerpf(WALK_STEP_DISTANCE, RUN_STEP_DISTANCE, intensity)
	distance_since_step = 0.0

func play_lighter(failed: bool) -> void:
	# Exactly one click at the real strike, even when the flame fails to catch.
	_play(lighter_player, "lighter_click", 1, rng.randf_range(0.97, 1.03) - (0.03 if failed else 0.0), -13 if failed else -11)

func play_ghost(world_position: Vector3, monster_variant: int = 0) -> void:
	if ghost_fade != null and ghost_fade.is_valid():
		ghost_fade.kill()
	ghost_player.global_position = world_position
	var index := _choose(previous_ghost)
	previous_ghost = index
	var pitch := rng.randf_range(0.93, 1.05) - (0.05 if monster_variant == 2 else 0.0)
	_play(ghost_player, "ghost_" + str(index), 0, pitch, rng.randf_range(-12, -10))

func finish_ghost() -> void:
	if not ghost_player.playing:
		return
	if ghost_fade != null and ghost_fade.is_valid():
		ghost_fade.kill()
	ghost_fade = create_tween()
	ghost_fade.tween_property(ghost_player, "volume_db", -48.0, 0.65)
	ghost_fade.tween_callback(ghost_player.stop)

func is_ghost_playing() -> bool:
	return ghost_player.playing

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		for speaker in [left_foot, right_foot, lighter_player, ghost_player]:
			if is_instance_valid(speaker):
				speaker.stream_paused = what == NOTIFICATION_PAUSED
	if what == NOTIFICATION_PAUSED:
		reset_stride()

func _exit_tree() -> void:
	for speaker in [left_foot, right_foot, lighter_player, ghost_player]:
		if is_instance_valid(speaker):
			speaker.stop()
			speaker.stream = null
