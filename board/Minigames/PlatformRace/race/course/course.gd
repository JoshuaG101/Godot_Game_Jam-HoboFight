class_name PRCourse
extends Node3D
## One team's tower. Placed twice in platform_race.tscn (Blue at x = 0, Gold
## at x = 200). Owns the checkpoints, devices, traps and finish gate, tells each
## of them which team it belongs to, and builds the castle back wall.

@export var team := 0
## Camera limits in course-local Y.
@export var bottom_y := -3.0
@export var top_y := 56.0

var _checkpoints: Array[PRCheckpoint] = []
var _devices: Array[PRDevice] = []
var _traps: Array[PRTrap] = []
var _gates: Array[PRFinishGate] = []


func _ready() -> void:
	_collect(self)
	_checkpoints.sort_custom(func(a: PRCheckpoint, b: PRCheckpoint) -> bool: return a.index < b.index)
	set_team(team)
	_build_backdrop()


func _collect(node: Node) -> void:
	for child in node.get_children():
		if child is PRCheckpoint:
			_checkpoints.append(child)
		elif child is PRDevice:
			_devices.append(child)
		elif child is PRTrap:
			_traps.append(child)
		elif child is PRFinishGate:
			_gates.append(child)
		_collect(child)


func set_team(p_team: int) -> void:
	team = p_team
	for cp in _checkpoints:
		cp.team = team
		cp.refresh()
	for d in _devices:
		d.team = team
		d.course = self
		if d.has_method("refresh_team"):
			d.refresh_team()
	for t in _traps:
		t.team = team
		t.course = self
	for gate in _gates:
		gate.team = team


func get_checkpoints() -> Array[PRCheckpoint]:
	return _checkpoints


func get_checkpoint(index: int) -> PRCheckpoint:
	for cp in _checkpoints:
		if cp.index == index:
			return cp
	return null


func get_start_position() -> Vector3:
	var cp := get_checkpoint(1)
	return cp.global_position if cp else global_position


func get_checkpoint_count() -> int:
	return _checkpoints.size()


## Devices in route order (section 1 → 6, then bottom to top).
func get_devices() -> Array[PRDevice]:
	var list := _devices.duplicate()
	list.sort_custom(func(a: PRDevice, b: PRDevice) -> bool:
		if a.route_index != b.route_index:
			return a.route_index < b.route_index
		return a.get_target_point().y < b.get_target_point().y)
	return list


func get_traps() -> Array[PRTrap]:
	return _traps


## The trap in a section, or null (section 1 has none).
func get_trap(section: int) -> PRTrap:
	for t in _traps:
		if t.section == section:
			return t
	return null


func get_finish_gate() -> PRFinishGate:
	return _gates[0] if not _gates.is_empty() else null


## Course-local [bottom, top] heights of each section, S1 first. A section runs
## from its checkpoint to the next one; S6 runs to the finish gate.
func get_section_bounds() -> Array:
	var out := []
	for i in _checkpoints.size():
		var lo := _checkpoints[i].position.y
		var hi: float
		if i + 1 < _checkpoints.size():
			hi = _checkpoints[i + 1].position.y
		elif not _gates.is_empty():
			hi = _gates[0].position.y
		else:
			hi = lo + 8.0
		out.append([lo, hi])
	return out


## HELP BOOST for this tower's machinery (the trailing team).
func set_boost(on: bool) -> void:
	for d in _devices:
		d.set_boost(on)


func get_center_x() -> float:
	return global_position.x


# --- Back wall -----------------------------------------------------------------------

func _build_backdrop() -> void:
	var back := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(19, top_y - bottom_y + 10, 0.5)
	back.mesh = mesh
	back.position = Vector3(0, (top_y + bottom_y) * 0.5, -3.25)
	var mat := PRBlock.material_for(PRBlock.Look.DARK).duplicate() as StandardMaterial3D
	mat.albedo_color = Color(0.36, 0.33, 0.4).lerp(PRConfig.team_color(team), 0.1)
	mat.uv1_scale = Vector3(0.33, 0.33, 0.33)
	# Shadows on the back wall read as extra platforms, so it doesn't receive any.
	mat.disable_receive_shadows = true
	back.material_override = mat
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back, false, Node.INTERNAL_MODE_BACK)
