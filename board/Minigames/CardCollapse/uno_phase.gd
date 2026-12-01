extends Node3D

# Two-player local prototype. UNO-inspired action cards, not standard UNO rules.
const CARD_TYPES: Array[String] = ["+2", "+4", "SKIP", "REVERSE", "WILD", "SHIELD"]
const CARD_COLORS: Array[Color] = [Color("e94e54"), Color("efae38"), Color("398ed1"), Color("38a87b"), Color("a46be0"), Color("5274bd")]
const EXTRA_CARD_POSITIONS := [Vector2i(-4, -4), Vector2i(-2, -4), Vector2i(0, -4), Vector2i(2, -4), Vector2i(4, -4), Vector2i(-4, -2), Vector2i(4, -2), Vector2i(-4, 0), Vector2i(4, 0), Vector2i(-4, 2), Vector2i(4, 2), Vector2i(-4, 4), Vector2i(-2, 4), Vector2i(0, 4), Vector2i(2, 4), Vector2i(4, 4)]
# Exactly twenty cards: offensive cards appear more often, positions change every round.
const CARD_POOL: Array[String] = ["+2", "+2", "+2", "+2", "+2", "+4", "+4", "+4", "+4", "SKIP", "SKIP", "SKIP", "SKIP", "REVERSE", "REVERSE", "REVERSE", "WILD", "WILD", "SHIELD", "SHIELD"]
const CARD_SCENE: PackedScene = preload("res://Minigames/card_pickup.tscn")

@onready var player = $Player
@onready var arena = $ArenaBlocks
@onready var timer = $"Game UI/TimerLabel"
@onready var game_ui: CanvasLayer = $"Game UI"

var player_two: CharacterBody3D
var phase_two := false
var game_ended := false
var hands: Array = [[], []]
var selected_cards := [0, 0]
var shield_active := [false, false]
var last_steal_time := [-10.0, -10.0]
var pending_tiles: Array[String] = []
var panel: PanelContainer
var hand_rows: Array = []
var status_label: Label
var phase_label: Label
var scoreboard: Label
var transition_pending := false
var pickups_cleared := false
var instructions_open := true
var instructions_overlay: ColorRect

# Sudden death starts only after both hands are empty and attacks finish.
var sudden_death_active := false
var pending_attacks := 0
var sudden_death_warning_seconds := 2.0
var sudden_death_interval := 2.0

# Push attacks are only available during sudden death.
const PUSH_RANGE: float = 2.5
const PUSH_STRENGTH: float = 8.0
const PUSH_COOLDOWN: float = 2.0
var last_push_time := [-10.0, -10.0]

func _ready() -> void:
	player.player_id = 1
	_spawn_second_player()
	_spawn_extra_cards()
	_create_ui()
	_create_instructions()
	# Pause gameplay until both players have read the rules.
	get_tree().paused = true
	update_scoreboard()
	timer.time_up.connect(_start_uno_phase)
	$"Game UI/RestartButton".pressed.connect(func(): get_tree().reload_current_scene())

func _process(_delta: float) -> void:
	if instructions_open:
		return
	if game_ended:
		return
	# Reuse the steal keys as push controls during sudden death.
	if sudden_death_active:
		if Input.is_key_pressed(KEY_F):
			_try_push(1)
		if Input.is_key_pressed(KEY_K):
			_try_push(2)
		return
	# Steal up to two cards from a nearby opponent during collection.
	if not phase_two:
		if Input.is_key_pressed(KEY_F):
			_try_steal(1)
		if Input.is_key_pressed(KEY_K):
			_try_steal(2)
	else:
		if Input.is_key_pressed(KEY_Q):
			_cycle_card(1)
		if Input.is_key_pressed(KEY_SLASH):
			_cycle_card(2)
		if Input.is_key_pressed(KEY_E):
			_play_selected(1)
		if Input.is_key_pressed(KEY_PERIOD):
			_play_selected(2)

