extends GutTest

func test_independent_short_and_constraint_conflict_keep_healthy_measurements() -> void:
	for shorted: bool in [true, false]:
		var data: CircuitData = CircuitData.new()
		data.add_component(CircuitComponent.new("good", "source", {"voltage":3.0}))
		data.add_component(CircuitComponent.new("load", "resistor", {"resistance":10.0}))
		data.connect_wire("a", "good::p", "load::a")
		data.connect_wire("b", "good::n", "load::b")
		data.add_component(CircuitComponent.new("bad", "source", {"voltage":3.0}))
		if shorted:
			data.connect_wire("c", "bad::p", "bad::n")
		else:
			data.add_component(CircuitComponent.new("conflict", "source", {"voltage":4.0}))
			data.connect_wire("c", "bad::p", "conflict::p")
			data.connect_wire("d", "bad::n", "conflict::n")
		var result: CircuitResult = DCSolver.new().solve(data)
		assert_eq(result.status, "error")
		assert_true(result.has_diagnostic("source_short" if shorted else "conflicting_constraints"))
		assert_almost_eq(result.component_values.load.current, 0.3, 1e-12)
		assert_almost_eq(result.component_values.load.power, 0.9, 1e-12)

func test_warning_priority_beats_unused_meter_and_is_insertion_independent() -> void:
	var result: CircuitResult = CircuitResult.new()
	result.diagnose("measurement_undefined", "warning", "unused")
	result.diagnose("meter_over_range", "warning", "live")
	assert_eq(CircuitMessages.sorted_diagnostics(result)[0].component_id, "live")
	result.diagnose("equipment_failed", "warning", "broken")
	assert_eq(CircuitMessages.sorted_diagnostics(result)[0].component_id, "broken")
	result.diagnose("source_short", "error", "source")
	assert_eq(CircuitMessages.sorted_diagnostics(result)[0].component_id, "source")

func test_reconnect_preserves_wire_id_color_and_invalid_drop_is_atomic() -> void:
	var data: CircuitData = CircuitData.new()
	for id: String in ["one", "two", "three"]:
		data.add_component(CircuitComponent.new(id, "resistor"))
	data.connect_wire("stable", "one::a", "two::b", "blue")
	assert_true(data.reconnect_wire("stable", "to", "three::a"))
	assert_eq(data.wires.stable["from"], "one::a")
	assert_eq(data.wires.stable["to"], "three::a")
	assert_eq(data.wires.stable.color, "blue")
	assert_false(data.reconnect_wire("stable", "to", "missing::a"))
	assert_false(data.reconnect_wire("stable", "to", "one::a"))
	assert_eq(data.wires.stable["to"], "three::a")

func test_led_severe_overload_fails_open_and_replacement_restores_conduction() -> void:
	var session: ElectricitySession = ElectricitySession.new()
	session.circuit.add_component(CircuitComponent.new("s", "source", {"voltage":3.0}))
	session.circuit.add_component(CircuitComponent.new("d", "led"))
	session.connect_terminals("s::p", "d::a")
	session.connect_terminals("s::n", "d::b")
	session.flush()
	assert_almost_eq(session.latest.component_values.d.current, 0.05, 1e-10)
	session.advance(1.1)
	assert_true(session.circuit.components.d.parameters.get("failed", false))
	assert_eq(session.latest.component_values.d.current, 0.0)
	session.replace_equipment("d")
	session.flush()
	assert_almost_eq(session.latest.component_values.d.current, 0.05, 1e-10)
