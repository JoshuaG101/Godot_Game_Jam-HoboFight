extends Node3D

# Scatters trees, bushes and grass over an arena floor.
#
# Add this as a Node3D child named "Decor" of an arena scene, at position (0, 0, 0).
# - Trees get a trunk collider, and are kept away from the track and the spawn points.
# - Bushes and grass have NO collision. They lean away from players who walk through them.
#
# It assumes the track (if the arena has one) is a MeshInstance3D named "Track" that
# runs along the X axis, like in arena_train.tscn.

# Which models to use. These are file names inside models_folder (without ".gltf").
# To use more of the pack (flowers, clover, mushrooms...), add their names here.
const TREE_NAMES: Array[String] = ["Pine_1", "Pine_2", "Pine_3", "Pine_4", "Pine_5"]
const BUSH_NAMES: Array[String] = ["Bush_Common", "Bush_Common_Flowers"]
const GRASS_NAMES: Array[String] = [
	"Grass_Common_Short", "Grass_Common_Tall", "Grass_Wispy_Short", "Grass_Wispy_Tall",
]

const TRUNK_RADIUS := 0.45   # trunk radius at scale 1.0 (measured from the tree models)
const TRUNK_HEIGHT := 3.0    # how tall the trunk collider is
const CELL_SIZE := 2.0       # grid cell for the lean lookup (bigger than any reach below)

@export_dir var models_folder: String = "res://Minigames/Sword_Fight/Assets/glTF"
@export var arena_size: Vector2 = Vector2(40.0, 30.0)   # floor width (x) and depth (z)
@export var floor_y: float = 0.0                        # height of the top of the floor
@export var random_seed: int = 0                        # 0 = a different layout every match

@export_group("Lighting")
# false = leaves, bark and grass ignore shadows, so no dark blotches from the leaf cards
# shading each other or from tree shadows landing on the grass. (Trees still cast shadows
# onto the floor and players.)
@export var foliage_receive_shadows: bool = false
# true = "wrap" lighting, so the side of a leaf facing away from the sun isn't near-black.
@export var foliage_soft_lighting: bool = true
# Lifts dark areas inside tree crowns and bushes (0 = off). Try 0.2 to 0.5.
@export_range(0.0, 1.0, 0.05) var foliage_brightness_lift: float = 0.0

@export_group("Trees")
@export var tree_count: int = 14
@export var tree_scale_range: Vector2 = Vector2(0.45, 0.6)   # the models are ~7-9 m tall at 1.0
@export var tree_edge_margin: float = 2.0       # keep trunks this far from the arena edge
@export var tree_track_clearance: float = 2.5   # keep trunks this far from the track's edge
@export var tree_spawn_clearance: float = 3.5   # keep trunks this far from spawn points
@export var tree_min_spacing: float = 4.5       # minimum distance between trunks

@export_group("Bushes")
@export var bush_count: int = 14
@export var bush_scale_range: Vector2 = Vector2(0.5, 0.8)
@export var bush_track_gap: float = 0.8         # bushes may sit this close to the track edge
@export var bush_reach: float = 1.5             # how close a player must be to push a bush
@export var bush_max_lean_degrees: float = 10.0

@export_group("Grass")
@export var grass_count: int = 500
@export var grass_scale_range: Vector2 = Vector2(0.3, 0.55)
@export var grass_track_gap: float = 0.3        # grass may grow this close to the track edge
@export var grass_reach: float = 1.0
@export var grass_max_lean_degrees: float = 30.0

# Track and spawn info, read from the arena this node belongs to
var has_track: bool = false
var track_z: float = 0.0
var track_half_width: float = 0.0
var spawn_points: Array[Vector2] = []

# Placed trees (x, z positions and trunk radii)
var tree_positions: Array[Vector2] = []
var tree_radii: Array[float] = []

# Everything that can lean (bushes and grass), stored in parallel lists
var _sway_pivots: Array[Node3D] = []
var _sway_pos: PackedVector2Array = PackedVector2Array()
var _sway_reach: PackedFloat32Array = PackedFloat32Array()
var _sway_max_lean: PackedFloat32Array = PackedFloat32Array()
var _sway_lean: PackedVector2Array = PackedVector2Array()
var _sway_grid: Dictionary = {}   # grid cell -> list of plant indices
var _leaning: Dictionary = {}     # indices of plants that are currently tilted
var _material_cache: Dictionary = {}   # original material -> adjusted copy (see _adjusted_material)


# HOST DECIDES (online: the host would pick random_seed and send it to every machine)
func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	if random_seed == 0:
		rng.randomize()
	else:
		rng.seed = random_seed

	_read_arena_layout()
	_place_trees(rng)
	_place_bushes(rng)
	_place_grass(rng)
	_build_sway_grid()


