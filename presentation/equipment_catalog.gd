class_name EquipmentCatalog
extends RefCounted
## Phase 0 geometry descriptors only. Electrical definitions start in Phase 1.
static func definitions() -> Array[EquipmentDefinition]:
	var result: Array[EquipmentDefinition] = []
	var rows: Array[Array] = [
		["supply", "直流电源", Vector2(0.23, 0.16), 0.13, Color("365e79")],
		["bulb", "小灯泡", Vector2(0.12, 0.10), 0.15, Color("ead8a3")],
		["switch", "开关", Vector2(0.16, 0.10), 0.05, Color("456f62")],
		["resistor", "定值电阻", Vector2(0.15, 0.09), 0.06, Color("ccb99b")],
		["rheostat", "滑动变阻器", Vector2(0.25, 0.12), 0.10, Color("a1a4a0")],
		["ammeter", "电流表", Vector2(0.18, 0.13), 0.12, Color("46525e")],
		["voltmeter", "电压表", Vector2(0.18, 0.13), 0.12, Color("46525e")],
	]
	for row: Array in rows:
		var definition: EquipmentDefinition = EquipmentDefinition.new()
		definition.kind = row[0]
		definition.display_name = row[1]
		definition.footprint = row[2]
		definition.height = row[3]
		definition.color = row[4]
		result.append(definition)
	return result
