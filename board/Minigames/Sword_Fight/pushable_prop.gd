extends RigidBody3D
class_name PushableProp

## Reuses one MeshInstance3D from the imported office GLB, preserving its
## world-space placement and non-uniform scale. The source mesh is hidden at
## runtime after its visual and convex collision shape are copied here.

@export var source_mesh_path: NodePath

@export_group("Prop Physics")
@export_range(0.1, 100.0, 0.1) var prop_mass: float = 10.0
@export_range(0.0, 10.0, 0.05) var prop_linear_damp: float = 0.1
@export_range(0.0, 10.0, 0.05) var prop_angular_damp: float = 2.5
## Floor friction. Low values let the prop skid; 1.0 makes it grind to a halt almost at once.
@export_range(0.0, 1.0, 0.01) var prop_friction: float = 0.1
## Constant braking while the prop slides, in m/s^2. Unlike damping, which leaves a long
## floaty glide, this makes the prop stop sharply, so it feels heavy. Slide distance is
## roughly speed^2 / (2 * deceleration).
@export_range(0.0, 100.0, 0.5) var slide_deceleration: float = 28.0
@export var lock_tipping: bool = true
@export var start_frozen: bool = true

@export_group("Sword Launch")
## Converts the sword's knockback strength into an initial object speed.
@export_range(0.01, 5.0, 0.01) var sword_strength_to_speed: float = 1.3
@export_range(0.1, 20.0, 0.1) var min_launch_speed: float = 10.0
@export_range(0.1, 60.0, 0.1) var max_launch_speed: float = 30.0
@export_subgroup("Aim and Spin")
## How much the launch follows the blade's direction instead of straight away from the
## attacker. 0 = always straight away, 1 = exactly where the blade points.
@export_range(0.0, 1.0, 0.05) var aim_blend: float = 0.25
## Spin gained per metre the strike lands off-centre (rad/s per metre). A dead-centre
## hit adds no spin. OfficePropSpawner applies a slightly different amount per prop type.
@export_range(0.0, 20.0, 0.1) var spin_per_meter: float = 2.0
@export_range(0.0, 20.0, 0.1) var max_spin: float = 3.0
## Spin-based trajectory curvature. Kept at zero for predictable, straight launches.
@export_range(-1.0, 1.0, 0.01) var spin_curve: float = 0.0
@export_subgroup("Soft Aim Assist")
## Slightly bends the launch toward the nearest eligible player. 0 disables assistance;
## 0.25 gives a subtle correction without making the prop home in on its target.
@export_range(0.0, 1.0, 0.05) var aim_assist_strength: float = 0.40
## Maximum distance at which a player can influence the launch direction.
@export_range(1.0, 30.0, 0.5) var aim_assist_range: float = 18.0
## Players outside this angle from the original launch direction are ignored.
@export_range(0.0, 89.0, 1.0) var aim_assist_cone_degrees: float = 55.0

@export_group("Prop-to-Prop Impact")
## Fraction of the mass-adjusted incoming speed transferred to a stationary prop.
## Higher values create more chain reactions; 0.55 is deliberately playful but controlled.
@export_range(0.0, 1.5, 0.05) var prop_transfer_efficiency: float = 0.55
@export_range(0.1, 30.0, 0.1) var min_prop_impact_speed: float = 2.5
@export_range(0.0, 2.0, 0.05) var prop_impact_cooldown: float = 0.25

@export_group("Player-to-Prop Impact")
## Fraction of a hit-driven player's incoming speed transferred to furniture.
@export_range(0.0, 1.5, 0.05) var player_bump_transfer: float = 0.55
## Knockback component directed into the prop required to move it. Normal walking does not qualify.
@export_range(0.0, 20.0, 0.25) var min_player_bump_knockback: float = 4.0
@export_range(0.1, 40.0, 0.1) var min_player_bump_speed: float = 5.0
@export_range(1.0, 40.0, 0.5) var max_player_bump_speed: float = 18.0
@export_range(0.0, 2.0, 0.05) var player_bump_cooldown: float = 0.35

