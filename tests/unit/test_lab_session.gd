extends GutTest
var session: LabSession
var definition: EquipmentDefinition

func before_each() -> void:
	session = LabSession.new()
	definition = EquipmentDefinition.new()
	definition.kind = &"test_equipment"
	definition.footprint = Vector2(0.2, 0.1)

func test_ids_are_stable_and_unique() -> void:
	var first: EquipmentState = session.add_equipment(definition)
	var second: EquipmentState = session.add_equipment(definition)
	var stable_id: String = first.id
	assert_ne(first.id, second.id)
	assert_eq(first.id.length(), 32)
	session.move_equipment(first.id, Vector3(0.2, 0, 0.1))
	session.rotate_equipment(first.id, PI / 2)
	assert_eq(first.id, stable_id)
	assert_eq(session.equipment.size(), 2)

func test_move_clamps_to_surface_and_keeps_origin_on_table() -> void:
	var item: EquipmentState = session.add_equipment(definition)
	session.move_equipment(item.id, Vector3(20, 30, -20))
	assert_almost_eq(item.position.x, 0.6, 0.000001)
	assert_almost_eq(item.position.z, -0.55, 0.000001)
	assert_eq(item.position.y, 0.0)

func test_rotated_footprint_stays_on_table() -> void:
	var item: EquipmentState = session.add_equipment(definition)
	session.move_equipment(item.id, Vector3(20, 0, 20))
	session.rotate_equipment(item.id, PI / 2)
	assert_almost_eq(item.position.z, 0.5, 0.000001)
	session.move_equipment(item.id, Vector3(20, 0, 20))
	assert_almost_eq(item.position.x, 0.65, 0.000001)

func test_non_finite_inputs_do_not_corrupt_state() -> void:
	var item: EquipmentState = session.add_equipment(definition)
	var original: Vector3 = item.position
	session.move_equipment(item.id, Vector3(NAN, 0, 0))
	session.rotate_equipment(item.id, INF)
	assert_eq(item.position, original)
	assert_eq(item.yaw, 0.0)

func test_removal_clears_selection_and_notifies_once() -> void:
	var item: EquipmentState = session.add_equipment(definition)
	watch_signals(session)
	session.remove_equipment(item.id)
	session.remove_equipment(item.id)
	assert_eq(session.selected_id, "")
	assert_eq(session.equipment.size(), 0)
	assert_signal_emit_count(session, "equipment_removed", 1)

func test_invalid_selection_and_mutations_are_safe() -> void:
	session.select("missing")
	session.move_equipment("missing", Vector3.ZERO)
	session.rotate_equipment("missing", PI)
	session.remove_equipment("missing")
	assert_eq(session.selected_id, "")
	assert_eq(session.equipment.size(), 0)
	assert_null(session.add_equipment(null))

func test_capacity_limit_and_reset() -> void:
	for i: int in range(LabSession.MAX_EQUIPMENT):
		assert_not_null(session.add_equipment(definition), "slot %d" % i)
	assert_null(session.add_equipment(definition))
	session.reset()
	assert_eq(session.equipment.size(), 0)
	assert_eq(session.selected_id, "")
	assert_not_null(session.add_equipment(definition))

func test_catalog_has_eleven_valid_definitions() -> void:
	var definitions: Array[EquipmentDefinition] = EquipmentCatalog.definitions()
	var kinds: Dictionary = {}
	assert_eq(definitions.size(), 13)
	for item: EquipmentDefinition in definitions:
		assert_false(kinds.has(item.kind))
		kinds[item.kind] = true
		assert_gt(item.footprint.x, 0.0)
		assert_gt(item.footprint.y, 0.0)
		assert_gt(item.height, 0.0)

func test_reconfiguration_keeps_id_and_clamps_enlarged_rotated_equipment() -> void:
	var item: EquipmentState = session.add_equipment(EquipmentCatalog.supply_definition(1))
	var stable_id: String = item.id
	session.rotate_equipment(item.id, PI / 2)
	session.move_equipment(item.id, Vector3(10, 0, 10))
	session.reconfigure_equipment(item.id, EquipmentCatalog.supply_definition(4))
	assert_eq(item.id, stable_id)
	assert_eq(session.equipment.size(), 1)
	assert_almost_eq(item.position.z, 0.6 - 0.360 / 2, 0.000001)
	assert_eq(item.definition.variant, &"4")
	session.reconfigure_equipment(item.id, definition)
	assert_eq(item.definition.kind, &"supply")
	assert_null(EquipmentCatalog.supply_definition(0))
	assert_null(EquipmentCatalog.supply_definition(5))
