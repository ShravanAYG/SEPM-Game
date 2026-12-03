extends Node

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 10

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _saw_player: AudioStreamPlayer
var _saw_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_streams()
	_init_players()


func _init_players() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.max_polyphony = 2
		add_child(p)
		_pool.append(p)

	_saw_player = AudioStreamPlayer.new()
	_saw_player.stream = _streams.get("saw_hum", null)
	_saw_player.volume_db = -15.0
	add_child(_saw_player)


func _exit_tree() -> void:
	for p in _pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	if is_instance_valid(_saw_player):
		_saw_player.stop()
		_saw_player.stream = null
	_streams.clear()


func play_swing(tool_id: String) -> void:
	match tool_id:
		"mallet":
			_play("swing_mallet", -8.0, randf_range(0.95, 1.06))
		"electric_saw":
			_play("swing_rod", -11.0, 0.78)
		_:
			_play("swing_rod", -9.0, randf_range(0.98, 1.12))


func set_saw_hum(active: bool) -> void:
	if _saw_player == null:
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and bool(audio.get("muted")):
		active = false
	if active == _saw_active:
		return
	_saw_active = active
	if active:
		if not _saw_player.playing:
			_saw_player.play()
	else:
		if _saw_player.playing:
			_saw_player.stop()


func play_crack() -> void:
	_play("crack", -6.0, randf_range(0.92, 1.12))


func play_shatter(combo: int = 1) -> void:
	var pitch := clampf(0.95 + float(maxi(combo - 1, 0)) * 0.055, 0.95, 1.35)
	_play("shatter", -5.0, pitch)


func play_fling() -> void:
	_play("fling", -8.0, randf_range(0.94, 1.08))


func play_kernel_blast() -> void:
	_play("kernel_blast", -5.0, randf_range(0.95, 1.08))


func play_chain_hit(depth: int = 1) -> void:
	var pitch := clampf(1.0 + float(depth) * 0.12, 1.0, 1.6)
	_play("chain_ping", -7.0, pitch)


func play_chilli_hit() -> void:
	_play("chilli_hit", -4.0, 1.0)


func play_chilli_detonate() -> void:
	_play("chilli_detonate", -4.5, randf_range(0.96, 1.08))


func play_fever_start() -> void:
	_play("fever_start", -5.0, 1.0)


func play_redeem() -> void:
	_play("redeem", -5.5, 1.0)


func play_equip() -> void:
	_play("equip", -7.5, 1.0)


func _play(key: String, volume_db: float = -6.0, pitch_scale: float = 1.0) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and bool(audio.get("muted")):
		return
	if _pool.is_empty() or not _streams.has(key):
		return
	var p := _pool[_pool_index]
	_pool_index = (_pool_index + 1) % _pool.size()
	p.stream = _streams[key]
	p.volume_db = volume_db
	p.pitch_scale = pitch_scale
	p.play()


func _build_streams() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203

	_streams["swing_rod"] = _gen_whoosh(0.095, 360.0, 170.0, 0.35, rng)
	_streams["swing_mallet"] = _gen_whoosh(0.145, 220.0, 95.0, 0.45, rng)
	_streams["saw_hum"] = _gen_saw_loop(0.24)
	_streams["crack"] = _gen_crack(0.085, rng)
	_streams["shatter"] = _gen_shatter(0.17, rng)
	_streams["fling"] = _gen_sweep(0.11, 220.0, 560.0, 0.32)
	_streams["kernel_blast"] = _gen_kernel_blast(0.19, rng)
	_streams["chain_ping"] = _gen_tone_burst(0.15, 740.0, 1180.0, 0.36)
	_streams["chilli_hit"] = _gen_chilli_hit(0.25, rng)
	_streams["chilli_detonate"] = _gen_kernel_blast(0.22, rng, 180.0)
	_streams["fever_start"] = _gen_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.44)
	_streams["redeem"] = _gen_arpeggio([659.25, 880.0, 1174.66], 0.28)
	_streams["equip"] = _gen_tone_burst(0.08, 480.0, 320.0, 0.3)