@export_group("Player Impact")
@export_range(0.1, 20.0, 0.1) var min_player_impact_speed: float = 3.5
## Knockback while the prop is moving fast (most of its slide).
@export_range(0.0, 100.0, 0.5) var impact_knockback_full: float = 30.0
## Knockback when the prop has nearly stopped (just above min_player_impact_speed).
@export_range(0.0, 100.0, 0.5) var impact_knockback_slow: float = 16.0
## At or above this speed the prop hits with full knockback. Below it, knockback
## fades linearly down to the slow value, so only the end of the slide is weaker.
@export_range(0.1, 40.0, 0.1) var knockback_falloff_speed: float = 14.0
@export_range(0.0, 3.0, 0.05) var player_hit_cooldown: float = 0.45
## The player who launched the prop cannot be hit by it for this long, so they
## can chase it and keep shoving it without being knocked back themselves.
@export_range(0.0, 5.0, 0.1) var attacker_immunity_time: float = 1.5
## Only players the prop is travelling toward are hit. 1.0 = dead ahead only,
## 0.0 = anyone in front of its sides, negative values also allow players behind it.
@export_range(-1.0, 1.0, 0.05) var min_approach_dot: float = 0.1

@export_group("Settling")
## Once the prop has nearly stopped for this long, it freezes again so players
## cannot simply walk into it and push it around.
@export_range(0.0, 3.0, 0.05) var settle_duration: float = 0.8
@export_range(0.0, 2.0, 0.05) var settle_linear_speed: float = 0.35
@export_range(0.0, 3.0, 0.05) var settle_angular_speed: float = 0.55
@export_range(1.0, 60.0, 0.5) var max_prop_speed: float = 30.0

var _settle_timer: float = 0.0
var _last_player_hit_ms: Dictionary = {}
var _last_player_bump_ms: Dictionary = {}
var _last_prop_impact_ms_by_source: Dictionary = {}
var _last_motion_velocity: Vector3 = Vector3.ZERO
var _last_attacker: Node3D = null
var _attacker_immune_until_ms: int = 0


func _ready() -> void:
	if source_mesh_path.is_empty():
		push_error("PushableProp: Assign source_mesh_path to a MeshInstance3D in the office GLB.")
		set_physics_process(false)
		return

	var source := get_node_or_null(source_mesh_path) as MeshInstance3D
	if source == null:
		push_error("PushableProp: source_mesh_path did not resolve to a MeshInstance3D: %s" % source_mesh_path)
		set_physics_process(false)
		return

	if source.mesh == null:
		push_error("PushableProp: The source MeshInstance3D has no mesh resource.")
		set_physics_process(false)
		return

	_build_visual_and_collision(source)

	# Furniture is also an obstacle for the player's existing knockback-bounce logic.
	add_to_group("obstacles")
	add_to_group("pushable_props")

	mass = prop_mass
	linear_damp = prop_linear_damp
	angular_damp = prop_angular_damp
	can_sleep = true
	contact_monitor = true
	max_contacts_reported = 8
	# Stops a fast prop from tunnelling through thin walls or other props.
	continuous_cd = true

	if lock_tipping:
		axis_lock_angular_x = true
		axis_lock_angular_z = true

	var physics_material := PhysicsMaterial.new()
	physics_material.friction = prop_friction
	physics_material.bounce = 0.0
	physics_material_override = physics_material

	freeze = start_frozen
	if start_frozen:
		sleeping = true


