class_name EquipmentCatalog
extends RefCounted
## Real-equipment visual catalog; electrical parameters live in ElectricitySession.
static func definitions() -> Array[EquipmentDefinition]:
	var result: Array[EquipmentDefinition] = []
	var rows: Array[Array] = [
		["supply", "干电池", Vector2(0.180, 0.048), 0.043, Color("365e79")],
		["bulb", "小灯泡", Vector2(0.090, 0.035), 0.053, Color("ead8a3")],
		["switch", "开关", Vector2(0.090, 0.035), 0.060, Color("456f62")],
		["resistor", "定值电阻", Vector2(0.100, 0.040), 0.040, Color("ccb99b")],
		["rheostat", "滑动变阻器", Vector2(0.154, 0.060), 0.055, Color("a1a4a0")],
		["ammeter", "电流表", Vector2(0.095, 0.130), 0.098, Color("46525e")],
		["voltmeter", "电压表", Vector2(0.095, 0.130), 0.098, Color("46525e")],
		["galvanometer", "灵敏电流计", Vector2(0.098, 0.130), 0.100, Color("46525e")],
		["spdt", "单刀双掷开关", Vector2(0.100, 0.065), 0.080, Color("456f62")],
		["led", "发光二极管", Vector2(0.090, 0.035), 0.045, Color("456f62")],
		["student_source", "学生电源", Vector2(0.180, 0.160), 0.108, Color("46525e")],
		["bell", "电铃", Vector2(0.128, 0.100), 0.197, Color("ccb99b")],
		["motor", "电动机与扇叶", Vector2(0.130, 0.070), 0.080, Color("46525e")],
	]
	for row: Array in rows:
		var definition: EquipmentDefinition = EquipmentDefinition.new()
		definition.kind = row[0]
		if definition.kind == &"supply":
			definition.variant = &"2"
		definition.display_name = row[1]
		definition.footprint = row[2]
		definition.height = row[3]
		definition.color = row[4]
		result.append(definition)
	return result

const MODEL_PATHS: Dictionary[StringName, String] = {
	&"student_source": "res://assets/models/student_source.glb",
	&"bell": "res://assets/models/bell.glb",
	&"supply": "res://assets/models/supply.glb",
	&"bulb": "res://assets/models/bulb.glb",
	&"switch": "res://assets/models/switch.glb",
	&"resistor": "res://assets/models/resistor.glb",
	&"rheostat": "res://assets/models/rheostat.glb",
	&"ammeter": "res://assets/models/ammeter.glb",
	&"voltmeter": "res://assets/models/voltmeter.glb",
	&"galvanometer": "res://assets/models/galvanometer.glb",
	&"spdt": "res://assets/models/spdt.glb",
	&"led": "res://assets/models/led.glb",
	&"motor": "res://assets/models/motor.glb",
}

const SUPPLY_VARIANTS: Dictionary[StringName, String] = {
	&"1": "res://assets/models/supply_1.glb",
	&"3": "res://assets/models/supply_3.glb",
	&"4": "res://assets/models/supply_4.glb",
}

static func model_scene(kind: StringName, variant: StringName = &"") -> PackedScene:
	if kind == &"supply" and variant in [&"1", &"3", &"4"]:
		return load(SUPPLY_VARIANTS[variant]) as PackedScene
	return load(MODEL_PATHS[kind]) as PackedScene if MODEL_PATHS.has(kind) else null

static func supply_definition(count: int) -> EquipmentDefinition:
	if count < 1 or count > 4:
		return null
	var definition: EquipmentDefinition = definitions()[0]
	definition.variant = StringName(str(count))
	definition.footprint.x = 0.090 * count
	return definition

static func resistor_definition(resistance: int) -> EquipmentDefinition:
	if resistance not in [5, 10, 15, 20, 25, 30]:
		return null
	var definition: EquipmentDefinition = definitions()[3]
	definition.variant = StringName(str(resistance))
	return definition

static func resolve(kind: String, variant: String) -> EquipmentDefinition:
	if kind == "supply":
		return supply_definition(int(variant)) if variant in ["1", "2", "3", "4"] else null
	if kind == "resistor" and not variant.is_empty():
		return resistor_definition(int(variant)) if variant in ["5", "10", "15", "20", "25", "30"] else null
	if not variant.is_empty():
		return null
	for definition: EquipmentDefinition in definitions():
		if str(definition.kind) == kind:
			return definition
	return null
