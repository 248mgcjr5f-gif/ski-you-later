class_name CrowdBlock
extends Node3D
## One group of spectators: how they look, how loud they are, and how they
## react. Excitement goes up as racers come close and drives both the hopping
## in crowd.gdshader and the cheering loop.

const REACH := 55.0

var excitement := 0.0

var _material: ShaderMaterial
var _murmur: AudioStreamPlayer3D
var _cheer: AudioStreamPlayer3D
var _gasp: AudioStreamPlayer3D
var _hush := 0.0


func setup(spectators: MultiMeshInstance3D, material: ShaderMaterial, center: Vector3) -> void:
	_material = material
	add_child(spectators)
	_murmur = _voice(_looped(preload("res://audio/sfx/crowd_loop.ogg")), center, 14.0)
	# Each crowd starts somewhere else in the loop, so two never sound the same.
	_murmur.play(randf() * 3.0)
	_cheer = _voice(_looped(preload("res://audio/sfx/cheer_loop.ogg")), center, 22.0)
	_cheer.volume_linear = 0.0
	_cheer.play(randf() * 4.0)
	_gasp = _voice(preload("res://audio/sfx/gasp.ogg"), center, 26.0)


## Called every frame with the distance to the nearest racer.
func update(distance: float, delta: float) -> void:
	_hush = maxf(0.0, _hush - delta)
	var wanted := clampf(1.0 - distance / REACH, 0.0, 1.0)
	if _hush > 0.0:
		wanted = 0.0
	# Quick to start cheering, slow to settle.
	var rate := 4.0 if wanted > excitement else 0.7
	excitement = lerpf(excitement, wanted, 1.0 - exp(-rate * delta))
	_material.set_shader_parameter(&"cheer", 0.25 + excitement * 1.6)
	_cheer.volume_linear = excitement * Settings.crowd_volume
	_murmur.volume_linear = (0.7 - 0.4 * excitement) * Settings.crowd_volume


func gasp() -> void:
	_hush = 2.5
	_gasp.volume_linear = Settings.crowd_volume
	_gasp.play()


static func _looped(stream: AudioStreamOggVorbis) -> AudioStreamOggVorbis:
	stream.loop = true
	return stream


func _voice(stream: AudioStream, at: Vector3, unit_size: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = &"Crowd"
	p.unit_size = unit_size
	p.max_distance = 240.0
	p.position = at + Vector3.UP * 2.0
	add_child(p)
	return p
