class_name DCSolver
extends RefCounted
## MNA per conductive island, no rendering, scene-tree, or artificial grounding resistors.

func solve(data: CircuitData) -> CircuitResult:
	var combined: CircuitResult = CircuitResult.new()
	if data == null or not _validate(data, combined):
		if data == null:
			combined.diagnose("invalid_input", "error")
		return combined
	combined.revision = data.revision
	# Partition at actual conductive islands, then join islands sharing a component.
	# A multi-terminal component remains atomic; wholly separate equipment networks are isolated.
	var graph: CircuitTopology = CircuitTopology.build(data)
	var groups: CircuitTopology = CircuitTopology.new()
	for key: String in graph.parent:
		groups.add_node(key)
	for key: String in graph.parent:
		groups.merge(key, graph.find_node(key))
	for branch: Dictionary in graph.branches:
		groups.merge(branch.a, branch.b)
	var partitions: Dictionary = {}
	# A component is atomic for nonlinear iteration and measurement; disconnected components stay separate.
	for c: CircuitComponent in data.components.values():
		var keys: Array[String] = c.terminal_ids()
		for key: String in keys:
			groups.merge(keys[0], key)
	for c: CircuitComponent in data.components.values():
		var group: String = groups.find_node(c.terminal_ids()[0])
		if not partitions.has(group):
			partitions[group] = CircuitData.new()
		partitions[group].add_component(c)
	for id: String in data.wires:
		var wire: Dictionary = data.wires[id]
		groups.merge(wire["from"], wire["to"])
	# Wire unions already exist in graph; keys above are canonical after component joins.
	for id: String in data.wires:
		var wire: Dictionary = data.wires[id]
		var group: String = groups.find_node(wire["from"])
		partitions[group].connect_wire(id, wire["from"], wire["to"], wire.color)
	for part: CircuitData in partitions.values():
		var result: CircuitResult = _solve_connected(part)
		for field: String in ["terminal_nodes", "terminal_voltages", "terminal_islands", "component_values"]:
			combined.get(field).merge(result.get(field))
		for diagnostic: Dictionary in result.diagnostics:
			combined.diagnose(diagnostic.code, diagnostic.severity, diagnostic.component_id, diagnostic.detail)
		for field: String in ["max_kcl_residual", "max_power_residual", "max_kcl_relative_residual", "max_power_relative_residual"]:
			combined.set(field, maxf(combined.get(field), result.get(field)))
	return combined

func _solve_connected(data: CircuitData) -> CircuitResult:
	if data == null:
		return _solve_leds(data)
	var validation: CircuitResult = CircuitResult.new()
	if not _validate(data, validation):
		return validation
	var thermal: Array[String] = []
	for c: CircuitComponent in data.components.values():
		if c.kind == "lamp" and c.parameters.get("temperature_dependent", false) and not c.parameters.get("burned", false):
			thermal.append(c.id)
	if thermal.is_empty():
		return _solve_leds(data)
	# Solve on a private copy: iterations must never rewrite the user's nominal values.
	var working: CircuitData = CircuitData.new()
	for c: CircuitComponent in data.components.values():
		working.add_component(CircuitComponent.new(c.id, c.kind, c.parameters))
	working.wires = data.wires.duplicate(true)
	var result: CircuitResult
	for iteration: int in range(160):
		result = _solve_leds(working)
		result.revision = data.revision
		if result.status == "error":
			return result
		var converged: bool = true
		for id: String in thermal:
			var power: Variant = result.component_values[id].get("power")
			if power == null:
				continue
			var target: float = LampThermal.resistance(data.components[id], float(power))
			if not is_finite(target) or target < 1e-9 or target > 1e12:
				result.diagnose("invalid_input", "error", id, "thermal_resistance_outside_numeric_domain")
				return result
			var current: float = working.components[id].value("resistance", 6.0)
			result.component_values[id]["temperature_kelvin"] = LampThermal.temperature(float(power), data.components[id].value("rated_power", 1.5))
			result.component_values[id]["resistance"] = current
			if absf(target - current) > maxf(target, current) * 1e-9:
				converged = false
				working.components[id].parameters["resistance"] = lerpf(current, target, 0.4)
		if converged:
			return result
	result = CircuitResult.new()
	result.revision = data.revision
	result.diagnose("thermal_nonconvergence", "error")
	return result

