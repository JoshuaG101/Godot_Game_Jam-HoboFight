class_name PRBoardLink
extends RefCounted
## Every place PlatformRace touches the main board game, in one file:
## the players' majors, their labels, coins for the winners, the board music,
## and the way back to the board.
##
## The board's autoloads (GameState, SoundManager) are looked up at runtime, so
## the minigame still compiles and runs on its own (tests, or another project).
##
## Seats follow the board's player order: P1 Blue Runner, P2 Blue Buddy,
## P3 Gold Runner, P4 Gold Buddy.

const BOARD_SCENE := "res://Board/Board.tscn"
## Coins each winning player gets (both the Runner and the Buddy).
const WIN_COINS := 7
## The board music plays a little quieter under the race.
const MUSIC_DB := -6.0


static func _autoload(tree: SceneTree, node_name: String) -> Node:
	return tree.root.get_node_or_null(node_name) if tree else null


static func game_state(tree: SceneTree) -> Node:
	return _autoload(tree, "GameState")


## True when the race was started from the board game (its players are known).
static func has_board(tree: SceneTree) -> bool:
	var gs := game_state(tree)
	return gs != null and gs.get("player_data") is Array and (gs.get("player_data") as Array).size() >= PRConfig.SLOT_COUNT


## The board players' majors in seat order, or [] without a board.
static func board_majors(tree: SceneTree) -> Array[int]:
	var out: Array[int] = []
	if not has_board(tree):
		return out
	var gs := game_state(tree)
	var players: Array = gs.get("player_data")
	for slot in PRConfig.SLOT_COUNT:
		var id := str((players[slot] as Dictionary).get("major_id", ""))
		# Let the board normalise old names ("art", "engineering"...) first.
		if gs.has_method("get_major_by_id"):
			id = str(gs.call("get_major_by_id", id).get("id", id))
		out.append(PRMajors.from_game_id(id))
	return out


## "P1" … "P4" for a seat (the board's player numbers).
static func player_tag(slot: int) -> String:
	return "P%d" % (slot + 1)


## Gives the winning team's two players their coins on the board.
static func award_winners(tree: SceneTree, team: int) -> void:
	var gs := game_state(tree)
	if gs == null or not gs.has_method("award_coins"):
		return
	for role in 2:
		var player_id := PRRoster.slot_for(team, role) + 1
		gs.call("award_coins", player_id, WIN_COINS)
	print("[PlatformRace] +%d coins to P%d and P%d" % [WIN_COINS, PRRoster.slot_for(team, 0) + 1, PRRoster.slot_for(team, 1) + 1])


## Plays the board's background music under the race. Returns false when there
## is no board music to play.
static func play_board_music(tree: SceneTree) -> bool:
	var sm := _autoload(tree, "SoundManager")
	if sm == null or not sm.has_method("play_music"):
		return false
	var stream: AudioStream = sm.get("music_bosanova")
	if stream == null:
		return false
	sm.call("play_music", stream, MUSIC_DB)
	return true


## Pauses / resumes the board music (while the tutorial video plays).
static func pause_board_music(tree: SceneTree, paused: bool) -> void:
	var sm := _autoload(tree, "SoundManager")
	var player: AudioStreamPlayer = sm.get("bgm_player") if sm else null
	if player:
		player.stream_paused = paused


## Stops the board music (tests do this before quitting the engine).
static func stop_board_music(tree: SceneTree) -> void:
	var sm := _autoload(tree, "SoundManager")
	if sm and sm.has_method("stop_music"):
		sm.call("stop_music")


## Leaves the race for the board (or quits when there is no board).
static func return_to_board(tree: SceneTree) -> void:
	tree.paused = false
	Engine.time_scale = 1.0
	if ResourceLoader.exists(BOARD_SCENE):
		tree.change_scene_to_file(BOARD_SCENE)
	else:
		tree.quit()
