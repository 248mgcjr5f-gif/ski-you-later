class_name SkierAudio
extends Node
## Loops that never stop; only their volume and pitch change. Snow and ice each
## have their own edge sound, and the track's grip decides the mix.

const GLIDE: AudioStreamOggVorbis = preload("res://audio/sfx/glide_loop.ogg")
const CARVE: AudioStreamOggVorbis = preload("res://audio/sfx/carve_loop.ogg")
const ICE: AudioStreamOggVorbis = preload("res://audio/sfx/ice_loop.ogg")
const RUSH: AudioStreamOggVorbis = preload("res://audio/sfx/rush_loop.ogg")
const MOUNTAIN: AudioStreamOggVorbis = preload("res://audio/sfx/mountain_loop.ogg")

var _skier: PlayerSkier
var _ice := 0.0
var _breeze_level := 0.0
var _glide: AudioStreamPlayer
var _carve: AudioStreamPlayer
var _scrape: AudioStreamPlayer
var _rush: AudioStreamPlayer
var _breeze: AudioStreamPlayer


func setup(skier: PlayerSkier, data: TrackData) -> void:
	_skier = skier
	_ice = clampf((1.0 - data.grip) * 2.6, 0.0, 0.85)
	_breeze_level = 0.5 + 0.25 * data.crosswind + 0.3 * data.spindrift
	_glide = _loop(GLIDE, &"Skis")
	_carve = _loop(CARVE, &"Skis")
	_scrape = _loop(ICE, &"Skis")
	_rush = _loop(RUSH, &"Wind")
	_breeze = _loop(MOUNTAIN, &"Wind")


func _process(delta: float) -> void:
	if _skier == null:
		return
	var v := clampf(_skier.speed / 30.0, 0.0, 1.0)
	var contact := 1.0 if _skier.is_on_floor() else 0.0
	var soft := 0.75 if _skier.off_piste else 1.0
	var edge := contact * clampf(_skier.side_slip / 5.0 + _skier.strain * v * 0.45, 0.0, 1.0)
	_blend(_glide, contact * sqrt(v) * 0.8, lerpf(0.75, 1.42, v) * soft, delta, 14.0)
	_blend(_carve, edge * (1.0 - _ice), lerpf(0.85, 1.12, v) * soft, delta, 18.0)
	_blend(_scrape, edge * _ice, lerpf(0.9, 1.15, v), delta, 18.0)
	# Rushing air takes over from the skis at speed, and in every jump.
	_blend(_rush, v * v * 1.9 + (1.0 - contact) * 0.25, lerpf(0.75, 1.5, v), delta, 3.0)
	_blend(_breeze, _breeze_level * (1.0 - 0.7 * v), 1.0, delta, 2.0)


func _loop(stream: AudioStreamOggVorbis, bus: StringName) -> AudioStreamPlayer:
	stream.loop = true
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
