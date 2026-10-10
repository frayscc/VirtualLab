extends GutTest
var lab: Control
func before_each() -> void:
	lab = load("res://scenes/laboratory.tscn").instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(3)
func add(kind: StringName) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			return lab.session.add_equipment(definition)
	return null
func test_resistor_six_presets_have_real_parameters_and_live_labels() -> void:
	for resistance: int in [5, 10, 15, 20, 25, 30]:
		var item: EquipmentState = lab.session.add_equipment(EquipmentCatalog.resistor_definition(resistance))
		lab.electricity.flush()
		assert_eq(lab.electricity.circuit.components[item.id].value("resistance", 0), float(resistance))
		assert_true(lab.world.views[item.id].nameplate.text.contains(str(resistance) + " Ω"))
	assert_eq(lab.find_child("ResistancePresets", true, false).get_child_count(), 6)
func test_meter_readings_hidden_by_default_and_can_be_revealed() -> void:
	for kind: StringName in [&"ammeter", &"voltmeter", &"galvanometer"]:
		var item: EquipmentState = add(kind)
		lab.session.select(item.id)
		lab.electricity.flush()
		assert_false(lab.show_readings.button_pressed)
		assert_false(lab.measurement.visible)
		assert_false(lab.meter_measurement.text.contains("参考"))
		assert_true(lab.read_button.visible)
		lab.show_readings.button_pressed = true
		assert_true(lab.measurement.visible)
		assert_true(lab.meter_measurement.text.contains("参考"))
		lab.show_readings.button_pressed = false
func test_galvanometer_scale_matches_signed_current_and_centre_zero() -> void:
	var item: EquipmentState = add(&"galvanometer")
	var view: EquipmentView = lab.world.views[item.id]
	view.set_process(false)
	for reading: float in [-300e-6, -150e-6, 0.0, 150e-6, 300e-6]:
		view.set_meter(reading, 300e-6)
		view.advance_meter(3.0)
		assert_almost_eq(view.meter_pivot.rotation.z, -deg_to_rad(60.0) * reading / 300e-6, 1e-7)
		var needle: Vector3 = view.meter_pivot.basis * Vector3.UP
		assert_almost_eq(rad_to_deg(atan2(needle.y, needle.x)), 90.0 - 60.0 * reading / 300e-6, 1e-5)
func test_switch_three_states_motor_and_led_have_working_presentations() -> void:
	var switch: EquipmentState = add(&"spdt")
	var switch_view: EquipmentView = lab.world.views[switch.id]
	var common: Vector3 = switch_view.terminals.common.global_position
	var one: Vector3 = switch_view.terminals.one.global_position
	var two: Vector3 = switch_view.terminals.two.global_position
	assert_almost_eq(common.distance_to((one + two) * 0.5), 0.0, 1e-7)
	assert_almost_eq(one.y, two.y, 1e-7)
	assert_almost_eq(one.z, two.z, 1e-7)
	lab.session.select(switch.id)
	lab.rotate_right.pressed.emit()
	assert_almost_eq(switch.yaw, PI / 4.0, 1e-7)
	lab.rotate_left.pressed.emit()
	assert_almost_eq(switch.yaw, 0.0, 1e-7)
	assert_false(lab.properties.text.contains("°"))
	assert_false(lab.rotate_left.text.contains("°"))
	var poses: Array[Vector3] = []
	for index: int in range(3):
		poses.append(lab.world.views[switch.id].switch_pivot.rotation)
		lab.electricity.toggle_switch(switch.id)
		if index < 2:
			var tip: Vector3 = switch_view.switch_pivot.to_global(Vector3(0.036, 0, 0))
			assert_almost_eq(tip.x, (one if index == 0 else two).x, 1e-6)
	assert_ne(poses[0], poses[1]); assert_ne(poses[1], poses[2])
	assert_eq(lab.electricity.circuit.components[switch.id].parameters["throw"], 0)
	var motor: EquipmentState = add(&"motor")
	var view: EquipmentView = lab.world.views[motor.id]
	view.set_process(false)
	assert_not_null(view.fan); assert_not_null(view.rotor)
	view.motor_speed = 10.0
	view.advance_motor(0.01)
	assert_almost_eq(view.fan.rotation.x, 0.1, 1e-7)
	view.motor_speed = -10.0
	view.advance_motor(0.01)
	assert_almost_eq(view.fan.rotation.x, 0.0, 1e-7)
	var led: EquipmentState = add(&"led")
	assert_not_null(lab.world.views[led.id].filament)
	assert_eq((lab.world.views[led.id].filament as MeshInstance3D).material_override, lab.world.views[led.id].lamp_surface)
	lab.world.views[led.id].set_brightness(1.0)
	assert_gt(lab.world.views[led.id].lamp_surface.emission_energy_multiplier, 0.0)
	assert_eq(lab.world.views[led.id].terminals.size(), 2)
func test_inertia_crosses_target_several_times_then_settles_exactly() -> void:
	var item: EquipmentState = add(&"ammeter")
	var view: EquipmentView = lab.world.views[item.id]
	view.set_process(false)
	view.set_meter(0.3, 0.6)
	var last: float = view.meter_pivot.rotation.z - view.meter_target
	var crossings: int = 0
	for frame: int in range(240):
		view.advance_meter(1.0 / 120.0)
		var difference: float = view.meter_pivot.rotation.z - view.meter_target
		if signf(difference) != signf(last): crossings += 1
		last = difference
	assert_gte(crossings, 6)
	view.advance_meter(1.01)
	assert_almost_eq(view.meter_pivot.rotation.z, -deg_to_rad(36.0), 1e-7)
func test_library_typography_help_credit_and_original_boot_assets() -> void:
	for kind: StringName in [&"supply", &"motor", &"galvanometer", &"spdt", &"led"]:
		var button: Button = lab.find_child("Add_" + str(kind), true, false)
		assert_gte(button.get_theme_font_size("font_size"), 20)
		assert_gte(button.custom_minimum_size.y, 44.0)
	assert_eq(lab.theme.default_font.variation_opentype.get(2003265652), 550.0)
	assert_eq(lab.find_child("AuthorCredit", true, false).text, "fray@SMS")
	assert_true(lab.find_child("OperationGuide", true, false).text.contains("接线"))
	assert_eq(ProjectSettings.get_setting("application/boot_splash/image"), "res://assets/branding/boot.png")
	assert_true(ResourceLoader.exists("res://assets/branding/boot.png"))

	for viewport_size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(3840, 2160)]:
		var host: SubViewport = SubViewport.new()
		host.size = viewport_size
		add_child_autofree(host)
		var other: Control = load("res://scenes/laboratory.tscn").instantiate()
		host.add_child(other)
		await wait_physics_frames(3)
		other.session.select(other.session.add_equipment(EquipmentCatalog.definitions()[-1]).id)
		other._change_text_size(1)
		await wait_physics_frames(3)
		assert_eq(other.find_child("Add_motor", true, false).get_theme_font_size("font_size"), 25)
		assert_lte(other.find_child("LayoutMargin", true, false).size.x, float(viewport_size.x))
		assert_gte(other.viewport_container.size.x, 500.0)
		assert_eq(other.subviewport.size, Vector2i(other.viewport_container.size))
		other._change_text_size(0)
		assert_eq(other.find_child("Add_motor", true, false).get_theme_font_size("font_size"), 20)
