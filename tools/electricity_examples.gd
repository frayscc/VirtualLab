extends SceneTree
## CLI acceptance harness: real solver output, no production scene loaded.

func _initialize() -> void:
	var examples: Array[Dictionary] = []
	for configuration: Dictionary in [
		{"name": "series", "parallel": false, "r1": 2.0, "r2": 4.0},
		{"name": "parallel", "parallel": true, "r1": 6.0, "r2": 3.0}
	]:
		var circuit: CircuitData = CircuitData.new()
		circuit.add_component(CircuitComponent.new("battery", "source", {"voltage": 6.0}))
		circuit.add_component(CircuitComponent.new("r1", "resistor", {"resistance": configuration["r1"]}))
		circuit.add_component(CircuitComponent.new("r2", "resistor", {"resistance": configuration["r2"]}))
		circuit.connect_wire("w1", "battery::p", "r1::a")
		if configuration["parallel"]:
			circuit.connect_wire("w2", "battery::p", "r2::a")
			circuit.connect_wire("w3", "battery::n", "r1::b")
		else:
			circuit.connect_wire("w2", "r1::b", "r2::a")
		circuit.connect_wire("w4", "r2::b", "battery::n")
		var result: CircuitResult = DCSolver.new().solve(circuit)
		if result.status == "error":
			print(JSON.stringify(result.diagnostics))
			quit(1)
			return
		examples.append({"name": configuration["name"], "status": result.status, "values": result.component_values, "diagnostics": result.diagnostics, "kcl_residual_A": result.max_kcl_residual, "power_residual_W": result.max_power_residual})
	print(JSON.stringify(examples, "  "))
	quit(0)
