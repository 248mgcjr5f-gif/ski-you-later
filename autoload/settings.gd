extends Node
## Autoload "Settings": player preferences, applied at once and saved.

signal changed

enum Quality { LOW, MEDIUM, HIGH }

const SAVE_PATH := "user://settings.cfg"

var quality := Quality.MEDIUM
var motion_blur := 0.7      ## 0..1
var camera_shake := 0.7     ## 0..1
var master_volume := 0.8    ## 0..1
var crowd_volume := 0.8     ## 0..1
var fullscreen := false


func _ready() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) == OK:
		for key in _keys():
			set(key, file.get_value("settings", key, get(key)))
	apply()


## Change one setting by property name, e.g. Settings.change("motion_blur", 0.5).
func change(key: String, value: Variant) -> void:
	set(key, value)
	apply()
	var file := ConfigFile.new()
	for k in _keys():
		file.set_value("settings", k, get(k))
	file.save(SAVE_PATH)


func apply() -> void:
	AudioServer.set_bus_volume_linear(0, master_volume)
	var view := get_viewport()
	view.msaa_3d = Viewport.MSAA_DISABLED if quality == Quality.LOW else Viewport.MSAA_2X
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if quality == Quality.LOW else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 0.75 if quality == Quality.LOW else 1.0
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality == Quality.LOW else 4096, true)
	RenderingServer.sub_surface_scattering_set_quality(
		RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED if quality == Quality.LOW
		else RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW)
	if DisplayServer.get_name() != "headless":
		var wanted := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		if is_full != fullscreen:
			DisplayServer.window_set_mode(wanted)
	changed.emit()


func _keys() -> Array[String]:
	return ["quality", "motion_blur", "camera_shake", "master_volume", "crowd_volume", "fullscreen"]
