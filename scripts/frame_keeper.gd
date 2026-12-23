## Keeps the game smooth: lowers the resolution of the 3D picture (never the buttons or
## text) when frames take too long, and raises it again when there is room.
extends Node

const Quality = preload("res://scripts/quality.gd")
const WINDOW := 0.75
const GOOD := 57.0
const BAD := 53.0
signal struggling_changed
var scale := 1.0
var ceiling := 1.0
var fps := 60.0
var frames := 0
var elapsed := 0.0
var settle := 2.5
var steady := 0.0
var slow := 0.0
var since_raise := 99.0
var since_limit := 0.0
var worst := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	restart()

func restart() -> void:
	var limits := Quality.resolution_range()
	ceiling = limits.y
	scale = limits.y if limits.x == limits.y else lerpf(limits.x, limits.y, 0.7)
	settle = 2.5
	steady = 0.0
	slow = 0.0
	_apply()

func _process(delta: float) -> void:
	# Loading and compiling hitches say nothing about the steady frame rate.
	if delta > 0.4 or get_tree().paused:
		settle = maxf(settle, 1.0)
	elapsed += delta
	frames += 1
	worst = maxf(worst, delta)
	if elapsed < WINDOW:
		return
	fps = frames / elapsed
	var span := elapsed
	# One hitch from loading a sound or a shader is not a slow graphics chip.
	var usual := (frames - 1) / maxf(elapsed - worst, 0.001) if frames > 4 else fps
	frames = 0
	elapsed = 0.0
	worst = 0.0
	if settle > 0.0:
		settle -= span
		return
	judge(usual, span)

func judge(rate: float, span: float) -> void:
	var limits := Quality.resolution_range()
	if limits.x == limits.y:
		return
	since_raise += span
	# Rooms differ: a limit found in a heavy one is forgotten after a while.
	since_limit += span
	if since_limit > 45.0:
		ceiling = limits.y
	if rate < BAD:
		steady = 0.0
		# The last step up was one too many: remember that.
		if since_raise < 3.0:
			ceiling = maxf(limits.x, scale - 0.05)
			since_limit = 0.0
		if scale > limits.x + 0.001:
			# Far off target drops further at once.
			scale = maxf(limits.x, scale - (0.12 if rate < 40.0 else 0.06))
			_apply()
			slow = 0.0
		elif not Quality.struggling:
			slow += span
			if slow > 2.0:
				Quality.struggling = true
				struggling_changed.emit()
	elif rate >= GOOD:
		slow = 0.0
		steady += span
		if steady > 5.0 and scale < minf(ceiling, limits.y) - 0.001:
			scale = minf(minf(ceiling, limits.y), scale + 0.05)
			steady = 0.0
			since_raise = 0.0
			_apply()

func _apply() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_scale = scale
