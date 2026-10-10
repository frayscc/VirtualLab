extends GutTest
const LAB_SCENE: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control

func before_each() -> void:
	lab = LAB_SCENE.instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(3)

func _add(kind: StringName, position: Vector3 = Vector3.ZERO) -> EquipmentState:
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

func _click(point: Vector3) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = lab.world.rig.camera.unproject_position(point)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	lab.subviewport.push_input(event)
	event.pressed = false
	lab.subviewport.push_input(event)

func test_meter_mouse_wiring_pointer_range_and_reading_closeup_restore() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.22, 0, 0))
	var load_item: EquipmentState = _add(&"resistor", Vector3(0.20, 0, 0))
	var meter: EquipmentState = _add(&"ammeter", Vector3(0, 0, -0.15))
	await wait_physics_frames(2)
	_click(lab.world.views[source.id].terminals.p.global_position)
	_click(lab.world.views[meter.id].terminals.low.global_position)
	_wire(meter, "n", load_item, "a")
	_wire(load_item, "b", source, "n")
	lab.electricity.flush()
	assert_almost_eq(lab.electricity.latest.component_values[meter.id].reading, 0.3, 1e-9)
	assert_almost_eq(lab.world.views[meter.id].meter_target, -PI / 5.0, 1e-6)
	lab.session.rotate_equipment(meter.id, 0.8)
	lab.session.select(meter.id)
	var target: Vector3 = lab.world.rig.target
	var distance: float = lab.world.rig.distance
	lab.find_child("ReadMeter", true, false).pressed.emit()
	assert_true(lab.world.reading_mode)
	assert_eq(lab.reading_id, meter.id)
	assert_eq(lab.world.rig.distance, 0.19)
	assert_eq(lab.world.rig.camera.fov, 32.0)
	var dial: Node3D = lab.world.views[meter.id].model.find_child("*__DialMount", true, false)
	var direction: Vector3 = (lab.world.rig.camera.position - lab.world.rig.target).normalized()
	assert_gt(direction.dot(dial.global_basis.z.normalized()), 0.999)
	assert_false(lab.meter_measurement.text.contains("0.3000 A"))
	lab.show_readings.button_pressed = true
	assert_true(lab.meter_measurement.text.contains("0.3000 A"))
	var escape: InputEventKey = InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	lab.subviewport.push_input(escape)
	assert_false(lab.world.reading_mode)
	assert_eq(lab.world.rig.target, target)
	assert_eq(lab.world.rig.distance, distance)
	assert_eq(lab.world.rig.camera.fov, 48.0)

func test_voltmeter_high_low_reversal_and_invalid_output_hide_pointer() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var meter: EquipmentState = _add(&"voltmeter", Vector3(0.2, 0, 0))
	lab.electricity.set_parameter(source.id, "voltage", 6.0)
	var high: String = _wire(source, "p", meter, "high")
	_wire(source, "n", meter, "n")
	lab.electricity.flush()
	assert_almost_eq(lab.world.views[meter.id].meter_target, -deg_to_rad(28.8), 1e-6)
	lab.electricity.remove_wire(high)
	var low: String = _wire(source, "p", meter, "low")
	lab.electricity.flush()
	assert_true(lab.electricity.latest.has_diagnostic("meter_over_range"))
	assert_true(lab.meter_measurement.text.contains("超量程"))
	assert_almost_eq(lab.world.views[meter.id].meter_target, -deg_to_rad(72.0) * 1.055, 1e-6)
	lab.electricity.remove_wire(low)
	_wire(source, "n", meter, "high")
	_wire(source, "p", meter, "n")
	# Remove the previous common lead to avoid shorting the source.
	lab.electricity.remove_wire(lab.electricity.circuit.wires.keys()[0])
	lab.electricity.flush()
	assert_true(lab.electricity.latest.has_diagnostic("meter_reversed"))
	_wire(source, "p", source, "n")
	lab.electricity.flush()
	assert_true(lab.world.views[meter.id].meter_pivot.visible)

