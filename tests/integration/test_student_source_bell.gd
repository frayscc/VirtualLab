extends GutTest
const LAB: PackedScene = preload("res://scenes/laboratory.tscn")
var lab: Control
func before_each() -> void:
	lab = LAB.instantiate()
	add_child_autofree(lab)
	await wait_physics_frames(2)

func _add(kind: String) -> EquipmentState:
	return lab.session.add_equipment(EquipmentCatalog.resolve(kind, ""))

func test_student_source_mode_voltage_knob_and_output_are_saved() -> void:
	var item: EquipmentState = _add("student_source")
	lab.session.select(item.id)
	assert_eq(lab.world.views[item.id].terminals.size(), 2)
	lab._change_source_mode(1)
	assert_eq(lab.voltage_knob.max_value, 220.0)
	assert_false(lab.electricity.set_parameter(item.id, "voltage", 221.0))
	lab.voltage_knob.value = 220
	assert_eq(lab.electricity.circuit.components[item.id].value("voltage", -1), 220.0)
	assert_true(lab.world.views[item.id].power_label.text.contains("220.0"))
	lab.source_enabled.button_pressed = false
	assert_false(lab.electricity.circuit.components[item.id].parameters.enabled)
	var decoded: Dictionary = ExperimentDocument.decode(ExperimentDocument.capture(lab.session, lab.electricity), EquipmentCatalog.resolve)
	assert_true(decoded.ok)
	assert_true(decoded.circuit.components[item.id].parameters.ac)
	assert_false(decoded.circuit.components[item.id].parameters.enabled)
	lab._change_source_mode(0)
	assert_eq(lab.electricity.circuit.components[item.id].value("voltage", -1), 24.0)

func test_bell_has_four_real_posts_armature_and_audible_pcm() -> void:
	var item: EquipmentState = _add("bell")
	var view: EquipmentView = lab.world.views[item.id]
	assert_eq(view.terminals.size(), 4)
	assert_not_null(view.bell_arm)
	assert_not_null(view.bell_audio.stream)
	assert_almost_eq(view.bell_audio.stream.get_length(), 0.5, 0.001)
	var mechanism: BellMechanism = BellMechanism.new()
	mechanism.advance(0.2, 0.02)
	view.set_bell(mechanism)
	assert_ne(view.bell_arm.rotation.z, 0.0)
	assert_true(view.bell_audio.playing)

func test_inspection_isolated_slow_motion_pause_and_return_preserve_experiment() -> void:
	var item: EquipmentState = _add("bell")
	lab.session.select(item.id)
	var fingerprint: String = ExperimentDocument.fingerprint(ExperimentDocument.capture(lab.session, lab.electricity))
	lab._inspect_bell()
	var preview: BellInspection = lab.bell_inspection
	assert_not_null(preview.view.bell_arm)
	assert_ne(preview.electrical, lab.electricity)
	assert_true(lab.world.views[item.id].bell_muted)
	preview.running = false
	var displacement: float = preview.view.bell_arm.rotation.z
	preview._process(0.1)
	assert_eq(preview.view.bell_arm.rotation.z, displacement)
	preview.speed = 0.1
	preview.running = true
	preview._process(0.1)
	assert_eq(ExperimentDocument.fingerprint(ExperimentDocument.capture(lab.session, lab.electricity)), fingerprint)
	preview.closed.emit()
	await wait_process_frames(1)
	assert_false(lab.world.views[item.id].bell_muted)
	assert_false(is_instance_valid(preview))

func test_full_hammer_and_stem_sweep_stays_outside_gong_mesh() -> void:
	var item: EquipmentState = _add("bell")
	var view: EquipmentView = lab.world.views[item.id]
	var gong: Node3D = view.model.find_child("*__Gong", true, false)
	assert_not_null(gong)
	var minimum: float = INF
	# Inspect actual imported moving meshes, including stem, elbow and armature.
	for step: int in range(101):
		view.bell_arm.rotation.z = EquipmentView.bell_arm_angle(step / 100.0)
		for mesh: MeshInstance3D in view.bell_arm.find_children("*", "MeshInstance3D", true, false):
			var relative: Transform3D = gong.global_transform.affine_inverse() * mesh.global_transform
			for surface: int in range(mesh.mesh.get_surface_count()):
				var arrays: Array = mesh.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				for index: int in range(0, indices.size(), 3):
					var a: Vector3 = relative * vertices[indices[index]]
					var b: Vector3 = relative * vertices[indices[index + 1]]
					var c: Vector3 = relative * vertices[indices[index + 2]]
					for point: Vector3 in [a, b, c, (a+b+c)/3.0, (a+b)/2.0, (b+c)/2.0, (c+a)/2.0]:
						# Blender gong flattened along Y -> Godot Z.
						var scaled: Vector3 = point / Vector3(0.032, 0.032, 0.0096)
						minimum = minf(minimum, scaled.length_squared())
	assert_gte(minimum, 1.0, "all imported moving surfaces remain outside the gong ellipsoid at every pose")
