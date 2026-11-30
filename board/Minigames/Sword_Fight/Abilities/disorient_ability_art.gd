class_name DisorientAbility
extends "res://Minigames/Sword_Fight/Abilities/ability.gd"

@export var radius: float = 8.0          # how close an opponent must be, in meters
@export var disorient_time: float = 3.0  # seconds their controls stay reversed

var affected_count: int = 0
var result_left: float = 0.0


func _init() -> void:
	cooldown = 18.0


func get_ability_name() -> String:
	return "Disorient"


func _physics_process(delta: float) -> void:
	super(delta)   # keeps the cooldown counting down
	result_left = maxf(result_left - delta, 0.0)


# Extra text the HUD shows next to the cooldown.
func get_status_text() -> String:
	if result_left > 0.0:
		if affected_count == 0:
			return "No targets"
		return "Disoriented %d" % affected_count
	return ""


# HOST DECIDES (online: the host applies the effect to every opponent in range)
func activate() -> void:
	affected_count = 0
	for other in get_tree().get_nodes_in_group("players"):
		if other == player or other.is_defeated:
			continue
		if other.global_position.distance_to(player.global_position) <= radius:
			other.apply_disorient(disorient_time)
			affected_count += 1

	result_left = 3.0
	_play_pulse()


# Cosmetic: a purple ring spreads out from the caster and fades away.
func _play_pulse() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.04

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.7, 0.2, 1.0, 0.5)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var pulse := MeshInstance3D.new()
	pulse.mesh = disc
	pulse.material_override = material
	pulse.scale = Vector3(0.1, 1.0, 0.1)

	# Add it next to the players (in Main), then move it under the caster
	player.get_parent().add_child(pulse)
	pulse.global_position = Vector3(player.global_position.x, 0.05, player.global_position.z)

	var tween := pulse.create_tween()
	tween.set_parallel(true)
	tween.tween_property(pulse, "scale", Vector3.ONE, 0.4)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.5)
	tween.chain().tween_callback(pulse.queue_free)
