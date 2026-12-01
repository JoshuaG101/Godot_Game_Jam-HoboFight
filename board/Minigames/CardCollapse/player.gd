extends CharacterBody3D

# Local multiplayer movement and collection.
@export var player_id: int = 1
@export var speed: float = 5.0
@export var jump_velocity: float = 7.5
@export_range(0.0, 1.5, 0.05) var air_control: float = 1.0
var gravity: float = 9.8
var card_count: int = 0
var collected_types: Array[String] = []
var collection_phase_finished: bool = false
var alive: bool = true
var speed_modifier: float = 1.0
var jump_was_pressed: bool = false

# Horizontal knockback fades out so players can recover after a push.
var push_velocity: Vector3 = Vector3.ZERO
@export var push_friction: float = 9.0

@onready var arena_blocks = get_parent().get_node("ArenaBlocks")
@onready var game_timer = get_parent().get_node("Game UI/TimerLabel")

func _physics_process(delta: float) -> void:
	if not alive:
		return
	# Gravity continues in the air, but horizontal steering stays available.
	var grounded: bool = is_on_floor()
	if not grounded:
		velocity.y -= gravity * delta
	var jump_pressed: bool = Input.is_key_pressed(KEY_SPACE) if player_id == 1 else (Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER))
	# Jump only on a fresh press, preventing automatic repeated jumps.
	if grounded and jump_pressed and not jump_was_pressed:
		velocity.y = jump_velocity
	jump_was_pressed = jump_pressed
	var direction := Vector3.ZERO
	if player_id == 1:
		if Input.is_key_pressed(KEY_W): direction.z -= 1
		if Input.is_key_pressed(KEY_S): direction.z += 1
		if Input.is_key_pressed(KEY_A): direction.x -= 1
		if Input.is_key_pressed(KEY_D): direction.x += 1
	else:
		if Input.is_key_pressed(KEY_UP): direction.z -= 1
		if Input.is_key_pressed(KEY_DOWN): direction.z += 1
		if Input.is_key_pressed(KEY_LEFT): direction.x -= 1
		if Input.is_key_pressed(KEY_RIGHT): direction.x += 1
	direction = direction.normalized()
	# Apply directional input while airborne as well as on the ground.
	var steering: float = 1.0 if grounded else air_control
	velocity.x = direction.x * speed * speed_modifier * steering + push_velocity.x
	velocity.z = direction.z * speed * speed_modifier * steering + push_velocity.z
	push_velocity = push_velocity.move_toward(Vector3.ZERO, push_friction * delta)
	move_and_slide()
	if global_position.y < -5.0:
		alive = false
		set_physics_process(false)
		get_parent().on_player_died(player_id)

# Apply a short horizontal shove without disabling movement controls.
func receive_push(direction: Vector3, strength: float) -> void:
	if not alive:
		return
	push_velocity = direction.normalized() * strength

func collect_card(card_type: String = "") -> void:
	if collection_phase_finished or not alive:
		return
	card_count += 1
	collected_types.append(card_type)
	get_parent().on_card_collected(player_id)

func lose_cards(amount: int) -> int:
	var lost: int = mini(card_count, amount)
	card_count -= lost
	for i in range(lost):
		if not collected_types.is_empty():
			collected_types.pop_back()
	get_parent().update_scoreboard()
	return lost