# Finds the track and the spawn points so decorations can stay away from them.
func _read_arena_layout() -> void:
	var arena := get_parent()

	var track := arena.get_node_or_null("Track") as MeshInstance3D
	if track != null and track.mesh != null:
		has_track = true
		track_z = track.position.z
		track_half_width = track.mesh.get_aabb().size.z * 0.5 * track.scale.z

	var spawns := arena.get_node_or_null("SpawnPoints")
	if spawns != null:
		for spawn in spawns.get_children():
			if spawn is Node3D:
				var local: Vector3 = to_local(spawn.global_position)
				spawn_points.append(Vector2(local.x, local.z))


# Loads the named models from models_folder (skips any that are missing).
func _load_scenes(model_names: Array[String]) -> Array[PackedScene]:
	var scenes: Array[PackedScene] = []
	for model_name in model_names:
		var path := models_folder.path_join(model_name + ".gltf")
		if ResourceLoader.exists(path):
			scenes.append(load(path) as PackedScene)
		else:
			push_warning("ArenaDecor: model not found: " + path)
	return scenes


# A random (x, z) point on the floor, at least `margin` meters from the edges.
func _random_point(rng: RandomNumberGenerator, margin: float) -> Vector2:
	var half := arena_size * 0.5 - Vector2(margin, margin)
	return Vector2(rng.randf_range(-half.x, half.x), rng.randf_range(-half.y, half.y))


# True if this z is on the track, or within `gap` meters of its edge.
func _near_track(z: float, gap: float) -> bool:
	return has_track and absf(z - track_z) < track_half_width + gap


func _near_any(point: Vector2, others: Array[Vector2], distance: float) -> bool:
	for other in others:
		if point.distance_to(other) < distance:
			return true
	return false


# True if the point is inside a trunk, or within `extra` meters of one.
func _near_tree(point: Vector2, extra: float) -> bool:
	for i in tree_positions.size():
		if point.distance_to(tree_positions[i]) < tree_radii[i] + extra:
			return true
	return false


# Gives every mesh of the model its own adjusted copy of its materials (see the Lighting exports).
# The original materials come from the imported .gltf files and may be shared with other
# minigames, so they are never changed: each copy is an override on this model only.
func _apply_lighting_options(model: Node3D) -> void:
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var original := mesh_instance.mesh.surface_get_material(surface) as BaseMaterial3D
			if original != null:
				mesh_instance.set_surface_override_material(surface, _adjusted_material(original))


# One adjusted copy per original material, shared by every plant that uses it.
func _adjusted_material(original: BaseMaterial3D) -> BaseMaterial3D:
	if _material_cache.has(original):
		return _material_cache[original]

	var material := original.duplicate() as BaseMaterial3D
	if not foliage_receive_shadows:
		material.disable_receive_shadows = true
	if foliage_soft_lighting:
		material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP

	# Leaves only: add a little self-lighting (the leaf's own color) so dark areas
	# are lifted without making everything flat
	if foliage_brightness_lift > 0.0 and original.resource_name.begins_with("Leaves") \
			and original.albedo_texture != null:
		material.emission_enabled = true
		material.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		material.emission_texture = original.albedo_texture
		material.emission = Color.WHITE
		material.emission_energy_multiplier = foliage_brightness_lift

	_material_cache[original] = material
	return material


func _place_trees(rng: RandomNumberGenerator) -> void:
	var scenes := _load_scenes(TREE_NAMES)
	if scenes.is_empty():
		return

	for _i in tree_count:
		# Try a few random spots; give up on this tree if none of them work
		for _attempt in 40:
			var point := _random_point(rng, tree_edge_margin)
			if _near_track(point.y, tree_track_clearance):
				continue
			if _near_any(point, spawn_points, tree_spawn_clearance):
				continue
			if _near_any(point, tree_positions, tree_min_spacing):
				continue
			_spawn_tree(scenes[rng.randi() % scenes.size()], point, rng)
			break


func _spawn_tree(scene: PackedScene, point: Vector2, rng: RandomNumberGenerator) -> void:
	var tree_scale := rng.randf_range(tree_scale_range.x, tree_scale_range.y)
	var radius := TRUNK_RADIUS * tree_scale

	# A StaticBody3D is something solid that doesn't move. Players collide with it.
	var body := StaticBody3D.new()
	body.add_to_group("obstacles")   # lets players bounce off it and spears stop on it
	body.position = Vector3(point.x, floor_y, point.y)
	add_child(body)

	var model := scene.instantiate() as Node3D
	model.scale = Vector3.ONE * tree_scale
	model.rotation.y = rng.randf() * TAU
	body.add_child(model)
	_apply_lighting_options(model)

	# The trunk collider: an upright cylinder standing on the floor
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = TRUNK_HEIGHT
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = TRUNK_HEIGHT * 0.5
	body.add_child(collision)

	tree_positions.append(point)
	tree_radii.append(radius)