func _solve_leds(data: CircuitData) -> CircuitResult:
	# Piecewise-linear LED active set. No artificial off-state leakage/grounding.
	var states: Dictionary = {}
	if data != null:
		for c: CircuitComponent in data.components.values():
			if c.kind == "led":
				states[c.id] = true
	if states.is_empty():
		return _solve_linear(data)
	for iteration: int in range(64):
		var result: CircuitResult = _solve_linear(data, states)
		if result.status == "error":
			return result
		var changed: bool = false
		for id: String in states:
			var values: Dictionary = result.component_values[id]
			var on: bool = states[id]
			if on and values.current != null and float(values.current) <= 1e-12:
				on = false
			elif not on and values.voltage != null and float(values.voltage) > data.components[id].value("forward_voltage", 2.0) + 1e-10:
				on = true
			changed = changed or on != states[id]
			states[id] = on
		if not changed:
			return result
	var failure: CircuitResult = CircuitResult.new()
	failure.revision = data.revision
	failure.diagnose("diode_nonconvergence", "error")
	return failure

func _solve_linear(data: CircuitData, diode_states: Dictionary = {}) -> CircuitResult:
	var result: CircuitResult = CircuitResult.new()
	if data == null:
		result.diagnose("invalid_input", "error")
		return result
	result.revision = data.revision
	if not _validate(data, result):
		return result
	var graph: CircuitTopology = CircuitTopology.build(data, diode_states)
	for branch: Dictionary in graph.branches:
		if branch["kind"] == "r" and float(branch["value"]) < 1e-9:
			result.diagnose("invalid_input", "error", branch["owner"], "derived_resistance_outside_numeric_domain")
			return result
	for terminal_id: String in data.terminals():
		result.terminal_nodes[terminal_id] = graph.find_node(terminal_id)
	if _has_source_short(data, graph, result):
		return result
	var adjacency: Dictionary = {}
	for key: String in graph.parent:
		adjacency[graph.find_node(key)] = []
	for branch: Dictionary in graph.branches:
		adjacency[branch["a"]].append(branch["b"])
		adjacency[branch["b"]].append(branch["a"])
	var visited: Dictionary = {}
	var island_states: Dictionary = {}
	var branch_values: Dictionary = {}
	var roots: Array = adjacency.keys()
	roots.sort()
	for root: String in roots:
		if visited.has(root):
			continue
		var nodes: Array[String] = [root]
		visited[root] = root
		var cursor: int = 0
		while cursor < nodes.size():
			for next: String in adjacency[nodes[cursor]]:
				if not visited.has(next):
					visited[next] = root
					nodes.append(next)
			cursor += 1
		nodes.sort()
		var branches: Array[Dictionary] = []
		var reference_node: String = nodes[0]
		var source_found: bool = false
		for branch: Dictionary in graph.branches:
			if not nodes.has(branch["a"]):
				continue
			branches.append(branch)
			var owner: CircuitComponent = data.components[branch["owner"]]
			if owner.kind == "source" and branch["kind"] == "v" and not source_found:
				reference_node = branch["b"]
				source_found = true
		if not source_found:
			result.diagnose("floating_island", "info", "", root)
		var state: Dictionary = _solve_island(nodes, branches, reference_node, result)
		if result.status == "error":
			return result
		island_states[root] = state
		branch_values.merge(state["branches"])
	for terminal_id: String in data.terminals():
		var node: String = graph.find_node(terminal_id)
		var island: String = visited[node]
		result.terminal_islands[terminal_id] = island
		result.terminal_voltages[terminal_id] = _voltage(node, island_states[island])
	for component: CircuitComponent in data.components.values():
		result.component_values[component.id] = _read_component(component, graph, visited, island_states, branch_values, result)
	return result

