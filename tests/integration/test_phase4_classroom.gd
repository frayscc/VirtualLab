extends GutTest
const LAB: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control

func before_each() -> void:
	lab = LAB.instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(3)

func test_presets_are_editable_real_circuits_with_correct_measurements() -> void:
	for index: int in [1, 2, 3]:
		lab.classroom.load_preset(index)
		var expected: float = [0.0, 0.1, 0.45, 0.15][index]
		var voltage: float = [0.0, 1.0, 3.0, 1.5][index]
		for c: CircuitComponent in lab.electricity.circuit.components.values():
			if c.kind == "ammeter":
				assert_almost_eq(lab.electricity.latest.component_values[c.id].reading, expected, 1e-9)
			if c.kind == "voltmeter":
				assert_almost_eq(lab.electricity.latest.component_values[c.id].reading, voltage, 1e-9)
		assert_false(lab.electricity.latest.status == "error")

func test_save_load_undo_redo_and_bad_file_keep_current_experiment() -> void:
	lab.classroom.load_preset(1)
	var original: Dictionary = lab.classroom.snapshot()
	var path: String = "user://phase4-integration.vlab"
	lab.classroom.save_path(path)
	assert_eq(lab.classroom.last_error, "")
	lab.session.reset()
	assert_true(lab.classroom.load_path(path))
	assert_eq(ExperimentDocument.fingerprint(lab.classroom.snapshot()), ExperimentDocument.fingerprint(original))
	lab.classroom.undo()
	assert_eq(lab.session.equipment.size(), 0)
	lab.classroom.redo()
	assert_eq(lab.session.equipment.size(), original.equipment.size())
	assert_false(lab.classroom.load_path("user://missing-classroom-test.vlab"))
	assert_eq(ExperimentDocument.fingerprint(lab.classroom.snapshot()), ExperimentDocument.fingerprint(original))
	DirAccess.remove_absolute(path)

func _event(point: Vector2, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	lab.subviewport.push_input(event)

func _rewire_start() -> Dictionary:
	var source: EquipmentState = lab.session.add_equipment(EquipmentCatalog.supply_definition(2))
	var first: EquipmentState = lab.session.add_equipment(EquipmentCatalog.resistor_definition(10))
	var second: EquipmentState = lab.session.add_equipment(EquipmentCatalog.resistor_definition(20))
	lab.session.move_equipment(source.id, Vector3(-0.25,0,-0.2))
	lab.session.move_equipment(first.id, Vector3(-0.1,0,0.2))
	lab.session.move_equipment(second.id, Vector3(0.25,0,0.1))
	var wire: String = lab.electricity.connect_terminals(source.id + "::p", first.id + "::a", "blue")
	return {"wire":wire, "source":source.id, "first":first.id, "target":second.id + "::a"}

func test_long_press_mouse_reconnects_same_wire_and_invalid_drop_restores() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminals: Dictionary = lab.world.terminal_views()
	var start: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.first + "::a"].global_position)
	_event(start, true)
	assert_eq(lab.world.endpoint_drag.candidate, f.wire)
	lab.world.endpoint_drag.advance(lab.world, 0.5)
	assert_true(lab.world.endpoint_drag.active)
	var point: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.target].global_position)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	lab.subviewport.push_input(motion)
	_event(point, false)
	var wire: Dictionary = lab.electricity.circuit.wires[f.wire]
	assert_eq(wire["to"], f.target)
	assert_eq(wire.color, "blue")
	assert_eq(lab.session.equipment.size(), 3)
	_event(point, true)
	lab.world.endpoint_drag.advance(lab.world, 0.5)
	motion.position = Vector2(20,20)
	lab.subviewport.push_input(motion)
	_event(motion.position, false)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.target)
	assert_true(lab.world.wires[f.wire].visible)

func test_touch_second_finger_cancels_rewire_and_preserves_original_endpoints() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminal: TerminalView = lab.world.terminal_views()[f.first + "::a"]
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = 1
	event.pressed = true
	event.position = lab.world.rig.camera.unproject_position(terminal.global_position)
	lab.subviewport.push_input(event)
	lab.world.endpoint_drag.advance(lab.world, 0.5)
	assert_true(lab.world.endpoint_drag.active)
	event.index = 2
	event.position += Vector2(90,20)
	lab.subviewport.push_input(event)
	assert_false(lab.world.endpoint_drag.active)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.first + "::a")
	assert_true(lab.world.wires[f.wire].visible)

func test_source_custom_voltage_caption_and_delete_confirmation() -> void:
	assert_eq(lab.classroom.save_dialog.get_theme_default_font(), lab.theme.default_font)
	assert_eq(lab.classroom.confirm.get_theme_default_font(), lab.theme.default_font)
	assert_eq(lab.classroom.message.get_theme_default_font(), lab.theme.default_font)
	var item: EquipmentState = lab.session.add_equipment(EquipmentCatalog.supply_definition(2))
	lab.electricity.set_parameter(item.id, "voltage", 12.0)
	assert_true(lab.world.views[item.id].supply_caption.visible)
	assert_true(lab.world.views[item.id].supply_caption.text.contains("12"))
	var view: EquipmentView = lab.world.views[item.id]
	var fixed_labels: Array[Node] = view.model.find_children("*__Cell_*__WarmWhite_Dial", "MeshInstance3D", true, false)
	assert_eq(fixed_labels.size(), 2)
	for label_node: Node in fixed_labels:
		assert_false((label_node as Node3D).visible, "baked 1.5V labels must be hidden")
	assert_eq(view.cell_captions.size(), 2)
	assert_true(view.cell_captions[0].text.contains("6.00"))
	assert_true(view.cell_captions[0].text.contains("+"))
	lab._delete_selected()
	assert_eq(lab.session.equipment.size(), 1)
	assert_true(lab.classroom.confirm.visible)
	lab.classroom.confirm.confirmed.emit()
	assert_eq(lab.session.equipment.size(), 0)
	lab.classroom.undo()
	assert_true(lab.session.equipment.has(item.id))
	assert_eq(lab.electricity.circuit.components[item.id].value("voltage",0),12.0)