func _place_bushes(rng: RandomNumberGenerator) -> void:
	var scenes := _load_scenes(BUSH_NAMES)
	if scenes.is_empty():
		return

	for _i in bush_count:
		for _attempt in 30:
			var point := _random_point(rng, 1.0)
			if _near_track(point.y, bush_track_gap):
				continue
			if _near_tree(point, 1.4):
				continue
			if _near_any(point, spawn_points, 1.5):
				continue
			var scene := scenes[rng.randi() % scenes.size()]
			_spawn_plant(scene, point, rng, bush_scale_range, bush_reach, bush_max_lean_degrees, true)
			break


func _place_grass(rng: RandomNumberGenerator) -> void:
	var scenes := _load_scenes(GRASS_NAMES)
	if scenes.is_empty():
		return

	for _i in grass_count:
		for _attempt in 10:
			var point := _random_point(rng, 0.3)
			if _near_track(point.y, grass_track_gap):
				continue
			if _near_tree(point, 0.2):
				continue
			var scene := scenes[rng.randi() % scenes.size()]
			_spawn_plant(scene, point, rng, grass_scale_range, grass_reach, grass_max_lean_degrees, false)
			break


# Places one bush or tuft of grass. No collision, but it can lean (see _process).
func _spawn_plant(scene: PackedScene, point: Vector2, rng: RandomNumberGenerator,
		scale_range: Vector2, reach: float, max_lean_degrees: float, casts_shadow: bool) -> void:
	# The pivot sits at the plant's base, so tilting it bends the plant from the ground up
	var pivot := Node3D.new()
	pivot.position = Vector3(point.x, floor_y, point.y)
	add_child(pivot)

	var model := scene.instantiate() as Node3D
	model.scale = Vector3.ONE * rng.randf_range(scale_range.x, scale_range.y)
	model.rotation.y = rng.randf() * TAU
	pivot.add_child(model)
	_apply_lighting_options(model)

	# Hundreds of grass shadows cost a lot and are barely visible
	if not casts_shadow:
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_sway_pivots.append(pivot)
	_sway_pos.append(point)
	_sway_reach.append(reach)
	_sway_max_lean.append(deg_to_rad(max_lean_degrees))
	_sway_lean.append(Vector2.ZERO)


func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE))


# Sorts the plants into grid cells, so each frame only nearby plants get checked.
func _build_sway_grid() -> void:
	for i in _sway_pos.size():
		var cell := _cell_of(_sway_pos[i])
		if not _sway_grid.has(cell):
			_sway_grid[cell] = []
		_sway_grid[cell].append(i)


# LOCAL ONLY: purely cosmetic (online: every machine runs its own copy)
func _process(delta: float) -> void:
	if _sway_pivots.is_empty():
		return

	# 1. Find the plants that a player is touching, and how far each one should lean
	var pushed: Dictionary = {}
	for player in get_tree().get_nodes_in_group("players"):
		if player.is_defeated or player.global_position.y < floor_y - 0.5:
			continue
		var player_pos := Vector2(player.global_position.x, player.global_position.z)
		var cell := _cell_of(player_pos)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var plants = _sway_grid.get(Vector2i(cell.x + dx, cell.y + dz))
				if plants == null:
					continue
				for i in plants:
					var offset: Vector2 = _sway_pos[i] - player_pos
					var distance := offset.length()
					if distance >= _sway_reach[i]:
						continue
					# Closer player = bigger lean, always away from the player
					var strength := 1.0 - distance / _sway_reach[i]
					var direction := offset / distance if distance > 0.001 else Vector2.RIGHT
					var target: Vector2 = direction * strength * _sway_max_lean[i]
					# If two players are close, the stronger push wins
					if not pushed.has(i) or target.length() > pushed[i].length():
						pushed[i] = target
					_leaning[i] = true

	# 2. Ease every tilted plant toward its target (or back upright if nobody is near)
	for i in _leaning.keys():
		var target: Vector2 = pushed.get(i, Vector2.ZERO)
		var rate := 14.0 if target != Vector2.ZERO else 5.0   # snaps over, eases back
		var lean: Vector2 = _sway_lean[i].lerp(target, 1.0 - exp(-rate * delta))
		_sway_lean[i] = lean
		# rotation.x tips the top toward +Z, rotation.z tips it toward -X
		_sway_pivots[i].rotation = Vector3(lean.y, 0.0, -lean.x)

		if target == Vector2.ZERO and lean.length() < 0.002:
			_sway_pivots[i].rotation = Vector3.ZERO
			_sway_lean[i] = Vector2.ZERO
			_leaning.erase(i)
