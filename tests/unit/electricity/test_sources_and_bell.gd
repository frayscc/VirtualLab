extends GutTest

func _pair(resistance: float = 0.0) -> CircuitData:
	var data: CircuitData = CircuitData.new()
	data.add_component(CircuitComponent.new("a", "source", {"voltage": 3.0, "internal_resistance": resistance}))
	data.add_component(CircuitComponent.new("b", "source", {"voltage": 4.5, "internal_resistance": resistance}))
	data.connect_wire("series", "a::n", "b::p")
	return data

func test_additive_ideal_source_chain_short_marks_both_batteries() -> void:
	var data: CircuitData = _pair()
	data.connect_wire("short", "a::p", "b::n")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_true(result.has_diagnostic("source_short"))
	assert_eq(result.status, "error")
	assert_true(result.component_values.is_empty())
	var session: ElectricitySession = ElectricitySession.new()
	session.circuit = data
	session.flush()
	session.advance(4.0)
	assert_true(data.components.a.parameters.get("failed", false))
	assert_true(data.components.b.parameters.get("failed", false))

func test_internal_resistances_limit_series_short_to_sum_emf_over_sum_r() -> void:
	var data: CircuitData = _pair(0.5)
	data.connect_wire("short", "a::p", "b::n")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_ne(result.status, "error")
	assert_true(result.has_diagnostic("source_short_limited"))
	assert_almost_eq(result.component_values.a.current, -7.5, 1e-9)
	assert_almost_eq(result.component_values.b.current, -7.5, 1e-9)
	assert_lt(result.max_power_relative_residual, 1e-8)

func test_loaded_and_open_source_chains_are_not_shorts() -> void:
	var data: CircuitData = _pair()
	assert_false(DCSolver.new().solve(data).has_diagnostic("source_short"))
	data.add_component(CircuitComponent.new("r", "resistor", {"resistance": 15.0}))
	data.connect_wire("load_a", "a::p", "r::a")
	data.connect_wire("load_b", "b::n", "r::b")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_false(result.has_diagnostic("source_short"))
	assert_almost_eq(result.component_values.r.current, 0.5, 1e-9)

func test_equal_parallel_sources_remain_redundant_not_short() -> void:
	var data: CircuitData = _pair()
	data.remove_wire("series")
	data.components.b.parameters.voltage = 3.0
	data.connect_wire("p", "a::p", "b::p")
	data.connect_wire("n", "a::n", "b::n")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_false(result.has_diagnostic("source_short"))
	assert_true(result.has_diagnostic("non_unique_solution"))

func _ac(voltage: float, resistance: float) -> CircuitData:
	var data: CircuitData = CircuitData.new()
	data.add_component(CircuitComponent.new("s", "source", {"voltage": voltage, "ac": true}))
	data.add_component(CircuitComponent.new("r", "resistor", {"resistance": resistance}))
	data.connect_wire("a", "s::p", "r::a")
	data.connect_wire("b", "s::n", "r::b")
	return data

func test_220v_ac_is_rms_and_resistor_heating_is_correct() -> void:
	var result: CircuitResult = PeriodicSolver.new().solve(_ac(220.0, 1100.0))
	assert_ne(result.status, "error")
	assert_almost_eq(result.component_values.r.current_rms, 0.2, 1e-9)
	assert_almost_eq(result.component_values.r.voltage_rms, 220.0, 1e-8)
	assert_almost_eq(result.component_values.r.current, 0.0, 1e-9)
	assert_almost_eq(result.component_values.r.power, 44.0, 1e-7)
	assert_almost_eq(result.component_values.s.power, -44.0, 1e-7)

func test_ac_does_not_turn_dc_voltmeter_into_rms_meter() -> void:
	var data: CircuitData = _ac(6, 30)
	data.add_component(CircuitComponent.new("v", "voltmeter", {"range": 3.0}))
	data.connect_wire("vp", "v::p", "s::p")
	data.connect_wire("vn", "v::n", "s::n")
	var result: CircuitResult = PeriodicSolver.new().solve(data)
	assert_almost_eq(result.component_values.v.reading, 0.0, 1e-8)
	assert_almost_eq(result.component_values.v.stress_reading, 6.0, 1e-8)
	assert_true(result.has_diagnostic("dc_meter_on_ac"))
	assert_true(result.has_diagnostic("meter_over_range"))

