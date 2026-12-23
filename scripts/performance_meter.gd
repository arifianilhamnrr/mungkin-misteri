## The numbers testers send back: frame rate, processor and graphics load, memory, heat.
extends PanelContainer

const Quality = preload("res://scripts/quality.gd")
const EVERY := 0.5
var keeper
var text: Label
var wait := 0.0
var worst := 0.0
var played := 0.0
var frames := 0
var late := 0
var measuring := false
## Script time is taken from the start of a frame to the start of drawing; the engine's
## own figure also counts waiting for the screen.
var began := 0
var script_time := 0.0
var script_samples := 0

func _init() -> void:
	name = "PerformanceMeter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	back.set_content_margin_all(6)
	add_theme_stylebox_override("panel", back)
	text = Label.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override("font_size", 13)
	text.add_theme_color_override("font_color", Color(0.76, 0.92, 0.68))
	text.add_theme_constant_override("line_spacing", 0)
	add_child(text)

func _ready() -> void:
	get_tree().process_frame.connect(func(): began = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(_before_drawing)

func _before_drawing() -> void:
	if measuring and began > 0:
		script_time += (Time.get_ticks_usec() - began) / 1000.0
		script_samples += 1

func update(delta: float, wanted: bool) -> void:
	visible = wanted and keeper != null
	if visible != measuring and is_inside_tree():
		measuring = visible
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), measuring)
	if not visible:
		return
	worst = maxf(worst, delta)
	# Menus and loading hitches would only blur the average of real play.
	if not get_tree().paused and delta < 0.4:
		played += delta
		frames += 1
		late += int(delta > 1.0 / 45.0)
	wait -= delta
	if wait > 0.0:
		return
	wait = EVERY
	text.text = report()
	worst = 0.0
	script_time = 0.0
	script_samples = 0

func report() -> String:
	var view := get_viewport().get_viewport_rid()
	var script_ms := script_time / maxi(script_samples, 1)
	var draw_ms := RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu()
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(view)
	var size := get_viewport().get_visible_rect().size
	if get_viewport() is Window: size = Vector2(get_viewport().size)
	var lines: Array[String] = []
	lines.append("%d FPS   rata-rata %d   terlama %d ms" % [roundi(keeper.fps), roundi(frames / played) if played > 0.0 else 0, roundi(worst * 1000.0)])
	lines.append("Di bawah 45 fps: %d%% waktu main" % (roundi(100.0 * late / frames) if frames > 0 else 0))
	lines.append("CPU: skrip %.1f ms, gambar %.1f ms" % [script_ms, draw_ms])
	lines.append("GPU: %.1f ms" % gpu_ms if gpu_ms > 0.01 else "GPU: tidak dilaporkan perangkat")
	lines.append("Gambar %d   segitiga %d rb" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	lines.append("%s   %d×%d (%d%%)" % [Quality.NAMES[Quality.level()], roundi(size.x * keeper.scale), roundi(size.y * keeper.scale), roundi(keeper.scale * 100.0)])
	lines.append("Memori GPU %d MB   game %d MB" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576, OS.get_static_memory_usage() / 1048576])
	if OS.get_name() == "Android" and Engine.has_singleton("RumahUpdateInstaller"):
		var plugin := Engine.get_singleton("RumahUpdateInstaller")
		if plugin.has_java_method("deviceStats"):
			lines.append(plugin.deviceStats())
	lines.append("%s" % RenderingServer.get_video_adapter_name())
	return "\n".join(lines)
