class_name Sfx
extends Node
## Placeholder sound effects. The sounds are made in code when the game starts,
## so the project needs no audio files yet. Swap in real sounds later by setting
## the streams on the two players.

@export_range(-40.0, 6.0) var volume_db: float = -10.0

const MIX_RATE: int = 22050

var _thunk_player: AudioStreamPlayer
var _chime_player: AudioStreamPlayer
var _error_player: AudioStreamPlayer


func _ready() -> void:
	_thunk_player = _make_player(_make_thunk())
	_chime_player = _make_player(_make_chime())
	_error_player = _make_player(_make_error())


## Soft "thunk" for placing something. Slightly different pitch every time.
func play_thunk() -> void:
	_thunk_player.pitch_scale = randf_range(0.9, 1.1)
	_thunk_player.play()


## Soft click for turning a building before placing it: the thunk, higher and 6 dB quieter.
func play_click() -> void:
	if _click_player == null:
		_click_player = _make_player(_thunk_player.stream as AudioStreamWAV)
		_click_player.volume_db = _thunk_player.volume_db - 6.0
	_click_player.pitch_scale = 1.8
	_click_player.play()


var _click_player: AudioStreamPlayer


## Light "chime" for a level-up.
func play_chime() -> void:
	_chime_player.pitch_scale = randf_range(0.97, 1.03)
	_chime_player.play()


## Short low buzz when a click can't build.
func play_error() -> void:
	_error_player.play()


func _make_player(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.max_polyphony = 4
	add_child(player)
	return player


func _make_thunk() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var length: int = int(MIX_RATE * 0.14)
	for i: int in length:
		var t: float = float(i) / MIX_RATE
		var envelope: float = exp(-t * 38.0)
		var tone: float = sin(TAU * (140.0 - 300.0 * t) * t)
		var noise: float = randf_range(-1.0, 1.0) * exp(-t * 90.0) * 0.35
		samples.append((tone + noise) * envelope * 0.8)
	return _to_wav(samples)


func _make_chime() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var length: int = int(MIX_RATE * 0.6)
	for i: int in length:
		var t: float = float(i) / MIX_RATE
		var envelope: float = exp(-t * 7.0) * minf(1.0, t * 200.0)
		var second_note: float = sin(TAU * 1318.5 * t) * (1.0 if t > 0.08 else 0.0)
		samples.append((sin(TAU * 987.8 * t) * 0.5 + second_note * 0.4) * envelope * 0.6)
	return _to_wav(samples)


func _make_error() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var length: int = int(MIX_RATE * 0.12)
	for i: int in length:
		var t: float = float(i) / MIX_RATE
		var square: float = 1.0 if fmod(t * 110.0, 1.0) < 0.5 else -1.0
		samples.append(square * exp(-t * 25.0) * 0.25)
	return _to_wav(samples)


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
