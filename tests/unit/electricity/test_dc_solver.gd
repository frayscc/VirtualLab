extends GutTest

var circuit: CircuitData
var solver: DCSolver
var wire_count: int

func before_each() -> void:
	circuit = CircuitData.new()
	solver = DCSolver.new()
	wire_count = 0

func device(id: String, kind: String, parameters: Dictionary = {}) -> CircuitComponent:
	var component: CircuitComponent = CircuitComponent.new(id, kind, parameters)
	assert_true(circuit.add_component(component))
	return component

func wire(a: String, b: String) -> void:
	wire_count += 1
	assert_true(circuit.connect_wire("wire_%d" % wire_count, a, b))

func source(voltage: float = 6.0) -> void:
	device("s", "source", {"voltage": voltage})

func load_resistor(resistance: float = 6.0) -> void:
	device("r", "resistor", {"resistance": resistance})
	wire("s::p", "r::a")
	wire("s::n", "r::b")

func values(result: CircuitResult, id: String) -> Dictionary:
	return result.component_values[id]

func assert_valid(result: CircuitResult, current_tolerance: float = 1e-8) -> void:
	assert_ne(result.status, "error", str(result.diagnostics))
	assert_lt(result.max_kcl_residual, current_tolerance)
	assert_lt(result.max_power_residual, 1e-7)
	assert_lt(result.max_kcl_relative_residual, 1e-9)
	assert_lt(result.max_power_relative_residual, 1e-9)
	assert_finite_tree(result.component_values)
	assert_finite_tree(result.terminal_voltages)

func assert_finite_tree(raw: Variant) -> void:
	if raw is Dictionary:
		for value: Variant in raw.values():
			assert_finite_tree(value)
	elif raw is Array:
		for value: Variant in raw:
			assert_finite_tree(value)
	elif raw is float:
		assert_true(is_finite(raw))

func test_series_truth() -> void:
	source()
	device("r1", "resistor", {"resistance": 2.0})
	device("r2", "resistor", {"resistance": 4.0})
	wire("s::p", "r1::a")
	wire("r1::b", "r2::a")
	wire("r2::b", "s::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r1")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "r1")["voltage"], 2.0, 1e-9)
	assert_almost_eq(values(result, "r2")["voltage"], 4.0, 1e-9)
	assert_almost_eq(values(result, "s")["current"], -1.0, 1e-9)

func test_parallel_truth_and_multi_wire_terminal() -> void:
	source()
	load_resistor()
	device("r2", "resistor", {"resistance": 3.0})
	wire("s::p", "r2::a")
	wire("s::n", "r2::b")
	wire("r::a", "r2::a")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "r2")["current"], 2.0, 1e-9)
	assert_almost_eq(values(result, "s")["current"], -3.0, 1e-9)
	assert_eq(result.terminal_nodes["r::a"], result.terminal_nodes["r2::a"])

func test_mixed_truth() -> void:
	source(12.0)
	device("r1", "resistor", {"resistance": 2.0})
	device("r2", "resistor", {"resistance": 6.0})
	device("r3", "resistor", {"resistance": 3.0})
	wire("s::p", "r1::a")
	wire("r1::b", "r2::a")
	wire("r1::b", "r3::a")
	wire("r2::b", "s::n")
	wire("r3::b", "s::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r1")["current"], 3.0, 1e-9)
	assert_almost_eq(values(result, "r2")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "r3")["current"], 2.0, 1e-9)

func test_balanced_bridge_not_series_parallel_template() -> void:
	source()
	for id: String in ["a", "b", "c", "d", "bridge"]:
		device(id, "resistor", {"resistance": 10.0})
	wire("s::p", "a::a")
	wire("s::p", "c::a")
	wire("a::b", "b::a")
	wire("c::b", "d::a")
	wire("b::b", "s::n")
	wire("d::b", "s::n")
	wire("bridge::a", "a::b")
	wire("bridge::b", "c::b")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "bridge")["current"], 0.0, 1e-9)
	assert_almost_eq(values(result, "s")["current"], -0.6, 1e-9)

func switch_fixture(closed: bool, resistance: float = 0.0) -> void:
	source()
	device("r", "resistor", {"resistance": 4.0})
	device("k", "switch", {"closed": closed, "on_resistance": resistance})
	wire("s::p", "k::a")
	wire("k::b", "r::a")
	wire("r::b", "s::n")

