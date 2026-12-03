extends Node3D
class_name OfficePropSpawner

## Attach this script to the InteractiveProps Node3D in arena_office.tscn.
## It finds the imported office mesh objects named TableTop*, chair*, and window*,
## then creates one PushableProp RigidBody3D for each one.
## Existing PushableProp children (such as the manually configured TestTable) are
## detected and skipped, so the source mesh is not duplicated.

@export var office_environment_path: NodePath = NodePath("../OfficeGeometry/OfficeArena2_0_optimized")
@export var spawn_on_ready: bool = true

@export_group("Object Types")
@export var spawn_tables: bool = true
@export var spawn_chairs: bool = true
@export var spawn_windows: bool = true

@export_group("Table Physics")
@export_range(0.1, 100.0, 0.1) var table_mass: float = 10.0
@export_range(0.0, 100.0, 0.5) var table_slide_deceleration: float = 28.0
@export_range(0.0, 100.0, 0.5) var table_impact_knockback: float = 34.0

@export_group("Chair Physics")
@export_range(0.1, 100.0, 0.1) var chair_mass: float = 3.0
@export_range(0.0, 100.0, 0.5) var chair_slide_deceleration: float = 22.0
@export_range(0.0, 100.0, 0.5) var chair_impact_knockback: float = 26.0
@export var chairs_can_tip: bool = true

@export_group("Window Physics")
@export_range(0.1, 100.0, 0.1) var window_mass: float = 6.0
@export_range(0.0, 100.0, 0.5) var window_slide_deceleration: float = 30.0
@export_range(0.0, 100.0, 0.5) var window_impact_knockback: float = 32.0

@export_group("Soft Aim Assist")
## Shared aim-assist tuning for every automatically generated prop.
@export_range(0.0, 1.0, 0.05) var aim_assist_strength: float = 0.30
@export_range(1.0, 30.0, 0.5) var aim_assist_range: float = 14.0
@export_range(0.0, 89.0, 1.0) var aim_assist_cone_degrees: float = 55.0

@export_group("Prop-to-Prop Impact")
@export_range(0.0, 1.5, 0.05) var prop_transfer_efficiency: float = 0.55
@export_range(0.1, 30.0, 0.1) var min_prop_impact_speed: float = 2.5
@export_range(0.0, 2.0, 0.05) var prop_impact_cooldown: float = 0.25

@export_group("Player-to-Prop Impact")
@export_range(0.0, 1.5, 0.05) var player_bump_transfer: float = 0.55
@export_range(0.0, 20.0, 0.25) var min_player_bump_knockback: float = 4.0
@export_range(0.1, 40.0, 0.1) var min_player_bump_speed: float = 5.0
@export_range(1.0, 40.0, 0.5) var max_player_bump_speed: float = 18.0
@export_range(0.0, 2.0, 0.05) var player_bump_cooldown: float = 0.35


func _ready() -> void:
	if spawn_on_ready:
		# Defer until the existing TestTable child has completed _ready(). This lets
		# us detect its source mesh and avoid creating a duplicate prop for it.
		call_deferred("_spawn_missing_props")


func _spawn_missing_props() -> void:
	# Existing manually-created props (for example TestTable) were added to the
	# scene before the spawner. Update their launch tuning too, so their saved
	# Inspector values cannot accidentally retain the older aim/spin settings.
	_apply_existing_prop_aim_and_spin_profiles()

	var office_root := get_node_or_null(office_environment_path)
	if office_root == null:
		push_error(
			"OfficePropSpawner: Could not find office environment at '%s'. " % office_environment_path
			+ "Check the Office Environment Path property on InteractiveProps."
		)
		return

	var source_meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(office_root, source_meshes)

	var handled_sources := _get_already_managed_source_ids()
	var created_tables := 0
	var created_chairs := 0
	var created_windows := 0
	var skipped_existing := 0

	for source in source_meshes:
		if source.mesh == null:
			continue

		var kind := _get_prop_kind(source.name)
		if kind == &"":
			continue

		if not _is_kind_enabled(kind):
			continue

		if handled_sources.has(source.get_instance_id()):
			skipped_existing += 1
			continue

		var prop := PushableProp.new()
		prop.name = "Prop_" + String(source.name).replace(".", "_")

		# get_path_to() is from InteractiveProps to the source. The extra ../
		# makes the path relative to the new prop, which will be a child of this node.
		var path_from_spawner: NodePath = get_path_to(source)
		prop.source_mesh_path = NodePath("../" + str(path_from_spawner))

		_apply_physics_profile(prop, kind)
		add_child(prop)

		handled_sources[source.get_instance_id()] = true

		match kind:
			&"table":
				created_tables += 1
			&"chair":
				created_chairs += 1
			&"window":
				created_windows += 1

	push_warning(
		"OfficePropSpawner: created %d tables, %d chairs, and %d windows; skipped %d already-managed source(s)."
		% [created_tables, created_chairs, created_windows, skipped_existing]
	)


