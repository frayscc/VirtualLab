extends GutTest
var data: CircuitData

func before_each() -> void:
	data = CircuitData.new()
	data.add_component(CircuitComponent.new("s", "source", {"voltage": 3.0}))
	data.add_component(CircuitComponent.new("l", "lamp", {"resistance": 6.0, "rated_power": 1.5, "temperature_dependent": true}))
	data.connect_wire("p", "s::p", "l::a")
	data.connect_wire("n", "s::n", "l::b")

func _solve() -> CircuitResult:
	var result: CircuitResult = DCSolver.new().solve(data)
	assert_ne(result.status, "error", str(result.diagnostics))
	assert_lt(result.max_kcl_relative_residual, 1e-8)
	assert_lt(result.max_power_relative_residual, 1e-8)
	return result

func test_rated_equilibrium_calibration_and_source_power_balance() -> void:
	var revision: int = data.revision
	var result: CircuitResult = _solve()
	assert_almost_eq(result.component_values.l.current, 0.5, 1e-8)
	assert_almost_eq(result.component_values.l.power, 1.5, 1e-8)
	assert_almost_eq(result.component_values.l.temperature_kelvin, 2700.0, 1e-5)
	assert_almost_eq(result.component_values.l.resistance, 6.0, 1e-8)
	assert_almost_eq(result.component_values.s.power + result.component_values.l.power, 0.0, 1e-9)
	assert_eq(data.components.l.parameters.resistance, 6.0)
	assert_eq(data.revision, revision)
	assert_eq(result.revision, revision)

func test_zero_voltage_is_cold_and_lower_voltage_has_lower_resistance() -> void:
	data.set_parameters("s", {"voltage": 0.0})
	var cold: CircuitResult = _solve()
	assert_almost_eq(cold.component_values.l.resistance, 0.6, 1e-8)
	assert_almost_eq(cold.component_values.l.temperature_kelvin, 293.15, 1e-8)
	assert_almost_eq(cold.component_values.l.current, 0.0, 1e-9)
	data.set_parameters("s", {"voltage": 1.5})
	var warm: CircuitResult = _solve()
	# Independent root of V² = R(T)*Pr*(T⁴-Ta⁴)/(Tr⁴-Ta⁴).
	assert_almost_eq(warm.component_values.l.current, 0.3306693792, 1e-8)
	assert_gt(warm.component_values.l.resistance, 0.6)
	assert_lt(warm.component_values.l.resistance, 6.0)
	assert_lt(warm.component_values.l.temperature_kelvin, 2700.0)

func test_constant_option_restores_ohms_law_and_mixed_parallel_is_conserved() -> void:
	data.set_parameters("s", {"voltage": 1.5})
	data.set_parameters("l", {"resistance": 6.0, "temperature_dependent": false})
	var constant: CircuitResult = _solve()
	assert_almost_eq(constant.component_values.l.current, 0.25, 1e-9)
	data.set_parameters("s", {"voltage": 3.0})
	data.set_parameters("l", {"resistance": 6.0, "rated_power": 1.5, "temperature_dependent": true})
	data.add_component(CircuitComponent.new("r", "resistor", {"resistance": 10.0}))
	data.connect_wire("rp", "s::p", "r::a")
	data.connect_wire("rn", "s::n", "r::b")
	var mixed: CircuitResult = _solve()
	assert_almost_eq(mixed.component_values.s.current, -0.8, 1e-8)
	assert_almost_eq(mixed.component_values.l.power + mixed.component_values.r.power + mixed.component_values.s.power, 0.0, 1e-8)

func test_series_thermal_lamps_and_invalid_parameter_domains() -> void:
	data.remove_wire("n")
	data.add_component(CircuitComponent.new("l2", "lamp", data.components.l.parameters))
	data.connect_wire("series", "l::b", "l2::a")
	data.connect_wire("return", "l2::b", "s::n")
	var series: CircuitResult = _solve()
	assert_almost_eq(series.component_values.l.voltage, 1.5, 1e-8)
	assert_almost_eq(series.component_values.l.current, 0.3306693792, 1e-8)
	assert_almost_eq(series.component_values.l.current, series.component_values.l2.current, 1e-9)
	assert_false(data.set_parameters("l", {"resistance": 6.0, "temperature_dependent": 1}))
	assert_false(data.set_parameters("l", {"resistance": NAN, "temperature_dependent": true}))
	data.set_parameters("l", {"resistance": 6.0, "temperature_dependent": true, "burned": true})
	var open: CircuitResult = _solve()
	assert_eq(open.component_values.l.current, 0.0)
