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

func test_closeup_hits_whole_carriage_and_metal_wiper() -> void:
	var item: EquipmentState = _add(&"rheostat")
	lab.world.rig.distance = 0.18
	lab.world.rig.target = Vector3(0, 0.04, 0)
	lab.world.rig.update_pose()
	await wait_physics_frames(2)
	var slider: Node3D = lab.world.views[item.id].slider
	for point: Vector3 in [Vector3(0.010, 0.005, 0.007), Vector3(0, -0.016, 0.009), Vector3(-0.010, 0.004, -0.007)]:
		var screen: Vector2 = lab.world.rig.camera.unproject_position(slider.to_global(point))
		assert_true(lab.world.pick_slider(item.id, screen), "all moving surfaces remain targets at maximum closeup")
		assert_true(lab.world.pick_slider(item.id, screen, true))
	var far: Vector2 = lab.world.rig.camera.unproject_position(slider.global_position) + Vector2(400, 300)
	assert_false(lab.world.pick_slider(item.id, far))

func test_live_nameplates_follow_edit_and_rheostat_motion() -> void:
	for kind: StringName in [&"resistor", &"rheostat"]:
		var item: EquipmentState = _add(kind)
		var view: EquipmentView = lab.world.views[item.id]
		assert_not_null(view.nameplate)
		lab.electricity.set_parameter(item.id, "resistance", 47.5)
		assert_true(view.nameplate.text.contains("47.5 Ω"))
		assert_false(view.nameplate.text.contains("1A"), "no invented current rating after changing resistance")
		lab.electricity.set_parameter(item.id, "resistance", 0.0)
		assert_true(view.nameplate.text.contains("0 Ω"))
		lab.electricity.set_parameter(item.id, "resistance", 10000.0)
		assert_true(view.nameplate.text.contains("10000 Ω"))
		if kind == &"rheostat":
			assert_eq(view.nameplate.text, "10000 Ω", "slider label contains only the resistance")
			lab.electricity.set_parameter(item.id, "position", 1.0)
			assert_almost_eq(view.slider.position.x, 0.045, 1e-8)

func test_unknown_meter_pointer_is_present_at_zero_and_numeric_remains_unknown() -> void:
	for kind: StringName in [&"ammeter", &"voltmeter"]:
		var item: EquipmentState = _add(kind)
		lab.electricity.flush()
		var view: EquipmentView = lab.world.views[item.id]
		assert_true(view.meter_pivot.visible)
		assert_null(lab.electricity.latest.component_values[item.id].reading)
		view.set_meter(1.5, 3.0)
		view.advance_meter(3.0)
		view.set_meter(null, 3.0)
		view.advance_meter(3.0)
		assert_almost_eq(view.meter_pivot.rotation.z, 0.0, 1e-9)

func test_bulb_default_thermal_toggle_and_filament_emission_has_no_sphere() -> void:
	var item: EquipmentState = _add(&"bulb")
	lab.session.select(item.id)
	assert_true(lab.thermal_check.button_pressed)
	lab.thermal_check.button_pressed = false
	assert_false(lab.electricity.circuit.components[item.id].parameters.temperature_dependent)
	lab.thermal_check.button_pressed = true
	assert_true(lab.electricity.circuit.components[item.id].parameters.temperature_dependent)
	var view: EquipmentView = lab.world.views[item.id]
	assert_null(view.lamp_glow, "no opaque yellow sphere surrounds the filament")
	assert_not_null(view.filament)
	view.set_brightness(0.8)
	assert_true(view.filament.visible)
	assert_true(view.lamp_surface.emission_enabled)
	assert_gt(view.lamp_surface.emission_energy_multiplier, 0.0)
	assert_eq((view.filament as MeshInstance3D).material_override, view.lamp_surface)
	view.set_burned(true)
	assert_false(view.filament.visible)

func test_material_filters_and_font_use_scalable_antialiasing() -> void:
	var item: EquipmentState = _add(&"resistor")
	var font: FontFile = load("res://assets/fonts/NotoSansSC.ttf") as FontFile
	assert_true(font.multichannel_signed_distance_field)
	var checked: int = 0
	for node: Node in lab.world.views[item.id].model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		for index: int in range(mesh.mesh.get_surface_count()):
			var material: StandardMaterial3D = mesh.get_active_material(index) as StandardMaterial3D
			if material != null:
				assert_eq(material.texture_filter, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC)
				checked += 1
	assert_gt(checked, 0)
