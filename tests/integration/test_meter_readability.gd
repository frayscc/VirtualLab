extends GutTest
const LAB: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control

func before_each() -> void:
	# Headless Window is 64x64; use a real classroom-sized GUI viewport.
	var host: SubViewport = SubViewport.new()
	host.size = Vector2i(1280, 900)
	add_child_autofree(host)
	lab = LAB.instantiate()
	host.add_child(lab)
	await wait_physics_frames(3)

func _meter(kind: StringName) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			return lab.session.add_equipment(definition)
	return null

func test_arbitrary_resistance_edit_updates_live_label_and_survives_reload() -> void:
	var item: EquipmentState = lab.session.add_equipment(EquipmentCatalog.resistor_definition(10))
	lab.session.select(item.id)
	for value: float in [6.0, 6.3, 17.2, 99.9]:
		lab.parameter_input.value = value
		assert_almost_eq(lab.electricity.circuit.components[item.id].value("resistance", -1), value, 1e-9)
		var nameplate: Label3D = lab.world.views[item.id].nameplate
		assert_true(nameplate.text.contains(str(value).trim_suffix(".0") + " Ω"))
		assert_true(nameplate.is_visible_in_tree())
		assert_eq(nameplate.font, load("res://assets/fonts/NotoSansSC.ttf"))
		assert_gt(nameplate.font.get_string_size(nameplate.text).x, 0.0)
		var baked: Node3D = lab.world.views[item.id].model.find_child("*__resistor_label", true, false)
		assert_not_null(baked)
		assert_false(baked.visible, "old 10-ohm texture must not cover the edited value")
	var path: String = "user://readability-regression.vlab"
	lab.classroom.save_path(path)
	assert_true(lab.classroom.load_path(path))
	DirAccess.remove_absolute(path)
	assert_almost_eq(lab.electricity.circuit.components[item.id].value("resistance", -1), 99.9, 1e-9)
	assert_true(lab.world.views[item.id].nameplate.text.contains("99.9 Ω"))

func test_floating_dial_is_opt_in_per_meter_and_uses_the_animated_needle() -> void:
	for kind: StringName in [&"ammeter", &"voltmeter", &"galvanometer"]:
		var item: EquipmentState = _meter(kind)
		lab.session.select(item.id)
		assert_true(lab.show_meter_dial.visible)
		assert_false(lab.show_meter_dial.button_pressed)
		assert_false(lab.show_readings.button_pressed)
		lab.show_meter_dial.button_pressed = true
		assert_true(lab.meter_readouts.readouts.has(item.id))
		var overlay: MeterReadout = lab.meter_readouts.readouts[item.id]
		var view: EquipmentView = lab.world.views[item.id]
		view.set_meter(0.5, 1.0)
		view.advance_meter(0.07)
		overlay.sync_needle()
		assert_almost_eq(overlay.needle_angle, view.meter_pivot.rotation.z, 1e-9, "same inertia, no independent pointer simulation")
		assert_ne(overlay.needle_angle, view.meter_target)
		view.advance_meter(3.0)
		overlay.sync_needle()
		var points: PackedVector2Array = overlay.needle_points()
		var angle: float = deg_to_rad(60.0 if kind == &"galvanometer" else 76.0)
		var difference: Vector2 = points[1] - points[0]
		assert_almost_eq(difference.x / overlay.size.x, cos(angle) * 0.041 / 0.086, 1e-6)
		assert_almost_eq(difference.y / overlay.size.y, -2 * sin(angle) * 0.041 / 0.077, 1e-6)
		assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		lab.show_meter_dial.button_pressed = false
		assert_false(lab.meter_readouts.readouts.has(item.id))

func test_overlay_cleanup_and_reading_closeup_do_not_leave_stale_dials() -> void:
	var item: EquipmentState = _meter(&"voltmeter")
	lab.meter_readouts.set_enabled(item.id, true)
	lab.world.reading_mode = true
	lab.meter_readouts.refresh()
	assert_false(lab.meter_readouts.readouts[item.id].is_visible_in_tree())
	lab.world.reading_mode = false
	lab.session.remove_equipment(item.id)
	lab.meter_readouts.refresh()
	assert_false(lab.meter_readouts.readouts.has(item.id))

