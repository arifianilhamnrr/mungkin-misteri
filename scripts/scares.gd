## Disturbances that do not need a ghost on screen: slamming doors, dying flames,
## failing lamps, footsteps. They change mood only, never items or progress, and a
## faint cold light always stays so the player can still find the way.
extends Node3D

const Props = preload("res://scripts/props.gd")
const Sounds = preload("res://scripts/sounds.gd")
const Settings = preload("res://scripts/settings.gd")

var game
var chapter_number := 1
var lamps: Array = []
var chair: Node3D
var done: Dictionary = {}
var elapsed := 0.0
var idle_wait := 30.0
var event_wait := 55.0
var slam_wait := 6.0
var swing := 0.0
var figure: Node3D
var figure_time := -1.0
var motes: CPUParticles3D
var rng := RandomNumberGenerator.new()
## Seconds of failed light still to come, and the soft glow that stands in for it.
var dark_time := 0.0
var glow: OmniLight3D
var lamp_state: Array = []
var moons: Array = []
var last_side: Dictionary = {}
var pending: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.randomize()
	figure = _make_figure()
	figure.visible = false
	add_child(figure)
	motes = _make_motes()
	add_child(motes)
	glow = OmniLight3D.new()
	glow.light_color = Color(0.42, 0.55, 0.85)
	glow.omni_range = 7.0
	glow.omni_attenuation = 0.8
	glow.light_energy = 0.0
	add_child(glow)
	for index in lamps.size():
		lamp_state.append({"on": true, "wait": rng.randf_range(4.0, 14.0), "level": 1.0, "stutter": 0.0})
	moons = game.find_children("Moon", "OmniLight3D", true, false)

func _make_figure() -> Node3D:
	var root := Node3D.new()
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.004, 0.004, 0.006)
	Props.ball(root, 0.12, Vector3(0, 1.62, 0), black)
	Props.tube(root, 0.2, 0.95, Vector3(0, 1.02, 0), black, Vector3(0.12, 0, 0), 0.13)
	Props.tube(root, 0.27, 0.55, Vector3(0, 0.3, 0), black, Vector3.ZERO, 0.18)
	return root

## Dust hanging in the air around the player catches the flame light.
func _make_motes() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = 90
	particles.lifetime = 9.0
	particles.preprocess = 9.0
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(2.2, 1.0, 2.2)
	particles.direction = Vector3(1, 0, 0)
	particles.spread = 180.0
	particles.initial_velocity_min = 0.01
	particles.initial_velocity_max = 0.05
	particles.gravity = Vector3(0, -0.006, 0)
	particles.scale_amount_min = 0.4
	particles.scale_amount_max = 1.0
	var dot := QuadMesh.new()
	dot.size = Vector2(0.007, 0.007)
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.albedo_color = Color(0.75, 0.68, 0.55, 0.5)
	var soft := GradientTexture2D.new()
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 16
	soft.height = 16
	material.albedo_texture = soft
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot.material = material
	particles.mesh = dot
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles

func _once(id: String, condition: bool) -> bool:
	if done.has(id) or not condition:
		return false
	done[id] = true
	return true

func _near(x: float, z: float, radius: float) -> bool:
	var p: Vector3 = game.player.position
	return Vector2(p.x - x, p.z - z).length() < radius

func _behind(distance: float) -> Vector3:
	return game.player.global_position + game.player.global_basis.z * distance + Vector3(0, 1.3, 0)

## Runs later on game time, so pausing also pauses the scare.
func _later(seconds: float, action: Callable) -> void:
	pending.append([seconds, action])

