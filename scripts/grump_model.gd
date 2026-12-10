class_name GrumpModel
extends Node3D
## 오리지널 "초록 심술쟁이 겨울 요정" 3D 모델. 기본 도형을 조립해 만들며, 산타와 같은 전면(-Z)을 바라봅니다.

const SKIN := Color(0.36, 0.74, 0.3, 1.0)
const SKIN_DARK := Color(0.26, 0.56, 0.22, 1.0)
const HAT := Color(0.42, 0.12, 0.42, 1.0)
const SCARF := Color(1.0, 0.82, 0.33, 1.0)
const BOOT := Color(0.3, 0.18, 0.1, 1.0)
const WHITE := Color(0.97, 0.98, 1.0, 1.0)
const DARK := Color(0.08, 0.06, 0.06, 1.0)


func _ready() -> void:
	rotation.y = PI
	_build()


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m


func _part(mesh: Mesh, c: Color, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = sc
	add_child(mi)
	return mi


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	return c


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _build() -> void:
	# 몸통과 머리
	_part(_sphere(0.36), SKIN, Vector3(0.0, 0.95, 0.0), Vector3.ZERO, Vector3(1.0, 1.05, 0.9))
	_part(_sphere(0.28), SKIN, Vector3(0.0, 1.5, 0.02))

	# 뾰족한 귀
	_part(_cyl(0.0, 0.07, 0.3), SKIN, Vector3(-0.3, 1.56, 0.0), Vector3(0.0, 0.0, 80.0))
	_part(_cyl(0.0, 0.07, 0.3), SKIN, Vector3(0.3, 1.56, 0.0), Vector3(0.0, 0.0, -80.0))

	# 눈(흰자, 검은 눈동자)과 찌푸린 눈썹
	for s in [-1.0, 1.0]:
		_part(_sphere(0.068), WHITE, Vector3(0.11 * s, 1.56, 0.22))
		_part(_sphere(0.034), DARK, Vector3(0.11 * s, 1.555, 0.283))
		_part(_box(Vector3(0.14, 0.035, 0.04)), SKIN_DARK, Vector3(0.11 * s, 1.67, 0.24), Vector3(0.0, 0.0, 22.0 * s))

	# 코
	_part(_sphere(0.075), SKIN_DARK, Vector3(0.0, 1.46, 0.28), Vector3.ZERO, Vector3(1.0, 0.85, 1.0))

	# 비뚤어진 심술 웃음
	_part(_box(Vector3(0.2, 0.03, 0.03)), DARK, Vector3(0.0, 1.35, 0.27))
	for s in [-1.0, 1.0]:
		_part(_box(Vector3(0.07, 0.03, 0.03)), DARK, Vector3(0.12 * s, 1.37, 0.25), Vector3(0.0, 0.0, 35.0 * s))

	# 털모자: 원뿔, 아래 띠, 흰 방울
	_part(_cyl(0.3, 0.3, 0.1), HAT, Vector3(0.0, 1.73, 0.0))
	_part(_cyl(0.02, 0.27, 0.6), HAT, Vector3(0.12, 2.02, -0.05), Vector3(0.0, 0.0, -28.0))
	_part(_sphere(0.1), WHITE, Vector3(0.3, 2.2, -0.1))

	# 금색 목도리와 늘어진 끝자락
	var ring := TorusMesh.new()
	ring.inner_radius = 0.2
	ring.outer_radius = 0.34
	_part(ring, SCARF, Vector3(0.0, 1.22, 0.0), Vector3(90.0, 0.0, 0.0))
	_part(_box(Vector3(0.12, 0.5, 0.06)), SCARF, Vector3(0.22, 1.02, 0.3), Vector3(0.0, 0.0, -10.0))

	# 팔과 손
	_part(_capsule(0.075, 0.45), SKIN, Vector3(-0.42, 1.0, 0.0), Vector3(0.0, 0.0, 35.0))
	_part(_capsule(0.075, 0.45), SKIN, Vector3(0.42, 1.0, 0.0), Vector3(0.0, 0.0, -35.0))
	_part(_sphere(0.085), SKIN, Vector3(-0.56, 0.8, 0.05))
	_part(_sphere(0.085), SKIN, Vector3(0.56, 0.8, 0.05))

	# 다리와 부츠
	for s in [-1.0, 1.0]:
		_part(_capsule(0.1, 0.42), SKIN_DARK, Vector3(0.16 * s, 0.38, 0.0))
		_part(_sphere(0.13), BOOT, Vector3(0.16 * s, 0.1, 0.06), Vector3.ZERO, Vector3(1.0, 0.7, 1.3))
