class_name PeriodicSolver
extends RefCounted
## 32 uniform phase samples of quasi-static 50 Hz MNA; no reactive C/L model.
## Thermal resistance is held across the period and iterated on mean power.
const SAMPLES: int = 32
var dc: DCSolver = DCSolver.new()

func solve(data: CircuitData) -> CircuitResult:
	if data == null:
		return dc.solve(data)
	var groups: CircuitTopology = CircuitTopology.new()
	for c: CircuitComponent in data.components.values():
		if c == null or not c.validation_error().is_empty():
			return dc.solve(data)
		groups.add_node(c.id)
	for wire: Dictionary in data.wires.values():
		var a: String = str(wire.get("from", "")).get_slice("::", 0)
		var b: String = str(wire.get("to", "")).get_slice("::", 0)
		if not groups.parent.has(a) or not groups.parent.has(b):
			return dc.solve(data)
		groups.merge(a, b)
	var partitions: Dictionary = {}
	for c: CircuitComponent in data.components.values():
		var key: String = groups.find_node(c.id)
		if not partitions.has(key):
			partitions[key] = CircuitData.new()
		partitions[key].add_component(c)
	for id: String in data.wires:
		var wire: Dictionary = data.wires[id]
		partitions[groups.find_node(str(wire.from).get_slice("::", 0))].wires[id] = wire
	var combined: CircuitResult = CircuitResult.new()
	combined.revision = data.revision
	for part: CircuitData in partitions.values():
		var result: CircuitResult = _solve_network(part)
		for field: String in ["terminal_nodes", "terminal_voltages", "terminal_islands", "component_values"]:
			combined.get(field).merge(result.get(field))
		for d: Dictionary in result.diagnostics:
			combined.diagnose(d.code, d.severity, d.component_id, d.detail)
		for field: String in ["max_kcl_residual", "max_power_residual", "max_kcl_relative_residual", "max_power_relative_residual"]:
			combined.set(field, maxf(combined.get(field), result.get(field)))
	return combined

func _solve_network(data: CircuitData) -> CircuitResult:
	var ac: bool = false
	for c: CircuitComponent in data.components.values():
		ac = ac or (c.kind == "source" and c.parameters.get("ac", false) and c.parameters.get("enabled", true) and not c.parameters.get("failed", false))
	if not ac:
		return dc.solve(data)
	var working: CircuitData = CircuitData.new()
	var thermal: Array[String] = []
	for c: CircuitComponent in data.components.values():
		var copy: CircuitComponent = CircuitComponent.new(c.id, c.kind, c.parameters)
		if c.kind == "lamp" and c.parameters.get("temperature_dependent", false) and not c.parameters.get("burned", false):
			thermal.append(c.id)
			copy.parameters.temperature_dependent = false
		working.add_component(copy)
	working.wires = data.wires.duplicate(true)
	for iteration: int in range(80):
		var samples: Array[CircuitResult] = []
		for phase: int in range(SAMPLES):
			for c: CircuitComponent in data.components.values():
				if c.kind == "source" and c.parameters.get("ac", false):
					working.components[c.id].parameters.student = false
					working.components[c.id].parameters.voltage = sqrt(2.0) * c.value("voltage", 6.0) * sin(TAU * (phase + 0.5) / SAMPLES)
			var sample: CircuitResult = dc.solve(working)
			if sample.status == "error":
				return sample
			samples.append(sample)
		var result: CircuitResult = _average(data, samples)
		var converged: bool = true
		for id: String in thermal:
			var power: Variant = result.component_values[id].get("power")
			if power == null:
				continue
			var target: float = LampThermal.resistance(data.components[id], float(power))
			var current: float = working.components[id].value("resistance", 6.0)
			result.component_values[id].resistance = current
			result.component_values[id].temperature_kelvin = LampThermal.temperature(float(power), data.components[id].value("rated_power", 1.5))
			if absf(target - current) > maxf(target, current) * 1e-7:
				converged = false
				working.components[id].parameters.resistance = lerpf(current, target, 0.4)
		if converged:
			return result
	var failed: CircuitResult = CircuitResult.new()
	failed.diagnose("thermal_nonconvergence", "error")
	return failed

