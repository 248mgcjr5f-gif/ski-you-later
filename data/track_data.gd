class_name TrackData
extends Resource
## Everything that makes one track different from another. One .tres per track.

enum TreeStyle { NONE, CONIFER, BIRCH }

@export var id: StringName = &"track"
@export var display_name := "Track"
@export var location := "Somewhere snowy"
@export_multiline var description := ""
@export_range(1, 5) var difficulty := 1

@export_group("Course shape")
@export var length := 1200.0            ## Metres from start line to finish line.
@export var half_width := 14.0          ## Groomed piste half-width.
@export_range(5.0, 35.0) var slope_deg := 14.0
@export_range(0.0, 0.6) var slope_variation := 0.3
@export var bend_amplitudes := PackedFloat32Array([24.0, 8.0])
@export var bend_wavelengths := PackedFloat32Array([420.0, 170.0])
@export var jumps := PackedFloat32Array()   ## Distances (m) where kickers sit.
@export var jump_height := 1.2
@export var bank_left := 9.0            ## Positive rises, negative drops away.
@export var bank_right := 9.0
@export var terrain_seed := 1
@export var bump_height := 0.12         ## Small bumps on the piste.
## Named passages, in metres from the start. Every key but from and to is optional:
## slope   steepness, 1 = the track's normal slope
## shift   metres the course swings to the right (negative: left)
## tilt    sideways tilt of the piste, positive = right side higher
## spacing distance between gates, 1 = gate_spacing
## name    shown as the skier enters it
@export var sections: Array[Dictionary] = []

@export_group("Gates")
@export var gate_spacing := 70.0        ## Metres from one gate to the next.
@export var gate_offset := 5.0          ## How far each turning pole stands from the middle.
@export var gate_width := 10.0          ## Opening between the poles.
## Shown in the menu only. After changing a track, run tests/bot_race.tscn with
## count=1 to print the new numbers.
@export var gate_count := 0
@export var drop := 0                   ## Metres of height from start to finish.
@export var record_time := 0.0          ## The course record until somebody beats it.
@export var record_splits := PackedFloat32Array()
@export var record_name := ""
@export var record_code := ""
@export var photo: Texture2D            ## Menu and loading screen. Made by tools/postcards.tscn.

@export_group("Obstacles")
@export var tree_style := TreeStyle.CONIFER
@export var trees_per_100m := 60
@export var layered_rock := false       ## Bedded cliffs instead of broken rock.
@export var tree_line := 0.0            ## Metres above the finish where distant forest stops. 0 = no forest.
@export var rock_color := Color(0.33, 0.33, 0.36)

@export_group("Snow and wind")
@export_range(0.3, 1.2) var grip := 1.0 ## 1 = packed snow, 0.6 = ice.
@export var crosswind := 0.0            ## Peak sideways push in m/s².

@export_group("Look")
@export var snow_tint := Color(0.93, 0.96, 1.0)
@export var sun_color := Color(1.0, 0.95, 0.86)
@export var sun_energy := 1.4
@export var sun_pitch_deg := -35.0
@export var sun_yaw_deg := 40.0
@export var sky_top := Color(0.16, 0.36, 0.72)
@export var sky_horizon := Color(0.72, 0.83, 0.94)
@export var sky_texture: Texture2D      ## Sharp photographed sky. Empty = painted sky.
@export var sky_light: Texture2D        ## Small HDR version that lights the scene.
@export var sky_sun_deg := 0.0          ## Where the sun is in the photo, 0..360 from its left edge.
@export var sky_energy := 1.0
@export_range(0.0, 1.0) var cloud_cover := 0.45 ## Drifting noise clouds. 0 = none.
@export_range(0.0, 1.0) var spindrift := 0.25  ## Loose snow blowing over the ground.
@export var ambient_energy := 0.6
@export var fog_density := 0.0008
@export var sun_size_deg := 0.55        ## Real sun: 0.53. Larger = softer shadows, for haze and cloud.
@export var volumetric_density := 0.0   ## Even haze that shows shafts of light. Forward+, Medium and High.
@export var mist_density := 0.0         ## Banks of mist on the course. 0 = none.
@export var mist_height := 6.0          ## Metres in which the mist thins out.
@export_range(0.0, 1.0) var mist_cover := 0.5 ## Share of the course under mist.
@export var snowfall := 0.0             ## 0..1
@export var floodlights := false
@export_range(0.0, 0.8) var cloud_shadows := 0.4  ## How dark the shadows of passing clouds are.
@export var aurora_light := 0.0          ## Strength of the changing light from an aurora.
@export var frozen_lake_finish := false
