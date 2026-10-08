class_name EquipmentState
extends RefCounted
## Domain state without rendering or subject-specific behaviour.
var id: String
var definition: EquipmentDefinition
var position: Vector3 = Vector3.ZERO
var yaw: float = 0.0

func _init(item_definition: EquipmentDefinition, stable_id: String = "") -> void:
	definition = item_definition
	id = stable_id if not stable_id.is_empty() else Crypto.new().generate_random_bytes(16).hex_encode()