func test_rheostat_four_posts_and_slider_boundaries_change_effective_resistance() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.3, 0, 0))
	var load_item: EquipmentState = _add(&"resistor", Vector3(0.3, 0, 0))
	var rheostat: EquipmentState = _add(&"rheostat")
	lab.electricity.set_parameter(source.id, "voltage", 6.0)
	_wire(source, "p", rheostat, "left")
	_wire(rheostat, "rail_right", load_item, "a")
	_wire(load_item, "b", source, "n")
	lab.session.select(rheostat.id)
	assert_eq(lab.world.views[rheostat.id].terminals.size(), 4)
	for position: float in [0.0, 0.25, 1.0]:
		lab.slider_input.value = position
		lab.electricity.flush()
		assert_almost_eq(lab.electricity.latest.component_values[load_item.id].current, 6.0 / (10.0 + 20.0 * position), 1e-9)
		assert_almost_eq(lab.world.views[rheostat.id].slider.position.x, (position - 0.5) * 0.09, 1e-7)

func test_slider_direct_mouse_drag_is_distinct_from_equipment_drag() -> void:
	var rheostat: EquipmentState = _add(&"rheostat")
	await wait_physics_frames(2)
	lab.world.rig.azimuth = 0.0
	lab.world.rig.distance = 0.4
	lab.world.rig.update_pose()
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = lab.world.rig.camera.unproject_position(lab.world.views[rheostat.id].slider.to_global(Vector3(0, 0.007, 0)))
	lab.subviewport.push_input(event)
	assert_eq(lab.world.slider_drag, rheostat.id)
	assert_eq(lab.world.drag_id, "")
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = lab.world.rig.camera.unproject_position(Vector3(0.04, 0.046, 0))
	lab.subviewport.push_input(motion)
	lab.world.flush_slider_change()
	assert_gt(lab.electricity.circuit.components[rheostat.id].parameters.position, 0.85)
	event.pressed = false
	lab.subviewport.push_input(event)
	assert_eq(lab.world.slider_drag, "")
	assert_eq(rheostat.position, Vector3.ZERO)

func test_overload_burns_lamp_open_and_replace_resets_accumulated_energy() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var lamp: EquipmentState = _add(&"bulb", Vector3(0.2, 0, 0))
	_wire(source, "p", lamp, "a")
	_wire(lamp, "b", source, "n")
	lab.electricity.flush()
	lab.electricity.advance(100.0)
	assert_false(lab.world.views[lamp.id].burned, "rated 3 V operation never burns")
	lab.electricity.set_parameter(source.id, "voltage", 6.0)
	lab.electricity.flush()
	lab.electricity.advance(0.5)
	assert_false(lab.world.views[lamp.id].burned)
	assert_almost_eq(lab.electricity.overload_energy[lamp.id], 2.25, 1e-7)
	lab.electricity.advance(0.2)
	assert_true(lab.world.views[lamp.id].burned)
	assert_false(lab.world.views[lamp.id].filament.visible)
	assert_eq(lab.world.views[lamp.id].brightness, 0.0)
	assert_eq(lab.electricity.latest.component_values[lamp.id].current, 0.0)
	lab.electricity.set_parameter(source.id, "voltage", 3.0)
	lab.electricity.flush()
	assert_true(lab.world.views[lamp.id].burned, "reducing voltage cannot repair broken filament")
	lab.session.select(lamp.id)
	lab.find_child("ReplaceLamp", true, false).pressed.emit()
	lab.electricity.flush()
	assert_false(lab.world.views[lamp.id].burned)
	assert_true(lab.world.views[lamp.id].filament.visible)
	assert_eq(lab.world.views[lamp.id].brightness, 1.0)
	assert_eq(lab.electricity.overload_energy[lamp.id], 0.0)

