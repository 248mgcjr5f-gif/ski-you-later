extends Node
## Autoload "Settings": player preferences, applied at once and saved.

signal changed
signal layout_changed   ## Browser only: the window changed shape.

enum Quality { LOW, MEDIUM, HIGH }

const SAVE_PATH := "user://settings.cfg"

var quality := Quality.MEDIUM
var motion_blur := 0.7      ## 0..1
var camera_shake := 0.7     ## 0..1
var master_volume := 0.8    ## 0..1
var crowd_volume := 0.8     ## 0..1
var fullscreen := false

## Set for the browser version. It runs the Compatibility renderer, often on a
## phone, so it starts at a lower quality and lays out its interface itself.
var web := OS.has_feature("web")
var touch := DisplayServer.is_touchscreen_available()
var narrow := false         ## Taller than wide: stack things vertically.


func _ready() -> void:
	if web and touch:
		quality = Quality.LOW
	_adopt_old_saves()
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) == OK:
		for key in _keys():
			set(key, file.get_value("settings", key, get(key)))
	apply()
	Look.install(24 if web else 22)
	if web:
		get_window().size_changed.connect(_fit_browser)
		_fit_browser()


## Up to build 9 the game was called "Fly to the Ski". Godot names the save folder
## after the game, so bring times, cups and settings along once.
func _adopt_old_saves() -> void:
	var old := OS.get_user_data_dir().get_base_dir().path_join("Fly to the Ski")
	for pair: Array in [["settings.cfg", SAVE_PATH], ["fly_to_the_ski.cfg", "user://ski_you_later.cfg"]]:
		var from := old.path_join(pair[0])
		if FileAccess.file_exists(from) and not FileAccess.file_exists(pair[1]):
			DirAccess.copy_absolute(from, ProjectSettings.globalize_path(pair[1]))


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
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if quality == Quality.LOW and not web else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 0.75 if quality == Quality.LOW else 1.0
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality == Quality.LOW else 4096, true)
	RenderingServer.sub_surface_scattering_set_quality(
		RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED if quality == Quality.LOW
		else RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW)
	# How finely the depth maps are followed. See shaders/relief.gdshaderinc.
	RenderingServer.global_shader_parameter_set(&"relief_steps", [4, 8, 16][quality])
	if web:
		_fit_browser()
	elif DisplayServer.get_name() != "headless":
		var wanted := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		if is_full != fullscreen:
			DisplayServer.window_set_mode(wanted)
	changed.emit()



## Browser windows come in any shape. Keep text readable on small ones, and cap
## how many pixels the 3D view draws on sharp phone and laptop screens.
func _fit_browser() -> void:
	var window := get_window()
	var pixels := Vector2(window.size)
	if pixels.x < 1.0 or pixels.y < 1.0:
		return
	var css := pixels / maxf(DisplayServer.screen_get_scale(), 1.0)
	narrow = css.x < css.y
	var smallest := minf(0.55, css.y / 1160.0) if narrow else minf(0.6, css.y / 700.0)
	var ui_scale := maxf(minf(css.x / 1600.0, css.y / 900.0), smallest)
	var base := Vector2i(css / ui_scale)
	if window.content_scale_size != base:
		window.content_scale_size = base
	var budget: float = [0.8e6, 1.5e6, 3.0e6][quality]
	get_viewport().scaling_3d_scale = clampf(sqrt(budget / (pixels.x * pixels.y)), 0.35, 1.0)
	layout_changed.emit()


func _keys() -> Array[String]:
	return ["quality", "motion_blur", "camera_shake", "master_volume", "crowd_volume", "fullscreen"]
