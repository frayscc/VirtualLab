extends GutTest

func _reading(id: String, value: Variant, full_scale: float = 1.0) -> CircuitResult:
	var result: CircuitResult = CircuitResult.new()
	result.component_values[id] = {"reading": value, "range": full_scale}
	return result

func test_meter_thresholds_signed_reverse_and_cooling() -> void:
	var model: EquipmentFailure = EquipmentFailure.new()
	for kind: String in EquipmentFailure.METERS:
		var c: CircuitComponent = CircuitComponent.new(kind, kind)
		assert_false(model.advance(c, _reading(kind, 1.4), 100.0), "small overload is a warning")
		assert_false(model.advance(c, _reading(kind, null), 100.0))
		assert_false(model.advance(c, _reading(kind, -0.4), 100.0), "mild reversal does not burn")
		if kind == "galvanometer":
			assert_false(model.advance(c, _reading(kind, -1.0), 100.0), "negative G full scale is normal")
		assert_false(model.advance(c, _reading(kind, 2.5), 0.4))
		assert_almost_eq(model.exposure[kind], 0.4, 1e-7)
		assert_false(model.advance(c, _reading(kind, 0.0), 1.0))
		assert_almost_eq(model.exposure[kind], 0.25, 1e-7)
		assert_true(model.advance(c, _reading(kind, 2.5), 0.75))
		model.reset(kind)
		assert_false(model.exposure.has(kind))
		assert_true(model.advance(c, _reading(kind, -2.5 if kind == "galvanometer" else -1.5), 1.0))

func test_short_detected_without_fabricating_infinite_current_and_replacement_preserves_wires() -> void:
	var domain: ElectricitySession = ElectricitySession.new()
	domain.circuit.add_component(CircuitComponent.new("s", "source", {"voltage": 3.0}))
	domain.connect_terminals("s::p", "s::n")
	domain.flush()
	assert_true(domain.latest.has_diagnostic("source_short"))
	assert_false(domain.latest.component_values.has("s"), "ideal short has no finite current")
	domain.advance(3.0)
	assert_false(domain.circuit.components.s.parameters.get("failed", false))
	assert_almost_eq(domain.failure.exposure.s, 0.75, 1e-7)
	domain.advance(1.0)
	assert_true(domain.circuit.components.s.parameters.failed)
	assert_true(domain.latest.has_diagnostic("equipment_failed"))
	assert_false(domain.latest.has_diagnostic("source_short"))
	assert_eq(domain.latest.component_values.s.current, 0.0)
	domain.replace_equipment("s")
	assert_false(domain.circuit.components.s.parameters.failed)
	assert_eq(domain.circuit.wires.size(), 1)
	domain.flush()
	assert_true(domain.latest.has_diagnostic("source_short"))
	domain.advance(4.0)
	assert_true(domain.circuit.components.s.parameters.failed, "uncorrected short damages replacement too")

func test_failed_meter_is_open_circuit_and_not_a_zero_reading() -> void:
	for kind: String in EquipmentFailure.METERS:
		var data: CircuitData = CircuitData.new()
		data.add_component(CircuitComponent.new("s", "source", {"voltage": 3.0}))
		data.add_component(CircuitComponent.new("r", "resistor", {"resistance": 10.0}))
		var params: Dictionary = {"failed": true}
		if kind != "galvanometer":
			params["three_terminal"] = true
		assert_true(data.add_component(CircuitComponent.new("m", kind, params)))
		data.connect_wire("w1", "s::p", "r::a")
		data.connect_wire("w2", "r::b", "m::low")
		data.connect_wire("w3", "m::n", "s::n")
		var result: CircuitResult = DCSolver.new().solve(data)
		assert_true(result.has_diagnostic("equipment_failed"))
		assert_null(result.component_values.m.reading)
		assert_almost_eq(result.component_values.r.current, 0.0, 1e-8)
		assert_eq(result.status, "warning")

func test_nonideal_short_and_finite_extreme_steps_are_bounded() -> void:
	var domain: ElectricitySession = ElectricitySession.new()
	domain.circuit.add_component(CircuitComponent.new("s", "source", {"voltage": 3.0, "internal_resistance": 0.5}))
	domain.connect_terminals("s::p", "s::n")
	domain.flush()
	assert_almost_eq(domain.latest.component_values.s.current, -6.0, 1e-8)
	assert_true(domain.latest.has_diagnostic("source_short_limited"))
	domain.advance(NAN)
	domain.advance(INF)
	assert_false(domain.circuit.components.s.parameters.get("failed", false))
	domain.advance(1e300)
	assert_true(domain.circuit.components.s.parameters.failed)
	assert_eq(domain.failure.exposure.s, 1.0)