func _build_visual_and_collision(source: MeshInstance3D) -> void:
	# Center the RigidBody on the mesh's actual geometry, not on the Blender
	# origin. This matters for the office table, whose mesh origin is near its top.
	var source_global: Transform3D = source.global_transform
	var mesh_center_local: Vector3 = source.mesh.get_aabb().get_center()
	var body_center_global: Vector3 = source_global * mesh_center_local
	var body_basis: Basis = source_global.basis.orthonormalized()

	global_transform = Transform3D(body_basis, body_center_global)
	var visual_local_transform: Transform3D = global_transform.affine_inverse() * source_global

	# Reuse the imported mesh resource and preserve its material overrides.
	var visual := MeshInstance3D.new()
	visual.name = "PropVisual"
	visual.mesh = source.mesh
	visual.material_override = source.material_override
	visual.cast_shadow = source.cast_shadow
	visual.transform = visual_local_transform

	for surface_index in range(source.mesh.get_surface_count()):
		var surface_material := source.get_surface_override_material(surface_index)
		if surface_material != null:
			visual.set_surface_override_material(surface_index, surface_material)

	add_child(visual)

	# A convex hull is appropriate for a moving RigidBody3D. It is a first-pass
	# collision shape; we can refine tables/chairs separately after testing.
	var convex_shape: Shape3D = source.mesh.create_convex_shape()
	if convex_shape == null:
		push_error("PushableProp: Could not generate a convex collision shape for %s." % source.name)
		visual.queue_free()
		return

	# Bake the mesh node's offset and non-uniform scale into the convex points.
	# That keeps the CollisionShape3D itself at unit scale, which is preferable
	# for physics bodies and preserves the mesh's actual dimensions.
	var collision_transform := visual_local_transform
	if convex_shape is ConvexPolygonShape3D:
		var original_convex := convex_shape as ConvexPolygonShape3D
		var baked_convex := ConvexPolygonShape3D.new()
		var baked_points := PackedVector3Array()
		for point in original_convex.points:
			baked_points.append(visual_local_transform * point)
		baked_convex.points = baked_points
		convex_shape = baked_convex
		collision_transform = Transform3D.IDENTITY

	var collision := CollisionShape3D.new()
	collision.name = "PropCollision"
	collision.shape = convex_shape
	collision.transform = collision_transform
	add_child(collision)

	# Keep the imported GLB itself intact. Only hide this source mesh at runtime;
	# the duplicate visual above is now attached to this RigidBody3D.
	source.visible = false


func _get_aim_assisted_direction(base_direction: Vector3, attacker: Node3D) -> Vector3:
	if aim_assist_strength <= 0.0 or aim_assist_range <= 0.0:
		return base_direction

	var best_direction := Vector3.ZERO
	var best_distance_squared := aim_assist_range * aim_assist_range
	var minimum_dot := cos(deg_to_rad(aim_assist_cone_degrees))

	for candidate in get_tree().get_nodes_in_group("players"):
		if not candidate is Node3D:
			continue

		var player := candidate as Node3D
		if player == attacker or player.get("is_defeated") == true:
			continue

		var to_player := player.global_position - global_position
		to_player.y = 0.0
		var distance_squared := to_player.length_squared()

		if distance_squared < 0.0001 or distance_squared >= best_distance_squared:
			continue

		var target_direction := to_player.normalized()
		if base_direction.dot(target_direction) < minimum_dot:
			continue

		best_distance_squared = distance_squared
		best_direction = target_direction

	if best_direction.length_squared() < 0.0001:
		return base_direction

	return base_direction.lerp(best_direction, aim_assist_strength).normalized()


## Called by sword.gd, which already checks for receive_hit() on hit objects.
## The launch follows the direction the blade is pointing, with a subtle correction
## toward a nearby opponent. Off-centre strikes also add spin to the prop.
func receive_hit(direction: Vector3, strength: float, attacker: Node3D) -> void:
	var away := Vector3(direction.x, 0.0, direction.z)

	if away.length_squared() < 0.0001 and is_instance_valid(attacker):
		away = global_position - attacker.global_position
		away.y = 0.0

	if away.length_squared() < 0.0001:
		return

	away = away.normalized()

	# Aim: blend between "straight away from the attacker" and "where the blade points".
	var launch_direction: Vector3 = away
	var sword: Node3D = null
	if is_instance_valid(attacker):
		sword = attacker.get_node_or_null("Sword") as Node3D
	if sword != null:
		var blade_direction: Vector3 = -sword.global_transform.basis.z
		blade_direction.y = 0.0
		if blade_direction.length_squared() > 0.0001:
			var blended: Vector3 = away.lerp(blade_direction.normalized(), aim_blend)
			if blended.length_squared() > 0.0001:
				launch_direction = blended.normalized()

	# Add a small correction toward the nearest eligible opponent in front of the prop.
	launch_direction = _get_aim_assisted_direction(launch_direction, attacker)

	# The attacker is briefly immune, so walking into their own launched prop never hurts them.
	_last_attacker = attacker if is_instance_valid(attacker) else null
	_attacker_immune_until_ms = Time.get_ticks_msec() + int(attacker_immunity_time * 1000.0)

	freeze = false
	sleeping = false
	_settle_timer = 0.0

	var launch_speed := clampf(
		strength * sword_strength_to_speed,
		min_launch_speed,
		max_launch_speed
	)
	# Set velocities directly instead of applying impulses. A body that was just
	# unfrozen still has a stale inverse mass until the next physics step, so an
	# impulse applied in the same frame would be multiplied by zero and lost.
	linear_velocity = launch_direction * launch_speed

	# Spin from the lever arm: how far the line of the strike passes from the table's
	# centre (signed, so the two sides spin opposite ways). Dead-centre = no spin.
	var lever := 0.0
	if is_instance_valid(attacker):
		var to_table: Vector3 = global_position - attacker.global_position
		lever = to_table.x * launch_direction.z - to_table.z * launch_direction.x
	angular_velocity = Vector3.UP * clampf(lever * spin_per_meter, -max_spin, max_spin)

	if linear_velocity.length() > max_prop_speed:
		linear_velocity = linear_velocity.normalized() * max_prop_speed


