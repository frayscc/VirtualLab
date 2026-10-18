class_name ClassroomPresets
extends RefCounted
## Editable ordinary circuits, never preset readings/animations.
const NAMES: Array[String] = ["课堂预设…", "串联测量", "并联测量", "欧姆定律"]
const PATHS: Array[String] = ["", "res://assets/presets/series.vlab", "res://assets/presets/parallel.vlab", "res://assets/presets/ohm.vlab"]

static func document(index: int) -> Dictionary:
	if index <= 0 or index >= PATHS.size():
		return {}
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(PATHS[index])) != OK or not json.data is Dictionary:
		return {}
	return json.data

static func example(index: int) -> Dictionary:
	var session: LabSession = LabSession.new()
	var electrical: ElectricitySession = ElectricitySession.new()
	electrical.bind_session(session)
	var source: String = _add(session, "supply", Vector3(-0.25,0,-0.25))
	var meter: String = _add(session, "ammeter", Vector3(-0.3,0,0.15))
	var volts: String = _add(session, "voltmeter", Vector3(0.35,0,0.15))
	var load_id: String = _add(session, "resistor", Vector3(0.1,0,0.1))
	var switch_id: String = _add(session, "switch", Vector3(-0.05,0,-0.25))
	electrical.set_parameter(switch_id, "closed", true)
	electrical.connect_terminals(source + "::p", switch_id + "::a")
	electrical.connect_terminals(switch_id + "::b", meter + "::high")
	electrical.connect_terminals(meter + "::n", load_id + "::a")
	electrical.connect_terminals(volts + "::low", load_id + "::a", "blue")
	electrical.connect_terminals(volts + "::n", load_id + "::b", "blue")
	if index == 2:
		var second: String = _add(session, "resistor", Vector3(0.1,0,-0.1))
		electrical.set_parameter(second, "resistance", 20.0)
		electrical.connect_terminals(load_id + "::a", second + "::a")
		electrical.connect_terminals(load_id + "::b", second + "::b", "black")
		electrical.connect_terminals(load_id + "::b", source + "::n", "black")
	else:
		var second: String = _add(session, "rheostat" if index == 3 else "resistor", Vector3(0.25,0,-0.25))
		if index == 3:
			electrical.connect_terminals(load_id + "::b", second + "::left", "black")
			electrical.connect_terminals(second + "::rail_left", source + "::n", "black")
		else:
			electrical.set_parameter(second, "resistance", 20.0)
			electrical.connect_terminals(load_id + "::b", second + "::a", "black")
			electrical.connect_terminals(second + "::b", source + "::n", "black")
	electrical.flush()
	return ExperimentDocument.capture(session, electrical)

static func _add(session: LabSession, kind: String, at: Vector3) -> String:
	var definition: EquipmentDefinition = EquipmentCatalog.resolve(kind, "2" if kind == "supply" else "")
	var item: EquipmentState = session.add_equipment(definition)
	session.move_equipment(item.id, at)
	return item.id