func test_ideal_ammeter_short_is_topology_hazard_without_infinite_reading() -> void:
	var domain: ElectricitySession = ElectricitySession.new()
	domain.circuit.add_component(CircuitComponent.new("s", "source", {"voltage": 3.0}))
	domain.circuit.add_component(CircuitComponent.new("m", "ammeter", {"three_terminal": true}))
	domain.connect_terminals("s::p", "m::low")
	domain.connect_terminals("s::n", "m::n")
	domain.flush()
	assert_true(domain.latest.has_diagnostic("source_short"))
	assert_true(domain.latest.has_diagnostic("meter_short_hazard"))
	assert_false(domain.latest.component_values.has("m"))
	domain.advance(0.25)
	assert_true(domain.circuit.components.m.parameters.failed)
	assert_false(domain.circuit.components.s.parameters.get("failed", false), "meter burns open first")
	assert_false(domain.latest.has_diagnostic("source_short"))
	domain.replace_equipment("m")
	domain.flush()
	assert_true(domain.latest.has_diagnostic("meter_short_hazard"))
	# A separate short already bypasses the meter, so its actual current is undetermined.
	domain.connect_terminals("s::p", "s::n")
	domain.flush()
	assert_false(domain.latest.has_diagnostic("meter_short_hazard"), "do not claim current in bypassed ideal branch")

func test_failed_flags_reject_wrong_types_and_unrelated_components() -> void:
	assert_eq(CircuitComponent.new("r", "resistor", {"failed": true}).validation_error(), "invalid_parameter")
	assert_eq(CircuitComponent.new("m", "ammeter", {"failed": 1}).validation_error(), "invalid_parameter")
	assert_eq(CircuitComponent.new("s", "source", {"failed": false}).validation_error(), "")

func test_actual_mna_overload_damages_both_meter_types_and_replacement_restores_reading() -> void:
	for kind: String in ["ammeter", "voltmeter"]:
		var domain: ElectricitySession = ElectricitySession.new()
		domain.circuit.add_component(CircuitComponent.new("s", "source", {"voltage": 3.0 if kind == "ammeter" else 7.5}))
		domain.circuit.add_component(CircuitComponent.new("m", kind, {"three_terminal": true, "low_range": 0.6 if kind == "ammeter" else 3.0}))
		domain.circuit.add_component(CircuitComponent.new("r", "resistor", {"resistance": 2.0}))
		if kind == "ammeter":
			domain.connect_terminals("s::p", "r::a")
			domain.connect_terminals("r::b", "m::low")
		else:
			domain.connect_terminals("s::p", "m::low")
		domain.connect_terminals("m::n", "s::n")
		domain.flush()
		assert_almost_eq(domain.latest.component_values.m.reading, 1.5 if kind == "ammeter" else 7.5, 1e-8)
		domain.advance(0.5)
		assert_false(domain.circuit.components.m.parameters.get("failed", false))
		domain.advance(0.500001)
		assert_true(domain.circuit.components.m.parameters.failed)
		assert_null(domain.latest.component_values.m.reading)
		domain.replace_equipment("m")
		domain.set_parameter("s", "voltage", 0.6 if kind == "ammeter" else 1.5)
		domain.flush()
		assert_almost_eq(domain.latest.component_values.m.reading, 0.3 if kind == "ammeter" else 1.5, 1e-8)
		domain.advance(10.0)
		assert_false(domain.circuit.components.m.parameters.failed)

func test_damaged_high_range_meter_keeps_range_metadata() -> void:
	var data: CircuitData = CircuitData.new()
	data.add_component(CircuitComponent.new("s", "source"))
	data.add_component(CircuitComponent.new("m", "voltmeter", {"failed": true, "three_terminal": true, "high_range": 15.0}))
	data.connect_wire("w1", "s::p", "m::high")
	data.connect_wire("w2", "s::n", "m::n")
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_null(result.component_values.m.reading)
	assert_eq(result.component_values.m.range, 15.0)
	assert_eq(result.component_values.m.active_port, "high")
