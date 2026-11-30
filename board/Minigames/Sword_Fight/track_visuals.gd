extends Node3D

# Attach this script to a Node3D child named "RailModels" under the existing
# Track MeshInstance3D in arena_train.tscn.
# The existing Track node must remain in place because train.gd uses it for
# the dark/red warning flash before and during each train pass.

@export_dir var models_folder: String = "res://Minigames/Sword_Fight/Assets/kenney_train-kit/Models/GLB format"
@export var model_scale: float = 2.6
@export var track_length: float = 40.0
@export var floor_y: float = 0.0
@export var track_top_offset: float = 0.04  # Top of the existing warning-strip BoxMesh.

const BASE_MODEL: String = "railroad-straight"
const RAIL_MODEL: String = "railroad-rail-straight"
const MODEL_SEGMENT_LENGTH: float = 4.0  # Each GLB runs 4 units along local +Z.


func _ready() -> void:
	_build_track()


func _build_track() -> void:
	var base_scene := _load_model(BASE_MODEL)
	var rail_scene := _load_model(RAIL_MODEL)
	if base_scene == null or rail_scene == null:
		return

	# The straight pieces are 4 units long. At scale 2.6, each covers 10.4 units.
	var segment_world_length := MODEL_SEGMENT_LENGTH * model_scale
	var segment_count := maxi(1, ceili(track_length / segment_world_length))
	var total_world_length := segment_count * segment_world_length
	var first_segment_x := -total_world_length * 0.5

	# The railroad GLBs have their mesh positioned 1 unit below the model origin.
	# Lift the wrapper by model_scale, plus the warning strip height, so the track
	# sits directly on top of the existing dark/red strip instead of intersecting it.
	var wrapper_y := floor_y + track_top_offset + model_scale - global_position.y

	var generated := Node3D.new()
	generated.name = "GeneratedTrack"
	add_child(generated)

	for i in range(segment_count):
		var segment_x := first_segment_x + i * segment_world_length

		# The base provides the sleepers/track bed; the second model provides the rails.
		_add_piece(generated, base_scene, "TrackBed_%02d" % i, segment_x, wrapper_y)
		_add_piece(generated, rail_scene, "Rails_%02d" % i, segment_x, wrapper_y)


func _add_piece(parent: Node3D, scene: PackedScene, piece_name: String, x: float, y: float) -> void:
	# Use a wrapper so the imported GLB's original transform is preserved.
	var wrapper := Node3D.new()
	wrapper.name = piece_name
	wrapper.position = Vector3(x, y, 0.0)
	wrapper.rotation.y = PI * 0.5  # Convert the model's local +Z direction to world +X.
	wrapper.scale = Vector3.ONE * model_scale
	parent.add_child(wrapper)

	var model := scene.instantiate()
	wrapper.add_child(model)


func _load_model(model_name: String) -> PackedScene:
	var path := models_folder.path_join(model_name + ".glb")
	if not ResourceLoader.exists(path):
		push_error("TrackVisuals: model not found: " + path)
		return null

	var scene := load(path) as PackedScene
	if scene == null:
		push_error("TrackVisuals: could not load model: " + path)
	return scene