func _validate(data: CircuitData, result: CircuitResult) -> bool:
	var ids: Array[String] = []
	for id: String in data.components:
		var component: CircuitComponent = data.components[id]
		if component == null or component.id != id:
			result.diagnose("invalid_input", "error", id)
			return false
		var error: String = component.validation_error()
		if not error.is_empty():
			result.diagnose("invalid_input", "error", id, error)
			return false
		if component.kind == "rheostat":
			var resistance: float = component.value("resistance", 20.0)
			var position: float = component.value("position", 0.5)
			if resistance > 0.0:
				# Compare before multiplying: subnormal products must not become
				# an accidental ideal zero-resistance endpoint.
				var minimum_fraction: float = 1e-9 / resistance
				if (position > 0.0 and position < minimum_fraction) or (position < 1.0 and 1.0 - position < minimum_fraction):
					result.diagnose("invalid_input", "error", id, "derived_resistance_outside_numeric_domain")
					return false
		ids.append_array(component.terminal_ids())
	if ids.size() > CircuitData.MAX_TERMINALS or data.wires.size() > CircuitData.MAX_WIRES:
		result.diagnose("capacity_exceeded", "error")
		return false
	for wire_id: String in data.wires:
		var wire: Dictionary = data.wires[wire_id]
		if wire_id.is_empty() or not ids.has(wire.get("from")) or not ids.has(wire.get("to")):
			result.diagnose("dangling_wire", "error", "", wire_id)
			return false
	return true

func _has_source_short(data: CircuitData, graph: CircuitTopology, result: CircuitResult) -> bool:
	var conductors: CircuitTopology = CircuitTopology.new()
	for key: String in graph.parent:
		conductors.add_node(graph.find_node(key))
	for branch: Dictionary in graph.branches:
		if branch["kind"] == "v" and branch["value"] == 0.0:
			conductors.merge(branch["a"], branch["b"])
	for branch: Dictionary in graph.branches:
		if branch["kind"] == "v" and branch["value"] != 0.0 and conductors.find_node(branch["a"]) == conductors.find_node(branch["b"]):
			result.diagnose("source_short", "error", branch["owner"])
			_diagnose_short_meters(data, graph, branch, result)
	for c: CircuitComponent in data.components.values():
		if c.kind != "source" or c.parameters.get("failed", false) or c.value("internal_resistance", 0.0) == 0.0:
			continue
		var p: String = conductors.find_node(graph.find_node(c.terminal("p")))
		var n: String = conductors.find_node(graph.find_node(c.terminal("n")))
		if p == n:
			result.diagnose("source_short_limited", "warning", c.id)
	SourceLoopFaults.diagnose(data, graph, result)
	return result.status == "error"

func _solve_island(nodes: Array[String], branches: Array[Dictionary], reference_node: String, result: CircuitResult) -> Dictionary:
	var indices: Dictionary = {}
	for node: String in nodes:
		if node != reference_node:
			indices[node] = indices.size()
	var node_count: int = indices.size()
	var source_indices: Dictionary = {}
	for branch: Dictionary in branches:
		if branch["kind"] == "v":
			source_indices[branch["id"]] = node_count + source_indices.size()
	var size: int = node_count + source_indices.size()
	var matrix: Array[PackedFloat64Array] = []
	var rhs: PackedFloat64Array = PackedFloat64Array()
	rhs.resize(size)
	for i: int in range(size):
		var row: PackedFloat64Array = PackedFloat64Array()
		row.resize(size)
		matrix.append(row)
	for branch: Dictionary in branches:
		var a: int = indices.get(branch["a"], -1)
		var b: int = indices.get(branch["b"], -1)
		if branch["kind"] == "r":
			if branch["value"] == 0.0:
				continue
			var g: float = 1.0 / float(branch["value"])
			_stamp(matrix, a, a, g)
			_stamp(matrix, b, b, g)
			_stamp(matrix, a, b, -g)
			_stamp(matrix, b, a, -g)
		else:
			var index: int = source_indices[branch["id"]]
			_stamp(matrix, a, index, 1.0)
			_stamp(matrix, index, a, 1.0)
			_stamp(matrix, b, index, -1.0)
			_stamp(matrix, index, b, -1.0)
			rhs[index] = branch["value"]
	var solved: Dictionary = DenseLinearSystem.solve(matrix, rhs)
	if solved["status"] in ["inconsistent", "numerical_failure"]:
		result.diagnose("conflicting_constraints" if solved["status"] == "inconsistent" else "numerical_failure", "error", "", reference_node)
		return {}
	if solved["status"] == "non_unique":
		result.diagnose("non_unique_solution", "warning", "", reference_node)
	var state: Dictionary = {"indices": indices, "solved": solved, "reference_node": reference_node, "branches": {}}
	var power_sum: float = 0.0
	var power_scale: float = 0.0
	for branch: Dictionary in branches:
		var voltage: Variant = _difference(branch["a"], branch["b"], state)
		var current: Variant = null
		if branch["kind"] == "v":
			current = DenseLinearSystem.evaluate({source_indices[branch["id"]]: 1.0}, solved)
		elif branch["value"] > 0.0 and voltage != null:
			current = float(voltage) / float(branch["value"])
		var power: Variant = null
		if voltage != null and current != null:
			power = float(voltage) * float(current)
			if not is_finite(float(power)) or not is_finite(float(current)):
				result.diagnose("numerical_failure", "error")
				return {}
		elif branch["kind"] == "r" and branch["value"] == 0.0:
			power = 0.0
		state["branches"][branch["id"]] = {"voltage": voltage, "current": current, "power": power}
		# Conservation uses the particular solution even when individual currents
		# are undetermined. These arbitrary currents are never published as readings.
		var node_a: float = 0.0 if branch["a"] == reference_node else float(solved["solution"][indices[branch["a"]]])
		var node_b: float = 0.0 if branch["b"] == reference_node else float(solved["solution"][indices[branch["b"]]])
		var audit_current: float = float(solved["solution"][source_indices[branch["id"]]]) if branch["kind"] == "v" else (node_a - node_b) / float(branch["value"])
		power_sum += (node_a - node_b) * audit_current
		power_scale += absf((node_a - node_b) * audit_current)
	for i: int in range(node_count):
		var residual: float = 0.0
		var current_scale: float = 0.0
		for j: int in range(size):
			var term: float = matrix[i][j] * float(solved["solution"][j])
			residual += term
			current_scale += absf(term)
		result.max_kcl_residual = maxf(result.max_kcl_residual, absf(residual))
		result.max_kcl_relative_residual = maxf(result.max_kcl_relative_residual, absf(residual) / maxf(1e-12, current_scale))
	result.max_power_residual = maxf(result.max_power_residual, absf(power_sum))
	result.max_power_relative_residual = maxf(result.max_power_relative_residual, absf(power_sum) / maxf(1e-12, power_scale))
	return state

