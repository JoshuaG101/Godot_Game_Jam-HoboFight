extends Node3D

# Simple reusable palette matching the board's colorful, low-poly style.
const TILE_COLORS = [Color("4a91bf"), Color("54a88c"), Color("d7a44f"), Color("9b80bd")]
const EDGE_COLOR = Color("273c59")

func _ready() -> void:
	# Decorate existing blocks without changing their collisions or positions.
	var index := 0
	for block in get_children():
		if block is StaticBody3D:
			style_block(block, index)
			index += 1


func style_block(block: StaticBody3D, index: int) -> void:
	var mesh: MeshInstance3D = block.get_node_or_null("BlockMesh")
	if mesh == null:
		return

	var surface_material := StandardMaterial3D.new()
	surface_material.albedo_color = TILE_COLORS[index % TILE_COLORS.size()]
	surface_material.metallic = 0.05
	surface_material.roughness = 0.8
	mesh.material_override = surface_material

	# Add a thin dark rim to make each tile readable from the camera.
	var rim := MeshInstance3D.new()
	rim.name = "VisualRim"
	var rim_mesh := BoxMesh.new()
	rim_mesh.size = Vector3(2.03, 0.09, 2.03)
	rim.mesh = rim_mesh
	rim.position.y = -0.11
	var rim_material := StandardMaterial3D.new()
	rim_material.albedo_color = EDGE_COLOR
	rim.material_override = rim_material
	block.add_child(rim)


func warn_block(block_name: String) -> void:
	var block = get_node_or_null(block_name)
	if block == null:
		return

	var mesh: MeshInstance3D = block.get_node_or_null("BlockMesh")
	if mesh == null:
		return

	var warning_material := StandardMaterial3D.new()
	warning_material.albedo_color = Color("ef5350")
	warning_material.emission_enabled = true
	warning_material.emission = Color("c72e28")
	warning_material.emission_energy_multiplier = 0.7
	mesh.material_override = warning_material

	print("Warning: ", block_name)
	await get_tree().create_timer(2.0).timeout


func collapse_block(block_name: String) -> void:
	var block = get_node_or_null(block_name)
	if block != null:
		block.queue_free()
		print("Block collapsed: ", block_name)


func get_random_block() -> String:
	var available_blocks = []
	for block in get_children():
		if block is StaticBody3D:
			available_blocks.append(block.name)
	if available_blocks.is_empty():
		return ""
	return available_blocks.pick_random()
