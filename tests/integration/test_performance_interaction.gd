extends GutTest
const LAB_SCENE: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control

func before_each() -> void:
	lab = LAB_SCENE.instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(3)

func _add(kind: StringName) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			var item: EquipmentState = lab.session.add_equipment(definition)
			lab.session.move_equipment(item.id, Vector3.ZERO)
			return item
	return null

func _press(point: Vector2, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.pressed = down
	event.button_index = MOUSE_BUTTON_LEFT
	lab.subviewport.push_input(event)

func _motion(point: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = point
	lab.subviewport.push_input(event)

func test_both_knives_drag_to_contact_snap_and_cancel_restore() -> void:
	for kind: StringName in [&"switch", &"spdt"]:
		var item: EquipmentState = _add(kind)
		lab.world.rig.distance = 0.32
		lab.world.rig.azimuth = 0.2
		lab.world.rig.update_pose()
		await wait_physics_frames(2)
		var view: EquipmentView = lab.world.views[item.id]
		var start: Vector2 = lab.world._knife_screen(item.id, view.switch_pivot.rotation.z)
		_press(start, true)
		assert_eq(lab.world.pressed_knife, item.id)
		var end: Vector2 = lab.world._knife_screen(item.id, deg_to_rad(5.0))
		_motion(end)
		var c: CircuitComponent = lab.electricity.circuit.components[item.id]
		assert_true(c.parameters.get("closed", false) if kind == &"switch" else c.parameters.get("throw", 0) == 2)
		assert_almost_eq(view.switch_pivot.rotation.z, 0.0, 1e-7, "magnetic snap exactly onto contact")
		_press(end, false)
		assert_eq(item.position, Vector3.ZERO, "knife drag must not move body")
		start = lab.world._knife_screen(item.id, 0.0)
		_press(start, true)
		_motion(lab.world._knife_screen(item.id, PI / 2.0))
		c = lab.electricity.circuit.components[item.id]
		assert_false(c.parameters.get("closed", false) if kind == &"switch" else c.parameters.get("throw", 0) != 0, "break before make")
		lab.world.cancel_interaction()
		c = lab.electricity.circuit.components[item.id]
		assert_true(c.parameters.get("closed", false) if kind == &"switch" else c.parameters.get("throw", 0) == 2, "cancel restores pre-drag state")
		if kind == &"spdt":
			_press(lab.world._knife_screen(item.id, 0.0), true)
			end = lab.world._knife_screen(item.id, PI - deg_to_rad(4.0))
			_motion(end)
			_press(end, false)
			c = lab.electricity.circuit.components[item.id]
			assert_eq(c.parameters.get("throw", 0), 1)
			assert_almost_eq(view.switch_pivot.rotation.z, PI, 1e-7)
		lab.session.remove_equipment(item.id)

func test_idle_stops_redrawing_camera_and_effects_wake_up_native_resolution_preserved() -> void:
	await wait_seconds(0.25)
	var before: int = lab.render_requests
	await wait_physics_frames(6)
	assert_eq(lab.render_requests, before, "static viewport does not rerender 3D")
	lab.world.rig.zoom(1.0)
	await wait_physics_frames(2)
	assert_gt(lab.render_requests, before)
	assert_eq(lab.subviewport.msaa_3d, Viewport.MSAA_4X)
	assert_eq(lab.viewport_container.stretch_shrink, 1)
	lab._change_quality(2)
	assert_eq(lab.subviewport.msaa_3d, Viewport.MSAA_8X)
	lab._change_quality(0)
	assert_eq(lab.subviewport.msaa_3d, Viewport.MSAA_2X)
	var source: EquipmentState = _add(&"supply")
	var view: EquipmentView = lab.world.views[source.id]
	view.set_fault(true)
	assert_true(lab.world.has_animation(), "fault effect continues rendering")
	assert_not_null(view.fault_effect.audio.stream)
	assert_false(view.fault_effect.flash.visible, "battery has no explosion")
	assert_true(view.hazard_label.text.contains("已损坏"))
	assert_almost_eq(view.fault_effect.audio.stream.get_length(), 0.7, 0.001)

func test_one_click_replacement_preserves_equipment_and_wires_and_fault_can_recur() -> void:
	var source: EquipmentState = _add(&"supply")
	var id: String = lab.electricity.connect_terminals(source.id + "::p", source.id + "::n")
	lab.electricity.flush()
	lab.electricity.advance(4.0)
	lab.session.select(source.id)
	assert_true(lab.replace_button.visible)
	assert_true(lab.world.views[source.id].failed)
	lab.replace_button.pressed.emit()
	assert_false(lab.world.views[source.id].failed)
	assert_true(lab.electricity.circuit.wires.has(id))
	assert_true(lab.session.equipment.has(source.id))
	assert_eq(lab.electricity.circuit.components[source.id].value("voltage", 0.0), 3.0)
	lab.electricity.flush()
	lab.electricity.advance(4.0)
	assert_true(lab.world.views[source.id].failed)

func test_meter_failure_is_one_shot_freezes_pointer_and_replacement_recovers() -> void:
	var meter: EquipmentState = _add(&"ammeter")
	var view: EquipmentView = lab.world.views[meter.id]
	view.set_meter(1.8, 0.6)
	view.set_fault(true)
	var effect: LampBurnEffect = view.fault_effect
	assert_eq(effect.kind, "meter")
	assert_almost_eq(effect.audio.stream.get_length(), 0.35, 0.001)
	var angle: float = view.meter_pivot.rotation.z
	view.advance_meter(0.1)
	view.set_meter(0.0, 0.6)
	assert_eq(view.meter_pivot.rotation.z, angle)
	view.set_fault(true)
	assert_eq(view.fault_effect, effect)
	view.set_fault(false)
	view.set_meter(0.0, 0.6)
	view.advance_meter(3.0)
	assert_eq(view.meter_pivot.rotation.z, 0.0)
	assert_false(view.hazard_label.visible)

func test_touch_drags_rotated_knife_and_second_finger_cancels_without_switching() -> void:
	var item: EquipmentState = _add(&"spdt")
	lab.session.rotate_equipment(item.id, PI / 4.0)
	lab.world.rig.distance = 0.35
	lab.world.rig.update_pose()
	await wait_physics_frames(2)
	var start: Vector2 = lab.world._knife_screen(item.id, PI / 2.0)
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = 4
	event.pressed = true
	event.position = start
	lab.subviewport.push_input(event)
	assert_eq(lab.world.pressed_knife, item.id)
	var motion: InputEventScreenDrag = InputEventScreenDrag.new()
	motion.index = 4
	motion.position = lab.world._knife_screen(item.id, 0.0)
	motion.relative = motion.position - start
	lab.subviewport.push_input(motion)
	assert_eq(lab.electricity.circuit.components[item.id].parameters.get("throw", 0), 2)
	event.index = 5
	event.position += Vector2(70, 0)
	lab.subviewport.push_input(event)
	assert_eq(lab.electricity.circuit.components[item.id].parameters.get("throw", 0), 0, "two-finger camera gesture restores initial state")
	assert_true(lab.world.touch_gesture)

func test_heating_cools_and_fault_ui_is_visible_before_damage() -> void:
	var source: EquipmentState = _add(&"supply")
	lab.session.select(source.id)
	var id: String = lab.electricity.connect_terminals(source.id + "::p", source.id + "::n")
	lab.electricity.flush()
	lab.electricity.advance(2.0)
	assert_true(lab.fault_state.visible)
	assert_true(lab.fault_state.text.contains("50%"))
	assert_true(lab.fault_state.text.contains("非真实温度"))
	var view: EquipmentView = lab.world.views[source.id]
	assert_gt(view.heat_surfaces.size(), 0)
	assert_gt(view.heat_surfaces[0].emission_energy_multiplier, 0.0)
	lab.electricity.remove_wire(id)
	lab.electricity.flush()
	lab.electricity.advance(4.0)
	assert_false(lab.fault_state.visible)
	assert_false(view.hazard_label.visible)
	assert_false(view.heat_surfaces[0].emission_enabled)