func _stamp(matrix: Array[PackedFloat64Array], row: int, column: int, value: float) -> void:
	if row >= 0 and column >= 0:
		matrix[row][column] += value

func _voltage(node: String, state: Dictionary) -> Variant:
	if node == state["reference_node"]:
		return 0.0
	return DenseLinearSystem.evaluate({state["indices"][node]: 1.0}, state["solved"])

func _difference(a: String, b: String, state: Dictionary) -> Variant:
	var coefficients: Dictionary = {}
	if a != state["reference_node"]:
		coefficients[state["indices"][a]] = 1.0
	if b != state["reference_node"]:
		var index: int = state["indices"][b]
		coefficients[index] = float(coefficients.get(index, 0.0)) - 1.0
	return DenseLinearSystem.evaluate(coefficients, state["solved"])

func _read_component(c: CircuitComponent, graph: CircuitTopology, islands: Dictionary, states: Dictionary, branches: Dictionary, result: CircuitResult) -> Dictionary:
	var keys: Array = c.terminal_keys()
	if c.kind == "spdt" and int(c.parameters.get("throw", 0)) == 2:
		keys = ["common", "two"]
	var input_port: String = "p"
	var range_value: float = c.value("range", 3.0)
	if graph.meter_inputs.has(c.id):
		var used: Array = graph.meter_inputs[c.id]
		input_port = "low" if used.has("low") else "high"
		keys = [input_port, "n"]
		range_value = c.value("range", 0.0003) if c.kind == "galvanometer" else c.value(input_port + "_range", 0.6 if c.kind == "ammeter" and input_port == "low" else 3.0 if c.kind == "ammeter" or input_port == "low" else 15.0)
	if c.parameters.get("failed", false):
		result.diagnose("equipment_failed", "warning", c.id)
		return {"voltage": null, "current": 0.0, "power": 0.0, "reading": null, "failed": true, "range": range_value, "active_port": input_port}
	var a: String = graph.find_node(c.terminal(keys[0]))
	var b: String = graph.find_node(c.terminal(keys[1]))
	var voltage: Variant = null
	if islands[a] == islands[b]:
		voltage = _difference(a, b, states[islands[a]])
	var current: Variant = null
	var power: Variant = null
	var values: Dictionary = {"voltage": voltage, "current": current, "power": power}
	var main_id: String = c.id + "/" + (input_port if graph.meter_inputs.has(c.id) and c.kind != "galvanometer" else "main")
	if branches.has(main_id):
		var main: Dictionary = branches[main_id]
		current = main["current"]
		if voltage != null and current != null:
			power = float(voltage) * float(current)
	elif (c.kind == "source" and not c.parameters.get("enabled", true)) or c.kind in ["voltmeter", "switch", "spdt", "led"] or (c.kind == "lamp" and c.parameters.get("burned", false)):
		current = 0.0
		power = 0.0
	values["current"] = current
	values["power"] = power
	match c.kind:
		"rheostat":
			values["segments"] = {"left": branches[c.id + "/left"], "right": branches[c.id + "/right"]}
			values.erase("current")
			var left_power: Variant = branches[c.id + "/left"]["power"]
			var right_power: Variant = branches[c.id + "/right"]["power"]
			values["power"] = null
			if left_power != null and right_power != null:
				values["power"] = float(left_power) + float(right_power)
		"ammeter", "voltmeter", "galvanometer":
			var reading: Variant = current if c.kind in ["ammeter", "galvanometer"] else voltage
			if graph.meter_inputs.has(c.id):
				var used: Array = graph.meter_inputs[c.id]
				if used.has("low") and used.has("high"):
					reading = null
					result.diagnose("meter_multiple_ranges", "warning", c.id)
				elif not used.has("n") or used.size() != 2:
					reading = null
			if c.kind == "galvanometer":
				var sum_power: Variant = 0.0
				for branch_id: String in graph.component_branches.get(c.id, []):
					var branch_power: Variant = branches[branch_id].get("power")
					if branch_power == null:
						sum_power = null
						break
					sum_power = float(sum_power) + float(branch_power)
				values["power"] = sum_power
			values["reading"] = reading
			values["range"] = range_value
			values["active_port"] = input_port
			if reading == null:
				result.diagnose("measurement_undefined", "warning", c.id)
			else:
				if float(reading) < -1e-10 and c.kind != "galvanometer":
					result.diagnose("meter_reversed", "warning", c.id)
				if absf(float(reading)) > range_value + 1e-10:
					result.diagnose("meter_over_range", "warning", c.id)
		"led":
			values["brightness"] = clampf(float(current) / c.value("rated_current", 0.02), 0.0, 1.0) if current != null else 0.0
			if current != null and float(current) > c.value("rated_current", 0.02) * 1.5:
				result.diagnose("led_over_current", "warning", c.id)
			if voltage != null and float(voltage) < -5.0:
				result.diagnose("led_reverse_voltage", "warning", c.id)
		"motor":
			var speed: Variant = null
			if current != null:
				speed = 0.0 if c.parameters.get("stalled", false) else c.value("constant", 0.02) * float(current) / c.value("drag", 0.00004)
			values["angular_speed"] = speed
			values["back_emf"] = null
			values["mechanical_power"] = null
			if speed != null:
				values["back_emf"] = c.value("constant", 0.02) * float(speed)
				values["mechanical_power"] = c.value("drag", 0.00004) * pow(float(speed), 2.0)
		"lamp":
			values["burned"] = c.parameters.get("burned", false)
			if values["burned"]:
				result.diagnose("lamp_burned", "warning", c.id)
			values["brightness"] = null
			if power != null:
				values["brightness"] = clampf(float(power) / c.value("rated_power", 1.5), 0.0, 1.0)
		"switch":
			if not c.parameters.get("closed", false):
				result.diagnose("switch_open", "info", c.id)
		"source":
			if current != null and float(current) == 0.0:
				result.diagnose("source_no_load", "info", c.id)
	return values

func _diagnose_short_meters(data: CircuitData, graph: CircuitTopology, source: Dictionary, result: CircuitResult) -> void:
	# A zero-ohm meter that is necessary to complete this short is exposed to a fault.
	# This is a topology hazard, never an invented infinite current measurement.
	for c: CircuitComponent in data.components.values():
		if c.kind != "ammeter" or c.parameters.get("failed", false) or c.value("resistance", 0.0) != 0.0:
			continue
		var without_meter: CircuitTopology = CircuitTopology.new()
		for key: String in graph.parent:
			without_meter.add_node(graph.find_node(key))
		for branch: Dictionary in graph.branches:
			if branch.owner != c.id and branch.kind == "v" and branch.value == 0.0:
				without_meter.merge(branch.a, branch.b)
		if without_meter.find_node(source.a) != without_meter.find_node(source.b):
			result.diagnose("meter_short_hazard", "warning", c.id)
