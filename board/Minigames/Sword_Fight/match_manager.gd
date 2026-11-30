class_name MatchManager
extends Node

# winner_id is the winner's player_id, or -1 for a draw.
signal match_ended(winner_id: int)
signal sudden_death_started
# Relays every landed hit, for effects like camera shake.
signal hit_landed(strength: float)

@export var sudden_death_time: float = 90   # seconds until sudden death begins

var match_over: bool = false
var sudden_death: bool = false
var time_elapsed: float = 0.0


func _ready() -> void:
	var sm = get_node_or_null("/root/SoundManager") if is_inside_tree() else null
	if sm:
		var sword_music = load("res://music/sword fight.wav")
		if sword_music:
			sm.play_music(sword_music)
	# Wait one frame so every player has finished its own _ready and joined the group
	await get_tree().process_frame
	for player in get_tree().get_nodes_in_group("players"):
		register_player(player)


# HOST DECIDES (online: only the host runs the clock)
func _physics_process(delta: float) -> void:
	if match_over or sudden_death:
		return
	time_elapsed += delta
	if time_elapsed >= sudden_death_time:
		start_sudden_death()


# Seconds left before sudden death (the HUD reads this).
func get_time_left() -> float:
	return maxf(sudden_death_time - time_elapsed, 0.0)


# Starts watching a player. Also call this for any player added later.
func register_player(player: Player) -> void:
	player.defeated.connect(_on_player_defeated)
	player.was_hit.connect(_on_player_hit)
	if sudden_death:
		player.set_sudden_death(true)   # late arrivals get the same rules


# HOST DECIDES (online: only the host starts sudden death)
func start_sudden_death() -> void:
	sudden_death = true
	for player in get_tree().get_nodes_in_group("players"):
		player.set_sudden_death(true)
	sudden_death_started.emit()


func _on_player_hit(strength: float) -> void:
	hit_landed.emit(strength)


# HOST DECIDES (online: only the host decides when the match ends)
func _on_player_defeated(_loser: Node3D) -> void:
	if match_over:
		return

	# Count who is still standing
	var alive: Array = []
	for player in get_tree().get_nodes_in_group("players"):
		if not player.is_defeated:
			alive.append(player)

	# The match goes on while two or more players remain
	if alive.size() > 1:
		return

	var winner_id := -1   # -1 means a draw (nobody left)
	if alive.size() == 1:
		winner_id = alive[0].player_id
	end_match(winner_id)


func end_match(winner_id: int) -> void:
	match_over = true

	# Stop the warning sound if the match ends mid-train-pass.
	var game_audio := get_tree().get_first_node_in_group("game_audio")
	if game_audio != null and game_audio.has_method("stop_train_bells"):
		game_audio.stop_train_bells(0.15)

	# Freeze every player so nothing keeps happening after the match
	for player in get_tree().get_nodes_in_group("players"):
		player.set_physics_process(false)
		if player.player_id == winner_id and player.has_method("play_anim"):
			player.play_anim("victory", true, 0.2)

	# Stop arena hazards too (the train, and anything added later)
	for hazard in get_tree().get_nodes_in_group("hazards"):
		hazard.process_mode = Node.PROCESS_MODE_DISABLED

	match_ended.emit(winner_id)
