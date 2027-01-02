extends Node
## Sintetizador leve em memória (AudioStreamWAV) para feedback sonoro imediato sem assets externos.

const SAMPLE_RATE := 22050
var _streams: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 42
	_streams["ak47"] = _make_gunshot(0.16, 150.0, 52.0, 0.72, 18.0)
	_streams["awp"] = _make_gunshot(0.38, 120.0, 34.0, 0.92, 9.5)
	_streams["deagle"] = _make_gunshot(0.22, 190.0, 62.0, 0.85, 14.0)
	_streams["katana"] = _make_slash(0.14)
	_streams["headshot_dink"] = _make_dink(0.12)
	_streams["body_hit"] = _make_thump(0.08, 180.0)
	_streams["reload"] = _make_click(0.11, 820.0)
	_streams["footstep"] = _make_thump(0.06, 95.0)
	_streams["wall_impact"] = _make_gunshot(0.06, 360.0, 140.0, 0.45, 36.0)
	_streams["scope"] = _make_click(0.07, 1300.0)
	_streams["ricochet"] = _make_ricochet(0.24)
	_streams["shatter"] = _make_shatter(0.28)
	_streams["splash"] = _make_splash(0.20)


func play_2d(key: String, volume_db: float = -6.0, pitch_jitter: float = 0.04) -> void:
	var stream := _streams.get(key) as AudioStream
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func play_3d(
	key: String,
	pos: Vector3,
	parent: Node,
	max_dist: float = 45.0,
	volume_db: float = -4.0,
	listener_pos: Vector3 = Vector3.ZERO,
	space_state: PhysicsDirectSpaceState3D = null
) -> void:
	var stream := _streams.get(key) as AudioStream
	if stream == null or parent == null:
		return

	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.max_distance = max_dist
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-0.04, 0.04)

	# Oclusão acústica leve via raycast único no mundo
	if space_state != null and listener_pos != Vector3.ZERO and pos.distance_to(listener_pos) > 1.2:
		var q := PhysicsRayQueryParameters3D.create(pos, listener_pos, 1)
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := space_state.intersect_ray(q)
		if not hit.is_empty():
			p.attenuation_filter_cutoff_hz = 1200.0
			p.volume_db -= 6.0

	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func _make_gunshot(duration: float, start_freq: float, end_freq: float, noise_mix: float, decay: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * decay)
		var freq := lerpf(start_freq, end_freq, minf(t * 9.0, 1.0))
		phase += TAU * freq / float(SAMPLE_RATE)
		var body := sin(phase) * (1.0 - noise_mix * 0.65)
		var noise := _rng.randf_range(-1.0, 1.0) * noise_mix
		var sample := clampf((body + noise) * env * 0.85, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _wrap_wav(data)


func _make_slash(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var prev := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := sin(u * PI) * (1.0 - u * 0.35)
		var n := _rng.randf_range(-1.0, 1.0)
		var filtered := lerpf(prev, n, 0.25 + 0.5 * u)
		prev = filtered
		var sample := clampf(filtered * env * 0.75, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _wrap_wav(data)


func _make_dink(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 28.0)
		var tone := sin(TAU * 2180.0 * t) * 0.55 + sin(TAU * 3420.0 * t) * 0.35
		var click := _rng.randf_range(-1.0, 1.0) * exp(-t * 160.0) * 0.4
		var sample := clampf((tone * env + click) * 0.85, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _wrap_wav(data)


func _make_thump(duration: float, freq: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 38.0)
		var s := sin(TAU * lerpf(freq, freq * 0.45, t / duration) * t)
		var n := _rng.randf_range(-1.0, 1.0) * exp(-t * 80.0) * 0.25
		var sample := clampf((s * env + n) * 0.7, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _wrap_wav(data)


func _make_click(duration: float, freq: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env1 := exp(-t * 70.0)
		var env2 := exp(-absf(t - 0.055) * 90.0)
		var s := (sin(TAU * freq * t) * env1 + sin(TAU * freq * 1.35 * t) * env2 * 0.75) * 0.55
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _make_ricochet(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := exp(-t * 11.0)
		var freq := lerpf(3200.0, 1150.0, pow(u, 0.65))
		phase += TAU * freq / float(SAMPLE_RATE)
		var metallic := sin(phase) * 0.65 + sin(phase * 1.47) * 0.30
		var ping := clampf(metallic * env * 0.85, -1.0, 1.0)
		data.encode_s16(i * 2, int(ping * 32767.0))
	return _wrap_wav(data)


func _make_shatter(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 10.5)
		var crunch := _rng.randf_range(-1.0, 1.0) * (0.7 + 0.3 * sin(TAU * 42.0 * t))
		var low := sin(TAU * lerpf(160.0, 48.0, t / duration) * t) * 0.55
		var s := clampf((crunch * 0.72 + low) * env * 0.88, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	return _wrap_wav(data)


func _make_splash(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 14.0) * minf(t * 90.0, 1.0)
		var n := _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, n, 0.22)
		var bubble := sin(TAU * lerpf(420.0, 980.0, t / duration) * t) * 0.25
		var s := clampf((prev * 0.85 + bubble) * env * 0.78, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	return _wrap_wav(data)


func _wrap_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