# Push a nearby rival away from the attacker, with an independent cooldown.
func _try_push(id: int) -> void:
	if not sudden_death_active or game_ended:
		return
	var attacker: CharacterBody3D = player if id == 1 else player_two
	var victim: CharacterBody3D = player_two if id == 1 else player
	if not attacker.alive or not victim.alive:
		return
	var displacement: Vector3 = victim.global_position - attacker.global_position
	displacement.y = 0.0
	if displacement.length() > PUSH_RANGE or displacement.length() < 0.01:
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - last_push_time[id - 1] < PUSH_COOLDOWN:
		return
	last_push_time[id - 1] = now
	victim.receive_push(displacement.normalized(), PUSH_STRENGTH)
	status_label.text = "P%d PUSHED P%d!" % [id, 3 - id]

func _spawn_second_player() -> void:
	player_two = player.duplicate()
	player_two.name = "Player2"
	player_two.player_id = 2
	player_two.position = Vector3(2, 0, 2)
	add_child(player_two)
	# A distinct cyan capsule identifies player two.
	var visual: MeshInstance3D = player_two.get_node("PlayerMesh")
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("20c9e6")
	visual.material_override = material
	player.position = Vector3(-2, 0, -2)
	var p1_material := StandardMaterial3D.new()
	p1_material.albedo_color = Color("f26b55")
	player.get_node("PlayerMesh").material_override = p1_material

func _spawn_extra_cards() -> void:
	# Shuffle a fixed deck so attack cards are always available on the arena.
	var deck: Array[String] = CARD_POOL.duplicate()
	deck.shuffle()
	var all_pickups: Array[Area3D] = []
	for child in get_children():
		if child is Area3D and child.has_method("configure_card"):
			all_pickups.append(child)
	for point in EXTRA_CARD_POSITIONS:
		var pickup: Area3D = CARD_SCENE.instantiate()
		pickup.position = Vector3(point.x, 0.6, point.y)
		add_child(pickup)
		all_pickups.append(pickup)
	# Reassign the colors of the four editor-placed cards as well.
	for index in range(mini(all_pickups.size(), deck.size())):
		all_pickups[index].card_type = deck[index]
		all_pickups[index].configure_card()


func _create_instructions() -> void:
	# Create a full-screen overlay for the instructions
	instructions_overlay = ColorRect.new()
	instructions_overlay.color = Color(0.06, 0.10, 0.18, 0.96)
	instructions_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	instructions_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	game_ui.add_child(instructions_overlay)

	# Center the instructions automatically
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	instructions_overlay.add_child(center)

	# Organize the instructions vertically
	var layout := VBoxContainer.new()
	layout.custom_minimum_size = Vector2(850, 0)
	layout.add_theme_constant_override("separation", 16)
	center.add_child(layout)

	# Display the game title
	var heading := Label.new()
	heading.text = "CARD COLLAPSE | 2-PLAYER DUEL"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 34)
	layout.add_child(heading)

	# Explain both gameplay phases and controls
	var rules := Label.new()
	rules.text = "PHASE 1 - CARD COLLECTION (30 SECONDS)\nCollect colored cards, avoid slow traps and collapsing tiles.\nSteal up to 2 cards when close to your opponent!\n\nPHASE 2 - UNO BATTLE\nUncollected cards disappear. Keep moving and use your hand to attack or defend.\nLast player standing wins!\n\nP1: WASD move | F steal | Q select | E play\nP2: Arrow keys move | K steal | / select | . play"
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.add_theme_font_size_override("font_size", 20)
	layout.add_child(rules)

	# Create the button to begin the match
	var start_button := Button.new()
	start_button.text = "START GAME"
	start_button.custom_minimum_size = Vector2(260, 65)
	start_button.add_theme_font_size_override("font_size", 25)
	layout.add_child(start_button)
	start_button.pressed.connect(_begin_game)


