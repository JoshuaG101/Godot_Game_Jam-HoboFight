@tool
class_name PRProp
extends Node3D
## Background decoration made of a few basic Godot shapes in flat colours
## (low poly, like the rest of the game). No imported models. Pick `kind` in
## the inspector and the pieces are rebuilt. Decoration only: no collision.
##
## Floor props stand on their origin, facing +z (the camera). The shield hangs
## on the wall: its origin is its centre and its back is at z = 0.

enum Kind { BARREL, BARREL_RACK, BOOKCASE, CANDLES, CHEST, COINS, CRATE, SHIELD, WEAPON_RACK }

@export var kind := Kind.BARREL:
	set(value):
		kind = value
		_rebuild()

enum Mat { WOOD, WOOD_DARK, IRON, STEEL, GOLD, WAX, FLAME, NAVY, RED, SKY, CREAM }

## Sides on round shapes: low poly.
const SIDES := 8

static var _mats := {}

var _model: Node3D


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _model:
		remove_child(_model)
		_model.queue_free()
	else:
		PRBlock.free_stale_internal_children(self)
	_model = PRProp.build(kind)
	add_child(_model, false, Node.INTERNAL_MODE_FRONT)


## A new node holding the pieces of one prop.
static func build(which: Kind) -> Node3D:
	var root := Node3D.new()
	root.name = String(Kind.keys()[which]).to_pascal_case()
	match which:
		Kind.BARREL:
			_barrel(root, Vector3.ZERO, false)
		Kind.BARREL_RACK:
			_barrel_rack(root)
		Kind.BOOKCASE:
			_bookcase(root)
		Kind.CANDLES:
			_candles(root)
		Kind.CHEST:
			_chest(root)
		Kind.COINS:
			_coins(root)
		Kind.CRATE:
			_crate(root)
		Kind.SHIELD:
			_shield(root)
		Kind.WEAPON_RACK:
			_weapon_rack(root)
	return root


## The wall torch used by PRTorch (flame and light not included). Its origin is
## on the wall; the top of the cup is at (0, 0.38, 0.3).
static func torch_bracket() -> Node3D:
	var root := Node3D.new()
	root.name = "TorchBracket"
	_box(root, Vector3(0.12, 0.3, 0.03), Vector3(0, -0.02, 0.015), Mat.IRON) # wall plate
	_box(root, Vector3(0.03, 0.03, 0.24), Vector3(0, 0.0, 0.14), Mat.IRON) # arm
	_cylinder(root, 0.03, 0.025, 0.5, Vector3(0, 0.05, 0.27), Mat.WOOD_DARK) # handle
	_cylinder(root, 0.08, 0.04, 0.1, Vector3(0, 0.33, 0.3), Mat.IRON) # cup
	return root


# --- Props (sizes match the course layout) -----------------------------------------------

## 0.7 wide, 0.9 tall, with two iron hoops. `lying` puts it on its side, ends to the camera.
static func _barrel(root: Node3D, at: Vector3, lying: bool) -> void:
	var rot := Vector3(90, 0, 0) if lying else Vector3.ZERO
	var up := Vector3(0, 0, 1) if lying else Vector3(0, 1, 0)
	var length := 0.62 if lying else 0.9
	var r := 0.3 if lying else 0.35
	var mid := at if lying else at + up * length * 0.5
	_cylinder(root, r, r, length, mid, Mat.WOOD, rot)
	for t: float in [-0.3, 0.3]:
		_cylinder(root, r + 0.015, r + 0.015, 0.06, mid + up * length * t, Mat.IRON, rot)


## 1.36 wide, 1.26 tall: a table with two barrels lying on it.
static func _barrel_rack(root: Node3D) -> void:
	_box(root, Vector3(1.36, 0.08, 0.62), Vector3(0, 0.62, 0), Mat.WOOD_DARK)
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.1, 0.58, 0.5), Vector3(sx * 0.58, 0.29, 0), Mat.WOOD_DARK)
	for bx: float in [-0.33, 0.33]:
		_barrel(root, Vector3(bx, 0.96, 0), true)


