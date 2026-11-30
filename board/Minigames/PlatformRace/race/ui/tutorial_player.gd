class_name PRTutorialPlayer
extends Control
## Plays the how-to-play video (race/tutorial/tutorial.ogv) full screen over the
## intro. Esc, Back / B or Tab skips it; it closes by itself at the end.
## The video is made by race/tutorial/tutorial_recorder.tscn.

signal closed

var _video: VideoStreamPlayer
var _bar: ProgressBar
var _length := 0.0
## The frame the video opened on: the key that opened it (Tab) must not also
## count as "skip" in that same frame.
var _opened_frame := -1


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = PRTheme.INK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_video = VideoStreamPlayer.new()
	_video.set_anchors_preset(Control.PRESET_FULL_RECT)
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.finished.connect(close)
	add_child(_video)
	_bar = PRTheme.meter(PRTheme.GOLD, 0.0, 6.0)
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_top = -6
	add_child(_bar)
	var skip := PRTheme.row(["[Esc]", "/", "[B]", "skip"], 13, PRTheme.WHITE)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", PRTheme.fill(Color(PRTheme.NAVY, 0.85), PRTheme.LEAN, 12, 4))
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(skip)
	chip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	chip.offset_left = -170
	chip.offset_top = 14
	chip.offset_right = -16
	add_child(chip)


## Starts the video. Returns false when there is no video to play.
func play() -> bool:
	if not PRIntroScreen.has_tutorial():
		return false
	var stream := load(PRIntroScreen.TUTORIAL_PATH) as VideoStream
	if stream == null:
		return false
	_video.stream = stream
	_length = maxf(_video.get_stream_length(), 0.0)
	_opened_frame = Engine.get_process_frames()
	visible = true
	_video.play()
	return true


func is_playing() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	_video.stop()
	_video.stream = null
	visible = false
	closed.emit()


func _process(_delta: float) -> void:
	if not visible:
		return
	if _length <= 0.0:
		_length = _video.get_stream_length()
	_bar.value = _video.stream_position / _length if _length > 0.0 else 0.0
	if Engine.get_process_frames() == _opened_frame:
		return
	if Input.is_action_just_pressed(&"pr2_pause") or Input.is_action_just_pressed(PRInput.menu_action("back")) or Input.is_action_just_pressed(&"pr2_tutorial"):
		close()