func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var buf := PackedByteArray()
	buf.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s := clampi(int(round(samples[i] * 32767.0)), -32768, 32767)
		buf.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = buf
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _gen_whoosh(dur: float, f_start: float, f_end: float, amp: float, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := sin(PI * t) * (1.0 - 0.35 * t)
		var freq := lerpf(f_start, f_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		out[i] = (sin(phase) * 0.45 + lp * 0.55) * env * amp
	return _make_wav(out)


func _gen_saw_loop(dur: float) -> AudioStreamWAV:
	var base_freq := 110.0
	var cycles := maxi(1, int(round(dur * base_freq)))
	var n := int(round(float(cycles) * float(SAMPLE_RATE) / base_freq))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var p := float(i) / float(n) * float(cycles)
		var frac := p - floorf(p)
		var saw := (frac * 2.0 - 1.0)
		var body := sin(TAU * p) * 0.55 + sin(TAU * p * 2.0) * 0.28 + saw * 0.25
		out[i] = clampf(body * 0.42, -1.0, 1.0)
	return _make_wav(out, true)


func _gen_crack(dur: float, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := exp(-t * 28.0)
		var noise := rng.randf_range(-1.0, 1.0)
		var hp := noise - prev * 0.65
		prev = noise
		var snap := sin(TAU * 420.0 * (float(i) / float(SAMPLE_RATE))) * exp(-t * 36.0)
		out[i] = clampf((hp * 0.65 + snap * 0.5) * env * 0.72, -1.0, 1.0)
	return _make_wav(out)


func _gen_shatter(dur: float, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := exp(-t * 14.0)
		var freq := lerpf(320.0, 95.0, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var crunch := rng.randf_range(-1.0, 1.0) * (0.7 + 0.3 * sin(t * 95.0))
		out[i] = clampf((crunch * 0.55 + sin(phase) * 0.45) * env * 0.65, -1.0, 1.0)
	return _make_wav(out)


func _gen_sweep(dur: float, f_start: float, f_end: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := sin(PI * t) * (1.0 - t * 0.4)
		var freq := lerpf(f_start, f_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		out[i] = sin(phase) * env * amp
	return _make_wav(out)


func _gen_kernel_blast(dur: float, rng: RandomNumberGenerator, f_base: float = 260.0) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := exp(-t * 11.0)
		var freq := lerpf(f_base * 1.9, f_base * 0.35, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var pop := sin(phase) * 0.65 + rng.randf_range(-1.0, 1.0) * exp(-t * 22.0) * 0.35
		out[i] = clampf(pop * env * 0.68, -1.0, 1.0)
	return _make_wav(out)


func _gen_tone_burst(dur: float, f_start: float, f_end: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := (1.0 - t) * exp(-t * 8.0)
		var freq := lerpf(f_start, f_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		out[i] = (sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * amp
	return _make_wav(out)


func _gen_chilli_hit(dur: float, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := exp(-t * 7.5)
		var freq := lerpf(155.0, 68.0, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var buzz := sin(phase) + 0.5 * sin(phase * 1.5)
		var sizzle := rng.randf_range(-1.0, 1.0) * 0.45
		out[i] = clampf((buzz * 0.45 + sizzle) * env * 0.55, -1.0, 1.0)
	return _make_wav(out)


func _gen_arpeggio(notes: Array, dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var seg := maxi(1, n / maxi(notes.size(), 1))
	for idx in range(notes.size()):
		var freq := float(notes[idx])
		var start_i := idx * seg
		for i in range(start_i, n):
			var local_t := float(i - start_i) / float(SAMPLE_RATE)
			var env := exp(-local_t * 9.0) * minf(1.0, local_t / 0.008)
			out[i] += sin(TAU * freq * local_t) * env * 0.26
	for i in range(n):
		out[i] = clampf(out[i], -1.0, 1.0)
	return _make_wav(out)
