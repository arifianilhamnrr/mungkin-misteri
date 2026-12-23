## Tiny synthesised effects, so the extra scares add no audio files to the download.
extends RefCounted

const RATE := 22050
static var _cache: Dictionary = {}

static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	return stream

static func get_stream(kind: String) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var seconds: float = {"knock": 0.7, "thud": 0.5, "creak": 1.3, "whisper": 1.8, "drip": 0.25, "clank": 1.1, "slap": 0.22, "paper": 0.4}[kind]
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	var low := 0.0
	var band := 0.0
	var phase := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		var value := 0.0
		match kind:
			"knock":
				for hit in [0.0, 0.32]:
					var s: float = t - hit
					if s >= 0.0:
						value += (sin(TAU * 165.0 * s) + 0.5 * sin(TAU * 390.0 * s) + noise * 0.6 * exp(-s * 160.0)) * exp(-s * 26.0) * 0.6
			"thud":
				low += 0.08 * (noise - low)
				value = (sin(TAU * (70.0 - 30.0 * t) * t) * 0.8 + low * 2.0) * exp(-t * 11.0)
			"creak":
				phase += (95.0 + 55.0 * sin(t * 7.0) + noise * 18.0) / RATE
				value = (fposmod(phase, 1.0) - 0.5) * sin(PI * t / seconds) * (0.55 + 0.45 * sin(t * 37.0)) * 0.6
			"whisper":
				low += 0.35 * (noise - low)
				band += 0.12 * (low - band)
				value = (low - band) * sin(PI * t / seconds) * maxf(0.0, sin(t * 13.0 + sin(t * 5.0) * 2.0)) * 0.9
			"drip":
				value = sin(TAU * (900.0 + 2600.0 * t) * t) * exp(-t * 28.0) * 0.5
			"clank":
				for partial in [211.0, 547.0, 893.0, 1381.0]:
					value += sin(TAU * partial * t) * 0.2
				value *= exp(-t * 4.5)
				value += noise * exp(-t * 60.0) * 0.3
			"paper":
				low += 0.5 * (noise - low)
				value = (noise - low) * sin(PI * t / seconds) * maxf(0.0, sin(t * 41.0) * sin(t * 17.0 + 1.0)) * 0.7
			"slap":
				low += 0.25 * (noise - low)
				value = low * exp(-t * 30.0) * 1.8
		samples[i] = value
	_cache[kind] = _wav(samples)
	return _cache[kind]

static func play_at(parent: Node, position: Vector3, kind: String, volume_db := 0.0, pitch := 1.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = get_stream(kind)
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.unit_size = 4.0
	player.max_distance = 24.0
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play()