func test_single_click_knife_toggles_twice_without_moving_the_base() -> void:
	var knife: EquipmentState = _add(&"switch")
	await wait_physics_frames(2)
	lab.world.rig.distance = 0.4
	lab.world.rig.update_pose()
	for closed: bool in [true, false]:
		_click(lab.world.views[knife.id].switch_pivot.to_global(Vector3(0.05, 0, 0)))
		assert_eq(lab.electricity.circuit.components[knife.id].parameters.closed, closed)
		assert_eq(lab.world.drag_id, "")
		assert_eq(knife.position, Vector3.ZERO)

func test_removing_meter_in_reading_mode_restores_camera_and_cleans_wires() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var meter: EquipmentState = _add(&"voltmeter", Vector3(0.2, 0, 0))
	_wire(source, "p", meter, "low")
	_wire(source, "n", meter, "n")
	lab.session.select(meter.id)
	lab.find_child("ReadMeter", true, false).pressed.emit()
	lab.session.remove_equipment(meter.id)
	assert_eq(lab.reading_id, "")
	assert_false(lab.world.reading_mode)
	assert_eq(lab.world.rig.distance, 2.15)
	assert_eq(lab.world.wires.size(), 0)
	assert_eq(lab.electricity.circuit.wires.size(), 0)

func test_ohms_law_combined_meters_and_rheostat_sweep() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.3, 0, -0.1))
	var resistor: EquipmentState = _add(&"resistor", Vector3(0.2, 0, 0.1))
	var rheostat: EquipmentState = _add(&"rheostat", Vector3(0.2, 0, -0.1))
	var ammeter: EquipmentState = _add(&"ammeter", Vector3(-0.3, 0, 0.1))
	var voltmeter: EquipmentState = _add(&"voltmeter")
	_wire(source, "p", rheostat, "left")
	_wire(rheostat, "rail_left", ammeter, "low")
	_wire(ammeter, "n", resistor, "a")
	_wire(resistor, "b", source, "n")
	_wire(voltmeter, "low", resistor, "a")
	_wire(voltmeter, "n", resistor, "b")
	lab.session.select(rheostat.id)
	for position: float in [0.0, 0.25, 0.5, 1.0]:
		lab.slider_input.value = position
		lab.electricity.flush()
		var current: float = lab.electricity.latest.component_values[ammeter.id].reading
		var voltage: float = lab.electricity.latest.component_values[voltmeter.id].reading
		assert_almost_eq(current, 3.0 / (10.0 + 20.0 * position), 1e-9)
		assert_almost_eq(voltage, current * 10.0, 1e-9)
		assert_almost_eq(voltage / current, 10.0, 1e-9, "measured U/I identifies the fixed 10-ohm resistance")
		assert_false(lab.electricity.latest.has_diagnostic("meter_over_range"))

func test_overload_time_partition_and_non_finite_time_are_safe() -> void:
	var source: EquipmentState = _add(&"supply", Vector3(-0.2, 0, 0))
	var lamp: EquipmentState = _add(&"bulb", Vector3(0.2, 0, 0))
	_wire(source, "p", lamp, "a")
	_wire(lamp, "b", source, "n")
	lab.electricity.set_parameter(source.id, "voltage", 6.0)
	lab.electricity.flush()
	lab.electricity.advance(NAN)
	lab.electricity.advance(INF)
	lab.electricity.advance(-1.0)
	assert_false(lab.electricity.overload_energy.has(lamp.id))
	for frame: int in range(60):
		lab.electricity.advance(0.01)
	assert_almost_eq(lab.electricity.overload_energy[lamp.id], 2.7, 1e-7)
	assert_false(lab.world.views[lamp.id].burned)
	lab.electricity.advance(1e300)
	assert_true(lab.world.views[lamp.id].burned)
	assert_true(is_finite(lab.electricity.overload_energy[lamp.id]))
	assert_eq(lab.electricity.overload_energy[lamp.id], 3.0)
	lab.session.remove_equipment(lamp.id)
	assert_false(lab.electricity.overload_energy.has(lamp.id))
