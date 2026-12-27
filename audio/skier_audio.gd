class_name SkierAudio
extends Node
## Three loops that never stop; only their volume and pitch change.

@export var glide_stream: AudioStream   ## Leave empty to use generated noise.
@export var scrape_stream: AudioStream
@export var wind_stream: AudioStream

var _skier: PlayerSkier
var _ice := 0.0
var _glide: AudioStreamPlayer
var _scrape: AudioStreamPlayer
var _wind: AudioStreamPlayer


func setup(skier: PlayerSkier, data: TrackData) -> void:
	_skier = skier
	_ice = clampf((1.0 - data.grip) * 2.0, 0.0, 1.0)
	# Icy snow hisses brighter than packed powder.
	_glide = _loop(glide_stream if glide_stream else Synth.noise_loop(3.0, 0.45, 1), &"Skis")
	_scrape = _loop(scrape_stream if scrape_stream else Synth.noise_loop(2.0, 0.9, 2), &"Skis")
	_wind = _loop(wind_stream if wind_stream else Synth.noise_loop(5.0, 0.05, 3), &"Wind")


func _process(delta: float) -> void:
	if _skier == null:
		return
	var v := clampf(_skier.speed / 34.0, 0.0, 1.0)
	var contact := 1.0 if _skier.is_on_floor() else 0.0
	var soft := 0.6 if _skier.off_piste else 1.0
	_blend(_glide, contact * v * lerpf(0.5, 0.75, _ice), lerpf(0.7, 1.35, v) * lerpf(1.0, 1.2, _ice) * soft, delta, 14.0)
	_blend(_scrape, contact * clampf(_skier.side_slip / 7.0, 0.0, 1.0) * lerpf(0.55, 0.9, _ice), lerpf(0.8, 1.2, v), delta, 18.0)
	_blend(_wind, v * v * 1.6 + 0.05, lerpf(0.8, 1.5, v), delta, 3.0)


func _loop(stream: AudioStream, bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	p.volume_linear = 0.0
	add_child(p)
	p.play()
	return p


func _blend(p: AudioStreamPlayer, volume: float, pitch: float, delta: float, rate: float) -> void:
	var t := 1.0 - exp(-rate * delta)
	p.volume_linear = lerpf(p.volume_linear, volume, t)
	p.pitch_scale = lerpf(p.pitch_scale, maxf(pitch, 0.05), t)
