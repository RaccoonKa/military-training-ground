class_name ScenarioData
extends Resource

@export var scenario_name: String = ""
@export var map_size_xz: Vector2 = Vector2(100.0, 100.0)
@export var entities: Array[TacticalEntityData] = []


func is_valid() -> bool:
	if map_size_xz.x <= 0.0 or map_size_xz.y <= 0.0:
		return false

	var seen_ids: Dictionary[int, bool] = {}
	for entity: TacticalEntityData in entities:
		if entity == null or not entity.is_valid():
			return false
		if seen_ids.has(entity.id):
			return false
		seen_ids[entity.id] = true

	return true
