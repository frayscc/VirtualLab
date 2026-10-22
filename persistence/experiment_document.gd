class_name ExperimentDocument
extends RefCounted
## Versioned data only. Catalog resolver is injected; no Node3D, paths or serialized Resources.
const VERSION: int = 1
const MAX_BYTES: int = 4 * 1024 * 1024

static func capture(session: LabSession, electrical: ElectricitySession, camera: Dictionary = {}) -> Dictionary:
	var items: Array[Dictionary] = []
	for item: EquipmentState in session.equipment.values():
		var c: CircuitComponent = electrical.circuit.components[item.id]
		items.append({"id": item.id, "kind": str(item.definition.kind), "variant": str(item.definition.variant),
			"position": [item.position.x, item.position.z], "yaw": item.yaw, "parameters": c.parameters.duplicate(true)})
	var wires: Array[Dictionary] = []
	for id: String in electrical.circuit.wires:
		var row: Dictionary = electrical.circuit.wires[id].duplicate()
		row["id"] = id
		wires.append(row)
	return {"schema_version": VERSION, "module": "electricity", "equipment": items, "wires": wires,
		"state": {"energy": electrical.overload_energy.duplicate(), "hazard": electrical.failure.exposure.duplicate(), "nonideal": electrical.nonideal_resistance.duplicate()},
		"camera": camera.duplicate()}

static func decode(raw: Variant, resolver: Callable) -> Dictionary:
	if not raw is Dictionary or raw.get("schema_version") != VERSION or raw.get("module") != "electricity":
		return _error("文件格式或版本不受支持")
	if not raw.get("equipment") is Array or not raw.get("wires") is Array or raw.equipment.size() > LabSession.MAX_EQUIPMENT or raw.wires.size() > CircuitData.MAX_WIRES:
		return _error("器材或导线数据无效/数量超限")
	var items: Array[EquipmentState] = []
	var circuit: CircuitData = CircuitData.new()
	var bounds: LabSession = LabSession.new()
	for row: Variant in raw.equipment:
		if not row is Dictionary or not _id(row.get("id")) or not row.get("kind") is String or not row.get("variant") is String or not row.get("parameters") is Dictionary:
			return _error("器材记录不完整")
		var definition: EquipmentDefinition = resolver.call(row.kind, row.variant)
		if definition == null or not row.get("position") is Array or row.position.size() != 2 or not _number(row.get("yaw")):
			return _error("器材型号或姿态无效")
		if not _number(row.position[0]) or not _number(row.position[1]) or absf(row.yaw) > PI + 0.0001:
			return _error("器材坐标无效")
		var item: EquipmentState = EquipmentState.new(definition, row.id)
		item.position = Vector3(row.position[0], 0, row.position[1])
		item.yaw = row.yaw
		if item.position.distance_to(bounds.bounded_position(item, item.position)) > 0.00001:
			return _error("器材超出实验台")
		var parameters: Dictionary = row.parameters.duplicate(true)
		if parameters.has("throw") and _number(parameters["throw"]) and parameters["throw"] == floorf(parameters["throw"]):
			parameters["throw"] = int(parameters["throw"])
		var kind: String = {"supply": "source", "student_source": "source", "bulb": "lamp"}.get(row.kind, row.kind)
		var component: CircuitComponent = CircuitComponent.new(row.id, kind, parameters)
		if kind in ["ammeter", "voltmeter"] and not parameters.get("three_terminal", false):
			return _error("电表端子布局无效")
		if not circuit.add_component(component):
			return _error("重复ID或电气参数无效")
		items.append(item)
	for row: Variant in raw.wires:
		if not row is Dictionary or not _id(row.get("id")) or not row.get("from") is String or not row.get("to") is String or row.get("color") not in ["red", "black", "blue"]:
			return _error("导线记录无效")
		if row["from"] == row["to"] or not circuit.connect_wire(row.id, row["from"], row["to"], row.color):
			return _error("重复导线ID或接线柱不存在")
	var saved: Variant = raw.get("state", {})
	if not saved is Dictionary:
		return _error("故障状态无效")
	for field: String in ["energy", "hazard", "nonideal"]:
		var values: Variant = saved.get(field, {})
		if not values is Dictionary:
			return _error("故障状态无效")
		for id: Variant in values:
			if not circuit.components.has(id) or not _number(values[id]) or values[id] < 0.0 or values[id] > (1.0 if field == "hazard" else 1e12):
				return _error("故障状态越界")
	var camera: Variant = raw.get("camera", {})
	if not camera is Dictionary:
		return _error("视角无效")
	if not camera.is_empty():
		for field: String in ["x", "z", "distance", "azimuth", "elevation"]:
			if not _number(camera.get(field)):
				return _error("视角无效")
		if camera.has("y") and (not _number(camera.y) or camera.y < 0.0 or camera.y > 0.2):
			return _error("视角高度越界")
		if absf(camera.x) > 0.8 or absf(camera.z) > 0.6 or camera.distance < 0.18 or camera.distance > 4.0 or camera.elevation < 0.25 or camera.elevation > 1.45 or absf(camera.azimuth) > 1e6:
			return _error("视角越界")
	return {"ok": true, "items": items, "circuit": circuit, "state": saved, "camera": camera}

static func apply(decoded: Dictionary, session: LabSession, electrical: ElectricitySession) -> bool:
	if not decoded.get("ok", false):
		return false
	session.restore_items(decoded.items)
	electrical.restore_data(decoded.circuit, decoded.state)
	return true

static func read_file(path: String, resolver: Callable) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _error("无法读取文件")
	if file.get_length() > MAX_BYTES:
		return _error("文件超过4MB上限")
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return _error("JSON文件损坏")
	return decode(json.data, resolver)

static func write_file(path: String, document: Dictionary) -> String:
	# Write/flush first; retain a recoverable previous file before replacing it.
	var text: String = JSON.stringify(document, "\t", true, true)
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return "文件超过4MB上限"
	var temp: String = path + ".tmp"
	var backup: String = path + ".bak"
	var file: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return "无法写入：请检查目录权限"
	file.store_string(text)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error != OK:
		return "写入失败，原文件未更改"
	var existed: bool = FileAccess.file_exists(path)
	if existed and FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
		return "无法更新备份，原文件未更改"
	if existed and DirAccess.rename_absolute(path, backup) != OK:
		return "无法备份原文件，未覆盖"
	if DirAccess.rename_absolute(temp, path) != OK:
		if existed:
			DirAccess.rename_absolute(backup, path)
		return "保存失败，已尝试恢复原文件"
	return ""

static func fingerprint(document: Dictionary) -> String:
	return JSON.stringify([document.equipment, document.wires], "", true, true)

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func _id(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length() <= 128 and not value.contains("::")

static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}
