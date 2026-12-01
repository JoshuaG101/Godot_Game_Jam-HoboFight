extends Node3D

# Collection-only hazards generated on existing arena tiles.
const HAZARD_TILES := [Vector2i(-2, -1), Vector2i(2, 1), Vector2i(-1, 2), Vector2i(1, -2), Vector2i(-2, 2), Vector2i(2, -2)]
const SLOW_DURATION := 2.0
const SLOW_MULTIPLIER := 0.45

@onready var player: CharacterBody3D = get_parent().get_node("Player")
@onready var arena: Node3D = get_parent().get_node("ArenaBlocks")
@onready var timer: Label = get_parent().get_node("Game UI/TimerLabel")

var active := true
var slow_remaining := 0.0
var base_speed := 5.0
var traps: Array[Area3D] = []

func _ready() -> void:
	base_speed = player.speed
	for coordinate in HAZARD_TILES:
		_create_trap(coordinate)
	timer.time_up.connect(stop_hazards)

func _physics_process(delta: float) -> void:
	if not active:
		return
	if slow_remaining > 0.0:
		slow_remaining -= delta
		if slow_remaining <= 0.0:
			player.speed = base_speed
	for trap in traps:
		if is_instance_valid(trap) and trap.visible:
			var block_name: String = trap.get_meta("block_name")
			if not arena.has_node(block_name):
				trap.monitoring = false
				trap.visible = false

func _create_trap(tile: Vector2i) -> void:
	# Arena tiles are spaced two units apart, with the center at the origin.
	var block_name := _find_block_at(Vector3(tile.x * 2.0, 0.0, tile.y * 2.0))
	if block_name.is_empty():
		return
	var trap := Area3D.new()
	trap.name = "SlowTrap_%s_%s" % [tile.x, tile.y]
	trap.position = Vector3(tile.x * 2.0, 0.22, tile.y * 2.0)
	trap.collision_layer = 0
	trap.collision_mask = 1
	trap.set_meta("block_name", block_name)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.57
	cylinder.height = 0.65
	shape.shape = cylinder
	trap.add_child(shape)
	var visual := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.55
	disc.height = 0.055
	visual.mesh = disc
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.73, 0.27, 0.88, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color(0.42, 0.1, 0.65)
	material.emission_energy_multiplier = 0.5
	visual.material_override = material
	trap.add_child(visual)
	add_child(trap)
	trap.body_entered.connect(_on_trap_entered.bind(trap))
	traps.append(trap)

func _find_block_at(target: Vector3) -> String:
	var closest := ""
	var distance := 0.8
	for block in arena.get_children():
		if block is StaticBody3D:
			var d: float = Vector2(block.position.x - target.x, block.position.z - target.z).length()
			if d < distance:
				distance = d
				closest = block.name
	return closest

func _on_trap_entered(body: Node3D, trap: Area3D) -> void:
	if not active or body != player or not trap.visible:
		return
	player.speed = base_speed * SLOW_MULTIPLIER
	slow_remaining = SLOW_DURATION
	print("SLOW TRAP! Movement reduced for 2 seconds.")

func stop_hazards() -> void:
	active = false
	player.speed = base_speed
	for trap in traps:
		if is_instance_valid(trap):
			trap.monitoring = false
			trap.visible = false
	set_physics_process(false)
