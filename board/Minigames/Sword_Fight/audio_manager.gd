extends Node
## Local sound-effects manager for the Sword Fight minigame.
## Main.gd creates one instance at runtime and registers it in "game_audio".

const SOUND_EFFECTS: Dictionary = {
    &"sword_hit": preload("res://Minigames/Sword_Fight/Audio/sword_hit.ogg"),
    &"sword_whiff": preload("res://Minigames/Sword_Fight/Audio/sword_whiff.wav"),
    &"sword_clash": preload("res://Minigames/Sword_Fight/Audio/sword_clash.wav"),
    &"train_bells": preload("res://Minigames/Sword_Fight/Audio/train_bells.wav"),
    &"table_smash": preload("res://Minigames/Sword_Fight/Audio/table_smash.wav"),
}

const SFX_POOL_SIZE: int = 12
const BELL_FADE_DB: float = -36.0

var _sfx_players: Array[AudioStreamPlayer] = []
var _train_bells_player: AudioStreamPlayer
var _bell_tween: Tween


func _ready() -> void:
    add_to_group("game_audio")

    for i in SFX_POOL_SIZE:
        var player := AudioStreamPlayer.new()
        player.bus = "Master"
        add_child(player)
        _sfx_players.append(player)

    _train_bells_player = AudioStreamPlayer.new()
    _train_bells_player.bus = "Master"
    add_child(_train_bells_player)


## Plays a short effect. Reuses one of the free players so sounds can overlap.
func play_sfx(sound_name: StringName, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
    if not SOUND_EFFECTS.has(sound_name):
        push_warning("Unknown Sword Fight sound effect: %s" % String(sound_name))
        return

    var player: AudioStreamPlayer = _find_available_player()
    player.stream = SOUND_EFFECTS[sound_name]
    player.volume_db = volume_db
    player.pitch_scale = pitch_scale
    player.play()


func _find_available_player() -> AudioStreamPlayer:
    for player in _sfx_players:
        if not player.playing:
            return player

    # If every channel is busy, reuse the one that started least recently.
    # AudioStreamPlayer has no public start-time property, so reuse the first slot.
    return _sfx_players[0]


## Starts once when the track begins flashing; it remains audible during the pass.
func start_train_bells() -> void:
    if _train_bells_player.playing:
        return
    if _bell_tween and _bell_tween.is_running():
        _bell_tween.kill()
    _train_bells_player.stream = SOUND_EFFECTS[&"train_bells"]
    _train_bells_player.volume_db = -2.0
    _train_bells_player.pitch_scale = 1.0
    _train_bells_player.play()


## Fades the bell recording out when the train stops (or the match ends).
func stop_train_bells(fade_seconds: float = 0.18) -> void:
    if not is_instance_valid(_train_bells_player) or not _train_bells_player.playing:
        return

    if _bell_tween and _bell_tween.is_running():
        _bell_tween.kill()

    if fade_seconds <= 0.0:
        _train_bells_player.stop()
        return

    _bell_tween = create_tween()
    _bell_tween.tween_property(_train_bells_player, "volume_db", BELL_FADE_DB, fade_seconds)
    _bell_tween.tween_callback(_train_bells_player.stop)
