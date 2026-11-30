extends Node3D

# Builds the train's appearance from the Kenney Train Kit models.
# One train type is selected when this node enters the scene (once per minigame):
# - Diesel: locomotive + exactly two coal cars + locomotive.
# - Subway: subway cab + exactly two subway middle cars + subway cab.
# The selected type stays the same for every train pass during that match.
#
# Add this as a Node3D child named "Consist" of the Train node, at position (0, 0, 0).
# It also resizes the Train's hitbox to match the assembled train and makes sure the
# train parks far enough away to be completely off the arena.
#
# The models face +Z in their source files. They are rotated to run along the arena's X axis.
# Their actual mesh bounds are used to center each car, which corrects the slightly offset
# pivot/mesh center on train-electric-subway-a.glb.

@export_dir var models_folder: String = "res://Minigames/Sword_Fight/Assets/kenney_train-kit/Models/GLB format"
@export var model_scale: float = 2.6
@export_range(0.0, 1.0, 0.05) var diesel_chance: float = 0.5

@export_group("Diesel train")
@export var diesel_locomotive: String = "train-diesel-c"
@export var diesel_cars: Array[String] = ["train-carriage-coal"] # First entry is used twice.

@export_group("Subway train")
@export var subway_head: String = "train-electric-subway-a"
@export var subway_cars: Array[String] = ["train-electric-subway-b", "train-electric-subway-c"]

@export_group("Fitting it to the arena")
@export var arena_half_width: float = 20.0
@export var floor_y: float = 0.0
@export var hitbox_margin: float = 0.3
@export var hide_original_box: bool = true

const DIESEL_COAL_COUNT: int = 2
const SUBWAY_MIDDLE_COUNT: int = 2
const DEFAULT_COAL_MODEL: String = "train-carriage-coal"

var train: Train
var cars: Node3D
var _original_box: Node
var _scene_cache: Dictionary = {}  # model name -> PackedScene
var _bounds_cache: Dictionary = {} # model name -> AABB at scale 1
var selected_train_is_diesel: bool = false


func _ready() -> void:
	train = get_parent() as Train
	if train == null:
		push_error("TrainConsist must be a child of the Train node.")
		return

	# The models stand on their origin, but the Train node floats above the floor.
	cars = Node3D.new()
	cars.name = "Cars"
	cars.position.y = floor_y - train.position.y
	add_child(cars)

	_original_box = train.get_node_or_null("MeshInstance3D")

	# Select the consist once, at minigame/arena creation. It will NOT change on later
	# train passes. Reloading/restarting the minigame creates a new arena and rolls again.
	selected_train_is_diesel = randf() < diesel_chance

	# Park far enough out that even the longest possible train is completely off the floor.
	# This child _ready runs before the Train parent's _ready, so the Train can read this value.
	var parked_at := arena_half_width + _longest_train() * 0.5 + 2.0
	train.track_half_length = maxf(train.track_half_length, parked_at)

	_build_selected_train()