func _process(delta: float) -> void:
	if not game.started:
		return
	elapsed += delta
	for entry in pending.duplicate():
		entry[0] -= delta
		if entry[0] <= 0.0:
			pending.erase(entry)
			entry[1].call()
	motes.global_position = game.player.global_position + Vector3(0, 1.3, 0)
	_animate_lamps(delta)
	_share_shadows()
	_animate_figure(delta)
	_keep_visible(delta)
	if game.hud.note_panel.visible or game.unconscious or game.player.climbing or game.ghost_elapsed >= 0.0 or game.player.lighter.state == 0:
		return
	if chapter_number == 1:
		_house()
	else:
		_basement()
	slam_wait -= delta
	if slam_wait <= 0.0:
		_watch_doors()
	idle_wait -= delta
	if idle_wait <= 0.0:
		idle_wait = rng.randf_range(24.0, 48.0)
		var kinds: Array = ["creak", "whisper", "knock"] if chapter_number == 1 else ["drip", "clank", "whisper"]
		Sounds.play_at(self, _behind(2.5), kinds[rng.randi_range(0, 2)], -2.0, rng.randf_range(0.85, 1.1))
	event_wait -= delta
	if event_wait <= 0.0 and dark_time <= 0.0:
		event_wait = rng.randf_range(60.0, 105.0)
		if rng.randf() < 0.62: all_flames_die()
		else: running_steps()

# --- the big ones ---------------------------------------------------------

## Every candle, the lighter and the lamps go out together.
func all_flames_die() -> void:
	dark_time = 7.5
	Sounds.play(self, "candles_out", 3.0)
	Sounds.play(self, "power_down", 1.0)
	game.haptics.play("ghost")
	game.snuff_everything()
	_later(1.7, func(): Sounds.play_at(self, _behind(0.9), "whisper", 5.0, 0.92))
	_later(2.6, func(): Sounds.play(self, "heartbeat", 0.0))
	_later(4.0, _finish_darkness)

func _finish_darkness() -> void:
	var door: StaticBody3D = _nearest_open_door(9.0)
	if door != null and rng.randf() < 0.75:
		_slam(door)
		_later(1.5, func(): Sounds.play_at(self, _door_position(door), "knock", 3.0))
	elif _clear_ahead(3.2):
		# Something stands in the dark for a heartbeat.
		figure.position = game.player.global_position - game.player.global_basis.z * 2.7
		figure.visible = true
		figure_time = -2.0
		Sounds.play(self, "sting", 1.0, 0.86)
		game.player.jolt = 0.6
		game.haptics.play("slam")
		_later(0.55, func():
			figure.visible = false
			figure_time = -1.0)

func running_steps() -> void:
	for i in 11:
		var distance := lerpf(8.5, 1.3, i / 10.0)
		_later(i * 0.135, func(): Sounds.play_at(self, _behind(distance) - Vector3(0, 1.2, 0), "thud", lerpf(-7.0, 3.0, i / 10.0), rng.randf_range(1.5, 1.8)))
	_later(1.62, func():
		Sounds.play_at(self, _behind(0.6), "whisper", 4.0, 1.12)
		game.player.jolt = maxf(game.player.jolt, 0.35)
		game.haptics.play("door"))

## A blink of darkness, used just before something appears.
func cut_lights(seconds: float) -> void:
	dark_time = maxf(dark_time, seconds)
	Sounds.play(self, "lamp_buzz", 2.0)

# --- doors --------------------------------------------------------------------

func _doors() -> Array:
	if chapter_number == 1:
		return game.swing_doors
	var found: Array = []
	for door in game.find_children("*", "StaticBody3D", true, false):
		if door.get_meta("kind", "") in ["authored_door", "pump_door"]:
			found.append(door)
	return found

func _door_position(door: StaticBody3D) -> Vector3:
	return door.get_meta("centre") + Vector3(0, 1.1, 0) if door.has_meta("centre") else door.get_meta("leaf_center")

func _is_open(door: StaticBody3D) -> bool:
	return door.get_meta("open", false) or door.get_meta("opened", false)

func _nearest_open_door(reach: float) -> StaticBody3D:
	var best: StaticBody3D = null
	for door in _doors():
		var distance: float = _door_position(door).distance_to(game.player.global_position)
		# Never while someone stands in the opening.
		if _is_open(door) and distance > 1.9 and distance < reach:
			reach = distance
			best = door
	return best

func _slam(door: StaticBody3D) -> void:
	if chapter_number == 1: game.swing_door(door, false, true)
	else: game.slam_source_door(door)

