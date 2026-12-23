extends SceneTree
## Guards the things that made the game run on small tablets.
const Quality = preload("res://scripts/quality.gd")
const Settings = preload("res://scripts/settings.gd")
const FrameKeeper = preload("res://scripts/frame_keeper.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func triangles(node: Node) -> int:
	var total := 0
	for instance in node.find_children("*", "MeshInstance3D", true, false):
		if instance.mesh is ArrayMesh:
			for surface in instance.mesh.get_surface_count():
				total += instance.mesh.surface_get_array_index_len(surface) / 3
	return total
func empty_textures(node: Node) -> Array:
	var empty: Array = []
	for instance in node.find_children("*", "MeshInstance3D", true, false):
		for surface in instance.mesh.get_surface_count() if instance.mesh else 0:
			var material: Material = instance.get_active_material(surface)
			if material is BaseMaterial3D and material.albedo_texture != null:
				if material.albedo_texture.get_width() < 2 or material.albedo_texture.get_image() == null: empty.append(str(instance.name))
	return empty
func _run() -> void:
	check(Quality.for_gpu("Mali-G57 MC2") == Quality.LIGHT and Quality.for_gpu("Mali-G57") == Quality.LIGHT, "Helio G100 starts in light mode")
	check(Quality.for_gpu("Adreno (TM) 619") == Quality.LIGHT and Quality.for_gpu("PowerVR Rogue GE8320") == Quality.LIGHT, "Other modest GPUs too")
	check(Quality.for_gpu("Adreno (TM) 740") == Quality.MEDIUM and Quality.for_gpu("Mali-G715-Immortalis MC11") == Quality.MEDIUM, "Strong phones start higher")
	Settings.values.graphics = 1
	var keeper = FrameKeeper.new()
	root.add_child(keeper)
	keeper.set_process(false)
	var start: float = keeper.scale
	keeper.judge(30.0, 0.75)
	check(keeper.scale < start - 0.1, "Far too slow drops the resolution at once")
	for i in 12: keeper.judge(45.0, 0.75)
	check(is_equal_approx(keeper.scale, Quality.resolution_range().x) and Quality.struggling, "At the floor the last shadow goes as well")
	check(not Quality.flame_shadow(), "Struggling devices skip the lighter shadow")
	Quality.struggling = false
	for i in 40: keeper.judge(60.0, 0.75)
	check(keeper.scale > Quality.resolution_range().x + 0.1 and keeper.scale <= Quality.resolution_range().y + 0.001, "Spare time buys resolution back")
	keeper.restart()
	var high: float = keeper.scale
	while keeper.scale <= high: keeper.judge(60.0, 0.75)
	keeper.judge(50.0, 0.75)
	for i in 40: keeper.judge(60.0, 0.75)
	check(keeper.scale <= high + 0.001, "It does not bounce above what the device could hold")
	keeper.queue_free()
	for scene in ["main", "chapter2"]:
		var game = load("res://scenes/%s.tscn" % scene).instantiate()
		root.add_child(game)
		game.haunt_enabled = false
		await process_frame
		var pieces: int = game.find_children("*", "MeshInstance3D", true, false).size()
		check(pieces < (330 if scene == "main" else 640), "%s is joined into few pieces: %d" % [scene, pieces])
		check(empty_textures(game).is_empty(), "Every texture still has its picture: " + str(empty_textures(game).slice(0, 5)))
		check(game.keeper != null and game.player.flame_light.shadow_enabled, "The lighter keeps its shadow in light mode")
		check(game.find_children("*", "OmniLight3D", true, false).filter(func(l): return l.shadow_enabled).size() == 1, "And it is the only one")
		if scene == "chapter2":
			check(triangles(game.authored_map) < 190000, "The map only holds what can be seen: %d" % triangles(game.authored_map))
			check(game.view.zones.size() > 200, "Views are recorded for the whole floor")
			game.view.update(game.START)
			var here: int = game.view.shown
			check(here > 5 and here < game.view.blocks.size() / 2, "Behind the walls nothing is drawn: %d" % here)
			game.view.update(Vector3(0, -2.4, -31))
			check(game.view.shown > 5, "Moving on brings the pool into view")
			game.view.update(Vector3(500, 0, 500))
			check(game.view.shown == game.view.blocks.size(), "An unknown place shows everything")
		var hud = game.hud
		Settings.values.show_fps = true
		hud._process(0.02)
		check(hud.meter.visible and hud.meter.text.text.contains("FPS") and hud.meter.text.text.contains("CPU"), "The performance meter can be shown")
		hud.meter.update(0.02, false)
		check(not hud.meter.visible, "And hidden again")
		Settings.values.show_fps = false
		hud.show_rumble_report(game.haptics.test())
		check(hud.rumble_report.visible, "Pad check explains itself")
		game.queue_free()
		await process_frame
	Settings.values.graphics = 0
	await create_timer(0.2).timeout
	print("PASS: " if failures == 0 else "FAILED: ", checks, " performance checks")
	quit(0 if failures == 0 else 1)
