## Movement and appearance of one apparition. The model keeps its own place in the
## world; `advance` poses the body and returns how far it travelled this frame, so
## planted feet and root motion always agree.
extends RefCounted

const RIGS := "res://assets/rigs/"
## Ground speed in metres per second, walking and running.
const SPEED := {"ghost": 0.62, "zombie": 0.45, "resident_body": 0.3, "creeping_flesh": 0.55, "flyboy": 0.42, "doll_head": 0.28}
const RUN := {"ghost": 2.7, "zombie": 1.9, "resident_body": 0.75, "creeping_flesh": 2.9, "flyboy": 2.1, "doll_head": 1.5}

const SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.62, 0.68, 0.72);
uniform float fade = 0.0;
uniform float crawl = -1.0;
uniform float shift = 0.0;
void vertex() {
	if (crawl >= 0.0) {
		// A headless body scooting feet first: the trunk heaves toward the legs and
		// falls back, while the legs twist and scrape along the floor.
		float z = VERTEX.z + shift;
		float torso = smoothstep(-0.1, 0.65, z);
		float legs = smoothstep(0.05, -0.75, z);
		float pull = sin(crawl);
		float angle = torso * (max(pull, 0.0) * 0.55 - max(-pull, 0.0) * 0.18);
		vec2 arm = vec2(VERTEX.y, z);
		VERTEX.y = arm.x * cos(angle) + arm.y * sin(angle) * torso;
		z = -arm.x * sin(angle) + arm.y - torso * max(pull, 0.0) * 0.12;
		VERTEX.x += torso * cos(crawl) * 0.09 + legs * sin(crawl - 1.4) * 0.2 * -z;
		VERTEX.y += legs * max(sin(crawl - 2.2), 0.0) * 0.07;
		VERTEX.z = z - shift;
	}
}
void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	float grey = dot(base, vec3(0.3, 0.59, 0.11));
	ALBEDO = mix(vec3(grey), base, 0.5) * tint;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = 0.7;
	// A cold edge keeps the shape readable in the dark.
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	EMISSION = vec3(0.20, 0.30, 0.46) * rim * 0.45 + ALBEDO * 0.035;
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (noise >= fade) {
		discard;
	}
}
"""

static var _shader: Shader
static var _rigged_meshes: Dictionary = {}

var model: Node3D
var id := ""
var materials: Array[ShaderMaterial] = []
var skeleton: Skeleton3D
var bones: Dictionary = {}
var to_model := Transform3D.IDENTITY
var rest_local: Array[Transform3D] = []
var rest_global: Array[Transform3D] = []
var time := 0.0
var phase := 0.0
var walking := 1.0
## 0 = walking gait, 1 = full run.
var running := 0.0
var twitch := 0.0
var twitch_side := 1.0
var next_twitch := 0.8
var head_pivot: Node3D
## The shoe that came off: it stays where it was lost instead of sliding along.
var shoe: MeshInstance3D
var shoe_material: ShaderMaterial
var rng := RandomNumberGenerator.new()

func setup(node: Node3D, asset_id: String) -> void:
	model = node
	id = asset_id
	rng.seed = hash(asset_id)
	for player in model.find_children("*", "AnimationPlayer", true, false):
		player.active = false
	var found := model.find_children("*", "Skeleton3D", true, false)
	if not found.is_empty():
		skeleton = found[0]
	elif ResourceLoader.exists("res://assets/runtime/%s.scn" % id) and FileAccess.file_exists(RIGS + id + ".bin"):
		skeleton = _build_skeleton()
	if skeleton != null:
		_read_skeleton()
	if id == "doll_head":
		_make_head_pivot()
	if id == "resident_body":
		_leave_shoe()
	_apply_materials(model)
	if id == "resident_body":
		_turn_body()

func reset() -> void:
	time = 0.0
	phase = rng.randf()
	walking = 1.0
	twitch = 0.0
	next_twitch = 0.5
	set_fade(0.0)
	if shoe != null:
		# Behind the trunk and a little to the side, where the crawl began.
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		shoe.global_transform = model.global_transform * Transform3D(Basis(Vector3.UP, rng.randf_range(0.6, 2.2) * side), Vector3(0.38 * side, 0, -0.95))
	advance(0.0, 4.0)

func set_fade(value: float) -> void:
	for material in materials:
		material.set_shader_parameter("fade", clampf(value, 0.0, 1.0))
	if shoe_material != null:
		shoe_material.set_shader_parameter("fade", clampf(value, 0.0, 1.0))

# --- appearance -------------------------------------------------------------

func _apply_materials(node: Node) -> void:
	if node == shoe and shoe_material != null:
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	if node is MeshInstance3D and node.mesh != null:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.extra_cull_margin = 2.0
		for surface in node.mesh.get_surface_count():
			var source := node.get_active_material(surface) as BaseMaterial3D
			var material := ShaderMaterial.new()
			material.shader = _shader
			if source != null:
				material.set_shader_parameter("albedo_tex", source.albedo_texture)
				if source.normal_enabled:
					material.set_shader_parameter("normal_tex", source.normal_texture)
			node.set_surface_override_material(surface, material)
			materials.append(material)
	for child in node.get_children():
		_apply_materials(child)

# --- rigging the two static scans -------------------------------------------

## Adds a skeleton to a mesh that shipped without one, using precomputed weights.
func _build_skeleton() -> Skeleton3D:
	var found := model.find_children("*", "MeshInstance3D", true, false)
	if found.size() != 1:
		return null
	var instance: MeshInstance3D = found[0]
	var joints: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RIGS + "joints.json"))[id]
	var names: Array = joints.keys()
	# JSON keys keep file order; the weight file indexes bones in that order.
	var placed := Transform3D.IDENTITY
	var walk: Node = instance
	while walk != model:
		placed = walk.transform * placed
		walk = walk.get_parent()
	if not _rigged_meshes.has(id):
		var mesh := _weighted_mesh(instance.mesh as ArrayMesh, placed)
		if mesh == null:
			return null
		_rigged_meshes[id] = mesh
	var rig := Skeleton3D.new()
	rig.name = "BuiltSkeleton"
	var skin := Skin.new()
	for index in names.size():
		var spec: Dictionary = joints[names[index]]
		var at := Vector3(spec.at[0], spec.at[1], spec.at[2])
		rig.add_bone(names[index])
		var parent_name: String = spec.parent
		var local := at
		if not parent_name.is_empty():
			rig.set_bone_parent(index, names.find(parent_name))
			var from: Array = joints[parent_name].at
			local = at - Vector3(from[0], from[1], from[2])
		rig.set_bone_rest(index, Transform3D(Basis.IDENTITY, local))
		rig.set_bone_pose_position(index, local)
		skin.add_bind(index, Transform3D(Basis.IDENTITY, -at))
	model.add_child(rig)
	instance.get_parent().remove_child(instance)
	rig.add_child(instance)
	var material := instance.get_active_material(0)
	instance.transform = Transform3D.IDENTITY
	instance.mesh = _rigged_meshes[id]
	instance.set_surface_override_material(0, material)
	instance.skin = skin
	instance.skeleton = NodePath("..")
	return rig

func _weighted_mesh(source: ArrayMesh, placed: Transform3D) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var data := FileAccess.get_file_as_bytes(RIGS + id + ".bin")
	if data.size() < 4 or data.decode_u32(0) != positions.size() or data.size() != 4 + positions.size() * 8:
		return null
	var indices := PackedInt32Array()
	var weights := PackedFloat32Array()
	indices.resize(positions.size() * 4)
	weights.resize(positions.size() * 4)
	for vertex in positions.size():
		for k in 4:
			indices[vertex * 4 + k] = data[4 + vertex * 8 + k]
			weights[vertex * 4 + k] = data[4 + vertex * 8 + 4 + k] / 255.0
	var moved := PackedVector3Array()
	moved.resize(positions.size())
	for vertex in positions.size():
		moved[vertex] = placed * positions[vertex]
	arrays[Mesh.ARRAY_VERTEX] = moved
	arrays[Mesh.ARRAY_BONES] = indices
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, source.surface_get_material(0))
	return mesh

## Cuts the loose shoe, beyond the bare toes, out of the body scan.
func _leave_shoe() -> void:
	var found := model.find_children("*", "MeshInstance3D", true, false)
	if found.size() != 1:
		return
	var body: MeshInstance3D = found[0]
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var loose := PackedInt32Array()
	var box := AABB()
	for i in range(0, index.size(), 3):
		var at: Vector3 = body.transform * points[index[i]]
		if at.z < -0.66:
			box = AABB(at, Vector3.ZERO) if loose.is_empty() else box.expand(at)
			loose.append_array([index[i], index[i + 1], index[i + 2]])
		else:
			kept.append_array([index[i], index[i + 1], index[i + 2]])
	if loose.is_empty() or kept.is_empty():
		return
	var source := body.get_active_material(0)
	body.mesh = _with_index(arrays, kept, source)
	shoe = MeshInstance3D.new()
	shoe.name = "LostShoe"
	shoe.top_level = true
	var centre := box.get_center()
	for i in points.size():
		points[i] = body.transform * points[i] - Vector3(centre.x, box.position.y, centre.z)
	arrays[Mesh.ARRAY_VERTEX] = points
	shoe.mesh = _with_index(arrays, loose, source)
	model.add_child(shoe)
	_apply_materials(shoe)
	# Not in the list that makes the body heave.
	shoe_material = materials.pop_back()

func _with_index(arrays: Array, index: PackedInt32Array, material: Material) -> ArrayMesh:
	var copy := arrays.duplicate()
	copy[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copy)
	mesh.surface_set_material(0, material)
	return mesh

## The scan sits facing away; turn it so the legs come first toward the player.
func _turn_body() -> void:
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if part == shoe:
			continue
		for material in materials:
			material.set_shader_parameter("shift", part.position.z)
		part.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * part.transform

func _make_head_pivot() -> void:
	head_pivot = Node3D.new()
	var height: float = model.get_meta("dimensions").y
	head_pivot.position.y = height * 0.5
	var parts := model.get_children()
	model.add_child(head_pivot)
	for part in parts:
		model.remove_child(part)
		head_pivot.add_child(part)
		part.position.y -= height * 0.5

# --- skeleton bookkeeping ----------------------------------------------------

func _read_skeleton() -> void:
	to_model = Transform3D.IDENTITY
	var walk: Node = skeleton
	while walk != model:
		to_model = walk.transform * to_model
		walk = walk.get_parent()
	rest_local.clear()
	rest_global.clear()
	bones.clear()
	for index in skeleton.get_bone_count():
		var local := skeleton.get_bone_rest(index)
		var parent := skeleton.get_bone_parent(index)
		rest_local.append(local)
		rest_global.append((to_model if parent < 0 else rest_global[parent]) * local)
		var name := skeleton.get_bone_name(index).trim_prefix("mixamorig_").trim_prefix("mixamorig:")
		var cut := name.rfind("_")
		if cut > 0 and name.substr(cut + 1).is_valid_int():
			name = name.substr(0, cut)
		if not bones.has(name):
			bones[name] = index

func _joint(name: String) -> Vector3:
	return rest_global[bones[name]].origin if bones.has(name) else Vector3.ZERO

# --- motion -------------------------------------------------------------------

## Returns the distance in metres the body should move toward the player.
func advance(delta: float, distance: float, run := 0.0, boost := 1.0) -> float:
	time += delta
	running = clampf(run, 0.0, 1.0)
	walking = move_toward(walking, 1.0 if distance > 1.25 else 0.0, delta * 2.5)
	twitch = move_toward(twitch, 0.0, delta * 5.0)
	next_twitch -= delta
	if next_twitch <= 0.0:
		next_twitch = rng.randf_range(0.5, 1.8)
		twitch = 1.0
		twitch_side = -twitch_side
	var speed: float = lerpf(SPEED.get(id, 0.4), RUN.get(id, 1.5), running) * boost
	if id == "doll_head":
		_float_head()
		return speed * delta * walking
	if id == "resident_body":
		return _crawl(delta, speed)
	if skeleton == null:
		return speed * delta * walking * 0.5
	if id == "creeping_flesh":
		return _prowl(delta, speed)
	return _stride(delta, speed)

func _float_head() -> void:
	if head_pivot == null:
		return
	head_pivot.position.y = model.get_meta("dimensions").y * (0.5 + sin(time * 1.9) * 0.09)
	head_pivot.rotation = Vector3(
		sin(time * 1.3) * 0.12 + twitch * 0.25,
		sin(time * 0.8) * 0.35 * (1.0 - smoothstep(0.6, 2.2, time)),
		sin(time * 2.3) * 0.07 + twitch * twitch_side * 0.55)

func _crawl(delta: float, speed: float) -> float:
	phase += delta * lerpf(4.2, 8.0, running)
	for material in materials:
		material.set_shader_parameter("crawl", fposmod(phase, TAU))
	# It only gains ground while hauling itself forward.
	return speed * delta * walking * pow(maxf(sin(phase), 0.0), 2.0) * 3.0

## Position of a foot or hand relative to where it rests. During the planted part
## of the cycle it slides back exactly as fast as the body moves forward.
func _step(offset: float, reach: float, lift: float, planted: float) -> Vector3:
	var p := fposmod(phase + offset, 1.0)
	if p < planted:
		return Vector3(0, 0, reach - 2.0 * reach * p / planted) * walking
	var u := (p - planted) / (1.0 - planted)
	return Vector3(0, sin(PI * u) * lift, -reach + 2.0 * reach * smoothstep(0.0, 1.0, u)) * walking

func _travel(delta: float, speed: float, reach: float, planted: float) -> float:
	var scale := model.scale.y
	var cycle := 2.0 * reach * scale / (speed * planted)
	phase = fposmod(phase + delta / cycle * walking, 1.0)
	return speed * delta * walking

func _stride(delta: float, speed: float) -> float:
	var leg := _joint("LeftUpLeg").distance_to(_joint("LeftLeg")) + _joint("LeftLeg").distance_to(_joint("LeftFoot"))
	# Running lengthens the stride instead of just whirling the legs.
	var reach := leg * lerpf(0.23, 0.46, running)
	var planted := lerpf(0.62, 0.42, running)
	var moved := _travel(delta, speed, reach, planted)
	var sway := sin(phase * TAU)
	var lean: float = {"ghost": 0.42, "zombie": 0.3, "flyboy": 0.14}.get(id, 0.25) + running * 0.22
	var pose := {}
	pose["Hips"] = {"shift": Vector3(sway * leg * 0.035, -leg * lerpf(0.075, 0.14, running) + absf(cos(phase * TAU)) * leg * lerpf(0.03, 0.07, running), 0),
		"turn": Basis(Vector3.UP, sway * 0.09) * Basis(Vector3.BACK, sway * 0.05)}
	for name in ["Spine", "Spine1", "Spine2"]:
		pose[name] = {"turn": Basis(Vector3.RIGHT, lean / 3.0) * Basis(Vector3.UP, -sway * 0.06) * Basis(Vector3.BACK, sin(time * 1.7) * 0.02)}
	var snap := twitch * twitch * twitch_side
	pose["Neck"] = {"turn": Basis(Vector3.RIGHT, -lean * 0.45) * Basis(Vector3.BACK, snap * 0.35)}
	pose["Head"] = {"turn": Basis(Vector3.RIGHT, -lean * 0.3) * Basis(Vector3.UP, snap * 0.3)
		* Basis(Vector3.BACK, (0.18 if id != "ghost" else 0.0) + sin(time * 2.6) * 0.07 + snap * 0.3)}
	for side in [["Left", 1.0, 0.0], ["Right", -1.0, 0.5]]:
		var prefix: String = side[0]
		var x: float = side[1]
		var swing := sin((phase + side[2]) * TAU)
		var upper: Vector3
		var lower: Vector3
		match id:
			"ghost":  # claws raised toward the player
				upper = Vector3(x * 0.38, -0.45 + swing * 0.12, 0.72)
				lower = Vector3(-x * 0.12, -0.05 + swing * 0.15 + snap * 0.2, 1.0)
			"zombie":  # one arm reaches, the other drags
				if x > 0:
					upper = Vector3(x * 0.2, -0.45 + swing * 0.08, 0.85)
					lower = Vector3(-0.05, -0.12, 1.0)
				else:
					upper = Vector3(x * 0.16, -1.0, 0.18 - swing * 0.2)
					lower = Vector3(x * 0.04, -1.0, 0.45 - swing * 0.2)
			_:  # slack arms that swing with the shamble
				upper = Vector3(x * 0.1, -1.0, -swing * 0.16)
				lower = Vector3(x * 0.04, -1.0, 0.16 - swing * 0.22)
		pose[prefix + "Arm"] = {"aim": upper}
		pose[prefix + "ForeArm"] = {"aim": lower}
		var foot: Vector3 = _joint(prefix + "Foot")
		var step := _step(side[2], reach, leg * (0.1 if not (id == "zombie" and x < 0) else 0.045) * (1.0 + running * 1.6), planted)
		pose[prefix + "UpLeg"] = {"ik": foot + step, "lower": prefix + "Leg", "end": prefix + "Foot", "pole": Vector3(x * 0.08, 0, 1)}
		pose[prefix + "Foot"] = {"keep": Basis(Vector3.RIGHT, step.y / maxf(leg * 0.1, 0.001) * 0.35)}
	_apply(pose)
	return moved

## Low on all fours, moving diagonal limbs together.
func _prowl(delta: float, speed: float) -> float:
	var leg := _joint("LeftUpLeg").distance_to(_joint("LeftLeg")) + _joint("LeftLeg").distance_to(_joint("LeftFoot"))
	var reach := leg * lerpf(0.2, 0.36, running)
	var planted := lerpf(0.62, 0.45, running)
	var moved := _travel(delta, speed, reach, planted)
	var sway := sin(phase * TAU)
	var snap := twitch * twitch * twitch_side
	var pose := {}
	pose["Hips"] = {"shift": Vector3(sway * 0.035, -0.07 + absf(sin(phase * TAU * 2.0)) * 0.035, 0),
		"turn": Basis(Vector3.BACK, sway * 0.11) * Basis(Vector3.UP, sway * 0.1)}
	pose["Spine1"] = {"turn": Basis(Vector3.UP, -sway * 0.14)}
	pose["Spine2"] = {"turn": Basis(Vector3.BACK, -sway * 0.1) * Basis(Vector3.RIGHT, 0.05)}
	pose["Neck"] = {"turn": Basis(Vector3.RIGHT, -0.08)}
	pose["Head"] = {"turn": Basis(Vector3.RIGHT, -0.1 + sin(time * 3.1) * 0.05) * Basis(Vector3.UP, sway * 0.08 + snap * 0.45) * Basis(Vector3.BACK, snap * 0.5)}
	for side in [["Left", 1.0, 0.0, 0.5], ["Right", -1.0, 0.5, 0.0]]:
		var prefix: String = side[0]
		var x: float = side[1]
		var hand: Vector3 = _joint(prefix + "Hand") + _step(side[2], reach, 0.2, planted)
		var foot: Vector3 = _joint(prefix + "Foot") + _step(side[3], reach, 0.12, planted)
		pose[prefix + "Arm"] = {"ik": hand, "lower": prefix + "ForeArm", "end": prefix + "Hand", "pole": Vector3(x, 0.1, -0.5)}
		pose[prefix + "Hand"] = {"keep": Basis.IDENTITY}
		pose[prefix + "UpLeg"] = {"ik": foot, "lower": prefix + "Leg", "end": prefix + "Foot", "pole": Vector3(x * 0.7, 0.4, 0.8)}
		pose[prefix + "Foot"] = {"keep": Basis.IDENTITY}
	_apply(pose)
	return moved

## Walks the skeleton from the root down, in model space, applying the requests.
func _apply(pose: Dictionary) -> void:
	var by_index := {}
	for name in pose:
		if bones.has(name):
			by_index[bones[name]] = pose[name]
	var globals: Array[Transform3D] = []
	globals.resize(skeleton.get_bone_count())
	var lower_aims := {}
	for index in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(index)
		var base: Transform3D = to_model if parent < 0 else globals[parent]
		var here: Transform3D = base * rest_local[index]
		var rule: Dictionary = by_index.get(index, {})
		if rule.has("shift"):
			here.origin += rule.shift
		if rule.has("turn"):
			here.basis = rule.turn * here.basis
		if rule.has("keep"):
			here.basis = rule.keep * rest_global[index].basis
		var aim := Vector3.ZERO
		var child_name := ""
		if rule.has("aim"):
			aim = rule.aim
			child_name = _child_of(index)
		if rule.has("ik"):
			var mid: int = bones[rule.lower]
			var end: int = bones[rule.end]
			var upper_length := rest_global[index].origin.distance_to(rest_global[mid].origin)
			var lower_length := rest_global[mid].origin.distance_to(rest_global[end].origin)
			var span: Vector3 = rule.ik - here.origin
			var reach := clampf(span.length(), absf(upper_length - lower_length) + 0.001, upper_length + lower_length - 0.001)
			var axis := span.normalized()
			var along := (upper_length * upper_length - lower_length * lower_length + reach * reach) / (2.0 * reach)
			var out := sqrt(maxf(upper_length * upper_length - along * along, 0.0))
			var pole: Vector3 = rule.pole
			var knee := here.origin + axis * along + (pole - axis * pole.dot(axis)).normalized() * out
			aim = knee - here.origin
			child_name = skeleton.get_bone_name(mid)
			lower_aims[mid] = [end, here.origin + axis * reach]
		if lower_aims.has(index):
			aim = lower_aims[index][1] - here.origin
			child_name = skeleton.get_bone_name(lower_aims[index][0])
		if aim != Vector3.ZERO and not child_name.is_empty():
			var child := skeleton.find_bone(child_name)
			var current := (here.basis * rest_local[child].origin).normalized()
			var wanted := aim.normalized()
			if current.dot(wanted) < 0.9999 and current.dot(wanted) > -0.999:
				here.basis = Basis(Quaternion(current, wanted)) * here.basis
		globals[index] = here
		var local := base.affine_inverse() * here
		skeleton.set_bone_pose_position(index, local.origin)
		skeleton.set_bone_pose_rotation(index, local.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(index, local.basis.get_scale())

func _child_of(index: int) -> String:
	var own := ""
	for name in bones:
		if bones[name] == index:
			own = name
	var side := "Left" if own.begins_with("Left") else "Right"
	if own.ends_with("ForeArm"):
		return skeleton.get_bone_name(bones[side + "Hand"])
	if own.ends_with("Arm"):
		return skeleton.get_bone_name(bones[side + "ForeArm"])
	return ""
