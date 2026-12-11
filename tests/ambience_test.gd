extends SceneTree
const Director = preload("res://scripts/encounter_director.gd")
const Music = preload("res://scripts/music.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)
func _run() -> void:
	var director := Director.new()
	director.rng.seed = 98451
	var plans := {}
	var variants := {}
	var balanced := true
	var bounded := true
	var no_repeats := true
	var last := -1
	for i in 100:
		var plan := director.plan()
		plans[str(plan)] = true
		var west := 0
		for zone in plan:
			if zone < 3: west += 1
		balanced = balanced and west >= 2 and plan.size() - west >= 2 and plan.size() >= 6 and plan.size() <= 7
		var variant := director.variant()
		variants[variant] = true
		no_repeats = no_repeats and variant != last
		last = variant
		bounded = bounded and director.delay() >= 0.7 and director.cooldown() >= 12 and director.cooldown() <= 22 and director.duration() <= 8.5
	check(balanced, "Plans cover both loops with six to seven possible encounters")
	check(plans.size() > 5, "Seeded runs produce varied encounter plans")
	check(variants.size() == 6 and no_repeats, "All six ghosts occur without immediate type repeats")
	check(bounded, "Random delays stay within authored bounds")
	var music := Music.new()
	root.add_child(music)
	music.set_process(false)
	music.phase = 0
	music.elapsed = 0
	var quiet := music.levels()
	music.elapsed = music.pulse_period * 0.25
	check(music.levels().y > quiet.y, "Designed naturally swells and falls while exploring")
	music.haunting = true
	var haunted := music.levels()
	check(haunted.y > quiet.y and haunted.x < quiet.x, "Ghost increases whispers and ducks wind")
	var before := music.designed.volume_db
	music._process(0.5)
	check(music.designed.volume_db > before and music.designed.volume_db <= before + 3.5, "Whispers fade upward rather than jumping")
	music.haunting = false
	music.designed.volume_db = -11
	music._process(0.5)
	check(music.designed.volume_db < -11, "Whispers decay after apparition")
	music.start()
	if music.wind.stream != null:
		check(music.wind.stream.loop and music.designed.stream.loop, "Both user-provided tracks loop")
		paused = true
		await process_frame
		check(music.wind.stream_paused and music.designed.stream_paused, "Pause freezes ambience")
		paused = false
		await process_frame
		check(not music.wind.stream_paused, "Resume continues ambience")
	music.queue_free()
	await process_frame
	print("PASS: " if failures == 0 else "FAILED: ", checks, " ambience checks")
	await create_timer(0.15).timeout
	quit(0 if failures == 0 else 1)
