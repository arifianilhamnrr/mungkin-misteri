## Picture quality: three levels, plus an automatic choice for the device at hand.
extends RefCounted

const Settings = preload("res://scripts/settings.gd")
enum {LIGHT, MEDIUM, HIGH}
const NAMES := ["RINGAN", "SEDANG", "TINGGI"]
## Set by the frame rate keeper when even the lowest resolution is not enough.
static var struggling := false

static func small_device() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web")

static func level() -> int:
	var chosen: int = Settings.values.graphics
	return chosen - 1 if chosen > 0 else automatic()

static func automatic() -> int:
	if not small_device():
		return HIGH
	return for_gpu(RenderingServer.get_video_adapter_name())

## Only GPUs known to have power to spare start higher; everything else starts light.
static func for_gpu(name: String) -> int:
	var gpu := name.to_lower()
	var number := 0
	var digits := RegEx.create_from_string("[0-9]{3,4}").search(gpu)
	if digits != null:
		number = int(digits.get_string())
	if "immortalis" in gpu or ("adreno" in gpu and number >= 700) or ("mali-g" in gpu and number >= 710) or ("apple" in gpu):
		return MEDIUM
	return LIGHT

## How many of the nearest candles and lamps may cast shadows besides the lighter.
static func candle_shadows() -> int:
	return [0, 1, 2][level()]

static func lamp_shadows() -> int:
	return [0, 1, 3][level()]

static func flame_shadow() -> bool:
	return not (struggling and level() == LIGHT)

## Highest and lowest share of the screen resolution used for the 3D picture.
static func resolution_range() -> Vector2:
	if not small_device() and level() == HIGH:
		return Vector2(1.0, 1.0)
	return [Vector2(0.5, 0.8), Vector2(0.6, 1.0), Vector2(0.75, 1.0)][level()]

static func apply(viewport: Viewport) -> void:
	viewport.positional_shadow_atlas_size = [1024, 2048, 2048 if small_device() else 4096][level()]
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][level()])
	# Above 60 a tablet only gets hot, and then slow.
	Engine.max_fps = 60 if OS.has_feature("mobile") else 0

## Surface detail nobody can see in the dark, but every pixel pays for: relief,
## roughness maps and highlights. The originals are kept, so it can be switched back.
static func simplify(root: Node) -> void:
	var light := level() == LIGHT
	var seen := {}
	for instance in root.find_children("*", "MeshInstance3D", true, false):
		if instance.mesh == null or instance.layers != 1:
			continue
		var materials: Array = [instance.material_override]
		for surface in instance.mesh.get_surface_count():
			materials.append(instance.get_active_material(surface))
		for material in materials:
			if not material is BaseMaterial3D or seen.has(material):
				continue
			seen[material] = true
			if not material.has_meta("full"):
				material.set_meta("full", [material.normal_enabled, material.roughness_texture, material.metallic_texture, material.specular_mode, material.roughness, material.metallic])
			var full: Array = material.get_meta("full")
			material.normal_enabled = full[0] and not light
			material.roughness_texture = null if light else full[1]
			material.metallic_texture = null if light else full[2]
			material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if light else full[3]
			material.roughness = 0.9 if light and full[1] != null else full[4]
			material.metallic = minf(full[5], 0.2) if light else full[5]

## Draw distance: lettering and small objects are lost in the haze long before this.
static func limit_distance(root: Node) -> void:
	var reach: float = [15.0, 24.0, 0.0][level()]
	for instance in root.find_children("*", "GeometryInstance3D", true, false):
		if instance.layers != 1 or (instance is MeshInstance3D and (instance.mesh == null or instance.get_aabb().size.length() * instance.global_basis.get_scale().x > 2.6)):
			continue
		if instance is CPUParticles3D:
			continue
		instance.visibility_range_end = reach

## Small lights fade out where they no longer matter instead of being computed forever.
static func limit_lights(root: Node) -> void:
	for light in root.find_children("*", "OmniLight3D", true, false):
		if light.name == "LighterLight":
			continue
		light.distance_fade_enabled = level() != HIGH
		light.distance_fade_begin = 9.0 if level() == LIGHT else 14.0
		light.distance_fade_length = 4.0
