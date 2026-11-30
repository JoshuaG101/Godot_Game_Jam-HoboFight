class_name PRSplitView
extends TextureRect
## One team's half of the split screen: shows the picture of its SubViewport
## child and keeps that SubViewport rendering at the real screen resolution.
##
## (A SubViewportContainer sizes its viewport in the 1280×720 design units of
## the project's "canvas_items" stretch mode, so in 2560×1440 fullscreen the 3D
## view was rendered at a quarter of the pixels and stretched: blurry and
## jagged.) The 3D view also gets 4× MSAA anti-aliasing.

@export var msaa := Viewport.MSAA_4X

var _viewport: SubViewport


func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in get_children():
		if c is SubViewport:
			_viewport = c
	if _viewport == null:
		return
	_viewport.msaa_3d = msaa
	_viewport.use_debanding = true
	texture = _viewport.get_texture()
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()


## Size of the rendered picture in real screen pixels.
func pixel_size() -> Vector2i:
	var px := (size * get_viewport().get_final_transform().get_scale()).round()
	return Vector2i(maxi(int(px.x), 1), maxi(int(px.y), 1))


func _fit() -> void:
	if _viewport:
		_viewport.size = pixel_size()