func test_switch_closed_open_recompute_no_stale_results() -> void:
	switch_fixture(true)
	var closed: CircuitResult = solver.solve(circuit)
	assert_valid(closed)
	assert_almost_eq(values(closed, "k")["current"], 1.5, 1e-9)
	assert_true(circuit.set_parameters("k", {"closed": false}))
	var opened: CircuitResult = solver.solve(circuit)
	assert_valid(opened)
	assert_almost_eq(values(opened, "r")["current"], 0.0, 1e-9)
	assert_almost_eq(values(opened, "k")["voltage"], 6.0, 1e-9)
	assert_true(opened.has_diagnostic("switch_open"))
	assert_gt(opened.revision, closed.revision)

func test_nonideal_switch_contact() -> void:
	switch_fixture(true, 2.0)
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "k")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "k")["voltage"], 2.0, 1e-9)

func meter_fixture(reverse: bool = false, meter_resistance: float = 0.0) -> void:
	source()
	device("r", "resistor", {"resistance": 6.0})
	device("a", "ammeter", {"range": 0.6, "resistance": meter_resistance})
	device("v", "voltmeter", {"range": 3.0})
	wire("s::p", "a::n" if reverse else "a::p")
	wire("r::a", "a::p" if reverse else "a::n")
	wire("r::b", "s::n")
	wire("v::p" if not reverse else "v::n", "r::a")
	wire("v::n" if not reverse else "v::p", "r::b")

func test_ideal_meters_and_over_range() -> void:
	meter_fixture()
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "a")["reading"], 1.0, 1e-9)
	assert_almost_eq(values(result, "v")["reading"], 6.0, 1e-9)
	assert_almost_eq(values(result, "v")["current"], 0.0, 1e-9)
	assert_true(result.has_diagnostic("meter_over_range"))
	assert_false(result.has_diagnostic("meter_reversed"))

func test_meter_reversed_preserves_signed_reading() -> void:
	meter_fixture(true)
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "a")["reading"], -1.0, 1e-9)
	assert_almost_eq(values(result, "v")["reading"], -6.0, 1e-9)
	assert_true(result.has_diagnostic("meter_reversed"))

func test_nonideal_ammeter() -> void:
	meter_fixture(false, 2.0)
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "a")["reading"], 0.75, 1e-9)
	assert_almost_eq(values(result, "v")["reading"], 4.5, 1e-9)

func test_nonideal_voltmeter_loads_circuit() -> void:
	source()
	load_resistor()
	device("v", "voltmeter", {"input_resistance": 6.0, "range": 15.0})
	wire("s::p", "v::p")
	wire("s::n", "v::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "v")["reading"], 6.0, 1e-9)
	assert_almost_eq(values(result, "v")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "s")["current"], -2.0, 1e-9)

func rheostat_fixture(position: float, reversed_end: bool = false) -> void:
	source()
	device("r", "resistor", {"resistance": 6.0})
	device("h", "rheostat", {"resistance": 20.0, "position": position})
	wire("s::p", "h::rail_left")
	wire("h::right" if reversed_end else "h::left", "r::a")
	wire("r::b", "s::n")

func test_rheostat_left_wiper_quarter_and_other_end_open() -> void:
	rheostat_fixture(0.25)
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r")["current"], 6.0 / 11.0, 1e-9)
	assert_almost_eq(values(result, "h")["segments"]["right"]["current"], 0.0, 1e-9)
	assert_eq(result.terminal_nodes["h::rail_left"], result.terminal_nodes["h::rail_right"])

func test_rheostat_right_wiper_uses_complement() -> void:
	rheostat_fixture(0.25, true)
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r")["current"], 6.0 / 21.0, 1e-9)

func test_rheostat_boundaries_zero_and_full() -> void:
	rheostat_fixture(0.0)
	var zero: CircuitResult = solver.solve(circuit)
	assert_valid(zero)
	assert_almost_eq(values(zero, "r")["current"], 1.0, 1e-9)
	assert_true(circuit.set_parameters("h", {"resistance": 20.0, "position": 1.0}))
	var full: CircuitResult = solver.solve(circuit)
	assert_valid(full)
	assert_almost_eq(values(full, "r")["current"], 6.0 / 26.0, 1e-9)

