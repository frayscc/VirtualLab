extends GutTest
## Production scene inputs and analytical DC values; no template in the product.
const LAB_SCENE: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control

func before_each() -> void:
	lab = LAB_SCENE.instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(3)

func _add(kind: StringName, position: Vector3) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			var item: EquipmentState = lab.session.add_equipment(definition)
			lab.session.move_equipment(item.id, position)
			if kind == &"bulb":
				lab.electricity.set_parameter(item.id, "temperature_dependent", false)
			return item
	return null

func _wire(first: EquipmentState, a: String, second: EquipmentState, b: String) -> String:
	return lab.electricity.connect_terminals(first.id + "::" + a, second.id + "::" + b)

func _click(position: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = position
	lab.subviewport.push_input(event)
	event.pressed = false
	lab.subviewport.push_input(event)

func _key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.pressed = true
	event.keycode = code
	lab.subviewport.push_input(event)

func test_mouse_terminal_snap_preview_connection_and_escape() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.22, 0, 0))
	var lamp: EquipmentState = _add(&"bulb", Vector3(0.20, 0, 0))
	await wait_physics_frames(2)
	var start: TerminalView = lab.world.views[source.id].terminals["p"]
	var end: TerminalView = lab.world.views[lamp.id].terminals["a"]
	var camera: Camera3D = lab.world.rig.camera
	_click(camera.unproject_position(start.global_position) + Vector2(3, 2))
	assert_eq(lab.world.pending_terminal, start.terminal_id, "14px snap tolerates an imprecise click")
	assert_not_null(lab.world.preview_wire)
	assert_eq(lab.electricity.circuit.wires.size(), 0)
	_click(camera.unproject_position(end.global_position))
	assert_eq(lab.electricity.circuit.wires.size(), 1)
	assert_eq(lab.world.wires.size(), 1)
	assert_eq(lab.world.pending_terminal, "")
	assert_null(lab.world.preview_wire)
	_click(camera.unproject_position(start.global_position))
	_key(KEY_ESCAPE)
	assert_eq(lab.world.pending_terminal, "")
	assert_eq(lab.electricity.circuit.wires.size(), 1)

func test_series_switch_results_and_lamp_feedback() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.3, 0, -0.12))
	var one: EquipmentState = _add(&"bulb", Vector3(-0.1, 0, 0.12))
	var two: EquipmentState = _add(&"bulb", Vector3(0.1, 0, 0.12))
	var knife: EquipmentState = _add(&"switch", Vector3(0.3, 0, -0.12))
	_wire(source, "p", one, "a")
	_wire(one, "b", two, "a")
	_wire(two, "b", knife, "a")
	_wire(knife, "b", source, "n")
	lab.electricity.flush()
	assert_almost_eq(lab.electricity.latest.component_values[one.id].current, 0.0, 1e-9)
	assert_eq(lab.world.views[one.id].brightness, 0.0)
	lab.session.select(knife.id)
	lab.find_child("ToggleSwitch", true, false).pressed.emit()
	lab.electricity.flush()
	for item: EquipmentState in [one, two]:
		var values: Dictionary = lab.electricity.latest.component_values[item.id]
		assert_almost_eq(values.current, 0.25, 1e-9, "3 V / (6 + 6) ohm")
		assert_almost_eq(values.voltage, 1.5, 1e-9)
		assert_almost_eq(values.power, 0.375, 1e-9)
		assert_almost_eq(lab.world.views[item.id].brightness, 0.25, 1e-9)
		assert_true(lab.world.views[item.id].lamp_light.visible)
	assert_eq(lab.world.views[knife.id].switch_pivot.rotation, Vector3.ZERO)
	_key(KEY_SPACE)
	lab.electricity.flush()
	assert_eq(lab.world.views[one.id].brightness, 0.0)
	assert_false(lab.world.views[one.id].lamp_light.visible)
	assert_ne(lab.world.views[knife.id].switch_pivot.rotation, Vector3.ZERO)

func test_parallel_multi_wire_junction_and_independent_lamp_materials() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.3, 0, 0))
	var one: EquipmentState = _add(&"bulb", Vector3(0.1, 0, -0.12))
	var two: EquipmentState = _add(&"bulb", Vector3(0.1, 0, 0.12))
	_wire(source, "p", one, "a")
	_wire(one, "b", source, "n")
	_wire(source, "p", two, "a")
	var removed: String = _wire(two, "b", source, "n")
	lab.electricity.flush()
	assert_eq(lab.electricity.circuit.wires.size(), 4)
	assert_almost_eq(lab.electricity.latest.component_values[source.id].current, -1.0, 1e-9)
	for item: EquipmentState in [one, two]:
		assert_almost_eq(lab.electricity.latest.component_values[item.id].current, 0.5, 1e-9)
		assert_almost_eq(lab.electricity.latest.component_values[item.id].power, 1.5, 1e-9)
		assert_eq(lab.world.views[item.id].brightness, 1.0)
	assert_ne(lab.world.views[one.id].lamp_surface, lab.world.views[two.id].lamp_surface)
	lab.electricity.remove_wire(removed)
	lab.electricity.flush()
	assert_eq(lab.world.views[one.id].brightness, 1.0)
	assert_eq(lab.world.views[two.id].brightness, 0.0)

