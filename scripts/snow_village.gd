class_name SnowVillage
extends Node3D
## 놀이터 바깥에 눈 덮인 마을(눈 쌓인 전나무, 바위, 통나무집)을 두르고, 실제 설경 사진 하늘을 씌운다.
## 충돌체와 그림자가 없어 전투와 렉에 영향을 주지 않는다. 종류마다 MultiMesh 하나로 그린다.

const TWIG := preload("res://assets/scenery/fir_snow.png")
const ROCK := preload("res://assets/scenery/rock.jpg")
const BARK := preload("res://assets/scenery/bark.jpg")
const SKY := preload("res://assets/scenery/sky_snow.jpg")

var _rng := RandomNumberGenerator.new()
var _inner := Rect2(-30, -30, 60, 60)
var _ground := 0.0


func _ready() -> void:
	_rng.seed = 2027
	call_deferred("_build")


func _build() -> void:
	var park := get_parent().get_node_or_null("SnowPark") as MeshInstance3D
	if park != null and park.mesh != null:
		var box: AABB = park.global_transform * park.mesh.get_aabb()
		_inner = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		_ground = box.position.y
	_sky()
	_floor()
	_trees(110)
	_rocks(45)
	_houses(12)


func _sky() -> void:
	var we := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null or we.environment.sky == null:
		return
	var m := PanoramaSkyMaterial.new()
	m.panorama = SKY
	we.environment.sky.sky_material = m
	we.environment.fog_sky_affect = 0.15


## 놀이터 테두리에서 near~far 만큼 떨어진 자리
func _around(near: float, far: float) -> Vector3:
	var d := _rng.randf_range(near, far)
	var r := _inner.grow(d)
	var s := _rng.randf() * 2.0 * (r.size.x + r.size.y)
	var p := Vector2.ZERO
	if s < r.size.x:
		p = Vector2(r.position.x + s, r.position.y)
	elif s < r.size.x + r.size.y:
		p = Vector2(r.end.x, r.position.y + s - r.size.x)
	elif s < 2.0 * r.size.x + r.size.y:
		p = Vector2(r.end.x - (s - r.size.x - r.size.y), r.end.y)
	else:
		p = Vector2(r.position.x, r.end.y - (s - 2.0 * r.size.x - r.size.y))
	return Vector3(p.x, _ground, p.y)


func _mat(color: Color, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex
	m.roughness = 0.9
	return m


func _many(mesh: Mesh, mat: Material, list: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _xf(pos: Vector3, size: Vector3, yaw: float = 0.0, pitch: float = 0.0) -> Transform3D:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis.from_scale(size)
	return Transform3D(b, pos)


func _floor() -> void:
	# 놀이터를 가리지 않도록 바닥보다 조금 아래에 눈밭을 깐다
	var p := PlaneMesh.new()
	p.size = _inner.size + Vector2(120, 120)
	var mi := MeshInstance3D.new()
	mi.mesh = p
	mi.material_override = _mat(Color(0.9, 0.93, 0.98))
	var c := _inner.get_center()
	mi.position = Vector3(c.x, _ground - 0.3, c.y)
	add_child(mi)


func _trees(count: int) -> void:
	var trunks: Array[Transform3D] = []
	var twigs: Array[Transform3D] = []
	for _i in range(count):
		var at := _around(2.0, 30.0)
		var h := _rng.randf_range(7.0, 13.0)
		trunks.append(_xf(at + Vector3(0, h * 0.45, 0), Vector3(1, h * 0.9, 1)))
		for t in range(5):
			var size := (1.0 - t / 5.0) * h * 0.4 + 1.0
			var y := h * 0.25 + t * h * 0.75 / 5.0
			var turn := _rng.randf() * TAU
			for k in range(5):
				var a := turn + k * TAU / 5.0
				twigs.append(_xf(at + Vector3(sin(a) * size * 0.42, y, cos(a) * size * 0.42), Vector3(size, size, 1), a, 1.25))
		for k in range(2):
			twigs.append(_xf(at + Vector3(0, h, 0), Vector3(1.8, 2.4, 1), k * PI / 2.0))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.2
	trunk.bottom_radius = 0.35
	trunk.height = 1.0
	trunk.radial_segments = 7
	_many(trunk, _mat(Color(0.75, 0.68, 0.6), BARK), trunks)
	var card := QuadMesh.new()
	var m := _mat(Color.WHITE, TWIG)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission_texture = TWIG
	m.emission_energy_multiplier = 0.2
	_many(card, m, twigs)


func _rocks(count: int) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 9
	s.rings = 5
	var list: Array[Transform3D] = []
	for _i in range(count):
		var k := _rng.randf_range(0.6, 2.2)
		list.append(_xf(_around(1.5, 22.0) + Vector3(0, k * 0.2, 0), Vector3(k * _rng.randf_range(0.9, 1.6), k * _rng.randf_range(0.5, 0.9), k), _rng.randf() * TAU))
	var m := _mat(Color(0.85, 0.9, 0.97), ROCK)
	m.uv1_scale = Vector3(2, 1, 1)
	_many(s, m, list)


func _houses(count: int) -> void:
	var walls: Array[Transform3D] = []
	var roofs: Array[Transform3D] = []
	var windows: Array[Transform3D] = []
	var c := _inner.get_center()
	for _i in range(count):
		var at := _around(9.0, 18.0)
		var w := _rng.randf_range(5.0, 7.0)
		var h := _rng.randf_range(3.2, 4.2)
		var yaw := atan2(c.x - at.x, c.y - at.z)
		walls.append(_xf(at + Vector3(0, h / 2.0, 0), Vector3(w, h, w * 0.8), yaw))
		roofs.append(_xf(at + Vector3(0, h + 1.3, 0), Vector3(w * 1.15, 2.6, w), yaw))
		var front := Basis(Vector3.UP, yaw)
		for side in [-0.25, 0.25]:
			windows.append(_xf(at + front * Vector3(w * side, h * 0.55, w * 0.4 + 0.02), Vector3(1.0, 1.0, 1.0), yaw))
	_many(BoxMesh.new(), _mat(Color(0.62, 0.42, 0.28), BARK), walls)
	var roof := PrismMesh.new()
	roof.size = Vector3.ONE
	_many(roof, _mat(Color(0.95, 0.97, 1.0)), roofs)
	var glass := _mat(Color(1.0, 0.85, 0.5))
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.75, 0.35)
	_many(QuadMesh.new(), glass, windows)