func test_lower_left_help_contains_mouse_touch_and_selected_wire_rules() -> void:
	var guide: Label = lab.viewport_container.get_node("OperationGuide")
	assert_true(guide.text.contains("键鼠"))
	assert_true(guide.text.contains("触屏"))
	assert_true(guide.text.contains("先选导线"))
	assert_true(guide.text.contains("双指平移/缩放"))
	assert_eq(guide.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(guide.anchor_bottom, 1.0)

func test_automatic_overlay_update_matches_spring_on_every_rendered_frame() -> void:
	var item: EquipmentState = _meter(&"galvanometer")
	var view: EquipmentView = lab.world.views[item.id]
	lab.meter_readouts.set_enabled(item.id, true)
	view.set_meter(-0.00015, 0.0003)
	for frame: int in range(6):
		await wait_process_frames(1)
		assert_almost_eq(lab.meter_readouts.readouts[item.id].needle_angle, view.meter_pivot.rotation.z, 1e-9)
	view.set_fault(true)
	await wait_process_frames(2)
	assert_true(lab.meter_readouts.readouts[item.id].last_failed)

func test_actual_root_mouse_route_toggles_selected_meter_overlay() -> void:
	var item: EquipmentState = _meter(&"ammeter")
	lab.session.select(item.id)
	await wait_physics_frames(3)
	var scroll: ScrollContainer = lab.show_meter_dial.get_parent().get_parent().get_parent()
	scroll.ensure_control_visible(lab.show_meter_dial)
	await wait_physics_frames(2)
	var point: Vector2 = lab.show_meter_dial.get_global_rect().get_center()
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	lab.get_viewport().push_input(motion)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	lab.get_viewport().push_input(event)
	event.pressed = false
	lab.get_viewport().push_input(event)
	await wait_physics_frames(2)
	assert_true(lab.show_meter_dial.button_pressed)
	assert_true(lab.meter_readouts.readouts.has(item.id))
	assert_false(lab.show_readings.button_pressed, "enlarging a dial never reveals a numerical answer")

func test_three_docked_dials_have_two_to_one_shape_and_preserve_instruction_space() -> void:
	for kind: StringName in [&"ammeter", &"voltmeter", &"galvanometer"]:
		var item: EquipmentState = _meter(kind)
		lab.meter_readouts.set_enabled(item.id, true)
	await wait_process_frames(5)
	var boxes: Array[Rect2] = []
	for readout: MeterReadout in lab.meter_readouts.readouts.values():
		var box: Rect2 = readout.get_global_rect()
		assert_almost_eq(readout.size.x / readout.size.y, 2.0, 1e-6)
		assert_gte(box.position.x, lab.viewport_container.get_global_rect().end.x)
		for previous: Rect2 in boxes:
			assert_false(previous.intersects(box))
		boxes.append(box)

func test_same_type_numbers_match_physical_and_docked_faces_after_save_and_delete() -> void:
	var first: EquipmentState = _meter(&"ammeter")
	var voltage: EquipmentState = _meter(&"voltmeter")
	var second: EquipmentState = _meter(&"ammeter")
	var voltage_two: EquipmentState = _meter(&"voltmeter")
	for row: Array in [[first.id, "A1"], [second.id, "A2"], [voltage.id, "V1"], [voltage_two.id, "V2"]]:
		var view: EquipmentView = lab.world.views[row[0]]
		assert_eq(view.meter_code, row[1])
		assert_eq(view.meter_unit_label.text, row[1])
		lab.meter_readouts.set_enabled(row[0], true)
		assert_eq(lab.meter_readouts.readouts[row[0]].meter_code, row[1])
		var face: MeshInstance3D = view.meter_unit_label.get_parent()
		assert_eq(face.material_override.albedo_texture, lab.meter_readouts.readouts[row[0]].dial)
	var path: String = "user://meter-number-regression.vlab"
	lab.classroom.save_path(path)
	assert_true(lab.classroom.load_path(path))
	await wait_process_frames(3)
	assert_eq(lab.world.views[second.id].meter_unit_label.text, "A2")
	assert_eq(lab.meter_readouts.readouts[second.id].meter_code, "A2")
	lab.session.remove_equipment(first.id)
	await wait_process_frames(2)
	assert_eq(lab.world.views[second.id].meter_unit_label.text, "A1")
	assert_eq(lab.meter_readouts.readouts[second.id].meter_code, "A1")
	assert_eq(lab.world.views[voltage_two.id].meter_unit_label.text, "V2")
	DirAccess.remove_absolute(path)

func test_dock_stays_fixed_during_camera_motion_and_scrolls_without_squeezing_cards() -> void:
	for index: int in range(6):
		var item: EquipmentState = _meter(&"ammeter" if index % 2 == 0 else &"voltmeter")
		lab.meter_readouts.set_enabled(item.id, true)
	await wait_process_frames(5)
	var first: MeterReadout = lab.meter_readouts.readouts.values()[0]
	var at: Vector2 = first.get_global_rect().position
	var dimensions: Vector2 = first.size
	lab.world.rig.orbit(Vector2(200, 40))
	lab.world.rig.zoom(3)
	await wait_process_frames(3)
	assert_eq(first.get_global_rect().position, at)
	assert_eq(first.size, dimensions)
	assert_almost_eq(first.size.x / first.size.y, 2.0, 1e-6)
	assert_gt(lab.meter_readouts.get_v_scroll_bar().max_value, lab.meter_readouts.size.y)
	lab.meter_readouts.scroll_vertical = 80
	await wait_process_frames(2)
	assert_eq(lab.meter_readouts.scroll_vertical, 80)
	assert_eq(first.size, dimensions)
