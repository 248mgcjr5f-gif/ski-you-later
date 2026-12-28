class_name PhotoRect
extends TextureRect
## Fills its rectangle with a picture without stretching it. When the picture is
## too wide, "side" decides which part stays: the racers stand right of centre.

var side := 0.68
var _crop := AtlasTexture.new()
var _source: Texture2D


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_source = texture
	resized.connect(_fit)
	_fit()


func show_photo(photo: Texture2D) -> void:
	_source = photo
	_fit()


func _fit() -> void:
	if _source == null or size.x < 1.0 or size.y < 1.0:
		return
	var whole := _source.get_size()
	var shape := size.x / size.y
	var part := Vector2(minf(whole.x, whole.y * shape), minf(whole.y, whole.x / shape))
	_crop.atlas = _source
	_crop.region = Rect2((whole.x - part.x) * side, (whole.y - part.y) * 0.5, part.x, part.y)
	texture = _crop
