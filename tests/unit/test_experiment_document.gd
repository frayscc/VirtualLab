extends GutTest

func _fixture() -> Dictionary:
	var session: LabSession = LabSession.new()
	var electrical: ElectricitySession = ElectricitySession.new()
	electrical.bind_session(session)
	var source: EquipmentState = session.add_equipment(EquipmentCatalog.supply_definition(3))
	var load_item: EquipmentState = session.add_equipment(EquipmentCatalog.resistor_definition(15))
	session.rotate_equipment(load_item.id, PI / 4.0)
	electrical.set_parameter(load_item.id, "resistance", 17.5)
	electrical.set_ideal(source.id, false)
	var wire: String = electrical.connect_terminals(source.id + "::p", load_item.id + "::a", "blue")
	electrical.connect_terminals(source.id + "::n", load_item.id + "::b", "black")
	electrical.failure.exposure[source.id] = 0.25
	electrical.flush()
	return {"session":session, "electrical":electrical, "source":source.id, "load":load_item.id, "wire":wire}

func test_roundtrip_json_preserves_identity_parameters_pose_wire_and_measurements() -> void:
	var f: Dictionary = _fixture()
	var original: Dictionary = ExperimentDocument.capture(f.session, f.electrical)
	var decoded: Dictionary = ExperimentDocument.decode(JSON.parse_string(JSON.stringify(original, "", true, true)), EquipmentCatalog.resolve)
	assert_true(decoded.ok)
	var session: LabSession = LabSession.new()
	var electrical: ElectricitySession = ElectricitySession.new()
	electrical.bind_session(session)
	assert_true(ExperimentDocument.apply(decoded, session, electrical))
	assert_eq(session.equipment.size(), 2)
	assert_eq(session.equipment[f.load].yaw, f.session.equipment[f.load].yaw)
	assert_eq(electrical.circuit.wires[f.wire].color, "blue")
	assert_eq(electrical.circuit.components[f.load].value("resistance", 0), 17.5)
	assert_almost_eq(electrical.latest.component_values[f.load].current, 4.5 / 18.0, 1e-10)
	assert_eq(electrical.failure.exposure[f.source], 0.25)
	assert_eq(ExperimentDocument.capture(session, electrical), original)

func test_reject_invalid_documents_without_mutating_current_experiment() -> void:
	var f: Dictionary = _fixture()
	var original: Dictionary = ExperimentDocument.capture(f.session, f.electrical)
	for field: String in ["version", "duplicate", "position", "parameter", "wire", "camera", "state"]:
		var bad: Dictionary = original.duplicate(true)
		match field:
			"version": bad.schema_version = 99
			"duplicate": bad.equipment.append(bad.equipment[0])
			"position": bad.equipment[0].position = [100.0, 0.0]
			"parameter": bad.equipment[0].parameters["voltage"] = "12"
			"wire": bad.wires[0]["to"] = "missing::a"
			"camera": bad.camera = {"distance": -1.0}
			"state": bad.state.hazard[f.source] = 1.5
		var decoded: Dictionary = ExperimentDocument.decode(bad, EquipmentCatalog.resolve)
		assert_false(decoded.ok, field)
		assert_false(ExperimentDocument.apply(decoded, f.session, f.electrical))
		assert_eq(ExperimentDocument.capture(f.session, f.electrical), original)

func test_save_backup_and_corrupt_file_read_are_safe() -> void:
	var f: Dictionary = _fixture()
	var document: Dictionary = ExperimentDocument.capture(f.session, f.electrical)
	var path: String = "user://phase4-test.vlab"
	assert_eq(ExperimentDocument.write_file(path, document), "")
	assert_eq(ExperimentDocument.write_file(path, document), "")
	assert_eq(ExperimentDocument.write_file(path, document), "")
	assert_true(FileAccess.file_exists(path + ".bak"))
	assert_true(ExperimentDocument.read_file(path, EquipmentCatalog.resolve).ok)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{truncated")
	file.close()
	assert_false(ExperimentDocument.read_file(path, EquipmentCatalog.resolve).ok)
	assert_true(ExperimentDocument.read_file(path + ".bak", EquipmentCatalog.resolve).ok)
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)

func test_history_discards_redo_only_on_new_edit_and_is_bounded() -> void:
	var f: Dictionary = _fixture()
	var history: ExperimentHistory = ExperimentHistory.new()
	for i: int in range(65):
		f.electrical.set_parameter(f.load, "resistance", float(i + 1))
		history.record(ExperimentDocument.capture(f.session, f.electrical))
	assert_eq(history.entries.size(), ExperimentHistory.LIMIT)
	assert_eq(history.step(-1).equipment[1].parameters.resistance, 64.0)
	assert_eq(history.step(1).equipment[1].parameters.resistance, 65.0)
	history.step(-1)
	f.electrical.set_parameter(f.load, "resistance", 12.0)
	history.record(ExperimentDocument.capture(f.session, f.electrical))
	assert_true(history.step(1).is_empty())