func test_disabled_ac_output_is_open_and_zero_setting_is_finite() -> void:
	var data: CircuitData = _ac(6, 30)
	data.components.s.parameters.enabled = false
	var result: CircuitResult = PeriodicSolver.new().solve(data)
	assert_almost_eq(result.component_values.r.current, 0.0, 1e-9)
	data.components.s.parameters.enabled = true
	data.components.s.parameters.voltage = 0.0
	result = PeriodicSolver.new().solve(data)
	assert_almost_eq(result.component_values.r.power, 0.0, 1e-9)

func test_ac_thermal_lamp_matches_dc_rms_steady_temperature() -> void:
	var data: CircuitData = _ac(3, 6)
	data.components.r = CircuitComponent.new("r", "lamp", {"resistance": 6.0, "rated_power": 1.5, "temperature_dependent": true})
	var ac: CircuitResult = PeriodicSolver.new().solve(data)
	data.components.s.parameters.ac = false
	var dc: CircuitResult = DCSolver.new().solve(data)
	assert_ne(ac.status, "error")
	assert_almost_eq(ac.component_values.r.power, dc.component_values.r.power, 1e-5)
	assert_almost_eq(ac.component_values.r.resistance, dc.component_values.r.resistance, 1e-5)

func _bell(loop: bool) -> ElectricitySession:
	var session: ElectricitySession = ElectricitySession.new()
	session.circuit.add_component(CircuitComponent.new("s", "source", {"voltage": 6.0}))
	session.circuit.add_component(CircuitComponent.new("bell", "bell", {"resistance": 30.0}))
	session.connect_terminals("s::p", "bell::coil_a")
	if loop:
		session.connect_terminals("bell::coil_b", "bell::contact_a")
		session.connect_terminals("bell::contact_b", "s::n")
	else:
		session.connect_terminals("bell::coil_b", "s::n")
	session.flush()
	return session

func test_four_terminal_bell_interrupts_its_own_current_and_rings_repeatedly() -> void:
	var session: ElectricitySession = _bell(true)
	var open_seen: bool = false
	var closed_seen: bool = false
	for frame: int in range(120):
		session.advance(1.0 / 120.0)
		var mechanism: BellMechanism = session.bells.bell
		open_seen = open_seen or not mechanism.closed
		closed_seen = closed_seen or mechanism.closed
	assert_true(open_seen)
	assert_true(closed_seen)
	assert_gt(session.bells.bell.strikes, 4)
	assert_lt(session.bells.bell.strikes, 100)
	session.remove_wire(session.circuit.wires.keys()[0])
	for frame: int in range(60):
		session.advance(1.0 / 120.0)
	assert_almost_eq(session.bells.bell.displacement, 0.0, 1e-6)

func test_coil_only_holds_armature_without_repeating_bell_strikes() -> void:
	var session: ElectricitySession = _bell(false)
	for frame: int in range(120):
		session.advance(1.0 / 120.0)
	assert_eq(session.bells.bell.strikes, 1)
	assert_almost_eq(session.latest.component_values.bell.current, 0.2, 1e-9)

func test_unpowered_bell_and_invalid_time_cannot_ring() -> void:
	var bell: BellMechanism = BellMechanism.new()
	bell.advance(0.0, 0.25)
	bell.advance(NAN, 0.01)
	bell.advance(1.0, -1.0)
	assert_eq(bell.strikes, 0)
	assert_eq(bell.displacement, 0.0)
	assert_true(bell.closed)

func test_separate_dc_network_is_not_relabelled_as_ac() -> void:
	var data: CircuitData = _ac(6, 30)
	data.add_component(CircuitComponent.new("battery", "source", {"voltage": 3.0}))
	data.add_component(CircuitComponent.new("v", "voltmeter", {"range": 15.0}))
	data.connect_wire("vp", "v::p", "battery::p")
	data.connect_wire("vn", "v::n", "battery::n")
	var result: CircuitResult = PeriodicSolver.new().solve(data)
	assert_almost_eq(result.component_values.v.reading, 3.0, 1e-9)
	assert_false(result.component_values.v.get("ac_present", false))
	assert_false(result.component_values.v.has("stress_reading"))

func test_three_series_sources_short_through_ideal_ammeter() -> void:
	var data: CircuitData = _pair()
	data.add_component(CircuitComponent.new("c", "source", {"voltage": 1.5}))
	data.add_component(CircuitComponent.new("m", "ammeter"))
	data.connect_wire("c", "b::n", "c::p")
	data.connect_wire("mp", "c::n", "m::p")
	data.connect_wire("mn", "m::n", "a::p")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_true(result.has_diagnostic("source_short"))
	assert_true(result.has_diagnostic("meter_short_hazard"))
	for id: String in ["a", "b", "c"]:
		assert_true(result.diagnostics.any(func(d: Dictionary) -> bool: return d.code == "source_short" and d.component_id == id))