func test_rheostat_lower_ends_total_constant_wiper_voltage_changes() -> void:
	source()
	device("h", "rheostat", {"resistance": 20.0, "position": 0.25})
	wire("s::p", "h::left")
	wire("s::n", "h::right")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "s")["current"], -0.3, 1e-9)
	assert_almost_eq(result.terminal_voltages["h::rail_left"], 4.5, 1e-9)
	assert_true(circuit.set_parameters("h", {"resistance": 20.0, "position": 0.75}))
	result = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "s")["current"], -0.3, 1e-9)
	assert_almost_eq(result.terminal_voltages["h::rail_left"], 1.5, 1e-9)

func test_rheostat_all_four_terminals_load_both_segments() -> void:
	source()
	device("h", "rheostat", {"resistance": 20.0, "position": 0.5})
	device("r", "resistor", {"resistance": 10.0})
	wire("s::p", "h::left")
	wire("s::n", "h::right")
	wire("r::a", "h::rail_left")
	wire("r::b", "h::right")
	# Lower-right 10Ω || external 10Ω gives 5Ω; total 15Ω.
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "s")["current"], -0.4, 1e-9)
	assert_almost_eq(values(result, "r")["current"], 0.2, 1e-9)
	assert_almost_eq(values(result, "h")["segments"]["left"]["current"], 0.4, 1e-9)

func test_rheostat_two_upper_posts_short_source() -> void:
	source()
	device("h", "rheostat")
	wire("s::p", "h::rail_left")
	wire("s::n", "h::rail_right")
	var result: CircuitResult = solver.solve(circuit)
	assert_eq(result.status, "error")
	assert_true(result.has_diagnostic("source_short"))
	assert_true(result.component_values.is_empty())

func test_source_direct_short_and_recovery() -> void:
	source()
	load_resistor()
	wire("s::p", "s::n")
	var shorted: CircuitResult = solver.solve(circuit)
	assert_eq(shorted.status, "error")
	assert_true(shorted.has_diagnostic("source_short"))
	assert_true(shorted.terminal_voltages.is_empty())
	circuit.remove_wire("wire_3")
	var repaired: CircuitResult = solver.solve(circuit)
	assert_valid(repaired)
	assert_almost_eq(values(repaired, "r")["current"], 1.0, 1e-9)

func test_short_through_ammeter() -> void:
	source()
	device("a", "ammeter")
	wire("s::p", "a::p")
	wire("s::n", "a::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_eq(result.status, "error")
	assert_true(result.has_diagnostic("source_short"))

func test_zero_ohm_series_current_not_fake_resistance() -> void:
	source()
	device("z", "resistor", {"resistance": 0.0})
	device("r", "resistor", {"resistance": 6.0})
	wire("s::p", "z::a")
	wire("z::b", "r::a")
	wire("r::b", "s::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "z")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "z")["voltage"], 0.0, 1e-9)

func test_floating_resistor_and_meter_between_islands() -> void:
	source()
	load_resistor()
	device("loose", "resistor")
	device("v", "voltmeter")
	wire("s::p", "v::p")
	wire("loose::a", "v::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "loose")["current"], 0.0, 1e-9)
	assert_null(values(result, "v")["reading"])
	assert_true(result.has_diagnostic("floating_island"))
	assert_true(result.has_diagnostic("measurement_undefined"))

func test_disconnected_sources_solve_independently() -> void:
	source()
	load_resistor()
	device("s2", "source", {"voltage": 3.0})
	device("r2", "resistor", {"resistance": 6.0})
	wire("s2::p", "r2::a")
	wire("s2::n", "r2::b")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "r2")["current"], 0.5, 1e-9)
	assert_ne(result.terminal_islands["s::p"], result.terminal_islands["s2::p"])

func test_series_sources_add_voltage() -> void:
	source(1.5)
	device("s2", "source", {"voltage": 1.5})
	device("r", "resistor", {"resistance": 3.0})
	wire("s::n", "s2::p")
	wire("s::p", "r::a")
	wire("s2::n", "r::b")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r")["current"], 1.0, 1e-9)

func test_parallel_identical_sources_preserve_unique_voltage_not_current() -> void:
	source()
	load_resistor()
	device("s2", "source", {"voltage": 6.0})
	wire("s::p", "s2::p")
	wire("s::n", "s2::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_true(result.has_diagnostic("non_unique_solution"))
	assert_almost_eq(values(result, "r")["current"], 1.0, 1e-9)
	assert_null(values(result, "s")["current"])
	assert_null(values(result, "s2")["current"])

func test_conflicting_sources_return_no_readings() -> void:
	source()
	device("s2", "source", {"voltage": 9.0})
	wire("s::p", "s2::p")
	wire("s::n", "s2::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_eq(result.status, "error")
	assert_true(result.has_diagnostic("conflicting_constraints"))
	assert_true(result.component_values.is_empty())

func test_parallel_ammeters_are_undetermined_not_zero() -> void:
	source()
	device("r", "resistor", {"resistance": 6.0})
	for id: String in ["a", "a2"]:
		device(id, "ammeter")
		wire("s::p", id + "::p")
		wire("r::a", id + "::n")
	wire("r::b", "s::n")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_null(values(result, "a")["reading"])
	assert_null(values(result, "a2")["reading"])
	assert_almost_eq(values(result, "r")["current"], 1.0, 1e-9)
	assert_true(result.has_diagnostic("non_unique_solution"))

func test_source_internal_resistance_and_short_current_are_finite() -> void:
	device("s", "source", {"voltage": 6.0, "internal_resistance": 2.0})
	load_resistor(4.0)
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r")["current"], 1.0, 1e-9)
	assert_almost_eq(values(result, "s")["voltage"], 4.0, 1e-9)
	wire("s::p", "s::n")
	result = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "s")["current"], -3.0, 1e-9)
	assert_true(result.has_diagnostic("source_short_limited"))

func test_lamp_power_brightness_truth_and_clamp() -> void:
	source(3.0)
	device("lamp", "lamp", {"resistance": 6.0, "rated_power": 3.0})
	wire("s::p", "lamp::a")
	wire("s::n", "lamp::b")
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "lamp")["power"], 1.5, 1e-9)
	assert_almost_eq(values(result, "lamp")["brightness"], 0.5, 1e-9)
	assert_true(circuit.set_parameters("s", {"voltage": 6.0}))
	result = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "lamp")["power"], 6.0, 1e-9)
	assert_almost_eq(values(result, "lamp")["brightness"], 1.0, 1e-9)