## 1.46 wide, 2.54 tall: a cabinet with four shelves of books.
static func _bookcase(root: Node3D) -> void:
	_box(root, Vector3(1.46, 2.54, 0.2), Vector3(0, 1.27, -0.12), Mat.WOOD_DARK) # back
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.1, 2.54, 0.42), Vector3(sx * 0.68, 1.27, 0), Mat.WOOD)
	_box(root, Vector3(1.46, 0.1, 0.44), Vector3(0, 2.49, 0), Mat.WOOD) # top
	_box(root, Vector3(1.26, 0.6, 0.42), Vector3(0, 0.3, 0), Mat.WOOD) # cupboard
	# Books in a repeating pattern of widths, heights and colours, with a gap
	# every few books.
	var colours: Array[Mat] = [Mat.NAVY, Mat.RED, Mat.CREAM, Mat.GOLD, Mat.SKY]
	var i := 0
	for shelf: Vector2 in [Vector2(0.6, 0.46), Vector2(1.1, 0.46), Vector2(1.6, 0.46), Vector2(2.1, 0.34)]:
		_box(root, Vector3(1.26, 0.05, 0.42), Vector3(0, shelf.x, 0), Mat.WOOD)
		var x := -0.6
		while true:
			var w := 0.09 + 0.02 * (i % 3)
			if x + w > 0.6:
				break
			var h := shelf.y - 0.08 - 0.05 * ((i * 2) % 3)
			_box(root, Vector3(w, h, 0.28), Vector3(x + w * 0.5, shelf.x + 0.025 + h * 0.5, 0), colours[i % colours.size()])
			x += w + 0.01 + (0.14 if i % 5 == 3 else 0.0)
			i += 1


## 0.4 wide, 0.5 tall: a candlestick with three candles.
static func _candles(root: Node3D) -> void:
	_cylinder(root, 0.06, 0.07, 0.03, Vector3(0, 0.015, 0), Mat.IRON) # foot
	_cylinder(root, 0.015, 0.015, 0.27, Vector3(0, 0.15, 0), Mat.IRON) # stem
	_box(root, Vector3(0.4, 0.03, 0.03), Vector3(0, 0.28, 0), Mat.IRON) # arm
	for cx: float in [-0.18, 0.0, 0.18]:
		var h := 0.12 if cx == 0.0 else 0.09
		_cylinder(root, 0.025, 0.025, h, Vector3(cx, 0.295 + h * 0.5, 0), Mat.WAX)
		_box(root, Vector3(0.03, 0.05, 0.03), Vector3(cx, 0.32 + h, 0), Mat.FLAME, Vector3(0, 45, 0))


## 1.24 wide, 0.74 tall: a chest with a darker lid and a gold lock.
static func _chest(root: Node3D) -> void:
	_box(root, Vector3(1.2, 0.46, 0.7), Vector3(0, 0.23, 0), Mat.WOOD)
	_box(root, Vector3(1.24, 0.28, 0.74), Vector3(0, 0.6, 0), Mat.WOOD_DARK)
	_box(root, Vector3(0.16, 0.18, 0.04), Vector3(0, 0.46, 0.38), Mat.GOLD)


## 0.32 wide: three stacks of gold coins.
static func _coins(root: Node3D) -> void:
	# (x, z, height)
	for stack: Vector3 in [Vector3(-0.08, 0.0, 0.06), Vector3(0.0, 0.04, 0.1), Vector3(0.09, -0.02, 0.04)]:
		_cylinder(root, 0.04, 0.04, stack.z, Vector3(stack.x, stack.z * 0.5, stack.y), Mat.GOLD)


