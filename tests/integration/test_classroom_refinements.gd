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

func test_dial_has_ten_intervals_per_label_and_physical_pointer_alignment() -> void:
	for kind: StringName in [&"ammeter", &"voltmeter"]:
		var meter: EquipmentState = _add(kind)
		var view: EquipmentView = lab.world.views[meter.id]
		view.set_process(false)
		var texture: Texture2D = load("res://assets/textures/equipment/" + String(kind) + "_dial.png")
		var image: Image = texture.get_image()
		var centre_y: float = (0.0395 + 0.077 / 2.0 - 0.015) / 0.077 * 2048.0
		# The old second row of ticks must be absent; both ranges share the outer row.
		var shared_angle: float = deg_to_rad(100.0)
		var inner_pixel: Color = image.get_pixel(roundi(1024.0 + 0.0362 / 0.086 * 2048.0 * cos(shared_angle)), roundi(centre_y - 0.0362 / 0.077 * 2048.0 * sin(shared_angle)))
		assert_gt(inner_pixel.r, 0.8, "no duplicate inner tick row")
		for i: int in range(21):
			var angle: float = deg_to_rad(112.0 - float(i) * 1.2)
			var pixel: Color = image.get_pixel(roundi(1024.0 + 0.0415 / 0.086 * 2048.0 * cos(angle)), roundi(centre_y - 0.0415 / 0.077 * 2048.0 * sin(angle)))
			assert_eq(pixel.r < 0.3, i % 2 == 0, "ten tick intervals, with clear gaps")
		for i: int in range(4):
			view.set_meter(float(i), 3.0)
			view.advance_meter(3.0)
			var needle: Vector3 = view.meter_pivot.basis * Vector3(cos(deg_to_rad(112.0)), sin(deg_to_rad(112.0)), 0)
			assert_almost_eq(rad_to_deg(atan2(needle.y, needle.x)), 112.0 - 24.0 * float(i), 0.001)
		assert_almost_eq(view.meter_pivot.position.y, 0.015, 1e-7, "asset pivot matches printed physical centre")
		assert_almost_eq(view.meter_pivot.position.z, 0.00135, 1e-7, "needle sits 0.35 mm above the printed face to limit parallax")

func test_pointer_inertia_overshoots_settles_and_is_frame_rate_independent() -> void:
	var meter: EquipmentState = _add(&"ammeter")
	var view: EquipmentView = lab.world.views[meter.id]
	view.set_process(false)
	view.set_meter(0.3, 0.6)
	assert_eq(view.meter_pivot.rotation.z, 0.0, "target update does not teleport pointer")
	var crossed: bool = false
	for frame: int in range(120):
		view.advance_meter(1.0 / 120.0)
		crossed = crossed or view.meter_pivot.rotation.z < view.meter_target
	assert_true(crossed, "visible damped overshoot")
	var fine: float = view.meter_pivot.rotation.z
	view.meter_pivot.rotation.z = 0.0
	view.meter_velocity = 0.0
	for frame: int in range(30):
		view.advance_meter(1.0 / 30.0)
	assert_almost_eq(view.meter_pivot.rotation.z, fine, 1e-6)
	view.advance_meter(2.0)
	assert_almost_eq(view.meter_pivot.rotation.z, -deg_to_rad(36.0), 1e-6)
	view.advance_meter(1e300)
	assert_true(is_finite(view.meter_pivot.rotation.z))
	view.advance_meter(INF)
	assert_almost_eq(view.meter_pivot.rotation.z, -deg_to_rad(36.0), 1e-6)
	view.set_meter(null, 0.6)
	assert_true(view.meter_pivot.visible)
	assert_eq(view.meter_velocity, 0.0)

func test_rotated_slider_mouse_drag_reaches_exact_endpoints_and_buttons_show_segments() -> void:
	var rheostat: EquipmentState = _add(&"rheostat")
	lab.session.rotate_equipment(rheostat.id, 0.7)
	await wait_physics_frames(2)
	var view: EquipmentView = lab.world.views[rheostat.id]
	lab.world.rig.distance = 0.4
	lab.world.rig.update_pose()
	for edge: float in [-0.046, 0.046]:
		var press: InputEventMouseButton = InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = lab.world.rig.camera.unproject_position(view.slider.to_global(Vector3(0, 0.007, 0)))
		lab.subviewport.push_input(press)
		assert_eq(lab.world.slider_drag, rheostat.id)
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.position = lab.world.rig.camera.unproject_position(view.to_global(Vector3(edge, 0.053, 0)))
		lab.subviewport.push_input(motion)
		press.pressed = false
		lab.subviewport.push_input(press)
		assert_eq(lab.electricity.circuit.components[rheostat.id].parameters.position, 0.0 if edge < 0.0 else 1.0)
		assert_eq(rheostat.position, Vector3.ZERO)
	lab.session.select(rheostat.id)
	lab.find_child("SliderLeft", true, false).pressed.emit()
	assert_eq(lab.slider_input.value, 0.0)
	assert_true(lab.slider_resistances.text.contains("A–滑片 0.00 Ω"))
	lab.find_child("SliderRight", true, false).pressed.emit()
	assert_eq(lab.slider_input.value, 1.0)
	assert_true(lab.slider_resistances.text.contains("A–滑片 20.00 Ω"))

func test_burn_feedback_is_one_shot_has_sound_and_cleans_up() -> void:
	var lamp: EquipmentState = _add(&"bulb")
	var view: EquipmentView = lab.world.views[lamp.id]
	view.set_burned(true)
	var effect: LampBurnEffect = view.burn_effect
	assert_not_null(effect)
	effect.set_process(false)
	assert_eq(effect.sparks.size(), 16)
	assert_eq(effect.smoke.size(), 7)
	assert_true(effect.flash.visible)
	assert_true(effect.audio.playing)
	assert_almost_eq(effect.audio.stream.get_length(), 0.26, 0.001)
	view.set_burned(true)
	assert_eq(view.burn_effect, effect, "result refresh must not repeat effect or sound")
	effect.advance(0.4)
	assert_false(effect.flash.visible)
	assert_gt(effect.smoke[0].position.y, 0.0)
	effect.advance(1.1)
	assert_true(effect.is_queued_for_deletion())
	await wait_physics_frames(1)
	assert_false(is_instance_valid(effect))
	view.set_burned(false)
	view.set_burned(true)
	assert_not_null(view.burn_effect, "replacement can burn again")
	view.set_burned(false)
	assert_null(view.burn_effect)

func test_ideal_controls_default_ideal_remember_values_and_change_actual_solver() -> void:
	for kind: StringName in [&"supply", &"ammeter", &"voltmeter"]:
		var item: EquipmentState = _add(kind)
		lab.session.select(item.id)
		var key: String = lab.electricity.resistance_key(item.id)
		assert_true(lab.ideal_check.button_pressed)
		assert_eq(lab.electricity.circuit.components[item.id].value(key, 0.0), 0.0)
		lab.ideal_check.button_pressed = false
		assert_gt(lab.electricity.circuit.components[item.id].value(key, 0.0), 0.0)
		lab.impedance_input.value = 123.0
		assert_eq(lab.electricity.circuit.components[item.id].parameters[key], 123.0)
		lab.ideal_check.button_pressed = true
		assert_eq(lab.electricity.circuit.components[item.id].parameters[key], 0.0)
		lab.ideal_check.button_pressed = false
		assert_eq(lab.impedance_input.value, 123.0)
		lab.session.remove_equipment(item.id)
		assert_false(lab.electricity.nonideal_resistance.has(item.id))