func test_remove_component_cleans_all_incident_wires() -> void:
	source()
	load_resistor()
	device("v", "voltmeter")
	wire("r::a", "v::p")
	wire("r::b", "v::n")
	circuit.remove_component("r")
	assert_true(circuit.wires.is_empty())
	assert_false(circuit.terminals().has("r::a"))
	assert_false(circuit.connect_wire("bad", "s::p", "r::a"))
	assert_false(circuit.add_component(CircuitComponent.new("s", "source")))
	assert_valid(solver.solve(circuit))

func test_reject_invalid_parameters_and_corrupted_wire_safely() -> void:
	for bad: Variant in [NAN, INF, -1.0, 1e-300, "10"]:
		assert_false(circuit.add_component(CircuitComponent.new("bad", "resistor", {"resistance": bad})))
	assert_false(circuit.add_component(CircuitComponent.new("bad", "rheostat", {"position": 1.1})))
	assert_false(circuit.add_component(CircuitComponent.new("bad", "switch", {"closed": 1})))
	assert_false(circuit.add_component(CircuitComponent.new("bad", "lamp", {"resistance": 0.0})))
	assert_false(circuit.add_component(CircuitComponent.new("bad", "lamp", {"rated_power": 1e-300})))
	assert_false(circuit.add_component(CircuitComponent.new("bad", "ammeter", {"range": 1e-300})))
	assert_false(circuit.add_component(CircuitComponent.new("bad", "resistor", {"typo": 1})))
	source()
	circuit.wires["broken"] = {"from": "s::p", "to": "missing"}
	var result: CircuitResult = solver.solve(circuit)
	assert_eq(result.status, "error")
	assert_true(result.has_diagnostic("dangling_wire"))

func test_extreme_slider_segment_returns_diagnostic_not_infinity() -> void:
	rheostat_fixture(1e-300)
	var result: CircuitResult = solver.solve(circuit)
	assert_eq(result.status, "error")
	assert_true(result.has_diagnostic("invalid_input"))
	assert_true(result.component_values.is_empty())
	assert_true(circuit.set_parameters("h", {"resistance": 1e-9, "position": 1e-300}))
	result = solver.solve(circuit)
	assert_eq(result.status, "error", "underflow must not silently become ideal zero")
	assert_true(result.has_diagnostic("invalid_input"))