func _collect_mesh_instances(node: Node, results: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			results.append(mesh_instance)

	for child in node.get_children():
		_collect_mesh_instances(child, results)


func _get_prop_kind(node_name: StringName) -> StringName:
	var lower_name := String(node_name).to_lower()
	if lower_name.begins_with("tabletop"):
		return &"table"
	if lower_name.begins_with("chair"):
		return &"chair"
	if lower_name.begins_with("window"):
		return &"window"
	return &""


func _is_kind_enabled(kind: StringName) -> bool:
	match kind:
		&"table":
			return spawn_tables
		&"chair":
			return spawn_chairs
		&"window":
			return spawn_windows
	return false


func _get_already_managed_source_ids() -> Dictionary:
	var handled: Dictionary = {}
	for child in get_children():
		var existing_prop := child as PushableProp
		if existing_prop == null or existing_prop.source_mesh_path.is_empty():
			continue

		var existing_source := existing_prop.get_node_or_null(existing_prop.source_mesh_path)
		if existing_source != null:
			handled[existing_source.get_instance_id()] = true
	return handled


func _apply_physics_profile(prop: PushableProp, kind: StringName) -> void:
	# All object profiles inherit the launch, impact, sound, and settling behaviour
	# from PushableProp. These settings mainly distinguish how each prop feels.
	prop.start_frozen = true
	prop.prop_linear_damp = 0.1
	prop.prop_friction = 0.1
	prop.sword_strength_to_speed = 1.3
	prop.player_hit_cooldown = 0.45
	prop.attacker_immunity_time = 1.5
	prop.min_player_impact_speed = 3.5

	prop.prop_transfer_efficiency = prop_transfer_efficiency
	prop.min_prop_impact_speed = min_prop_impact_speed
	prop.prop_impact_cooldown = prop_impact_cooldown
	prop.player_bump_transfer = player_bump_transfer
	prop.min_player_bump_knockback = min_player_bump_knockback
	prop.min_player_bump_speed = min_player_bump_speed
	prop.max_player_bump_speed = max_player_bump_speed
	prop.player_bump_cooldown = player_bump_cooldown

	match kind:
		&"table":
			prop.prop_mass = table_mass
			prop.prop_angular_damp = 2.5
			prop.slide_deceleration = table_slide_deceleration
			prop.lock_tipping = true
			prop.impact_knockback_full = table_impact_knockback
			prop.impact_knockback_slow = table_impact_knockback * 0.5

		&"chair":
			prop.prop_mass = chair_mass
			prop.prop_angular_damp = 1.5
			prop.slide_deceleration = chair_slide_deceleration
			prop.lock_tipping = not chairs_can_tip
			prop.impact_knockback_full = chair_impact_knockback
			prop.impact_knockback_slow = chair_impact_knockback * 0.5

		&"window":
			prop.prop_mass = window_mass
			prop.prop_angular_damp = 3.0
			prop.slide_deceleration = window_slide_deceleration
			prop.lock_tipping = true
			prop.impact_knockback_full = window_impact_knockback
			prop.impact_knockback_slow = window_impact_knockback * 0.5

	# Apply the same aiming and spin profile to newly-created props and to any
	# existing PushableProp children handled by the spawner.
	_apply_aim_and_spin_profile(prop, kind)


func _apply_existing_prop_aim_and_spin_profiles() -> void:
	for child in get_children():
		var existing_prop := child as PushableProp
		if existing_prop == null or existing_prop.source_mesh_path.is_empty():
			continue

		var source := existing_prop.get_node_or_null(existing_prop.source_mesh_path) as MeshInstance3D
		if source == null:
			continue

		var kind := _get_prop_kind(source.name)
		if kind != &"":
			_apply_aim_and_spin_profile(existing_prop, kind)


func _apply_aim_and_spin_profile(prop: PushableProp, kind: StringName) -> void:
	# Reduced blade-direction influence plus the same subtle player assist for all props.
	prop.aim_blend = 0.25
	prop.aim_assist_strength = aim_assist_strength
	prop.aim_assist_range = aim_assist_range
	prop.aim_assist_cone_degrees = aim_assist_cone_degrees

	# Spin remains as a small visual flourish, but no longer curves trajectories.
	prop.spin_curve = 0.0
	match kind:
		&"table":
			prop.spin_per_meter = 2.0
			prop.max_spin = 3.0
		&"chair":
			prop.spin_per_meter = 3.0
			prop.max_spin = 4.0
		&"window":
			prop.spin_per_meter = 1.5
			prop.max_spin = 2.5
