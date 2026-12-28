class_name RaceAudio
extends Node
## One-shot race sounds. The countdown stays a plain tone on purpose: real start
## clocks beep too.

const GATE := preload("res://audio/sfx/gate.ogg")
const KNOCK := preload("res://audio/sfx/knock.ogg")
const LANDING := preload("res://audio/sfx/landing.ogg")
const CRASH := preload("res://audio/sfx/crash.ogg")

var _beep := Synth.beep(520.0, 0.16)
var _go := Synth.beep(1040.0, 0.6)
var _fanfare: Array[AudioStreamWAV] = [
	Synth.beep(659.0, 0.18), Synth.beep(784.0, 0.18), Synth.beep(1047.0, 0.5)]


func play_countdown(n: int) -> void:
	_play(_go if n == 0 else _beep, 0.5)
	if n == 0:
		_play(GATE, 1.0)


## Two notes up when you are ahead, two down when you are behind.
func play_split(ahead: bool) -> void:
	_play(_fanfare[0], 0.35)
	await get_tree().create_timer(0.12).timeout
	_play(_fanfare[1] if ahead else _beep, 0.35)


## Boots, poles and skis driving out of the start hut.
func play_launch() -> void:
	_play(KNOCK, 0.7, 0.8)
	_play(LANDING, 0.6, 1.25)


func play_bump() -> void:
	_play(KNOCK, 0.9, randf_range(0.92, 1.08))


func play_landing(impact: float) -> void:
	_play(LANDING, clampf(impact / 10.0, 0.2, 1.2), randf_range(0.9, 1.05))


func play_crash() -> void:
	_play(CRASH, 1.2)
	# Duck the rest of the mix for a moment so the crash is unmistakable.
	for bus_name: StringName in [&"Skis", &"Wind", &"Crowd"]:
		var bus := AudioServer.get_bus_index(bus_name)
		var tween := create_tween()
		tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_linear(bus, v), 0.15, 1.0, 1.6)


func play_finish() -> void:
	for note in _fanfare:
		_play(note, 0.6)
		await get_tree().create_timer(0.17).timeout


func _play(stream: AudioStream, volume: float, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_linear = volume
	p.pitch_scale = pitch
	p.bus = &"Effects"
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()
