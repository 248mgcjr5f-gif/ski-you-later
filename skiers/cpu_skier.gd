class_name CpuSkier
extends Node3D
## Shows a rival's finished run. All the skiing is worked out in CpuRun.

## Multiplied with the painted skin.
const SKIN_TONES: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(1.08, 1.06, 1.04), Color(0.72, 0.62, 0.55), Color(0.92, 0.86, 0.80), Color(0.48, 0.40, 0.36)]

var run: CpuRun
var clock := 0.0
var speed := 0.0
var progress := 0.0

var _track: Track

@onready var visual: SkierVisual = $Visual
@onready var tracks: SkiTracks = $SkiTracks
@onready var spray: SkiSpray = $Spray


func setup(track: Track, its_run: CpuRun, color: Color) -> void:
	_track = track
	run = its_run
	visual.build(color, run.entry.bib, SKIN_TONES[run.entry.bib % SKIN_TONES.size()])


func jump_to(t: float) -> void:
	clock = t
	_show(0.0)
	reset_physics_interpolation()


func advance(delta: float) -> void:
	clock += delta
	_show(delta)


func _show(delta: float) -> void:
	var before := progress
	progress = run.read(run.progress, clock)
	speed = run.read(run.speed, clock)
	var lane := run.read(run.lane, clock)
	position = _track.point_at(progress, lane)
	var ahead := _track.point_at(progress + 2.0, run.read(run.lane, clock + 2.0 / maxf(speed, 4.0)))
	var way := (ahead - position).normalized()
	rotation = Vector3(asin(clampf(way.y, -1.0, 1.0)), atan2(-way.x, -way.z), 0.0)
	var side_load := run.read(run.load, clock)
	var move := SkierVisual.start_move(clock)
	visual.pose(SkierVisual.lean_for(side_load) + move.x, run.read(run.tuck, clock), move.y, move.z)
	spray.throw(side_load, 0.0, speed, true)
	if delta > 0.0 and progress > before:
		tracks.mark(position, basis.x, true)
