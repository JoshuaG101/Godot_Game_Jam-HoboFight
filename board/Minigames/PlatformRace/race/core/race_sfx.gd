class_name PRSfx
extends Node
## Every PlatformRace sound plays through a named slot: PRSfx.play("crash").
##
## A slot plays race/audio/sfx/<slot>.wav when that file exists and stays silent
## otherwise (the team uses real .wav sounds only). Slots: click, switch, lift,
## bridge, drop, crash, stun, trap_warn, crumble, gust, spikes, checkpoint,
## spree, boost, countdown, go, win, lose, mode_help, mode_hinder, respawn, ready.
##
## Music: race/audio/music.wav loops quietly if it exists; otherwise the board
## game's background music keeps playing under the race.

const SFX_DIR := "res://Minigames/PlatformRace/race/audio/sfx/"
const MUSIC_BASE := "res://Minigames/PlatformRace/race/audio/music"
const VOICES := 10

var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _cache := {}
var _music: AudioStreamPlayer
## True once the board's music was asked to play under the race.
var _board_music := false


## Plays a slot from anywhere in the race scene (devices, traps, barrels).
static func emit(from: Node, slot: String, volume_db := 0.0, pitch_jitter := 0.0) -> void:
	if from == null or not from.is_inside_tree():
		return
	var s := from.get_tree().get_first_node_in_group(&"pr_sfx") as PRSfx
	if s:
		s.play(slot, volume_db, pitch_jitter)


func _ready() -> void:
	add_to_group(&"pr_sfx")
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_voices.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -14.0
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music)


## Stops every sound and drops the cached streams, so nothing keeps playing
## (or stays referenced by the audio server) after the race scene is gone.
func _exit_tree() -> void:
	for p in _voices:
		p.stop()
		p.stream = null
	if _music:
		_music.stop()
		_music.stream = null
	_cache.clear()


## Plays a slot. pitch_jitter adds a little random pitch so repeats sound alive.
func play(slot: String, volume_db := 0.0, pitch_jitter := 0.0) -> void:
	var stream := get_stream(slot)
	if stream == null or not (stream is AudioStreamWAV):
		return
	var p := _voices[_next]
	_next = (_next + 1) % _voices.size()
	p.stream = stream
	p.volume_db = -6.0 + volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func get_stream(slot: String) -> AudioStream:
	if _cache.has(slot):
		return _cache[slot]
	var stream: AudioStream = null
	for ext: String in ["wav"]:
		var path := SFX_DIR + slot + "." + ext
		if ResourceLoader.exists(path):
			stream = load(path)
			break
	_cache[slot] = stream
	return stream


## Starts the race music: race/audio/music.wav when it exists, otherwise the
## board game's background music (through the board's SoundManager).
func start_music() -> void:
	if _music.playing or _board_music:
		return
	var path := MUSIC_BASE + ".wav"
	if ResourceLoader.exists(path):
		var wav := load(path) as AudioStreamWAV
		if wav:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			var bytes_per_frame := (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if wav.stereo else 1)
			@warning_ignore("integer_division")
			wav.loop_end = wav.data.size() / bytes_per_frame
			_music.stream = wav
			_music.play()
			return
	_board_music = PRBoardLink.play_board_music(get_tree())


## Pauses / resumes the race's own music (the tutorial video has its own sound).
func pause_music(paused: bool) -> void:
	_music.stream_paused = paused


func stop_music() -> void:
	_music.stop()