## Called when this moving prop contacts another PushableProp.
## If the other prop is already moving, Godot's rigid-body solver handles the collision.
## If it is frozen, this explicitly wakes it and gives it a mass-adjusted share of the
## incoming movement so settled furniture can participate in chain reactions.
func receive_prop_impact(
	incoming_direction: Vector3,
	incoming_speed: float,
	source_mass: float,
	source_spin: float,
	source_prop: Node
) -> void:
	if not freeze:
		return
	if incoming_speed < min_prop_impact_speed:
		return
	if incoming_direction.length_squared() < 0.0001:
		return

	var now_ms := Time.get_ticks_msec()
	var source_id := source_prop.get_instance_id() if is_instance_valid(source_prop) else 0
	var previous_ms := int(_last_prop_impact_ms_by_source.get(source_id, -1000000))
	if now_ms - previous_ms < int(prop_impact_cooldown * 1000.0):
		return
	_last_prop_impact_ms_by_source[source_id] = now_ms

	var direction := incoming_direction.normalized()
	var safe_source_mass := maxf(source_mass, 0.1)
	var safe_target_mass := maxf(mass, 0.1)
	var mass_factor := (2.0 * safe_source_mass) / (safe_source_mass + safe_target_mass)
	var transferred_speed := incoming_speed * prop_transfer_efficiency * mass_factor
	transferred_speed = clampf(transferred_speed, 0.0, max_prop_speed)
	if transferred_speed < min_prop_impact_speed * 0.5:
		return

	freeze = false
	sleeping = false
	_settle_timer = 0.0
	linear_velocity = direction * transferred_speed
	angular_velocity.y = clampf(source_spin * 0.2, -max_spin, max_spin)
	_last_motion_velocity = linear_velocity


## Called by player.gd when hit-driven knockback carries a player into this prop.
## Ordinary walking is ignored; the knockback component must be strong enough.
func receive_player_bump(
	push_direction: Vector3,
	incoming_speed: float,
	knockback_speed: float,
	player: Node3D
) -> void:
	if not is_instance_valid(player) or player.get("is_defeated") == true:
		return
	if knockback_speed < min_player_bump_knockback:
		return
	if incoming_speed < min_player_bump_speed:
		return
	if push_direction.length_squared() < 0.0001:
		return

	var now_ms := Time.get_ticks_msec()
	var player_id := player.get_instance_id()
	var previous_ms := int(_last_player_bump_ms.get(player_id, -1000000))
	if now_ms - previous_ms < int(player_bump_cooldown * 1000.0):
		return
	_last_player_bump_ms[player_id] = now_ms

	var direction := push_direction.normalized()
	var transferred_speed := clampf(
		incoming_speed * player_bump_transfer,
		0.0,
		max_player_bump_speed
	)
	if transferred_speed <= 0.0:
		return

	if freeze:
		freeze = false
		sleeping = false
		_settle_timer = 0.0
		linear_velocity = direction * transferred_speed
	else:
		linear_velocity += direction * transferred_speed

	if linear_velocity.length() > max_prop_speed:
		linear_velocity = linear_velocity.normalized() * max_prop_speed
	_last_motion_velocity = Vector3(linear_velocity.x, 0.0, linear_velocity.z)