func _average(data: CircuitData, samples: Array[CircuitResult]) -> CircuitResult:
	var result: CircuitResult = CircuitResult.new()
	result.terminal_nodes = samples[0].terminal_nodes.duplicate()
	result.terminal_islands = samples[0].terminal_islands.duplicate()
	result.component_values = samples[0].component_values.duplicate(true)
	result.diagnostics = samples[0].diagnostics.duplicate(true)
	for terminal: String in samples[0].terminal_voltages:
		var mean: float = 0.0
		var known: bool = true
		for sample: CircuitResult in samples:
			if sample.terminal_voltages.get(terminal) == null or sample.terminal_islands.get(terminal) != result.terminal_islands.get(terminal):
				known = false
				break
			mean += float(sample.terminal_voltages[terminal]) / SAMPLES
		result.terminal_voltages[terminal] = null
		if known:
			result.terminal_voltages[terminal] = mean
	for sample: CircuitResult in samples:
		for field: String in ["max_kcl_residual", "max_power_residual", "max_kcl_relative_residual", "max_power_relative_residual"]:
			result.set(field, maxf(result.get(field), sample.get(field)))
	result.revision = data.revision
	# Drop instantaneous reversal/overload diagnostics; moving-coil reading is mean.
	result.diagnostics = result.diagnostics.filter(func(d: Dictionary) -> bool: return d.code not in ["meter_reversed", "meter_over_range", "led_over_current", "led_reverse_voltage"])
	result.status = "ok"
	for d: Dictionary in result.diagnostics:
		if d.severity == "warning":
			result.status = "warning"
	for c: CircuitComponent in data.components.values():
		var output: Dictionary = result.component_values[c.id].duplicate(true)
		for key: String in ["voltage", "current", "power", "reading", "brightness", "angular_speed"]:
			if not output.has(key):
				continue
			var sum: float = 0
			var squares: float = 0
			var known: bool = true
			for sample: CircuitResult in samples:
				var value: Variant = sample.component_values[c.id].get(key)
				if value == null:
					known = false
					break
				sum += float(value) / SAMPLES
				squares += float(value) * float(value) / SAMPLES
			output[key] = null
			if known:
				output[key] = sum
			if key in ["current", "voltage"]:
				output[key + "_rms"] = null
				if known:
					output[key + "_rms"] = sqrt(squares)
		if c.kind == "led":
			var peak_current: float = 0.0
			var reverse_voltage: float = 0.0
			for sample: CircuitResult in samples:
				var values: Dictionary = sample.component_values[c.id]
				if values.get("current") != null:
					peak_current = maxf(peak_current, float(values.current))
				if values.get("voltage") != null:
					reverse_voltage = minf(reverse_voltage, float(values.voltage))
			output["peak_current"] = peak_current
			output["reverse_voltage"] = reverse_voltage
		if c.kind == "lamp" and output.get("power") != null:
			output.brightness = clampf(float(output.power) / c.value("rated_power", 1.5), 0, 1)
		if c.kind in ["ammeter", "voltmeter", "galvanometer"]:
			output["ac_present"] = true
			result.diagnose("dc_meter_on_ac", "warning", c.id)
			var rms: Variant = output.get("current_rms" if c.kind != "voltmeter" else "voltage_rms")
			output["stress_reading"] = rms
			if rms != null and float(rms) > float(output.get("range", 3.0)):
				result.diagnose("meter_over_range", "warning", c.id)
		result.component_values[c.id] = output
	# Preserve diagnostics that occur only on one half-cycle (e.g. LED reverse stress).
	for sample: CircuitResult in samples:
		for d: Dictionary in sample.diagnostics:
			if d.code in ["led_reverse_voltage", "led_over_current"] and not result.diagnostics.has(d):
				result.diagnose(d.code, d.severity, d.component_id, d.detail)
	result.diagnose("ac_quasistatic", "info")
	return result
