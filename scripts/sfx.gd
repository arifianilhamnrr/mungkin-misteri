extends Node3D
## One-shot foley. Cadence follows actual displacement, never held movement buttons.
const Sounds = preload("res://scripts/sounds.gd")
const Settings = preload("res://scripts/settings.gd")
## Each apparition has one voice of its own; nothing is layered on top of it.
const VOICES := ["voice_ghost", "voice_zombie", "voice_resident_body", "voice_creeping_flesh", "voice_flyboy", "voice_doll_head"]
## The cry when it breaks into a sprint (the crawler and the floating head never do).
const CRIES := ["cry_ghost", "cry_zombie", "voice_resident_body", "cry_creeping_flesh", "cry_flyboy", "voice_doll_head"]
## These two appear with the recorded screams instead.
const SCREAMERS := [0, 4]
signal cue_played(clip: String, side: int, pitch: float, volume_db: float)
const STEP_START_DISTANCE := 0.18
const WALK_STEP_DISTANCE := 0.73
const RUN_STEP_DISTANCE := 0.90
var left_foot: AudioStreamPlayer3D
var right_foot: AudioStreamPlayer3D
var lighter_player: AudioStreamPlayer3D
var ghost_player: AudioStreamPlayer3D
var voice_player: AudioStreamPlayer3D
var moan_wait := 0.0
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
	Settings.ensure()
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
	voice_player = _make_player("ApparitionThroat", Vector3.ZERO, 1.2)
	voice_player.top_level = true
	voice_player.max_distance = 20
	voice_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	voice_player.unit_size = 4.5
	voice_player.attenuation_filter_cutoff_hz = 20500.0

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
	speaker.bus = "Effects"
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

## Both feet at once, a little heavier than a step.
func play_landing() -> void:
	_play(left_foot, "step_left_" + str(_choose(-1)), -1, 0.92, -11.0)
	_play(right_foot, "step_right_" + str(_choose(-1)), 1, 0.9, -13.0)

func play_lighter(failed: bool) -> void:
	# Exactly one click at the real strike, even when the flame fails to catch.
	# The rig plays the wheel itself; this older click only fills in without it.
	if Sounds.get_stream("flint") != null:
		cue_played.emit("lighter_click", 1, 1.0, -11.0)
		return
	_play(lighter_player, "lighter_click", 1, rng.randf_range(0.97, 1.03) - (0.03 if failed else 0.0), -13 if failed else -11)

func play_ghost(world_position: Vector3, monster_variant: int = 0) -> void:
	if ghost_fade != null and ghost_fade.is_valid():
		ghost_fade.kill()
	ghost_player.global_position = world_position
	if monster_variant in SCREAMERS and clips.has("ghost_0"):
		var index := _choose(previous_ghost)
		previous_ghost = index
		_play(ghost_player, "ghost_" + str(index), 0, rng.randf_range(0.95, 1.03), rng.randf_range(-12, -10))
		moan_wait = 3.6
	else:
		_speak(world_position, monster_variant, -5.0)
		cue_played.emit(VOICES[clampi(monster_variant, 0, VOICES.size() - 1)], 0, voice_player.pitch_scale, voice_player.volume_db)

func _speak(world_position: Vector3, variant: int, volume: float, words: Array = VOICES) -> void:
	voice_player.global_position = world_position
	voice_player.stream = Sounds.get_stream(words[clampi(variant, 0, words.size() - 1)])
	voice_player.pitch_scale = rng.randf_range(0.96, 1.04)
	voice_player.volume_db = volume
	if voice_player.stream != null:
		voice_player.play()
	# Silence between breaths; without it the same take sounds like a loop.
	moan_wait = rng.randf_range(4.8, 7.5)

## The cry of something breaking into a sprint.
func play_lunge(world_position: Vector3, variant: int) -> void:
	if ghost_fade != null and ghost_fade.is_valid():
		ghost_fade.kill()
	ghost_player.stop()
	_speak(world_position, variant, -2.0, CRIES)
	moan_wait = 9.0

## While it is near, it keeps breathing, clicking or giggling in its own voice.
func haunt_voice(delta: float, world_position: Vector3, variant: int) -> void:
	voice_player.global_position = world_position
	moan_wait -= delta
	if moan_wait <= 0.0 and not voice_player.playing and not ghost_player.playing:
		_speak(world_position, variant, -8.0)

## Mechanical and flame sounds of the lighter in the hand.
func play_lighter_part(kind: String) -> void:
	var level: float = {"lid_open": -7.0, "lid_close": -5.0, "flint": -7.0, "flame_on": -14.0, "flame_out": -16.0}.get(kind, -8.0)
	# Held in the hand, so it never changes with distance.
	Sounds.play(self, kind, level, rng.randf_range(0.97, 1.03))

func finish_ghost() -> void:
	if not ghost_player.playing and not voice_player.playing:
		return
	if ghost_fade != null and ghost_fade.is_valid():
		ghost_fade.kill()
	ghost_fade = create_tween()
	ghost_fade.tween_property(ghost_player, "volume_db", -48.0, 0.65)
	ghost_fade.parallel().tween_property(voice_player, "volume_db", -48.0, 0.65)
	ghost_fade.parallel().tween_callback(voice_player.stop).set_delay(0.7)
	ghost_fade.tween_callback(ghost_player.stop)

func is_ghost_playing() -> bool:
	return ghost_player.playing or voice_player.playing

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		for speaker in [left_foot, right_foot, lighter_player, ghost_player, voice_player]:
			if is_instance_valid(speaker):
				speaker.stream_paused = what == NOTIFICATION_PAUSED
	if what == NOTIFICATION_PAUSED:
		reset_stride()

func _exit_tree() -> void:
	for speaker in [left_foot, right_foot, lighter_player, ghost_player, voice_player]:
		if is_instance_valid(speaker):
			speaker.stop()
			speaker.stream = null