func _try_transfer_to_prop(body: Node, incoming_velocity: Vector3) -> void:
	if not body.is_in_group("pushable_props"):
		return
	if body == self or not body is PushableProp:
		return

	var other := body as PushableProp
	# Moving-to-moving collisions are already handled by Godot's physics solver.
	# We only need to wake stationary props that were frozen after settling.
	if not other.freeze:
		return

	var flat_incoming := Vector3(incoming_velocity.x, 0.0, incoming_velocity.z)
	var impact_speed := flat_incoming.length()
	if impact_speed < min_prop_impact_speed:
		return

	var to_other := other.global_position - global_position
	to_other.y = 0.0
	if to_other.length_squared() < 0.0001:
		to_other = flat_incoming.normalized()
	else:
		to_other = to_other.normalized()

	# Ignore side/back contacts where the stored travel direction was not moving
	# generally toward the other prop.
	if flat_incoming.normalized().dot(to_other) < 0.1:
		return

	other.receive_prop_impact(
		to_other,
		impact_speed,
		mass,
		angular_velocity.y,
		self
	)


## Polling touching bodies lets a player already touching the prop be hit as it starts moving.
func _try_hit_player(body: Node) -> void:
	if not body.is_in_group("players"):
		return
	if not body.has_method("receive_unblockable_hit"):
		return
	if body.get("is_defeated") == true:
		return

	var now_ms := Time.get_ticks_msec()
	if body == _last_attacker and now_ms < _attacker_immune_until_ms:
		return

	var horizontal_velocity := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var impact_speed := horizontal_velocity.length()
	if impact_speed < min_player_impact_speed:
		return

	var travel_direction := horizontal_velocity / impact_speed
	var to_player: Vector3 = body.global_position - global_position
	to_player.y = 0.0
	if to_player.length_squared() > 0.0001 and travel_direction.dot(to_player.normalized()) < min_approach_dot:
		return

	var player_id := body.get_instance_id()
	var previous_hit_ms := int(_last_player_hit_ms.get(player_id, -1000000))
	if now_ms - previous_hit_ms < int(player_hit_cooldown * 1000.0):
		return
	_last_player_hit_ms[player_id] = now_ms

	var falloff_range := maxf(knockback_falloff_speed - min_player_impact_speed, 0.01)
	var speed_t := clampf((impact_speed - min_player_impact_speed) / falloff_range, 0.0, 1.0)
	var impact_strength := lerpf(impact_knockback_slow, impact_knockback_full, speed_t)
	body.call("receive_unblockable_hit", travel_direction, impact_strength)
	_play_sfx(&"table_smash", -1.0)


func _physics_process(delta: float) -> void:
	if freeze:
		return

	# get_colliding_bodies() reports contacts from the latest physics step. The
	# velocity cached at the end of the previous tick preserves the approach speed
	# even if this prop has already slowed or bounced against a frozen prop.
	for body in get_colliding_bodies():
		_try_transfer_to_prop(body, _last_motion_velocity)
		_try_hit_player(body)

	# Spin bends the path: the heading turns the way the table is spinning.
	var flat_velocity := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if absf(angular_velocity.y) > 0.05 and flat_velocity.length_squared() > 0.0001:
		flat_velocity = Basis(Vector3.UP, angular_velocity.y * spin_curve * delta) * flat_velocity

	# Constant braking on the floor plane: a sharp stop instead of a long glide.
	var flat_speed := flat_velocity.length()
	if flat_speed > 0.0:
		var braked_speed := maxf(flat_speed - slide_deceleration * delta, 0.0)
		var braked := flat_velocity / flat_speed * braked_speed
		linear_velocity = Vector3(braked.x, linear_velocity.y, braked.z)

	if linear_velocity.length() <= settle_linear_speed and angular_velocity.length() <= settle_angular_speed:
		_settle_timer += delta
		if _settle_timer >= settle_duration:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			freeze = true
			sleeping = true
			_settle_timer = 0.0
			_last_motion_velocity = Vector3.ZERO
	else:
		_settle_timer = 0.0
		_last_motion_velocity = Vector3(linear_velocity.x, 0.0, linear_velocity.z)


func _play_sfx(sound_name: StringName, volume_db: float = 0.0) -> void:
	var audio_manager := get_tree().get_first_node_in_group("game_audio")
	if audio_manager != null and audio_manager.has_method("play_sfx"):
		audio_manager.play_sfx(sound_name, volume_db)
