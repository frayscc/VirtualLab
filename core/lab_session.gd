class_name LabSession
extends RefCounted
## Single mutation boundary shared by mouse interaction, UI, and future commands.
signal equipment_added(item: EquipmentState)
signal equipment_removed(id: String)
signal equipment_changed(item: EquipmentState)
signal selection_changed(id: String)

const TABLE_HALF: Vector2 = Vector2(0.7, 0.6)
const MAX_EQUIPMENT: int = 40
var equipment: Dictionary[String, EquipmentState] = {}
var revision: int = 0
var selected_id: String = ""

func add_equipment(definition: EquipmentDefinition) -> EquipmentState:
	if definition == null or equipment.size() >= MAX_EQUIPMENT:
		return null
	var item: EquipmentState = EquipmentState.new(definition)
	# Find a free spawn slot. Moving can overlap, as with a physical classroom table.
	for slot: int in range(MAX_EQUIPMENT):
		var candidate: Vector3 = Vector3(-0.5 + (slot % 6) * 0.2, 0.0, -0.45 + floori(slot / 6.0) * 0.15)
		var occupied: bool = false
		for other: EquipmentState in equipment.values():
			if other.position.distance_to(candidate) < 0.16:
				occupied = true
				break
		if not occupied:
			item.position = bounded_position(item, candidate)
			break
	equipment[item.id] = item
	revision += 1
	equipment_added.emit(item)
	select(item.id)
	return item

func select(id: String) -> void:
	selected_id = id if equipment.has(id) else ""
	selection_changed.emit(selected_id)

func move_equipment(id: String, target: Vector3) -> void:
	if not equipment.has(id) or not target.is_finite():
		return
	var item: EquipmentState = equipment[id]
	item.position = bounded_position(item, target)
	revision += 1
	equipment_changed.emit(item)

func rotate_equipment(id: String, radians: float) -> void:
	if not equipment.has(id) or not is_finite(radians):
		return
	var item: EquipmentState = equipment[id]
	item.yaw = wrapf(item.yaw + radians, -PI, PI)
	item.position = bounded_position(item, item.position)
	revision += 1
	equipment_changed.emit(item)

func remove_equipment(id: String) -> void:
	if not equipment.has(id):
		return
	equipment.erase(id)
	if selected_id == id:
		select("")
	revision += 1
	equipment_removed.emit(id)

func reset() -> void:
	for id: String in equipment.keys():
		remove_equipment(id)

func bounded_position(item: EquipmentState, target: Vector3) -> Vector3:
	var half: Vector2 = item.definition.footprint * 0.5
	var extent: Vector2 = Vector2(absf(cos(item.yaw)) * half.x + absf(sin(item.yaw)) * half.y,
		absf(sin(item.yaw)) * half.x + absf(cos(item.yaw)) * half.y)
	return Vector3(clampf(target.x, -TABLE_HALF.x + extent.x, TABLE_HALF.x - extent.x),
		0.0, clampf(target.z, -TABLE_HALF.y + extent.y, TABLE_HALF.y - extent.y))

func reconfigure_equipment(id: String, definition: EquipmentDefinition) -> void:
	if not equipment.has(id) or definition == null:
		return
	var item: EquipmentState = equipment[id]
	if definition.kind != item.definition.kind or not definition.footprint.is_finite():
		return
	if definition.footprint.x <= 0.0 or definition.footprint.y <= 0.0 or definition.footprint.length() > 1.0:
		return
	if not is_finite(definition.height) or definition.height <= 0.0:
		return
	item.definition = definition
	item.position = bounded_position(item, item.position)
	revision += 1
	equipment_changed.emit(item)

func restore_items(items: Array[EquipmentState]) -> void:
	# Caller must validate the complete document before this mutation boundary.
	reset()
	for item: EquipmentState in items:
		equipment[item.id] = item
		revision += 1
		equipment_added.emit(item)
	select("")
