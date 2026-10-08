class_name ElectricitySession
extends RefCounted
## Subject adapter observes Core; the solver and Core remain independent of 3D.
signal topology_changed
signal result_changed(result: CircuitResult)
signal component_changed(id: String)

const TERMINAL_MAPS: Dictionary = {
	"supply": {"positive": "p", "negative": "n"},
	"bulb": {"left": "a", "right": "b"},
	"switch": {"left": "a", "right": "b"},
	"resistor": {"left": "a", "right": "b"}
}
var circuit: CircuitData = CircuitData.new()
var latest: CircuitResult = CircuitResult.new()
var solver: DCSolver = DCSolver.new()
var dirty: bool = true
var solve_count: int = 0
var _cell_counts: Dictionary[String, int] = {}

func bind_session(session: LabSession) -> void:
	session.equipment_added.connect(_add)
	session.equipment_removed.connect(_remove)
	session.equipment_changed.connect(_update)
	for item: EquipmentState in session.equipment.values():
		_add(item)

static func terminal_map(kind: StringName) -> Dictionary:
	return TERMINAL_MAPS.get(str(kind), {})

func _add(item: EquipmentState) -> void:
	var kind: String = str(item.definition.kind)
	var parameters: Dictionary = {}
	match kind:
		"supply":
			kind = "source"
			var count: int = clampi(int(str(item.definition.variant)), 1, 4)
			_cell_counts[item.id] = count
			parameters = {"voltage": 1.5 * count}
		"bulb":
			kind = "lamp"
			parameters = {"resistance": 6.0, "rated_power": 1.5}
		"switch": parameters = {"closed": false}
		"resistor": parameters = {"resistance": 10.0}
		_: return
	if circuit.add_component(CircuitComponent.new(item.id, kind, parameters)):
		dirty = true
		topology_changed.emit()

func _remove(id: String) -> void:
	if circuit.components.has(id):
		circuit.remove_component(id)
		_cell_counts.erase(id)
		dirty = true
		topology_changed.emit()

func _update(item: EquipmentState) -> void:
	if not _cell_counts.has(item.id):
		return
	var count: int = clampi(int(str(item.definition.variant)), 1, 4)
	if count != _cell_counts[item.id]:
		_cell_counts[item.id] = count
		set_parameter(item.id, "voltage", 1.5 * count)

func connect_terminals(a: String, b: String, color: String = "red") -> String:
	if a == b:
		return ""
	var id: String = Crypto.new().generate_random_bytes(16).hex_encode()
	if not circuit.connect_wire(id, a, b, color):
		return ""
	dirty = true
	topology_changed.emit()
	return id

func remove_wire(id: String) -> void:
	if circuit.wires.has(id):
		circuit.remove_wire(id)
		dirty = true
		topology_changed.emit()

func set_parameter(id: String, key: String, value: Variant) -> bool:
	if not circuit.components.has(id):
		return false
	var parameters: Dictionary = circuit.components[id].parameters.duplicate(true)
	parameters[key] = value
	if not circuit.set_parameters(id, parameters):
		return false
	dirty = true
	component_changed.emit(id)
	return true

func toggle_switch(id: String) -> void:
	if circuit.components.has(id) and circuit.components[id].kind == "switch":
		set_parameter(id, "closed", not circuit.components[id].parameters.get("closed", false))

func flush() -> void:
	if dirty:
		dirty = false
		latest = solver.solve(circuit)
		solve_count += 1
		result_changed.emit(latest)