func test_endpoints_follow_move_rotate_and_battery_rebuild_without_resolving_motion() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var lamp: EquipmentState = _add(&"bulb", Vector3(0.2, 0, 0))
	var id: String = _wire(source, "p", lamp, "a")
	_wire(lamp, "b", source, "n")
	lab.electricity.flush()
	var count: int = lab.electricity.solve_count
	var initial: Vector3 = lab.world.wires[id].from_position
	lab.session.move_equipment(source.id, Vector3(-0.1, 0, -0.15))
	lab.session.rotate_equipment(source.id, 0.5)
	lab.electricity.flush()
	assert_eq(lab.electricity.solve_count, count, "geometry changes do not modify the electrical circuit")
	assert_ne(lab.world.wires[id].from_position, initial)
	assert_eq(lab.world.wires[id].from_position, lab.world.views[source.id].terminals.p.global_position)
	lab.session.reconfigure_equipment(source.id, EquipmentCatalog.supply_definition(4))
	lab.electricity.flush()
	assert_eq(lab.electricity.circuit.wires.size(), 2)
	assert_eq(lab.world.wires[id].from_terminal, source.id + "::p")
	assert_eq(lab.world.wires[id].from_position, lab.world.views[source.id].terminals.p.global_position)
	assert_almost_eq(lab.electricity.latest.component_values[lamp.id].current, 1.0, 1e-9)
	await wait_physics_frames(2)

func test_mouse_wire_selection_delete_and_equipment_removal_cleanup() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.3, 0, 0))
	var lamp: EquipmentState = _add(&"bulb", Vector3(0.3, 0, 0))
	var id: String = _wire(source, "p", lamp, "a")
	var other: String = _wire(lamp, "b", source, "n")
	var midpoint: Vector3 = lab.world.wires[id].points[12]
	_click(lab.world.rig.camera.unproject_position(midpoint))
	assert_eq(lab.world.selected_wire, id)
	assert_true(lab.wire_delete.visible)
	assert_true(lab.properties.text.contains("已选中导线"))
	_key(KEY_DELETE)
	assert_false(lab.electricity.circuit.wires.has(id))
	assert_false(lab.world.wires.has(id))
	lab.session.remove_equipment(lamp.id)
	assert_false(lab.electricity.circuit.wires.has(other))
	assert_eq(lab.world.wires.size(), 0)

func test_short_clears_old_output_and_repair_recomputes() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var lamp: EquipmentState = _add(&"bulb", Vector3(0.2, 0, 0))
	_wire(source, "p", lamp, "a")
	_wire(lamp, "b", source, "n")
	lab.electricity.flush()
	assert_eq(lab.world.views[lamp.id].brightness, 1.0)
	var short_id: String = _wire(source, "p", source, "n")
	lab.electricity.flush()
	assert_true(lab.electricity.latest.has_diagnostic("source_short"))
	assert_eq(lab.world.views[lamp.id].brightness, 0.0)
	assert_true(lab.status.text.contains("短路"))
	lab.electricity.remove_wire(short_id)
	lab.electricity.flush()
	assert_eq(lab.world.views[lamp.id].brightness, 1.0)

func test_inspector_parameters_and_three_terminal_meter_models() -> void:
	var resistor: EquipmentState = _add(&"resistor", Vector3(0.1, 0, 0))
	lab.session.select(resistor.id)
	lab.parameter_input.value = 15.0
	assert_eq(lab.electricity.circuit.components[resistor.id].parameters.resistance, 15.0)
	var meter: EquipmentState = _add(&"ammeter", Vector3(-0.2, 0, 0))
	assert_true(lab.electricity.circuit.components.has(meter.id))
	assert_eq(lab.world.views[meter.id].terminals.size(), 3)
	assert_true(lab.electrical_controls.visible)

func test_color_and_duplicate_endpoint_are_visual_only() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var resistor: EquipmentState = _add(&"resistor", Vector3(0.2, 0, 0))
	var p: String = source.id + "::p"
	assert_eq(lab.electricity.connect_terminals(p, p), "")
	var id: String = lab.electricity.connect_terminals(p, resistor.id + "::a", "blue")
	assert_eq(lab.world.wires[id].color, "blue")
	assert_eq(lab.electricity.circuit.wires.size(), 1)
	assert_eq(lab.electricity.circuit.components.size(), 2, "the spatial curve does not create extra nodes or components")

func test_single_click_operates_switch_and_dirty_changes_are_coalesced() -> void:
	var knife: EquipmentState = _add(&"switch", Vector3.ZERO)
	await wait_physics_frames(2)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.double_click = false
	event.position = lab.world.rig.camera.unproject_position(lab.world.views[knife.id].switch_pivot.to_global(Vector3(0.04, 0, 0)))
	lab.subviewport.push_input(event)
	assert_false(lab.electricity.circuit.components[knife.id].parameters.closed, "press waits for click or drag")
	event.pressed = false
	lab.subviewport.push_input(event)
	assert_true(lab.electricity.circuit.components[knife.id].parameters.closed)
	assert_eq(lab.world.drag_id, "")
	lab.electricity.flush()
	var count: int = lab.electricity.solve_count
	lab.electricity.toggle_switch(knife.id)
	lab.electricity.toggle_switch(knife.id)
	lab.electricity.flush()
	assert_eq(lab.electricity.solve_count, count + 1)
	lab.electricity.flush()
	assert_eq(lab.electricity.solve_count, count + 1)
