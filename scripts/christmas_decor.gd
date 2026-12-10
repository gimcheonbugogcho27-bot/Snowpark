class_name ChristmasDecor
extends Node3D
## 맵에 크리스마스 장식(장식 트리, 사탕 지팡이, 선물 더미, 눈사람)을 배치한다.
## 충돌체가 없고 그림자를 끄므로 전투와 렉에 영향을 주지 않는다.

const PLACE_RANGE: float = 52.0
const SAFE_RADIUS: float = 7.0

var _rng := RandomNumberGenerator.new()
var _mat_green: StandardMaterial3D
var _mat_trunk: StandardMaterial3D
var _mat_red: StandardMaterial3D
var _mat_white: StandardMaterial3D
var _mat_gold: StandardMaterial3D
var _mat_black: StandardMaterial3D
var _mat_orange: StandardMaterial3D
var _mat_snow: StandardMaterial3D
var _mat_ornaments: Array[StandardMaterial3D] = []
var _mat_gifts: Array[StandardMaterial3D] = []


func _ready() -> void:
	_rng.seed = 2026
	_make_materials()
	call_deferred("_populate")


func _mat(c: Color, rough: float = 0.7, emit: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emit:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.6
	return m


func _make_materials() -> void:
	_mat_green = _mat(Color(0.1, 0.42, 0.26))
	_mat_trunk = _mat(Color(0.35, 0.22, 0.12))
	_mat_red = _mat(Color(0.86, 0.14, 0.18))
	_mat_white = _mat(Color(0.96, 0.97, 1.0), 0.5)
	_mat_gold = _mat(Color(1.0, 0.82, 0.33), 0.35, true)
	_mat_black = _mat(Color(0.08, 0.07, 0.07))
	_mat_orange = _mat(Color(1.0, 0.5, 0.15))
	_mat_snow = _mat(Color(0.97, 0.99, 1.0), 0.45)
	for c in [Color(1.0, 0.25, 0.25), Color(1.0, 0.82, 0.3), Color(0.4, 0.8, 1.0), Color(1.0, 0.5, 0.8), Color(0.9, 0.95, 1.0)]:
		_mat_ornaments.append(_mat(c, 0.3, true))
	for c in [Color(0.8, 0.12, 0.15), Color(0.12, 0.5, 0.3), Color(0.2, 0.35, 0.75)]:
		_mat_gifts.append(_mat(c))


func _piece(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	return s


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 10
	return c


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _find_ground(x: float, z: float) -> Variant:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -30.0, z))
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return null
	return hit["position"]


func _spot() -> Variant:
	for _i in range(40):
		var x: float = _rng.randf_range(-PLACE_RANGE, PLACE_RANGE)
		var z: float = _rng.randf_range(-PLACE_RANGE, PLACE_RANGE)
		if Vector2(x, z).length() < SAFE_RADIUS:
			continue
		var g: Variant = _find_ground(x, z)
		if g != null:
			return g
	return null


func _new_root(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = _rng.randf() * TAU
	root.scale = Vector3.ONE * _rng.randf_range(0.85, 1.2)
	add_child(root)
	return root


func _populate() -> void:
	for _i in range(16):
		var g: Variant = _spot()
		if g != null:
			_tree(_new_root(g))
	for _i in range(10):
		var g2: Variant = _spot()
		if g2 != null:
			_candy_cane(_new_root(g2))
	for _i in range(10):
		var g3: Variant = _spot()
		if g3 != null:
			_gift_pile(_new_root(g3))
	for _i in range(4):
		var g4: Variant = _spot()
		if g4 != null:
			_snowman(_new_root(g4))


func _tree(root: Node3D) -> void:
	_piece(_cyl(0.12, 0.16, 0.9), _mat_trunk, Vector3(0, 0.45, 0), root)
	var tiers: Array = [[1.1, 1.0, 1.2], [1.9, 0.78, 1.1], [2.6, 0.55, 0.95]]
	for t in tiers:
		_piece(_cyl(0.0, t[1], t[2]), _mat_green, Vector3(0, t[0], 0), root)
	_piece(_sphere(0.14), _mat_gold, Vector3(0, 3.2, 0), root)
	for _i in range(9):
		var t_idx: int = _rng.randi() % tiers.size()
		var t: Array = tiers[t_idx]
		var a: float = _rng.randf() * TAU
		var r: float = float(t[1]) * 0.9
		var y: float = float(t[0]) - float(t[2]) * 0.1
		var mat: StandardMaterial3D = _mat_ornaments[_rng.randi() % _mat_ornaments.size()]
		_piece(_sphere(0.07), mat, Vector3(cos(a) * r, y, sin(a) * r), root)


func _candy_cane(root: Node3D) -> void:
	_piece(_cyl(0.08, 0.08, 1.6), _mat_white, Vector3(0, 0.8, 0), root, Vector3(0, 0, _rng.randf_range(-8.0, 8.0)))
	for i in range(6):
		_piece(_cyl(0.095, 0.095, 0.12), _mat_red, Vector3(0, 0.25 + i * 0.22, 0), root)
	_piece(_cyl(0.035, 0.035, 0.45), _mat_white, Vector3(0.14, 1.6, 0), root, Vector3(0, 0, -60))


func _gift_pile(root: Node3D) -> void:
	var count: int = _rng.randi_range(2, 4)
	for i in range(count):
		var s: float = _rng.randf_range(0.45, 0.8)
		var ox: float = _rng.randf_range(-0.6, 0.6)
		var oz: float = _rng.randf_range(-0.6, 0.6)
		var y: float = s * 0.5 + (0.0 if i == 0 else 0.45 * (i - 1))
		var mat: StandardMaterial3D = _mat_gifts[_rng.randi() % _mat_gifts.size()]
		_piece(_box(Vector3(s, s, s)), mat, Vector3(ox, y, oz), root, Vector3(0, _rng.randf_range(-20.0, 20.0), 0))
		_piece(_box(Vector3(s * 1.04, 0.07, s * 0.2)), _mat_gold, Vector3(ox, y, oz), root)
		_piece(_box(Vector3(s * 0.2, 0.07, s * 1.04)), _mat_gold, Vector3(ox, y, oz), root)


func _snowman(root: Node3D) -> void:
	_piece(_sphere(0.45), _mat_snow, Vector3(0, 0.45, 0), root)
	_piece(_sphere(0.33), _mat_snow, Vector3(0, 1.12, 0), root)
	_piece(_sphere(0.24), _mat_snow, Vector3(0, 1.6, 0), root)
	_piece(_cyl(0.2, 0.2, 0.05), _mat_black, Vector3(0, 1.92, 0), root)
	_piece(_cyl(0.13, 0.13, 0.3), _mat_black, Vector3(0, 2.08, 0), root)
	_piece(_cyl(0.0, 0.05, 0.25), _mat_orange, Vector3(0, 1.6, 0.26), root, Vector3(90, 0, 0))
	for s in [-1.0, 1.0]:
		_piece(_sphere(0.04), _mat_black, Vector3(0.09 * s, 1.68, 0.2), root)
