class_name ElectricitySession
extends RefCounted
## Subject adapter observes Core; the solver and Core remain independent of 3D.
signal topology_changed
signal result_changed(result: CircuitResult)
signal component_changed(id: String)
signal hazard_changed(id: String, exposure: float)
var failure: EquipmentFailure = EquipmentFailure.new()

const TERMINAL_MAPS: Dictionary = {
	"spdt": {"common": "common", "one": "one", "two": "two"},
	"led": {"left": "a", "right": "b"}, "motor": {"left": "a", "right": "b"},
	"galvanometer": {"common": "n", "low": "low", "high": "high"},
	"student_source": {"positive": "p", "negative": "n"},
	"bell": {"coil_a": "coil_a", "coil_b": "coil_b", "contact_a": "contact_a", "contact_b": "contact_b"},
	"supply": {"positive": "p", "negative": "n"},
	"bulb": {"left": "a", "right": "b"},
	"switch": {"left": "a", "right": "b"},
	"resistor": {"left": "a", "right": "b"},
	"ammeter": {"common": "n", "low": "low", "high": "high"},
	"voltmeter": {"common": "n", "low": "low", "high": "high"},
	"rheostat": {"coil_left": "left", "coil_right": "right", "rail_left": "rail_left", "rail_right": "rail_right"}
}
var circuit: CircuitData = CircuitData.new()
var latest: CircuitResult = CircuitResult.new()
var solver: PeriodicSolver = PeriodicSolver.new()
var bells: Dictionary[String, BellMechanism] = {}
signal bell_updated(id: String, mechanism: BellMechanism)
var dirty: bool = true
var solve_count: int = 0
var nonideal_resistance: Dictionary[String, float] = {}
var overload_energy: Dictionary[String, float] = {}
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
		"student_source":
			kind = "source"
			parameters = {"voltage": 6.0, "student": true, "ac": false, "enabled": true}
		"bell": parameters = {"resistance": 30.0, "contact_closed": true}
		"bulb":
			kind = "lamp"
			parameters = {"resistance": 6.0, "rated_power": 1.5, "failure_energy": 3.0, "burned": false, "temperature_dependent": true}
		"switch": parameters = {"closed": false}
		"resistor": parameters = {"resistance": float(str(item.definition.variant)) if not str(item.definition.variant).is_empty() else 10.0}
		"spdt": parameters = {"throw": 0}
		"led": parameters = {"forward_voltage": 2.0, "resistance": 20.0, "rated_current": 0.02}
		"motor": parameters = {"resistance": 4.0, "constant": 0.02, "drag": 0.00004, "stalled": false}
		"galvanometer": parameters = {"resistance": 100.0, "series_resistance": 2400.0, "range": 0.0003}
		"ammeter": parameters = {"three_terminal": true, "low_range": 0.6, "high_range": 3.0}
		"voltmeter": parameters = {"three_terminal": true, "low_range": 3.0, "high_range": 15.0}
		"rheostat": parameters = {"resistance": 20.0, "position": 0.5}
		_: return
	if circuit.add_component(CircuitComponent.new(item.id, kind, parameters)):
		dirty = true
		topology_changed.emit()
		component_changed.emit(item.id)

func _remove(id: String) -> void:
	if circuit.components.has(id):
		circuit.remove_component(id)
		bells.erase(id)
		_cell_counts.erase(id)
		overload_energy.erase(id)
		failure.reset(id)
		nonideal_resistance.erase(id)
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
	if circuit.components.has(id) and circuit.components[id].kind == "spdt":
		set_parameter(id, "throw", (int(circuit.components[id].parameters.get("throw", 0)) + 1) % 3)
		return
	if circuit.components.has(id) and circuit.components[id].kind == "switch":
		set_parameter(id, "closed", not circuit.components[id].parameters.get("closed", false))

func flush() -> void:
	if dirty:
		dirty = false
		latest = solver.solve(circuit)
		solve_count += 1
		result_changed.emit(latest)

