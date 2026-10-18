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
	lab.world.select_wire(wire)
	return {"wire":wire, "source":source.id, "first":first.id, "target":second.id + "::a"}

func test_selected_wire_drags_immediately_and_invalid_drop_restores() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminals: Dictionary = lab.world.terminal_views()
	var start: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.first + "::a"].global_position)
	_event(start, true)
	assert_eq(lab.world.endpoint_drag.candidate, f.wire)
	var point: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.target].global_position)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	lab.subviewport.push_input(motion)
	assert_true(lab.world.endpoint_drag.active, "movement activates immediately without a timer")
	_event(point, false)
	var wire: Dictionary = lab.electricity.circuit.wires[f.wire]
	assert_eq(wire["to"], f.target)
	assert_eq(wire.color, "blue")
	assert_eq(lab.world.wires[f.wire].to_terminal, f.target)
	assert_eq(lab.world.wires[f.wire].to_position, terminals[f.target].global_position, "visible endpoint follows the topology")
	assert_eq(lab.session.equipment.size(), 3)
	_event(point, true)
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
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 1
	drag.position = event.position + Vector2(30, 0)
	lab.subviewport.push_input(drag)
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

func test_unselected_connected_post_creates_wire_and_selected_post_click_reconnects() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminals: Dictionary = lab.world.terminal_views()
	var start: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.first + "::a"].global_position)
	var target: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.target].global_position)
	lab.world.select_wire("")
	_event(start, true)
	_event(start, false)
	assert_eq(lab.world.pending_terminal, f.first + "::a", "unselected connected posts still start new wires")
	assert_false(lab.world.endpoint_drag.active)
	_event(target, true)
	_event(target, false)
	assert_eq(lab.electricity.circuit.wires.size(), 2)
	lab.world.select_wire(f.wire)
	_event(start, true)
	_event(start, false)
	assert_true(lab.world.endpoint_drag.awaiting_target)
	_event(target, true)
	_event(target, false)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.target)
	assert_eq(lab.electricity.circuit.wires.size(), 2, "click reconnection preserves the wire ID and wire count")
	assert_eq(lab.world.wires[f.wire].to_position, terminals[f.target].global_position)
	assert_false(lab.world.endpoint_drag.active)

func test_release_uses_final_position_even_without_last_motion_and_root_fallback_commits() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminals: Dictionary = lab.world.terminal_views()
	var start: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.first + "::a"].global_position)
	var target: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.target].global_position)
	_event(start, true)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = start + Vector2(40, -40)
	lab.subviewport.push_input(motion)
	_event(target, false)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.target, "release must not use a stale hover")
	_event(target, true)
	motion.position = target + Vector2(40, -40)
	lab.subviewport.push_input(motion)
	# Exercise the actual composition-root fallback when a child release is lost.
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = lab.viewport_container.global_position + start * lab.viewport_container.size / Vector2(lab.subviewport.size)
	lab._input(release)
	await wait_physics_frames(2)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.first + "::a")
	assert_eq(lab.world.wires[f.wire].to_position, terminals[f.first + "::a"].global_position)
	assert_false(lab.world.primary_active)

func test_connected_cap_shows_hand_only_after_selecting_wire_and_escape_restores() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminal: TerminalView = lab.world.terminal_views()[f.first + "::a"]
	var cap: Vector2 = lab.world.rig.camera.unproject_position(terminal.global_position + Vector3(0, 0.012, 0))
	lab.world.pointer = cap
	lab._update_endpoint_cursor()
	assert_eq(lab.viewport_container.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND)
	_event(cap, true)
	_event(cap, false)
	assert_true(lab.world.endpoint_drag.active)
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	lab.subviewport.push_input(escape)
	assert_false(lab.world.endpoint_drag.active)
	assert_true(lab.world.wires[f.wire].visible)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.first + "::a")
	lab.world.select_wire("")
	lab._update_endpoint_cursor()
	assert_eq(lab.viewport_container.mouse_default_cursor_shape, Control.CURSOR_ARROW)

func test_root_viewport_routes_mouse_press_motion_and_release_to_rewire() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminals: Dictionary = lab.world.terminal_views()
	var start: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.first + "::a"].global_position)
	var target: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.target].global_position)
	var offset: Vector2 = lab.viewport_container.global_position
	var scale_factor: Vector2 = lab.viewport_container.size / Vector2(lab.subviewport.size)
	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.position = offset + start * scale_factor
	button.global_position = button.position
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	lab.get_viewport().push_input(button)
	assert_eq(lab.world.endpoint_drag.candidate, f.wire)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = offset + target * scale_factor
	motion.global_position = motion.position
	motion.relative = (target - start) * scale_factor
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	lab.get_viewport().push_input(motion)
	button.position = motion.position
	button.global_position = motion.position
	button.pressed = false
	lab.get_viewport().push_input(button)
	await wait_physics_frames(2)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.target)
	assert_eq(lab.world.wires[f.wire].to_position, terminals[f.target].global_position)
	assert_false(lab.world.endpoint_drag.active)

func test_shared_post_edits_only_selected_wire_and_release_without_motion_is_valid() -> void:
	var f: Dictionary = _rewire_start()
	var extra: String = lab.electricity.connect_terminals(f.source + "::p", f.first + "::a", "red")
	await wait_physics_frames(2)
	var terminals: Dictionary = lab.world.terminal_views()
	var start: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.first + "::a"].global_position)
	var target: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.target].global_position)
	_event(start, true)
	_event(target, false)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.target)
	assert_eq(lab.electricity.circuit.wires[extra]["to"], f.first + "::a")
	assert_eq(lab.world.wires[extra].to_position, terminals[f.first + "::a"].global_position)
	assert_eq(lab.electricity.circuit.wires.size(), 2)

func test_root_touch_release_fallback_commits_and_outside_mouse_release_cancels() -> void:
	var f: Dictionary = _rewire_start()
	await wait_physics_frames(2)
	var terminals: Dictionary = lab.world.terminal_views()
	var start: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.first + "::a"].global_position)
	var target: Vector2 = lab.world.rig.camera.unproject_position(terminals[f.target].global_position)
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = 4
	touch.position = start
	touch.pressed = true
	lab.subviewport.push_input(touch)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 4
	drag.position = start + Vector2(40, -40)
	lab.subviewport.push_input(drag)
	touch.position = lab.viewport_container.global_position + target * lab.viewport_container.size / Vector2(lab.subviewport.size)
	touch.pressed = false
	lab._input(touch)
	await wait_physics_frames(2)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.target)
	assert_true(lab.world.touches.is_empty())
	_event(target, true)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = start
	lab.subviewport.push_input(motion)
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.position = Vector2(5, 5)
	release.button_index = MOUSE_BUTTON_LEFT
	lab._input(release)
	await wait_physics_frames(2)
	assert_eq(lab.electricity.circuit.wires[f.wire]["to"], f.target)
	assert_true(lab.world.wires[f.wire].visible)
	assert_false(lab.world.primary_active)
