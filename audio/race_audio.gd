class_name RaceAudio
extends Node
## One-shot race sounds.

var _beep := Synth.beep(520.0, 0.16)
var _go := Synth.beep(1040.0, 0.6)
var _bump := Synth.thud(0.35, 95.0, 0.5)
var _crash := Synth.thud(1.1, 60.0, 1.0)
var _fanfare: Array[AudioStreamWAV] = [
	Synth.beep(659.0, 0.18), Synth.beep(784.0, 0.18), Synth.beep(1047.0, 0.5)]


func play_countdown(n: int) -> void:
	_play(_go if n == 0 else _beep, 0.7)


func play_bump() -> void:
	_play(_bump, 0.8)


func play_landing(impact: float) -> void:
	_play(_bump, clampf(impact / 12.0, 0.15, 1.0), 0.8)


func play_crash() -> void:
	_play(_crash, 1.0)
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
