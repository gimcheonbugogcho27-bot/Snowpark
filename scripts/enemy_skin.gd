class_name EnemySkin
extends RefCounted
## 적 캐릭터 선택 상태. "santa"(기본 산타) 또는 "grump"(오리지널 초록 심술쟁이). 메모리에만 유지됩니다.

static var kind: String = "santa"


static func is_grump() -> bool:
	return kind == "grump"