func _build_selected_train() -> void:
	# Remove any previously assembled cars (normally this runs only once per match).
	for old_car in cars.get_children():
		cars.remove_child(old_car)
		old_car.free()

	var end_name: String
	var names: Array[String] = []

	if selected_train_is_diesel:
		end_name = diesel_locomotive
		names.append(end_name)

		var coal_model := DEFAULT_COAL_MODEL
		if not diesel_cars.is_empty():
			coal_model = diesel_cars[0]
		for _i in range(DIESEL_COAL_COUNT):
			names.append(coal_model)
	else:
		end_name = subway_head
		names.append(end_name)

		# Always add exactly two middle cars. Fall back to the standard B/C models
		# if the exported list has accidentally been cleared in the Inspector.
		var middle_models: Array[String] = subway_cars
		if middle_models.is_empty():
			middle_models = ["train-electric-subway-b", "train-electric-subway-c"]
		for _i in range(SUBWAY_MIDDLE_COUNT):
			names.append(middle_models[randi() % middle_models.size()])

	names.append(end_name)

	var total_length := 0.0
	for car_name in names:
		total_length += _bounds_of(car_name).size.z * model_scale

	# Lay the cars end to end along X, centered on the Train node.
	var cursor := -total_length * 0.5
	var widest := 0.0
	var tallest := 0.0

	for i in names.size():
		var scene := _load_scene(names[i])
		if scene == null:
			continue

		var bounds := _bounds_of(names[i])
		var length := bounds.size.z * model_scale
		var car := scene.instantiate() as Node3D
		car.scale = Vector3.ONE * model_scale

		# Face the two locomotives/cabs outward: left end toward -X, right end toward +X.
		car.rotation.y = PI * 0.5 if i == names.size() - 1 else -PI * 0.5

		# Align the actual mesh-bounds center, not just the model origin. Some GLBs
		# (notably the subway cab) have a slightly off-center pivot. Rotating their
		# bounds center and subtracting it puts every car on the same centerline.
		var segment_center_x := cursor + length * 0.5
		var scaled_bounds_center := bounds.get_center() * model_scale
		var rotated_bounds_center := Basis(Vector3.UP, car.rotation.y) * scaled_bounds_center
		car.position = Vector3(
			segment_center_x - rotated_bounds_center.x,
			0.0,
			-rotated_bounds_center.z
		)

		cars.add_child(car)
		cursor += length

		widest = maxf(widest, bounds.size.x * model_scale)
		tallest = maxf(tallest, bounds.size.y * model_scale)

	if cars.get_child_count() == 0:
		return # Nothing loaded: keep the old red box so the train is still visible.

	_resize_hitbox(total_length, widest + hitbox_margin, tallest)

	if hide_original_box and _original_box != null:
		_original_box.queue_free()
		_original_box = null

	print("TrainConsist: selected ", "DIESEL (2 coal cars)" if selected_train_is_diesel else "SUBWAY")


# Makes the Train's hitbox the size of the assembled train, standing on the floor.
func _resize_hitbox(length: float, width: float, height: float) -> void:
	var collision := train.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision == null:
		return
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, height, width)
	collision.shape = shape
	collision.position = Vector3(0.0, floor_y - train.position.y + height * 0.5, 0.0)


# The longest possible train of either type; used to park it completely off the arena.
func _longest_train() -> float:
	var diesel_coal_model := DEFAULT_COAL_MODEL
	if not diesel_cars.is_empty():
		diesel_coal_model = diesel_cars[0]
	var diesel_length := (
		2.0 * _bounds_of(diesel_locomotive).size.z
		+ float(DIESEL_COAL_COUNT) * _bounds_of(diesel_coal_model).size.z
	)

	var middle_models: Array[String] = subway_cars
	if middle_models.is_empty():
		middle_models = ["train-electric-subway-b", "train-electric-subway-c"]
	var longest_subway_middle := 0.0
	for car_name in middle_models:
		longest_subway_middle = maxf(longest_subway_middle, _bounds_of(car_name).size.z)
	var subway_length := 2.0 * _bounds_of(subway_head).size.z + float(SUBWAY_MIDDLE_COUNT) * longest_subway_middle

	return maxf(diesel_length, subway_length) * model_scale


func _load_scene(model_name: String) -> PackedScene:
	if _scene_cache.has(model_name):
		return _scene_cache[model_name]

	var path := models_folder.path_join(model_name + ".glb")
	var scene: PackedScene = null
	if ResourceLoader.exists(path):
		scene = load(path) as PackedScene
	else:
		push_warning("TrainConsist: model not found: " + path)

	_scene_cache[model_name] = scene
	return scene


# The size and center of a model at scale 1, measured from its meshes (cached).
func _bounds_of(model_name: String) -> AABB:
	if _bounds_cache.has(model_name):
		return _bounds_cache[model_name]

	var bounds := AABB()
	var scene := _load_scene(model_name)
	if scene != null:
		var model := scene.instantiate() as Node3D
		cars.add_child(model) # It has to be in the scene for its transforms to work.
		var first := true
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := node as MeshInstance3D
			var relative: Transform3D = model.global_transform.affine_inverse() * mesh_instance.global_transform
			var box: AABB = relative * mesh_instance.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		cars.remove_child(model)
		model.free()

	_bounds_cache[model_name] = bounds
	return bounds