## A door shuts behind the player, or in their face just before they reach it.
func _watch_doors() -> void:
	var door := _nearest_open_door(4.6)
	if door == null:
		return
	var offset: Vector3 = (_door_position(door) - game.player.global_position) * Vector3(1, 0, 1)
	var facing: float = offset.normalized().dot(-game.player.global_basis.z)
	var moving: bool = game.player.horizontal_speed > 0.4
	if not moving or absf(facing) < 0.75:
		return
	var id := "slam%d" % door.get_instance_id()
	if facing < 0.0 and offset.length() < 3.4 and not done.has(id):
		done[id] = true
		if done.size() > 0 and rng.randf() < 0.7:
			slam_wait = rng.randf_range(35.0, 70.0)
			_slam(door)
			_blink_lamps(1.6)
	elif facing > 0.0 and offset.length() > 2.3 and not done.has(id + "front"):
		done[id + "front"] = true
		if rng.randf() < 0.35:
			slam_wait = rng.randf_range(35.0, 70.0)
			_slam(door)
			_blink_lamps(1.2)

# --- small ones ------------------------------------------------------------------

func _house() -> void:
	# Two knocks, as in the testimony, from a wall with no door.
	if _once("knock", game.player.position.z < -7.5 and absf(game.player.position.x) < 1.2):
		Sounds.play_at(self, Vector3(1.0, 1.4, -10.0), "knock", 6.0)
	# Something crosses the far end of the corridor.
	if _once("figure", _near(0.0, -14.5, 1.4) and -game.player.global_basis.z.z < -0.7):
		figure_time = 0.0
		figure.visible = true
		Sounds.play_at(self, Vector3(0, 0.3, -21.0), "creak", 4.0, 0.8)
	if chair != null and _once("chair", _near(-9.0, -10.5, 1.9)):
		create_tween().tween_property(chair, "position", chair.position + Vector3(-0.42, 0, -0.18), 0.35).set_ease(Tween.EASE_OUT)
		Sounds.play_at(self, chair.global_position, "creak", 5.0, 1.5)
		_later(0.35, func(): Sounds.play_at(self, chair.global_position, "thud", 2.0, 1.3))
	if _once("lamp", _near(0.0, -29.0, 3.0)):
		swing = 1.0
		Sounds.play_at(self, Vector3(0, 2.6, -29.0), "creak", 2.0, 0.7)
	if _once("portrait", _near(0.0, -26.0, 1.5)):
		var frame: Node3D = Props.portrait(1)
		frame.position = Vector3(0.82, 1.6, -28.6)
		frame.rotation.y = -PI / 2
		add_child(frame)
		var fall := create_tween()
		fall.tween_property(frame, "position", Vector3(0.62, 0.05, -28.6), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.parallel().tween_property(frame, "rotation", Vector3(-PI / 2, -PI / 2, 0.3), 0.55)
		fall.tween_callback(func():
			Sounds.play_at(self, frame.global_position, "thud", 6.0)
			game.player.jolt = maxf(game.player.jolt, 0.3)
			game.haptics.play("door"))
	# Once the power returns, someone has walked the corridor again.
	if game.chapter.power_on and _once("prints", _near(0.0, -17.0, 2.5)):
		for i in 5:
			var print_mark := Props.decal("hand", Vector2(0.27, 0.27))
			print_mark.position = Vector3(-0.895, 1.05 + 0.12 * (i % 2), -19.15 - i * 0.4)
			print_mark.rotation = Vector3(0, PI / 2, -0.25 + 0.12 * i)
			print_mark.visible = false
			add_child(print_mark)
			_later(0.45 * i, func():
				print_mark.visible = true
				Sounds.play_at(self, print_mark.global_position, "slap", 5.0, rng.randf_range(0.9, 1.1)))

func _basement() -> void:
	if _once("clank", _near(-0.3, 12.0, 3.0)):
		Sounds.play_at(self, Vector3(-0.3, 2.4, 6.0), "clank", 5.0)
	if _once("figure", _near(-0.3, 4.0, 2.0) and -game.player.global_basis.z.z < -0.7):
		figure_time = 0.0
		figure.visible = true
	if _once("whisper", game.chapter.drained and _near(-0.4, -16.0, 4.0)):
		Sounds.play_at(self, Vector3(-0.4, 0.5, -22.0), "whisper", 7.0)

func _clear_ahead(reach: float) -> bool:
	var eye: Vector3 = game.player.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(eye, eye - game.player.global_basis.z * reach)
	query.exclude = [game.player.get_rid()]
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _animate_figure(delta: float) -> void:
	if figure_time < 0.0:
		return
	figure_time += delta
	var t := figure_time / 1.1
	var z := -20.8 if chapter_number == 1 else -6.0
	figure.position = Vector3(lerpf(-1.7, 1.7, t), absf(sin(t * 14.0)) * 0.03, z)
	if t >= 1.0:
		figure_time = -1.0
		figure.visible = false

# --- light ------------------------------------------------------------------------

## While everything is out, a cold spill keeps walls and doorways readable.
func _keep_visible(delta: float) -> void:
	var was_dark := dark_time > 0.0
	dark_time = maxf(0.0, dark_time - delta)
	if was_dark and dark_time <= 0.0:
		for state in lamp_state:
			state.on = true
			state.wait = rng.randf_range(5.0, 12.0)
			state.stutter = 0.9
		if not lamps.is_empty() and elapsed > 1.0:
			Sounds.play(self, "power_up", -3.0)
	glow.global_position = game.player.global_position + Vector3(0, 2.3, 0)
	glow.light_energy = move_toward(glow.light_energy, 0.34 if dark_time > 0.0 else 0.0, delta * (0.9 if dark_time > 0.0 else 0.25))

func _blink_lamps(seconds: float) -> void:
	for state in lamp_state:
		state.stutter = maxf(state.stutter, seconds)

## Tired wiring: every lamp has its own rhythm of burning, stuttering and going out.
func _animate_lamps(delta: float) -> void:
	swing = maxf(0.0, swing - delta * 0.12)
	var haunted: bool = game.ghost_elapsed >= 0.0
	var calm: bool = not Settings.values.flicker
	for index in lamps.size():
		var lamp: Node3D = lamps[index]
		var state: Dictionary = lamp_state[index]
		var seed := index * 7.31
		var pivot: Node3D = lamp.get_node("Swing")
		var near: bool = lamp.global_position.distance_to(game.player.global_position) < 9.0
		state.wait -= delta
		state.stutter = maxf(0.0, state.stutter - delta)
		if state.wait <= 0.0:
			state.on = not state.on
			state.wait = rng.randf_range(7.0, 20.0) if state.on else rng.randf_range(1.2, 4.0)
			state.stutter = rng.randf_range(0.35, 0.8)
			if near:
				Sounds.play_at(self, lamp.global_position - Vector3(0, 0.5, 0), "lamp_buzz", -5.0, rng.randf_range(0.85, 1.15), 12.0)
		if haunted:
			state.stutter = maxf(state.stutter, 0.1)
		var target := 1.0 if state.on else 0.0
		if dark_time > 0.0:
			target = 0.0
		elif state.stutter > 0.0:
			# Irregular dropouts, a few per second. The comfort option dims instead.
			var beat := sin(elapsed * 23.0 + seed) + sin(elapsed * 14.3 + seed * 1.7)
			target = 0.45 if calm else (0.05 if beat > 0.15 else 0.95)
		state.level = move_toward(state.level, target, delta * (2.0 if calm else 22.0))
		var power := 1.4 if game.chapter.power_on else 1.0
		pivot.get_node("Light").light_energy = 1.05 * power * state.level
		pivot.get_node("Light").visible = state.level > 0.02
		pivot.get_node("Bulb").visible = state.level > 0.25
		pivot.rotation.z = sin(elapsed * 2.6 + seed) * (0.015 + (0.42 * swing if index == 4 else 0.0))

## The closest lamp and window also cast shadows, so furniture and doors throw them
## from whatever is really lighting them. Phones and browsers get one, desktops three.
func _share_shadows() -> void:
	var sources: Array = []
	for lamp in lamps:
		sources.append(lamp.get_node("Swing/Light"))
	sources.append_array(moons)
	var ranked: Array = []
	for light in sources:
		ranked.append([light.global_position.distance_to(game.player.global_position), light])
	ranked.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
	var budget := 1 if game.small_device else 3
	for index in ranked.size():
		var light: OmniLight3D = ranked[index][1]
		var wanted: bool = index < budget and ranked[index][0] < 9.0 and light.visible
		if light.shadow_enabled != wanted:
			light.shadow_enabled = wanted
			light.shadow_bias = 0.03
			light.shadow_normal_bias = 1.0
			light.shadow_opacity = 0.8