func test_empty_circuit_and_null_input() -> void:
	var empty: CircuitResult = solver.solve(circuit)
	assert_eq(empty.status, "ok")
	assert_true(empty.component_values.is_empty())
	assert_eq(solver.solve(null).status, "error")

func test_deterministic_seeded_series_networks_and_conservation() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 472
	for trial: int in range(20):
		circuit = CircuitData.new()
		wire_count = 0
		var voltage: float = rng.randf_range(1.5, 15.0)
		source(voltage)
		var total: float = 0.0
		var last: String = "s::p"
		for index: int in range(8):
			var resistance: float = rng.randf_range(1.0, 100.0)
			total += resistance
			var id: String = "r%d" % index
			device(id, "resistor", {"resistance": resistance})
			wire(last, id + "::a")
			last = id + "::b"
		wire(last, "s::n")
		var result: CircuitResult = solver.solve(circuit)
		assert_valid(result)
		assert_almost_eq(values(result, "s")["current"], -voltage / total, 1e-9)
		assert_almost_eq(values(result, "r0")["current"], voltage / total, 1e-9)

func test_wire_deletion_disconnects_and_reconnection_restores() -> void:
	source()
	load_resistor()
	var connected: CircuitResult = solver.solve(circuit)
	assert_valid(connected)
	circuit.remove_wire("wire_1")
	var opened: CircuitResult = solver.solve(circuit)
	assert_valid(opened)
	assert_almost_eq(values(opened, "r")["current"], 0.0, 1e-9)
	assert_almost_eq(values(opened, "s")["current"], 0.0, 1e-9)
	assert_true(opened.has_diagnostic("source_no_load"))
	wire("s::p", "r::a")
	var restored: CircuitResult = solver.solve(circuit)
	assert_valid(restored)
	assert_almost_eq(values(restored, "r")["current"], 1.0, 1e-9)
	assert_eq(circuit.components["r"].terminal("a"), "r::a")

func test_wire_order_and_color_do_not_change_topology_or_solution() -> void:
	source()
	load_resistor()
	var original: CircuitResult = solver.solve(circuit)
	circuit.remove_wire("wire_1")
	circuit.remove_wire("wire_2")
	assert_true(circuit.connect_wire("blue", "r::b", "s::n", "blue"))
	assert_true(circuit.connect_wire("black", "r::a", "s::p", "black"))
	assert_true(circuit.connect_wire("duplicate", "r::a", "s::p"))
	assert_true(circuit.connect_wire("self", "r::a", "r::a"))
	var changed: CircuitResult = solver.solve(circuit)
	assert_valid(changed)
	assert_eq(changed.terminal_nodes, original.terminal_nodes)
	assert_eq(changed.component_values, original.component_values)

func test_failed_parameter_change_is_atomic_and_external_corruption_rejected() -> void:
	source()
	load_resistor()
	var revision: int = circuit.revision
	assert_false(circuit.set_parameters("r", {"resistance": -2.0}))
	assert_eq(circuit.revision, revision)
	assert_almost_eq(circuit.components["r"].value("resistance", 0.0), 6.0, 1e-12)
	circuit.components["r"].parameters["resistance"] = NAN
	var result: CircuitResult = solver.solve(circuit)
	assert_eq(result.status, "error")
	assert_true(result.has_diagnostic("invalid_input"))
	assert_true(result.component_values.is_empty())

func test_maximum_capacity_and_invalid_identity() -> void:
	assert_false(circuit.add_component(CircuitComponent.new("", "resistor")))
	assert_false(circuit.add_component(CircuitComponent.new("id::collision", "resistor")))
	assert_false(circuit.add_component(CircuitComponent.new("id", "unsupported")))
	for index: int in range(128):
		device("r%d" % index, "resistor")
	assert_eq(circuit.terminals().size(), CircuitData.MAX_TERMINALS)
	assert_false(circuit.add_component(CircuitComponent.new("overflow", "resistor")))
	assert_valid(solver.solve(circuit))

func test_extreme_supported_resistances_remain_finite() -> void:
	source()
	load_resistor(1e12)
	var result: CircuitResult = solver.solve(circuit)
	assert_valid(result)
	assert_almost_eq(values(result, "r")["current"], 6e-12, 1e-18)
	assert_true(circuit.set_parameters("r", {"resistance": 1e-9}))
	result = solver.solve(circuit)
	assert_valid(result, 1e-3)
	assert_almost_eq(values(result, "r")["current"], 6e9, 1e-3)
