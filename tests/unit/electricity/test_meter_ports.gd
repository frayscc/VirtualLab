extends GutTest
var wire_counter: int = 0
var data: CircuitData

func before_each() -> void:
	wire_counter = 0
	data = CircuitData.new()
	data.add_component(CircuitComponent.new("s", "source", {"voltage": 6.0}))
	data.add_component(CircuitComponent.new("r", "resistor", {"resistance": 10.0}))

func _wire(a: String, b: String) -> void:
	assert_true(data.connect_wire(str(wire_counter), a, b))
	wire_counter += 1

func _add_meter(kind: String) -> void:
	assert_true(data.add_component(CircuitComponent.new("m", kind, {"three_terminal": true, "low_range": 0.6 if kind == "ammeter" else 3.0, "high_range": 3.0 if kind == "ammeter" else 15.0})))

func test_ammeter_low_and_high_measure_actual_branch_current() -> void:
	_add_meter("ammeter")
	_wire("s::p", "m::low")
	_wire("m::n", "r::a")
	_wire("r::b", "s::n")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_almost_eq(result.component_values.m.reading, 0.6, 1e-9)
	assert_eq(result.component_values.m.range, 0.6)
	assert_false(result.has_diagnostic("meter_over_range"))
	data.remove_wire("0")
	_wire("s::p", "m::high")
	result = DCSolver.new().solve(data)
	assert_almost_eq(result.component_values.m.reading, 0.6, 1e-9)
	assert_eq(result.component_values.m.range, 3.0)
	assert_almost_eq(result.component_values.s.current, -0.6, 1e-9)

func test_voltmeter_ranges_reversal_and_ideal_loading() -> void:
	_add_meter("voltmeter")
	_wire("s::p", "r::a")
	_wire("r::b", "s::n")
	_wire("m::high", "r::a")
	_wire("m::n", "r::b")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_eq(result.component_values.m.reading, 6.0)
	assert_eq(result.component_values.m.range, 15.0)
	assert_eq(result.component_values.m.current, 0.0)
	assert_almost_eq(result.component_values.s.current, -0.6, 1e-9)
	data.remove_wire("2")
	_wire("m::low", "r::a")
	result = DCSolver.new().solve(data)
	assert_eq(result.component_values.m.reading, 6.0)
	assert_true(result.has_diagnostic("meter_over_range"))
	data.remove_wire("3")
	data.remove_wire("4")
	_wire("m::high", "r::b")
	_wire("m::n", "r::a")
	result = DCSolver.new().solve(data)
	assert_eq(result.component_values.m.reading, -6.0)
	assert_true(result.has_diagnostic("meter_reversed"))

func test_multiple_ranges_are_ambiguous_and_unconnected_is_unknown() -> void:
	_add_meter("ammeter")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_null(result.component_values.m.reading)
	_wire("s::p", "m::low")
	_wire("s::p", "m::high")
	_wire("m::n", "r::a")
	_wire("r::b", "s::n")
	result = DCSolver.new().solve(data)
	assert_ne(result.status, "error")
	assert_null(result.component_values.m.reading)
	assert_true(result.has_diagnostic("meter_multiple_ranges"))
	assert_almost_eq(result.component_values.s.current, -0.6, 1e-9)

func test_parameter_change_cannot_invalidate_stable_terminal_schema() -> void:
	_add_meter("voltmeter")
	var before: int = data.revision
	assert_false(data.set_parameters("m", {"three_terminal": false}))
	assert_eq(data.revision, before)
	assert_eq(data.components.m.terminal_ids().size(), 3)
	assert_false(data.add_component(CircuitComponent.new("bad", "lamp", {"failure_energy": 0.0})))
	assert_false(data.add_component(CircuitComponent.new("bad", "voltmeter", {"low_range": -1.0})))

func test_burned_lamp_is_open_circuit_and_preserves_terminals() -> void:
	assert_true(data.add_component(CircuitComponent.new("l", "lamp", {"resistance": 6.0, "rated_power": 1.5, "burned": true})))
	_wire("s::p", "l::a")
	_wire("l::b", "s::n")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_eq(result.component_values.l.current, 0.0)
	assert_eq(result.component_values.l.brightness, 0.0)
	assert_eq(result.component_values.l.voltage, 6.0)
	assert_true(result.has_diagnostic("lamp_burned"))
	assert_almost_eq(result.component_values.s.current, 0.0, 1e-9)
