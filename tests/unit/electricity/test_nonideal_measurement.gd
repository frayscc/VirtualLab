extends GutTest
var data: CircuitData
var wires: int = 0

func _wire(a: String, b: String) -> void:
	assert_true(data.connect_wire(str(wires), a, b))
	wires += 1

func test_finite_source_and_meter_resistances_load_both_ranges_with_kcl_and_power() -> void:
	for port: String in ["low", "high"]:
		data = CircuitData.new()
		wires = 0
		data.add_component(CircuitComponent.new("s", "source", {"voltage": 6.0, "internal_resistance": 2.0}))
		data.add_component(CircuitComponent.new("r", "resistor", {"resistance": 10.0}))
		data.add_component(CircuitComponent.new("a", "ammeter", {"three_terminal": true, "resistance": 1.0}))
		data.add_component(CircuitComponent.new("v", "voltmeter", {"three_terminal": true, "input_resistance": 10.0}))
		_wire("s::p", "a::" + port)
		_wire("a::n", "r::a")
		_wire("r::b", "s::n")
		_wire("v::" + port, "r::a")
		_wire("v::n", "r::b")
		var result: CircuitResult = DCSolver.new().solve(data)
		# 10 || 10 = 5 ohms, series 2 + 1 + 5 = 8 ohms.
		assert_almost_eq(result.component_values.a.reading, 0.75, 1e-9)
		assert_almost_eq(result.component_values.v.reading, 3.75, 1e-9)
		assert_almost_eq(result.component_values.v.current, 0.375, 1e-9)
		assert_almost_eq(result.component_values.s.voltage, 4.5, 1e-9)
		assert_almost_eq(result.component_values.r.current, 0.375, 1e-9)
		assert_lt(result.max_kcl_residual, 1e-8)
		assert_lt(result.max_power_residual, 1e-8)

func test_internal_resistance_limits_short_and_ideal_source_rejects_it() -> void:
	data = CircuitData.new()
	wires = 0
	data.add_component(CircuitComponent.new("s", "source", {"voltage": 6.0, "internal_resistance": 2.0}))
	_wire("s::p", "s::n")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_true(result.has_diagnostic("source_short_limited"))
	assert_almost_eq(result.component_values.s.current, -3.0, 1e-9)
	data.set_parameters("s", {"voltage": 6.0})
	result = DCSolver.new().solve(data)
	assert_true(result.has_diagnostic("source_short"))
