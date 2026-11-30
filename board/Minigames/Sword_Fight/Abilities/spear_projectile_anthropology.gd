class_name SpearProjectile
extends Area3D

# Set by the ability that creates the spear (before it enters the scene)
var shooter: Node3D
var direction: Vector3 = Vector3.FORWARD
var speed: float = 25.0
var max_range: float = 14.0
var knockback_strength: float = 22.0

var distance_travelled: float = 0.0


func _ready() -> void:
	add_to_group("hazards")   # the match manager freezes hazards when the match ends

	# Hitbox and visible shaft: a long thin box (long side along Z, the forward axis)
	var size := Vector3(0.3, 0.3, 1.8)

	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)

	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.35, 0.15)
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.material_override = material
	add_child(mesh)

	body_entered.connect(_on_body_entered)


# HOST DECIDES (online: only the host moves the spear and applies hits)
func _physics_process(delta: float) -> void:
	var step := speed * delta
	global_position += direction * step
	distance_travelled += step
	if distance_travelled >= max_range:
		queue_free()


# HOST DECIDES (online: only the host applies hits)
func _on_body_entered(body: Node3D) -> void:
	# Trees and other solid obstacles stop the spear
	if body.is_in_group("obstacles"):
		queue_free()
		return

	# Ignore the thrower, the floor, and anything that can't be hit
	if body == shooter or not body.has_method("receive_hit"):
		return
	if body.is_defeated:
		return

	# Same entry point the sword uses, so a frontal deflect can block the spear
	body.receive_hit(direction, knockback_strength, shooter)
	queue_free()   # the spear is used up on its first hit
