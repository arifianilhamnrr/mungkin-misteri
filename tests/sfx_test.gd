extends SceneTree
const SFX = preload("res://scripts/sfx.gd")
var checks := 0
var failures := 0
var cues: Array[Dictionary] = []
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)
func count_steps() -> int:
	var count := 0
	for cue in cues:
		if cue.clip.begins_with("step_"): count += 1
	return count
func walk(sfx, speed: float, seconds: float) -> void:
	for i in int(seconds * 60):
		sfx.advance_footsteps(1.0 / 60.0, speed, true, true)
func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	game.begin_game()
	game.player.set_physics_process(false)
	game.set_process_input(false)
	var sfx = game.player.audio
	sfx.rng.seed = 984151
	sfx.cue_played.connect(func(clip, side, pitch, volume): cues.append({"clip":clip,"side":side,"pitch":pitch,"volume":volume}))
	check(sfx.left_foot.position.x < 0 and sfx.right_foot.position.x > 0, "Foot sources occupy opposite sides")
	check(sfx.get_parent() == game.player and sfx is Node3D, "Foot sources inherit player movement")
	var clips_present: bool = ResourceLoader.exists("res://assets/audio/sfx/lighter_click.wav")
	if clips_present:
		check(sfx.clips.size() == 10, "Ten extracted one-shot clips loaded")
		var cuts_are_short := true
		for clip in sfx.clips:
			var stream: AudioStreamWAV = sfx.clips[clip]
			cuts_are_short = cuts_are_short and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED
			if clip.begins_with("step_"): cuts_are_short = cuts_are_short and stream.get_length() < 0.46
		check(cuts_are_short, "Steps contain isolated impacts and no looping tracks")
	walk(sfx, 1.25, 6)
	var walk_cues := cues.duplicate()
	var walking_steps := count_steps()
	check(walking_steps >= 9 and walking_steps <= 12, "Walking has a natural individual-foot cadence")
	var alternating := true
	var previous := 1
	for cue in walk_cues:
		alternating = alternating and cue.side == -previous
		previous = cue.side
	check(alternating, "Feet alternate on every impact")
	var count := count_steps()
	for i in 120: sfx.advance_footsteps(1.0 / 60, 0, true, true)
	check(count_steps() == count, "Zero displacement makes no footsteps")
	for i in 120: sfx.advance_footsteps(1.0 / 60, 3.3, false, true)
	check(count_steps() == count, "No footsteps in midair")
	for i in 120: sfx.advance_footsteps(1.0 / 60, 3.3, true, false)
	check(count_steps() == count, "Reading and disabled movement make no footsteps")
	cues.clear()
	sfx.reset_stride()
	walk(sfx, 3.3, 6)
	var running_steps := count_steps()
	check(running_steps > walking_steps * 1.7 and running_steps < 25, "Running shortens the interval")
	check(cues[0].volume > walk_cues[0].volume, "Running has heavier footfalls")
	var before := cues.size()
	sfx.advance_footsteps(20, 3.3, true, true)
	check(cues.size() <= before + 1, "Frame stalls never create a sound burst")
	cues.clear()
	game.pick_up_lighter()
	game.player.lighter.calm_failure_chance = 1.0
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(0.4, 0)
	check(cues.is_empty(), "Beginning hold does not click prematurely")
	game.player.lighter.set_holding(false)
	check(cues.is_empty(), "Canceled hold stays silent")
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(1.0, 0)
	check(cues.size() == 1 and cues[0].clip == "lighter_click", "Failed real strike plays one click")
	game.player.lighter.advance(3.0, 0)
	check(cues.size() == 1, "Continued hold does not repeat clicks")
	game.player.lighter.set_holding(false)
	game.player.lighter.calm_failure_chance = 0.0
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(1.0, 0)
	check(cues.size() == 2 and game.player.lighter.is_lit(), "Fresh successful strike plays one click")
	game.player.lighter.set_holding(false)
	cues.clear()
	var variants := {}
	var last := ""
	var no_repeat := true
	for i in 12:
		sfx.play_ghost(Vector3(0, 1, -4), sfx.SCREAMERS[i % 2])
		var cue: Dictionary = cues.back()
		variants[cue.clip] = true
		no_repeat = no_repeat and cue.clip != last
		last = cue.clip
	if clips_present:
		check(variants.size() == 3 and no_repeat, "Screams vary without immediate repeats")
	sfx.ghost_player.stop()
	var own := {}
	for i in [1, 2, 3, 5]:
		sfx.play_ghost(Vector3(0, 1, -4), i)
		own[cues.back().clip] = true
		check(sfx.voice_player.playing and not sfx.ghost_player.playing, "One voice at a time")
	check(own.size() == 4, "The others each have a voice of their own")
	sfx.play_lunge(Vector3(0, 1, -2), 1)
	check(sfx.voice_player.stream != null and not sfx.ghost_player.playing, "A sprint replaces the first voice")
	var origin: Vector3 = sfx.voice_player.global_position
	game.player.position.x += 1.5
	check(sfx.voice_player.global_position.is_equal_approx(origin), "Apparition audio is anchored in the world")
	check(sfx.left_foot.global_position.x > 1, "Foot source follows player")
	game.player.position = Vector3(0, 0.05, -10)
	game._start_haunt(1)
	check(cues.back().clip == "voice_zombie", "Actual apparition triggers its SFX")
	await process_frame
	if clips_present:
		check(game.music.sfx_duck_db == 4.0, "Ambience ducks while scream plays")
		paused = true
		await process_frame
		check(sfx.lighter_player.stream_paused and sfx.ghost_player.stream_paused, "Pause freezes active SFX")
		paused = false
		await process_frame
		check(not sfx.ghost_player.stream_paused, "Resume restores active SFX")
	game._advance_ghost(game.GHOST_DURATION + .1)
	if clips_present:
		check(sfx.ghost_fade != null, "Apparition exit fades its remaining scream")
	# Exercise the actual movement integration, including a held key against a wall.
	game.player.position = Vector3(0, 0.05, -4)
	game.player.rotation = Vector3.ZERO
	game.player.velocity = Vector3.ZERO
	game.player.set_physics_process(true)
	cues.clear()
	Input.action_press("move_right")
	for i in 80:
		await physics_frame
	var wall_steps := count_steps()
	check(wall_steps > 0, "Real player displacement triggers footfalls")
	for i in 45:
		await physics_frame
	Input.action_release("move_right")
	check(count_steps() == wall_steps, "Held movement against a real wall stays silent")
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("PASS: " if failures == 0 else "FAILED: ", checks, " SFX checks")
	quit(0 if failures == 0 else 1)