func _begin_game() -> void:
	# Start both movement and the timer only after the instructions close.
	instructions_open = false
	instructions_overlay.queue_free()
	get_tree().paused = false
	timer.start_countdown()

func _create_ui() -> void:
	phase_label = Label.new()
	phase_label.position = Vector2(320, 65)
	phase_label.add_theme_font_size_override("font_size", 32)
	phase_label.add_theme_color_override("font_color", Color("ffe7a1"))
	game_ui.add_child(phase_label)
	scoreboard = Label.new()
	scoreboard.position = Vector2(20, 52)
	scoreboard.add_theme_font_size_override("font_size", 20)
	game_ui.add_child(scoreboard)
	status_label = Label.new()
	status_label.position = Vector2(220, 112)
	status_label.add_theme_font_size_override("font_size", 18)
	game_ui.add_child(status_label)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 20
	panel.offset_right = -20
	panel.offset_top = -270
	panel.offset_bottom = -10
	panel.visible = false
	game_ui.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	for index in range(2):
		var label := Label.new()
		label.text = "P%d  |  %s: select  |  %s: play" % [index + 1, "Q" if index == 0 else "/", "E" if index == 0 else "."]
		label.add_theme_font_size_override("font_size", 17)
		column.add_child(label)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 9)
		column.add_child(row)
		hand_rows.append(row)
	status_label.text = "COLLECTION: P1 WASD + F steal  |  P2 Arrows + K steal (close range)"

func update_scoreboard() -> void:
	if is_instance_valid(scoreboard) and is_instance_valid(player_two):
		scoreboard.text = "P1 Cards: %d    |    P2 Cards: %d" % [player.card_count, player_two.card_count]
	$"Game UI/CardCounter".text = ""

func on_card_collected(_player_id: int) -> void:
	update_scoreboard()
	# Keep enough tiles for the UNO battle.
	var remaining: int = arena.get_child_count()
	if remaining > 15 and (player.card_count + player_two.card_count) % 3 == 0:
		var tile: String = arena.get_random_block()
		if not tile.is_empty():
			await arena.warn_block(tile)
			if not phase_two and not game_ended and arena.get_child_count() > 15:
				arena.collapse_block(tile)

