extends GutTest
const LAB_SCENE: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control

func before_each() -> void:
	lab = LAB_SCENE.instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(3)

func test_library_button_and_properties_and_delete_are_connected() -> void:
	var add: Button = lab.find_child("Add_supply", true, false)
	add.pressed.emit()
	assert_eq(lab.session.equipment.size(), 1)
	var id: String = lab.session.selected_id
	assert_true(lab.world.views.has(id))
	assert_true(lab.properties.text.contains("干电池"))
	assert_true(lab.world.views[id].selection_ring.visible)
	lab.find_child("DeleteEquipment", true, false).pressed.emit()
	assert_eq(lab.session.equipment.size(), 1, "confirmation prevents accidental deletion")
	lab.classroom.confirm.confirmed.emit()
	await wait_physics_frames(2)
	assert_eq(lab.session.equipment.size(), 0)
	assert_eq(lab.world.views.size(), 0)
	assert_true(lab.delete_button.disabled)

func test_ray_pick_and_mouse_drag_and_keyboard_rotation() -> void:
	var item: EquipmentState = lab.session.add_equipment(EquipmentCatalog.definitions()[0])
	lab.session.move_equipment(item.id, Vector3.ZERO)
	await wait_physics_frames(3)
	var camera: Camera3D = lab.world.rig.camera
	var screen: Vector2 = camera.unproject_position(Vector3(0, 0.06, 0))
	assert_eq(lab.world.pick_equipment(screen), item.id)
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = screen
	lab.subviewport.push_input(press)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = screen + Vector2(60, 20)
	motion.relative = Vector2(60, 20)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	lab.subviewport.push_input(motion)
	assert_gt(item.position.length(), 0.01, "viewport mouse events move domain state")
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = motion.position
	lab.subviewport.push_input(release)
	assert_eq(lab.world.drag_id, "")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_R
	key.pressed = true
	lab.subviewport.push_input(key)
	assert_almost_eq(item.yaw, PI / 4.0, 0.000001)

func test_camera_bounds_and_reset() -> void:
	var rig: OrbitCamera = lab.world.rig
	rig.orbit(Vector2(80, -1000))
	rig.zoom(100)
	rig.pan(Vector2(10000, 10000))
	assert_almost_eq(rig.elevation, 0.25, 0.000001)
	assert_almost_eq(rig.distance, 0.18, 0.000001)
	assert_true(rig.camera.position.is_finite())
	lab.find_child("ResetCamera", true, false).pressed.emit()
	assert_eq(rig.target, Vector3.ZERO)
	assert_eq(rig.distance, 2.15)

func test_reset_confirmation_and_all_views_removed() -> void:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		lab.session.add_equipment(definition)
	lab.find_child("ResetTable", true, false).pressed.emit()
	assert_true(lab.reset_dialog.visible)
	assert_eq(lab.session.equipment.size(), 13, "opening dialog does not delete")
	lab.reset_dialog.confirmed.emit()
	await wait_physics_frames(2)
	assert_eq(lab.world.views.size(), 0)
	assert_eq(lab.session.selected_id, "")

func test_camera_mouse_and_trackpad_event_routes() -> void:
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	lab.subviewport.push_input(wheel)
	assert_almost_eq(lab.world.rig.distance, 2.15 * 0.9, 0.000001)
	var pan: InputEventPanGesture = InputEventPanGesture.new()
	pan.delta = Vector2(0, 4)
	lab.subviewport.push_input(pan)
	assert_almost_eq(lab.world.rig.distance, 2.15, 0.000001)
	var right: InputEventMouseButton = InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	lab.subviewport.push_input(right)
	await wait_physics_frames(2)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(10, 0)
	lab.subviewport.push_input(motion)
	assert_almost_eq(lab.world.rig.azimuth, 0.35 - 0.08, 0.000001)
	right.pressed = false
	lab.subviewport.push_input(right)
	var middle: InputEventMouseButton = InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	middle.pressed = true
	lab.subviewport.push_input(middle)
	lab.subviewport.push_input(motion)
	assert_gt(lab.world.rig.target.length(), 0.0)

func test_release_over_side_panel_cancels_drag() -> void:
	var item: EquipmentState = lab.session.add_equipment(EquipmentCatalog.definitions()[0])
	lab.world.drag_id = item.id
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = Vector2(50, 250)
	get_viewport().push_input(release)
	await wait_physics_frames(2)
	assert_eq(lab.world.drag_id, "")

func test_battery_count_changes_model_without_changing_identity_or_other_supplies() -> void:
	lab.find_child("Add_supply", true, false).pressed.emit()
	var first: EquipmentState = lab.session.equipment[lab.session.selected_id]
	assert_eq(first.definition.variant, &"2", "left library adds dry cells without count selector")
	assert_null(lab.find_child("SupplyCellChoice", true, false))
	lab.cell_count.item_selected.emit(0)
	assert_eq(first.definition.variant, &"1")
	lab.find_child("Add_supply", true, false).pressed.emit()
	var second: EquipmentState = lab.session.equipment[lab.session.selected_id]
	lab.cell_count.item_selected.emit(3)
	assert_eq(second.definition.variant, &"4")
	lab.session.select(first.id)
	for count: int in range(1, 5):
		lab.cell_count.item_selected.emit(count - 1)
		await wait_physics_frames(2)
		assert_eq(lab.session.selected_id, first.id)
		assert_eq(lab.session.equipment.size(), 2)
		assert_eq(second.definition.variant, &"4")
		assert_eq(first.definition.variant, StringName(str(count)))
		assert_true(lab.world.views[first.id].selection_ring.visible)
		var cells: Array[Node] = lab.world.views[first.id].model.find_children("*__Cell_?", "Node3D", true, false)
		assert_eq(cells.size(), count)
		assert_eq(lab.cell_count.selected, count - 1)
	lab.session.select(second.id)
	assert_eq(lab.cell_count.selected, 3)

func test_focus_mode_returns_space_without_losing_selection() -> void:
	var item: EquipmentState = lab.session.add_equipment(EquipmentCatalog.definitions()[0])
	await wait_physics_frames(3)
	var initial_width: float = lab.viewport_container.size.x
	assert_true(lab.inspector_panel.visible)
	lab.find_child("FocusWorkspace", true, false).pressed.emit()
	await wait_physics_frames(3)
	assert_false(lab.library_panel.visible)
	assert_false(lab.inspector_panel.visible)
	assert_gt(lab.viewport_container.size.x, initial_width + 300.0)
	assert_eq(lab.session.selected_id, item.id)
	lab.find_child("FocusWorkspace", true, false).pressed.emit()
	await wait_physics_frames(3)
	assert_true(lab.library_panel.visible)
	assert_true(lab.inspector_panel.visible)

func test_4k_layout_preserves_native_3d_pixels_and_large_workspace() -> void:
	var host: SubViewport = SubViewport.new()
	host.size = Vector2i(3840, 2160)
	add_child_autofree(host)
	var large_lab: Control = LAB_SCENE.instantiate()
	host.add_child(large_lab)
	await wait_physics_frames(5)
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "disabled")
	assert_eq(large_lab.subviewport.size, Vector2i(large_lab.viewport_container.size))
	assert_gt(large_lab.subviewport.size.x, 3500)
	assert_gt(large_lab.subviewport.size.y, 1944, "at least 90% of 4K height despite document toolbar")
	assert_false(large_lab.inspector_panel.visible)
	assert_eq(large_lab.subviewport.msaa_3d, Viewport.MSAA_4X)