func advance(seconds: float) -> void:
	# Explicit classroom failure approximation: integrate excess electrical energy.
	# Separate from steady-state temperature: this does not model thermal transients or lifetime.
	if not is_finite(seconds) or seconds <= 0.0:
		return
	_advance_bells(seconds)
	for c: CircuitComponent in circuit.components.values():
		if c.kind != "lamp" or c.parameters.get("burned", false):
			continue
		var power: Variant = latest.component_values.get(c.id, {}).get("power")
		if power == null:
			continue
		var excess: float = maxf(0.0, float(power) - c.value("rated_power", 1.5))
		var threshold: float = c.value("failure_energy", 3.0)
		var energy: float = overload_energy.get(c.id, 0.0)
		if excess > 0.0:
			energy = threshold if seconds >= maxf(0.0, threshold - energy) / excess else energy + excess * seconds
		overload_energy[c.id] = energy
		if energy >= threshold:
			set_parameter(c.id, "burned", true)
	for c: CircuitComponent in circuit.components.values():
		var old: float = failure.exposure.get(c.id, 0.0)
		if failure.advance(c, latest, seconds):
			set_parameter(c.id, "failed", true)
		var level: float = failure.exposure.get(c.id, 0.0)
		if int(old * 20.0) != int(level * 20.0):
			hazard_changed.emit(c.id, level)
	flush()

func replace_equipment(id: String) -> void:
	if not circuit.components.has(id):
		return
	var c: CircuitComponent = circuit.components[id]
	if c.kind == "lamp":
		replace_lamp(id)
	elif c.kind in ["source", "led"] or c.kind in EquipmentFailure.METERS:
		failure.reset(id)
		set_parameter(id, "failed", false)
		hazard_changed.emit(id, 0.0)

func replace_lamp(id: String) -> void:
	if circuit.components.has(id) and circuit.components[id].kind == "lamp":
		overload_energy[id] = 0.0
		set_parameter(id, "burned", false)

func resistance_key(id: String) -> String:
	if not circuit.components.has(id):
		return ""
	return {"source": "internal_resistance", "ammeter": "resistance", "voltmeter": "input_resistance"}.get(circuit.components[id].kind, "")

func set_ideal(id: String, ideal: bool) -> void:
	var key: String = resistance_key(id)
	if key.is_empty():
		return
	var current: float = circuit.components[id].value(key, 0.0)
	if current > 0.0:
		nonideal_resistance[id] = current
	var fallback: float = {"source": 0.5, "ammeter": 0.1, "voltmeter": 3000.0}[circuit.components[id].kind]
	set_parameter(id, key, 0.0 if ideal else nonideal_resistance.get(id, fallback))

func reconnect_wire(id: String, endpoint: String, terminal_id: String) -> bool:
	if not circuit.reconnect_wire(id, endpoint, terminal_id):
		return false
	dirty = true
	topology_changed.emit()
	return true

func restore_data(data: CircuitData, saved: Dictionary) -> void:
	circuit = data
	bells.clear()
	failure.exposure.clear()
	overload_energy.clear()
	nonideal_resistance.clear()
	for id: String in saved.get("hazard", {}):
		failure.exposure[id] = float(saved.hazard[id])
	for id: String in saved.get("energy", {}):
		overload_energy[id] = float(saved.energy[id])
	for id: String in saved.get("nonideal", {}):
		nonideal_resistance[id] = float(saved.nonideal[id])
	dirty = true
	topology_changed.emit()
	for id: String in circuit.components:
		component_changed.emit(id)
		hazard_changed.emit(id, failure.exposure.get(id, 0.0))
	flush()

func _advance_bells(seconds: float) -> void:
	var remaining: float = minf(seconds, 0.25)
	while remaining > 1e-9:
		var dt: float = minf(remaining, 1.0 / 240.0)
		remaining -= dt
		flush()
		for c: CircuitComponent in circuit.components.values():
			if c.kind != "bell":
				continue
			if not bells.has(c.id):
				bells[c.id] = BellMechanism.new()
			var mechanism: BellMechanism = bells[c.id]
			var values: Dictionary = latest.component_values.get(c.id, {})
			var current: Variant = values.get("current_rms", values.get("current"))
			mechanism.advance(float(current) if current != null else 0.0, dt)
			if mechanism.closed != c.parameters.get("contact_closed", true):
				# Runtime contact events are not user edits/history entries.
				c.parameters.contact_closed = mechanism.closed
				dirty = true
			bell_updated.emit(c.id, mechanism)
