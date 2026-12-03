extends Node

const SAMPLE_RATE := 22050
const POOL_SIZE := 8
const MUSIC_PATH := "res://resources/WhatsApp Audio 2026-12-04 at 12.14.02 AM.mp3"

var muted: bool = false:
	set(value):
		muted = value
		_apply_mute_state()

var _players: Array[AudioStreamPlayer] = []
var _music_player: AudioStreamPlayer
var _next_player: int = 0
var _streams: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)

	_streams["swing"] = _build_tone_sweep(220.0, 95.0, 0.11, 0.25, 0.35)
	_streams["saw_hum"] = _build_tone_sweep(130.0, 145.0, 0.12, 0.18, 0.25)
	_streams["crack"] = _build_tone_sweep(480.0, 160.0, 0.09, 0.35, 0.55)
	_streams["shatter"] = _build_tone_sweep(640.0, 120.0, 0.16, 0.42, 0.65)
	_streams["kernel_blast"] = _build_tone_sweep(520.0, 960.0, 0.12, 0.32, 0.2)
	_streams["chilli_hit"] = _build_tone_sweep(165.0, 75.0, 0.25, 0.45, 0.5)
	_streams["fever"] = _build_chord([523.25, 659.25, 783.99], 0.38, 0.35)
	_streams["shop_buy"] = _build_chord([660.0, 880.0], 0.22, 0.32)
	_streams["bounce_stone"] = _build_tone_sweep(190.0, 110.0, 0.06, 0.2, 0.15)
	_streams["sizzle"] = _build_tone_sweep(900.0, 400.0, 0.16, 0.22, 0.9)
	_streams["thud_sticky"] = _build_tone_sweep(110.0, 55.0, 0.08, 0.28, 0.2)
	_streams["clang_brass"] = _build_chord([740.0, 1110.0, 1480.0], 0.28, 0.28)
	_start_background_music()


func _exit_tree() -> void:
	if is_instance_valid(_music_player):
		_music_player.stop()
		_music_player.stream = null
		if _music_player.get_parent() == self:
			remove_child(_music_player)
		_music_player.free()
		_music_player = null
	for player in _players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_streams.clear()


func _start_background_music() -> void:
	var music_stream: AudioStream = null
	if ResourceLoader.exists(MUSIC_PATH):
		music_stream = load(MUSIC_PATH) as AudioStream
	if music_stream == null:
		return
	if music_stream is AudioStreamMP3:
		(music_stream as AudioStreamMP3).loop = true

	_music_player = AudioStreamPlayer.new()
	_music_player.stream = music_stream
	_music_player.volume_db = -10.0
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished)
	_apply_mute_state()
	_music_player.play()


func _on_music_finished() -> void:
	if is_instance_valid(_music_player) and not muted:
		_music_player.play()


func _apply_mute_state() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted)
	if is_instance_valid(_music_player):
		_music_player.stream_paused = muted


func play_sfx(sfx_name: String, volume_db: float = 0.0) -> void:
	if muted or not _streams.has(sfx_name) or _players.is_empty():
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _streams[sfx_name]
	player.volume_db = volume_db
	player.play()


func _build_tone_sweep(freq_start: float, freq_end: float, duration: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count := maxi(int(SAMPLE_RATE * duration), 1)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := (1.0 - t) * (1.0 - t)
		var freq := lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var tone := sin(phase)
		var noise := randf_range(-1.0, 1.0)
		var sample := clampf((tone * (1.0 - noise_mix) + noise * noise_mix) * env * amp, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _build_chord(freqs: Array, duration: float, amp: float) -> AudioStreamWAV:
	var count := maxi(int(SAMPLE_RATE * duration), 1)
	var data := PackedByteArray()
	data.resize(count * 2)
	var inv_n := 1.0 / float(maxi(freqs.size(), 1))
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 1.4)
		var val := 0.0
		for f in freqs:
			val += sin(TAU * float(f) * (float(i) / float(SAMPLE_RATE)))
		var sample := clampf(val * inv_n * env * amp, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _make_wav(pcm_data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm_data
	return wav