## 0.84 wide, 0.9 tall: a crate with darker planks across the front.
static func _crate(root: Node3D) -> void:
	_box(root, Vector3(0.84, 0.9, 0.86), Vector3(0, 0.45, 0), Mat.WOOD)
	var inner := Vector2(0.7, 0.76)
	_box(root, Vector3(inner.length(), 0.1, 0.03), Vector3(0, 0.45, 0.44), Mat.WOOD_DARK, Vector3(0, 0, rad_to_deg(inner.angle())))
	for y: float in [0.06, 0.84]:
		_box(root, Vector3(0.86, 0.1, 0.03), Vector3(0, y, 0.44), Mat.WOOD_DARK)


## 0.64 across: a navy shield with a gold rim and boss.
static func _shield(root: Node3D) -> void:
	_cylinder(root, 0.32, 0.32, 0.04, Vector3(0, 0, 0.02), Mat.GOLD, Vector3(90, 0, 0)) # rim
	_cylinder(root, 0.27, 0.27, 0.04, Vector3(0, 0, 0.05), Mat.NAVY, Vector3(90, 0, 0)) # face
	_box(root, Vector3(0.12, 0.12, 0.08), Vector3(0, 0, 0.07), Mat.GOLD, Vector3(0, 0, 45)) # boss


## 1.39 wide, 1.53 tall: a frame holding two spears and a sword.
static func _weapon_rack(root: Node3D) -> void:
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.1, 1.1, 0.1), Vector3(sx * 0.62, 0.55, 0), Mat.WOOD)
	_box(root, Vector3(1.39, 0.08, 0.14), Vector3(0, 0.95, 0), Mat.WOOD)
	_box(root, Vector3(1.24, 0.06, 0.36), Vector3(0, 0.2, 0), Mat.WOOD)
	for wx: float in [-0.3, 0.3]:
		_cylinder(root, 0.02, 0.02, 1.15, Vector3(wx, 0.8, 0.1), Mat.WOOD_DARK, Vector3.ZERO, 6) # spear shaft
		_cylinder(root, 0.0, 0.045, 0.16, Vector3(wx, 1.45, 0.1), Mat.STEEL, Vector3.ZERO, 4) # spear head
	_box(root, Vector3(0.06, 0.6, 0.02), Vector3(0, 0.6, 0.1), Mat.STEEL) # sword blade
	_box(root, Vector3(0.2, 0.04, 0.04), Vector3(0, 0.92, 0.1), Mat.GOLD) # guard
	_box(root, Vector3(0.04, 0.16, 0.04), Vector3(0, 1.02, 0.1), Mat.WOOD_DARK) # grip


# --- Helpers -------------------------------------------------------------------------------

static func _piece(parent: Node3D, mesh: Mesh, at: Vector3, mat: Mat, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material(mat)
	mi.position = at
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Mat, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _piece(parent, m, at, mat, rot)


static func _cylinder(parent: Node3D, top: float, bottom: float, height: float, at: Vector3, mat: Mat, rot := Vector3.ZERO, sides := SIDES) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return _piece(parent, m, at, mat, rot)


## Shared flat-colour materials, made once.
static func material(which: Mat) -> StandardMaterial3D:
	if _mats.has(which):
		return _mats[which]
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	match which:
		Mat.WOOD:
			m.albedo_color = Color(0.62, 0.42, 0.26)
		Mat.WOOD_DARK:
			m.albedo_color = Color(0.4, 0.26, 0.17)
		Mat.IRON:
			m.albedo_color = Color(0.3, 0.31, 0.35)
		Mat.STEEL:
			m.albedo_color = Color(0.78, 0.8, 0.86)
		Mat.GOLD:
			m.albedo_color = PRTheme.GOLD
			m.roughness = 0.5
		Mat.WAX:
			m.albedo_color = Color(0.97, 0.92, 0.8)
		Mat.FLAME:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.75, 0.3)
		Mat.NAVY:
			m.albedo_color = PRTheme.NAVY_LIGHT
		Mat.RED:
			m.albedo_color = PRTheme.RED.darkened(0.3)
		Mat.SKY:
			m.albedo_color = PRTheme.SKY.darkened(0.3)
		Mat.CREAM:
			m.albedo_color = PRTheme.WHITE.darkened(0.15)
	_mats[which] = m
	return m
