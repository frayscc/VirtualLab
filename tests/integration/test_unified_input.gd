extends GutTest
## Native screen events exercise production viewport routes, not OS touch hardware.
const LAB_SCENE: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control

func before_each() -> void:
	lab = LAB_SCENE.instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(3)

func _add(kind: StringName, at: Vector3 = Vector3.ZERO) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			var item: EquipmentState = lab.session.add_equipment(definition)
			lab.session.move_equipment(item.id, at)
			return item
	return null

func _screen(point: Vector3) -> Vector2:
	return lab.world.rig.camera.unproject_position(point)

func _touch(index: int, point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	lab.subviewport.push_input(event)

func _drag(index: int, from: Vector2, to: Vector2) -> void:
	var event: InputEventScreenDrag = InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - from
	lab.subviewport.push_input(event)

func _mouse(point: Vector2, pressed: bool, device: int = 0) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.pressed = pressed
	event.button_index = MOUSE_BUTTON_LEFT
	event.device = device
	lab.subviewport.push_input(event)

func _close_camera() -> void:
	lab.world.rig.distance = 0.4
	lab.world.rig.azimuth = 0.0
	lab.world.rig.update_pose()

func test_touch_connects_without_mode_and_emulated_mouse_does_not_duplicate() -> void:
	var a: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var b: EquipmentState = _add(&"bulb", Vector3(0.2, 0, 0))
	await wait_physics_frames(2)
	var start: TerminalView = lab.world.views[a.id].terminals.p
	var end: TerminalView = lab.world.views[b.id].terminals.a
	var screen: Vector2 = _screen(start.global_position)
	_touch(4, screen, true)
	assert_eq(lab.world.pending_terminal, "", "touch action waits until release, allowing a second finger")
	_touch(4, screen, false)
	assert_eq(lab.world.pending_terminal, start.terminal_id)
	assert_true(start.marker.visible, "selected post has a circular indicator")
	_mouse(screen, true, InputEvent.DEVICE_ID_EMULATION)
	_mouse(screen, false, InputEvent.DEVICE_ID_EMULATION)
	assert_eq(lab.world.pending_terminal, start.terminal_id)
	_touch(7, _screen(end.global_position), true)
	_touch(7, _screen(end.global_position), false)
	assert_eq(lab.electricity.circuit.wires.size(), 1)
	assert_eq(lab.world.pending_terminal, "")
	var wire: WireView = lab.world.wires.values()[0]
	assert_eq(wire.from_position, start.global_position)
	assert_eq(start.position, Vector3(0, 0.004, 0), "wire is anchored under the plastic cap")

func test_mouse_body_drag_keeps_viewport_size_until_release() -> void:
	var item: EquipmentState = _add(&"supply")
	lab.session.select("")
	await wait_physics_frames(3)
	var size_before: Vector2i = lab.subviewport.size
	var at: Vector2 = _screen(Vector3(0, 0.06, 0))
	_mouse(at, true)
	await wait_physics_frames(2)
	assert_eq(lab.subviewport.size, size_before, "opening properties cannot change coordinates mid-drag")
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at + Vector2(60, 20)
	event.relative = Vector2(60, 20)
	lab.subviewport.push_input(event)
	assert_gt(item.position.length(), 0.01)
	_mouse(event.position, false)
	await wait_physics_frames(2)
	assert_true(lab.inspector_panel.visible)
	assert_false(lab.world.primary_active)
	lab.session.select("")
	await wait_physics_frames(2)
	size_before = lab.subviewport.size
	at = _screen(item.position + Vector3(0, 0.06, 0))
	_touch(1, at, true)
	_touch(2, at + Vector2(100, 0), true)
	await wait_physics_frames(2)
	assert_eq(lab.subviewport.size, size_before, "second finger must not open a sidebar mid-gesture")
	_touch(1, at, false)
	_touch(2, at, false)
	await wait_physics_frames(2)
	assert_true(lab.inspector_panel.visible)

func test_touch_body_drag_and_outside_release_clear_capture() -> void:
	var item: EquipmentState = _add(&"supply")
	await wait_physics_frames(2)
	var at: Vector2 = _screen(Vector3(0, 0.06, 0))
	_touch(2, at, true)
	_drag(2, at, at + Vector2(70, 20))
	assert_gt(item.position.length(), 0.01)
	var release: InputEventScreenTouch = InputEventScreenTouch.new()
	release.index = 2
	release.position = Vector2(20, 200)
	get_viewport().push_input(release)
	await wait_physics_frames(2)
	assert_eq(lab.world.drag_id, "")
	assert_true(lab.world.touches.is_empty())
	assert_false(lab.world.primary_active)

func test_empty_one_finger_orbits_and_two_fingers_pan_and_zoom() -> void:
	var a: Vector2 = Vector2(180, 170)
	var b: Vector2 = Vector2(380, 170)
	var azimuth: float = lab.world.rig.azimuth
	_touch(1, a, true)
	_drag(1, a, a + Vector2(30, 0))
	assert_ne(lab.world.rig.azimuth, azimuth)
	_touch(1, a, false)
	_touch(1, a, true)
	_touch(3, b, true)
	var distance: float = lab.world.rig.distance
	var target: Vector3 = lab.world.rig.target
	_drag(3, b, b + Vector2(90, 20))
	assert_lt(lab.world.rig.distance, distance)
	assert_ne(lab.world.rig.target, target)
	assert_true(lab.world.rig.camera.position.is_finite())
	_touch(1, a, false)
	var pose: Vector3 = lab.world.rig.camera.position
	_drag(3, b, b + Vector2(140, 20))
	assert_eq(lab.world.rig.camera.position, pose, "remaining finger must not suddenly start a drag")
	_touch(3, b, false)
	assert_false(lab.world.touch_gesture)

func test_second_finger_and_canceled_touch_do_not_wire() -> void:
	var item: EquipmentState = _add(&"bulb")
	_close_camera()
	await wait_physics_frames(2)
	var at: Vector2 = _screen(lab.world.views[item.id].terminals.a.global_position)
	_touch(1, at, true)
	_touch(2, at + Vector2(120, 0), true)
	_touch(1, at, false)
	_touch(2, at, false)
	assert_eq(lab.world.pending_terminal, "")
	_touch(1, at, true)
	_touch(1, at, false, true)
	assert_eq(lab.world.pending_terminal, "")
	assert_eq(lab.electricity.circuit.wires.size(), 0)

func test_touch_switch_tap_toggles_but_pinch_start_does_not() -> void:
	var item: EquipmentState = _add(&"switch")
	_close_camera()
	await wait_physics_frames(2)
	var at: Vector2 = _screen(lab.world.views[item.id].switch_pivot.to_global(Vector3(0.04, 0, 0)))
	_touch(0, at, true)
	assert_false(lab.electricity.circuit.components[item.id].parameters.closed)
	_touch(2, at + Vector2(120, 0), true)
	_touch(0, at, false)
	_touch(2, at, false)
	assert_false(lab.electricity.circuit.components[item.id].parameters.closed)
	_touch(0, at, true)
	_touch(0, at, false)
	assert_true(lab.electricity.circuit.components[item.id].parameters.closed)

func test_expanded_slider_pickup_visual_response_and_batched_parameters() -> void:
	var item: EquipmentState = _add(&"rheostat")
	_close_camera()
	await wait_physics_frames(2)
	var view: EquipmentView = lab.world.views[item.id]
	var center: Vector2 = _screen(view.slider.to_global(Vector3(0, 0.007, 0)))
	var at: Vector2 = center + Vector2(0, -24)
	assert_true(lab.world.pick_slider(item.id, at))
	_mouse(at, true)
	assert_eq(lab.world.slider_drag, item.id)
	var old: float = lab.electricity.circuit.components[item.id].value("position", -1)
	var count: Array[int] = [0]
	lab.electricity.component_changed.connect(func(_id: String) -> void: count[0] += 1)
	for offset: float in [5.0, 10.0, 15.0, 20.0]:
		var event: InputEventMouseMotion = InputEventMouseMotion.new()
		event.position = at + Vector2(offset, 0)
		lab.subviewport.push_input(event)
	assert_ne(view.slider.position.x, 0.0, "visual handle responds without waiting for a solve")
	assert_eq(lab.electricity.circuit.components[item.id].value("position", -1), old)
	assert_eq(count[0], 0, "high frequency pointer events do not refresh electrical UI repeatedly")
	lab.world.flush_slider_change()
	assert_eq(count[0], 1)
	assert_gt(lab.electricity.circuit.components[item.id].value("position", -1), old)
	_mouse(at, false)
	assert_eq(count[0], 1)
	assert_eq(item.position, Vector3.ZERO)

func test_touch_rotated_slider_reaches_zero_and_full_resistance() -> void:
	var item: EquipmentState = _add(&"rheostat")
	lab.session.rotate_equipment(item.id, 0.7)
	_close_camera()
	await wait_physics_frames(2)
	var view: EquipmentView = lab.world.views[item.id]
	for edge: float in [-0.046, 0.046]:
		var at: Vector2 = _screen(view.slider.to_global(Vector3(0, 0.007, 0)))
		_touch(8, at, true)
		assert_eq(lab.world.slider_drag, item.id)
		var end: Vector2 = _screen(view.to_global(Vector3(edge, 0.053, 0)))
		_drag(8, at, end)
		_touch(8, end, false)
		assert_eq(lab.electricity.circuit.components[item.id].value("position", -1), 0.0 if edge < 0 else 1.0)
	assert_eq(item.position, Vector3.ZERO)

func test_cancel_button_and_reading_return_work_without_keyboard() -> void:
	var item: EquipmentState = _add(&"voltmeter")
	lab.world.click_terminal(item.id + "::common")
	lab.find_child("CancelConnection", true, false).pressed.emit()
	assert_eq(lab.world.pending_terminal, "")
	lab.session.select(item.id)
	lab.find_child("ReadMeter", true, false).pressed.emit()
	assert_true(lab.world.reading_mode)
	assert_true(lab.return_toolbar.visible)
	lab.return_toolbar.pressed.emit()
	assert_false(lab.world.reading_mode)
	assert_false(lab.return_toolbar.visible)
	assert_null(lab.find_child("WiringMode", true, false), "there is no placement/wiring toggle")

func test_switch_posts_connect_without_operating_the_knife() -> void:
	var item: EquipmentState = _add(&"switch")
	_close_camera()
	await wait_physics_frames(2)
	for closed: bool in [false, true]:
		lab.electricity.set_parameter(item.id, "closed", closed)
		for terminal: TerminalView in lab.world.views[item.id].terminals.values():
			var at: Vector2 = _screen(terminal.global_position)
			_touch(1, at, true)
			_touch(1, at, false)
			assert_eq(lab.world.pending_terminal, terminal.terminal_id)
			assert_eq(lab.electricity.circuit.components[item.id].parameters.closed, closed)
			lab.world.cancel_connection()

func test_focus_loss_releases_native_touch_and_commits_latest_slider_value() -> void:
	var item: EquipmentState = _add(&"rheostat")
	_close_camera()
	await wait_physics_frames(2)
	var view: EquipmentView = lab.world.views[item.id]
	var at: Vector2 = _screen(view.slider.to_global(Vector3(0, 0.007, 0)))
	_touch(0, at, true)
	_drag(0, at, at + Vector2(20, 0))
	lab.get_window().focus_exited.emit()
	assert_true(lab.world.touches.is_empty())
	assert_eq(lab.world.slider_drag, "")
	assert_eq(lab.world.queued_slider, "")
	assert_gt(lab.electricity.circuit.components[item.id].value("position", -1), 0.5)
	assert_false(lab.world.primary_active)

func test_root_viewport_forwards_native_touch_to_the_3d_region() -> void:
	var item: EquipmentState = _add(&"supply")
	await wait_physics_frames(3)
	var at: Vector2 = _screen(Vector3(0, 0.06, 0)) + lab.viewport_container.global_position
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = 5
	event.position = at
	event.pressed = true
	get_viewport().push_input(event)
	assert_eq(lab.world.drag_id, item.id, "the real SubViewportContainer forwards native screen input")
	var motion: InputEventScreenDrag = InputEventScreenDrag.new()
	motion.index = 5
	motion.position = at + Vector2(70, 20)
	motion.relative = Vector2(70, 20)
	get_viewport().push_input(motion)
	assert_gt(item.position.length(), 0.01)
	event.pressed = false
	event.position = motion.position
	get_viewport().push_input(event)
	await wait_physics_frames(2)
	assert_true(lab.world.touches.is_empty())
	assert_false(lab.world.primary_active)
