## Small one-off disturbances. They change mood only: never doors, items or progress.
extends Node3D

const Props = preload("res://scripts/props.gd")
const Sounds = preload("res://scripts/sounds.gd")

var game
var chapter_number := 1
var lamps: Array = []
var chair: Node3D
var done: Dictionary = {}
var elapsed := 0.0
var idle_wait := 35.0
var swing := 0.0
var figure: Node3D
var figure_time := -1.0
var motes: CPUParticles3D
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.randomize()
	figure = _make_figure()
	figure.visible = false
	add_child(figure)
	motes = _make_motes()
	add_child(motes)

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
	material.albedo_color = Color(0.75, 0.68, 0.55, 0.55)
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

func _process(delta: float) -> void:
	if not game.started:
		return
	elapsed += delta
	motes.global_position = game.player.global_position + Vector3(0, 1.3, 0)
	_animate_lamps(delta)
	_animate_figure(delta)
	if game.hud.note_panel.visible or game.unconscious or game.ghost_elapsed >= 0.0 or game.player.lighter.state == 0:
		return
	if chapter_number == 1:
		_house()
	else:
		_basement()
	idle_wait -= delta
	if idle_wait <= 0.0:
		idle_wait = rng.randf_range(28.0, 55.0)
		var behind: Vector3 = game.player.global_position + game.player.global_basis.z * 2.5 + Vector3(0, 1.4, 0)
		var kinds: Array = ["creak", "whisper", "knock"] if chapter_number == 1 else ["drip", "clank", "whisper"]
		Sounds.play_at(self, behind, kinds[rng.randi_range(0, 2)], -6.0, rng.randf_range(0.85, 1.1))

func _house() -> void:
	# Two knocks, as in the testimony, from a wall with no door.
	if _once("knock", game.player.position.z < -7.5 and absf(game.player.position.x) < 1.2):
		Sounds.play_at(self, Vector3(1.0, 1.4, -10.0), "knock", 4.0)
	# Something crosses the far end of the corridor.
	if _once("figure", _near(0.0, -13.0, 1.6) and -game.player.global_basis.z.z < -0.7):
		figure_time = 0.0
		figure.visible = true
		Sounds.play_at(self, Vector3(0, 0.3, -21.0), "creak", 2.0, 0.8)
	if chair != null and _once("chair", _near(-9.0, -10.5, 1.9)):
		create_tween().tween_property(chair, "position", chair.position + Vector3(-0.42, 0, -0.18), 0.35).set_ease(Tween.EASE_OUT)
		Sounds.play_at(self, chair.global_position, "creak", 3.0, 1.7)
	if _once("lamp", _near(0.0, -29.0, 3.0)):
		swing = 1.0
		Sounds.play_at(self, Vector3(0, 2.6, -29.0), "creak", 0.0, 0.7)
	if _once("portrait", _near(0.0, -26.0, 1.5)):
		var frame: Node3D = Props.portrait(1)
		frame.position = Vector3(0.82, 1.6, -28.6)
		frame.rotation.y = -PI / 2
		add_child(frame)
		var fall := create_tween()
		fall.tween_property(frame, "position", Vector3(0.62, 0.05, -28.6), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.parallel().tween_property(frame, "rotation", Vector3(-PI / 2, -PI / 2, 0.3), 0.55)
		fall.tween_callback(func(): Sounds.play_at(self, frame.global_position, "thud", 5.0))
	# Once the power returns, someone has walked the corridor again.
	if game.chapter.power_on and _once("prints", _near(0.0, -17.0, 2.5)):
		for i in 5:
			var print_mark := Props.decal("hand", Vector2(0.27, 0.27))
			print_mark.position = Vector3(-0.895, 1.05 + 0.12 * (i % 2), -19.15 - i * 0.4)
			print_mark.rotation = Vector3(0, PI / 2, -0.25 + 0.12 * i)
			print_mark.visible = false
			add_child(print_mark)
			get_tree().create_timer(0.45 * i, false).timeout.connect(func():
				if is_instance_valid(print_mark):
					print_mark.visible = true
					Sounds.play_at(self, print_mark.global_position, "slap", 2.0))

func _basement() -> void:
	if _once("clank", _near(-0.3, 12.0, 3.0)):
		Sounds.play_at(self, Vector3(-0.3, 2.4, 6.0), "clank", 3.0)
	if _once("figure", _near(-0.3, 4.0, 2.0) and -game.player.global_basis.z.z < -0.7):
		figure_time = 0.0
		figure.visible = true
	if _once("whisper", game.chapter.drained and _near(-0.4, -16.0, 4.0)):
		Sounds.play_at(self, Vector3(-0.4, 0.5, -22.0), "whisper", 5.0)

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

func _animate_lamps(delta: float) -> void:
	swing = maxf(0.0, swing - delta * 0.12)
	var haunted: bool = game.ghost_elapsed >= 0.0
	for index in lamps.size():
		var lamp: Node3D = lamps[index]
		var seed := index * 7.31
		# Weak mains: brief dropouts now and then, violent ones when something is near.
		var glitch := sin(elapsed * 1.7 + seed) * sin(elapsed * 2.9 + seed * 2.0)
		var on := 1.0
		if haunted:
			on = 0.0 if sin(elapsed * 31.0 + seed) + sin(elapsed * 17.0) > 0.4 else 0.6
		elif glitch > 0.82:
			on = 0.15 if sin(elapsed * 47.0 + seed) > 0.0 else 0.8
		var power := 1.7 if game.chapter.power_on else 1.0
		var pivot: Node3D = lamp.get_node("Swing")
		pivot.get_node("Light").light_energy = 0.5 * power * on
		pivot.get_node("Bulb").visible = on > 0.3
		pivot.rotation.z = sin(elapsed * 2.6 + seed) * (0.015 + (0.42 * swing if index == 4 else 0.0))
