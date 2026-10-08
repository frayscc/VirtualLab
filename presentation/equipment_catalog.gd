class_name EquipmentCatalog
extends RefCounted
## Textbook reference visuals. Electrical definitions remain a separate future module.
static func definitions() -> Array[EquipmentDefinition]:
	var result: Array[EquipmentDefinition] = []
	var rows: Array[Array] = [
		["supply", "直流电源", Vector2(0.235, 0.085), 0.067, Color("365e79")],
		["bulb", "小灯泡", Vector2(0.135, 0.085), 0.135, Color("ead8a3")],
		["switch", "开关", Vector2(0.17, 0.095), 0.125, Color("456f62")],
		["resistor", "定值电阻", Vector2(0.165, 0.074), 0.074, Color("ccb99b")],
		["rheostat", "滑动变阻器", Vector2(0.25, 0.13), 0.13, Color("a1a4a0")],
		["ammeter", "电流表", Vector2(0.18, 0.15), 0.214, Color("46525e")],
		["voltmeter", "电压表", Vector2(0.18, 0.15), 0.214, Color("46525e")],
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
	&"supply": "res://assets/models/supply.glb",
	&"bulb": "res://assets/models/bulb.glb",
	&"switch": "res://assets/models/switch.glb",
	&"resistor": "res://assets/models/resistor.glb",
	&"rheostat": "res://assets/models/rheostat.glb",
	&"ammeter": "res://assets/models/ammeter.glb",
	&"voltmeter": "res://assets/models/voltmeter.glb",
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
	definition.footprint.x = 0.098 * count + 0.039
	return definition