func _try_steal(id: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_steal_time[id - 1] < 1.3:
		return
	last_steal_time[id - 1] = now
	var attacker: CharacterBody3D = player if id == 1 else player_two
	var victim: CharacterBody3D = player_two if id == 1 else player
	if not attacker.alive or not victim.alive:
		return
	if attacker.global_position.distance_to(victim.global_position) > 2.5:
		status_label.text = "P%d missed! Get closer to steal." % id
		return
	# Transfer the actual card types rather than generating new ones.
	var transferred: Array[String] = []
	for i in range(mini(2, victim.collected_types.size())):
		transferred.append(victim.collected_types.pop_back())
	var stolen: int = transferred.size()
	victim.card_count -= stolen
	attacker.card_count += stolen
	attacker.collected_types.append_array(transferred)
	update_scoreboard()
	status_label.text = "P%d stole %d cards from P%d!" % [id, stolen, 3 - id]

func _start_uno_phase() -> void:
	if game_ended:
		return
	phase_two = true
	# Remove all uncollected pickups before the UNO battle starts.
	_clear_collection_pickups()
	if not player.alive or not player_two.alive:
		_end_game("PLAYER %d WINS!" % (1 if player.alive else 2))
		return
	transition_pending = true
	player.collection_phase_finished = true
	player_two.collection_phase_finished = true
	phase_label.text = "TIME'S UP!  UNO BATTLE!"
	status_label.text = "Prepare your action cards!"
	for id in range(2):
		var participant: CharacterBody3D = player if id == 0 else player_two
		for card_type in participant.collected_types:
			hands[id].append(card_type)
	_refresh_hands()
	await get_tree().create_timer(2.0).timeout
	if game_ended:
		return
	transition_pending = false
	phase_label.text = "UNO BATTLE - LAST PLAYER STANDING WINS"
	panel.visible = true
	status_label.text = "Keep moving! Use your cards to destroy tiles or defend."

func _refresh_hands() -> void:
	for id in range(2):
		var row: HBoxContainer = hand_rows[id]
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
		for index in range(hands[id].size()):
			var name: String = hands[id][index]
			var button := Button.new()
			button.text = name
			button.custom_minimum_size = Vector2(94, 66)
			button.add_theme_font_size_override("font_size", 19)
			var style := StyleBoxFlat.new()
			style.bg_color = CARD_COLORS[CARD_TYPES.find(name)]
			style.corner_radius_top_left = 10
			style.corner_radius_top_right = 10
			style.corner_radius_bottom_left = 10
			style.corner_radius_bottom_right = 10
			style.border_width_bottom = 5 if selected_cards[id] == index else 0
			style.border_color = Color.WHITE
			button.add_theme_stylebox_override("normal", style)
			button.pressed.connect(_play_card.bind(id + 1, index))
			row.add_child(button)

func _cycle_card(id: int) -> void:
	if transition_pending or hands[id - 1].is_empty():
		return
	# Key repeat is throttled by input release.
	var key: Key = KEY_Q if id == 1 else KEY_SLASH
	if not Input.is_key_pressed(key):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_steal_time[id - 1] < 0.22:
		return
	last_steal_time[id - 1] = now
	selected_cards[id - 1] = (selected_cards[id - 1] + 1) % hands[id - 1].size()
	_refresh_hands()

func _play_selected(id: int) -> void:
	if transition_pending or hands[id - 1].is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_steal_time[id - 1] < 0.45:
		return
	last_steal_time[id - 1] = now
	_play_card(id, selected_cards[id - 1])

func _play_card(id: int, index: int) -> void:
	if not phase_two or transition_pending or game_ended or index >= hands[id - 1].size():
		return
	var card: String = hands[id - 1][index]
	hands[id - 1].remove_at(index)
	selected_cards[id - 1] = 0
	_refresh_hands()
	var target: int = 3 - id
	match card:
		"+2":
			status_label.text = "P%d +2: two tiles near P%d!" % [id, target]
			_collapse_near_opponent(target, 2)
		"+4":
			status_label.text = "P%d +4: four tiles near P%d!" % [id, target]
			_collapse_near_opponent(target, 4)
		"WILD":
			status_label.text = "P%d WILD: one tile near P%d!" % [id, target]
			_collapse_near_opponent(target, 1)
		"SKIP":
			shield_active[id - 1] = true
			status_label.text = "P%d SKIP: protected from the next attack!" % id
		"REVERSE":
			shield_active[id - 1] = true
			status_label.text = "P%d REVERSE: next attack blocked!" % id
		"SHIELD":
			shield_active[id - 1] = true
			status_label.text = "P%d SHIELD activated!" % id
	# Defer the final-hand check so attack routines can register first.
	_check_sudden_death.call_deferred()

func _collapse_near_opponent(target_id: int, count: int) -> void:
	if shield_active[target_id - 1]:
		shield_active[target_id - 1] = false
		status_label.text = "P%d blocked the attack!" % target_id
		return
	var target: CharacterBody3D = player if target_id == 1 else player_two
	# Track the entire attack to prevent sudden death from starting mid-attack.
	pending_attacks += 1
	for i in range(count):
		if game_ended or not target.alive:
			break
		var tile := _closest_available_tile(target.global_position)
		if tile.is_empty():
			break
		pending_tiles.append(tile)
		await arena.warn_block(tile)
		pending_tiles.erase(tile)
		if not game_ended:
			arena.collapse_block(tile)
	pending_attacks -= 1
	_check_sudden_death()

# Begin sudden death once neither player can play more cards.
func _check_sudden_death() -> void:
	if not phase_two or transition_pending or game_ended or sudden_death_active:
		return
	if not hands[0].is_empty() or not hands[1].is_empty() or pending_attacks > 0:
		return
	sudden_death_active = true
	_start_sudden_death()


# Collapse one remaining tile at a time until a player falls.
func _start_sudden_death() -> void:
	phase_label.text = "SUDDEN DEATH!"
	status_label.text = "Both hands empty! F (P1) / K (P2) to PUSH nearby rivals!"
	panel.visible = false
	await get_tree().create_timer(sudden_death_warning_seconds).timeout
	while sudden_death_active and not game_ended:
		if not player.alive or not player_two.alive:
			break
		var tile: String = arena.get_random_block()
		if tile.is_empty():
			_end_game("DRAW - NO TILES REMAIN")
			return
		# Reuse the existing red warning animation before each collapse.
		await arena.warn_block(tile)
		if game_ended:
			return
		arena.collapse_block(tile)
		await get_tree().create_timer(sudden_death_interval).timeout


func _closest_available_tile(location: Vector3) -> String:
	var best := ""
	var best_distance := INF
	for block in arena.get_children():
		if block is StaticBody3D and not block.is_queued_for_deletion() and not pending_tiles.has(block.name):
			var distance: float = block.global_position.distance_squared_to(location)
			if distance < best_distance:
				best_distance = distance
				best = block.name
	return best

# In collection, falling costs two cards but does not eliminate a player.
func on_player_died(id: int) -> void:
	if game_ended:
		return
	if not phase_two:
		_respawn_collection_player(id)
		return
	if not player.alive and not player_two.alive:
		_end_game("DRAW - BOTH PLAYERS FELL")
	else:
		_end_game("PLAYER %d WINS!" % (3 - id))

func _respawn_collection_player(id: int) -> void:
	var participant: CharacterBody3D = player if id == 1 else player_two
	var opponent: CharacterBody3D = player_two if id == 1 else player
	var lost: int = participant.lose_cards(2)
	status_label.text = "P%d fell! Lost %d cards. Respawning..." % [id, lost]

	# Select an existing tile, away from the opponent and pending collapses.
	var spawn_tile: StaticBody3D = null
	var best_distance := -1.0
	for block in arena.get_children():
		if not block is StaticBody3D:
			continue
		if block.is_queued_for_deletion() or pending_tiles.has(block.name):
			continue
		var distance: float = block.global_position.distance_squared_to(opponent.global_position)
		if distance > best_distance:
			best_distance = distance
			spawn_tile = block

	if spawn_tile == null:
		_end_game("NO SAFE PLATFORM REMAINS")
		return

	# Mark alive immediately so the phase transition does not end the match.
	participant.alive = true
	participant.velocity = Vector3.ZERO
	participant.push_velocity = Vector3.ZERO
	participant.speed_modifier = 1.0
	participant.global_position = spawn_tile.global_position + Vector3(0, 1.6, 0)
	participant.visible = false
	participant.set_physics_process(false)
	await get_tree().create_timer(1.0).timeout
	if not is_instance_valid(participant) or game_ended:
		return
	participant.visible = true
	participant.set_physics_process(true)
	status_label.text = "P%d respawned! Keep collecting!" % id if not phase_two else "UNO BATTLE - KEEP MOVING!"

func _end_game(message: String) -> void:
	game_ended = true
	sudden_death_active = false
	timer.stop_countdown()
	$CollectionObstacles.stop_hazards()
	panel.visible = false
	phase_label.text = message
	status_label.text = "Press Restart to play again."
	$"Game UI/RestartButton".show()
	player.set_physics_process(false)
	player_two.set_physics_process(false)

# Hide and disable every remaining pickup, including the four placed in the editor.
func _clear_collection_pickups() -> void:
	if pickups_cleared:
		return
	pickups_cleared = true
	for child in get_children():
		if child is Area3D and child.has_method("configure_card"):
			child.set_deferred("monitoring", false)
			child.hide()
			child.queue_free()
