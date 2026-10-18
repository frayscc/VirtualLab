class_name CircuitData
extends RefCounted
## Owns components/wires only; wire curves and spatial intersections have no role.

const MAX_TERMINALS: int = 256
const MAX_WIRES: int = 512
var components: Dictionary[String, CircuitComponent] = {}
var wires: Dictionary[String, Dictionary] = {}
var revision: int = 0

func add_component(component: CircuitComponent) -> bool:
	if component == null or not component.validation_error().is_empty() or components.has(component.id):
		return false
	if terminals().size() + component.terminal_ids().size() > MAX_TERMINALS:
		return false
	components[component.id] = component
	revision += 1
	return true

func terminals() -> Array[String]:
	var ids: Array[String] = []
	for component: CircuitComponent in components.values():
		ids.append_array(component.terminal_ids())
	ids.sort()
	return ids

func connect_wire(wire_id: String, from_terminal: String, to_terminal: String, color: String = "red") -> bool:
	var ids: Array[String] = terminals()
	if wire_id.is_empty() or wires.has(wire_id) or wires.size() >= MAX_WIRES:
		return false
	if not ids.has(from_terminal) or not ids.has(to_terminal):
		return false
	wires[wire_id] = {"from": from_terminal, "to": to_terminal, "color": color}
	revision += 1
	return true

func remove_wire(wire_id: String) -> void:
	if wires.erase(wire_id):
		revision += 1

func remove_component(component_id: String) -> void:
	if not components.has(component_id):
		return
	var removed: Array[String] = components[component_id].terminal_ids()
	for wire_id: String in wires.keys():
		var wire: Dictionary = wires[wire_id]
		if removed.has(wire.get("from")) or removed.has(wire.get("to")):
			wires.erase(wire_id)
	components.erase(component_id)
	revision += 1

func set_parameters(component_id: String, values: Dictionary) -> bool:
	if not components.has(component_id):
		return false
	var old: CircuitComponent = components[component_id]
	var replacement: CircuitComponent = CircuitComponent.new(old.id, old.kind, values)
	if not replacement.validation_error().is_empty() or replacement.terminal_ids() != old.terminal_ids():
		return false
	components[component_id] = replacement
	revision += 1
	return true

func reconnect_wire(wire_id: String, endpoint: String, terminal_id: String) -> bool:
	if not wires.has(wire_id) or endpoint not in ["from", "to"] or not terminals().has(terminal_id):
		return false
	var other: String = "to" if endpoint == "from" else "from"
	if wires[wire_id][other] == terminal_id:
		return false
	if wires[wire_id][endpoint] != terminal_id:
		wires[wire_id][endpoint] = terminal_id
		revision += 1
	return true
