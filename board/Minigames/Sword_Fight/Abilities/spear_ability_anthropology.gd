class_name SpearAbility
extends "res://Minigames/Sword_Fight/Abilities/ability.gd"

const SpearProjectile = preload("res://Minigames/Sword_Fight/Abilities/spear_projectile_anthropology.gd")

@export var spear_speed: float = 25.0       # meters per second
@export var spear_range: float = 14.0       # how far it flies before disappearing
@export var spear_knockback: float = 22.0   # a bit stronger than the sword (19)


func _init() -> void:
	cooldown = 12.0


func get_ability_name() -> String:
	return "Spear"


# Can't throw while deflecting (attacking is also blocked during a deflect).
func can_use() -> bool:
	return not player.deflect.is_active()


# HOST DECIDES (online: the host creates the spear)
func activate() -> void:
	var forward: Vector3 = -player.global_transform.basis.z
	var start: Vector3 = player.global_position + forward * 1.2

	var spear := SpearProjectile.new()
	spear.shooter = player
	spear.direction = forward
	spear.speed = spear_speed
	spear.max_range = spear_range
	spear.knockback_strength = spear_knockback

	# Add it next to the players (in Main), then place it and point it forward
	player.get_parent().add_child(spear)
	spear.global_position = start
	spear.look_at(start + forward, Vector3.UP)
