class_name CircuitComponent
extends RefCounted
## Scene-independent SI model. Terminal keys are stable within each instance.

const KEYS: Dictionary = {
	"source": ["p", "n"], "bell": ["coil_a", "coil_b", "contact_a", "contact_b"], "resistor": ["a", "b"], "lamp": ["a", "b"],
	"switch": ["a", "b"], "ammeter": ["p", "n"], "voltmeter": ["p", "n"],
	"rheostat": ["left", "right", "rail_left", "rail_right"],
	"spdt": ["common", "one", "two"], "led": ["a", "b"], "motor": ["a", "b"],
	"galvanometer": ["low", "n", "high"]
}
var id: String
var kind: String
var parameters: Dictionary

func _init(instance_id: String = "", component_kind: String = "", values: Dictionary = {}) -> void:
	id = instance_id
	kind = component_kind
	parameters = values.duplicate(true)

func terminal(key: String) -> String:
	return id + "::" + key

func terminal_keys() -> Array:
	if kind in ["ammeter", "voltmeter"] and parameters.get("three_terminal", false):
		return ["low", "n", "high"]
	return KEYS.get(kind, [])

func terminal_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: String in terminal_keys():
		ids.append(terminal(key))
	return ids

func value(key: String, fallback: float) -> float:
	return float(parameters.get(key, fallback))

func validation_error() -> String:
	if id.is_empty() or id.contains("::") or not KEYS.has(kind):
		return "invalid_identity_or_kind"
	for key: Variant in parameters:
		if not key is String and not key is StringName:
			return "invalid_parameter"
		var raw: Variant = parameters[key]
		if key in ["student", "ac", "enabled", "contact_closed", "closed", "burned", "three_terminal", "temperature_dependent", "stalled", "failed"]:
			var expected_kind: bool = (key in ["student", "ac", "enabled"] and kind == "source") or (key == "contact_closed" and kind == "bell") or (key == "failed" and kind in ["source", "ammeter", "voltmeter", "galvanometer", "led"]) or (key == "stalled" and kind == "motor") or (key == "closed" and kind == "switch") or (key in ["burned", "temperature_dependent"] and kind == "lamp") or (key == "three_terminal" and kind in ["ammeter", "voltmeter"])
			if not expected_kind or not raw is bool:
				return "invalid_parameter"
			continue
		if not raw is float and not raw is int:
			return "invalid_parameter"
		if not is_finite(float(raw)):
			return "non_finite_parameter"
	var allowed: Array = []
	match kind:
		"source": allowed = ["voltage", "internal_resistance", "failed", "student", "ac", "enabled"]
		"bell": allowed = ["resistance", "contact_closed"]
		"resistor": allowed = ["resistance"]
		"spdt": allowed = ["throw"]
		"led": allowed = ["forward_voltage", "resistance", "rated_current", "failed"]
		"motor": allowed = ["resistance", "constant", "drag", "stalled"]
		"galvanometer": allowed = ["resistance", "series_resistance", "range", "failed"]
		"lamp": allowed = ["resistance", "rated_power", "burned", "failure_energy", "temperature_dependent"]
		"switch": allowed = ["closed", "on_resistance"]
		"ammeter": allowed = ["resistance", "range", "three_terminal", "low_range", "high_range", "failed"]
		"voltmeter": allowed = ["input_resistance", "range", "three_terminal", "low_range", "high_range", "failed"]
		"rheostat": allowed = ["resistance", "position"]
	for key: String in parameters:
		if not allowed.has(key):
			return "unknown_parameter"
		if key.contains("resistance"):
			var resistance: float = value(key, 0.0)
			if resistance < 0.0 or resistance > 1e12 or (resistance > 0.0 and resistance < 1e-9):
				return "resistance_outside_numeric_domain"
	if kind == "bell" and value("resistance", 30.0) <= 0:
		return "invalid_bell_resistance"
	if kind == "spdt" and (not parameters.get("throw", 0) is int or int(parameters.get("throw", 0)) not in [0, 1, 2]):
		return "invalid_throw"
	if kind == "led" and (value("forward_voltage", 2.0) <= 0.0 or value("forward_voltage", 2.0) > 100.0 or value("resistance", 20.0) <= 0.0 or value("rated_current", 0.02) < 1e-9 or value("rated_current", 0.02) > 1.0):
		return "invalid_led_parameters"
	if kind == "motor" and (value("resistance", 4.0) <= 0.0 or value("constant", 0.02) < 1e-6 or value("constant", 0.02) > 10.0 or value("drag", 0.00004) < 1e-9 or value("drag", 0.00004) > 10.0):
		return "invalid_motor_parameters"
	if kind == "galvanometer" and (value("resistance", 100.0) <= 0.0 or value("series_resistance", 2400.0) <= 0.0 or value("range", 0.0003) < 1e-9 or value("range", 0.0003) > 1.0):
		return "invalid_galvanometer_parameters"
	if kind == "source" and parameters.get("student", false) and (value("voltage", 6.0) < 0 or value("voltage", 6.0) > (220.0 if parameters.get("ac", false) else 24.0)):
		return "student_voltage_outside_range"
	if kind == "source" and absf(value("voltage", 1.5)) > 1e6:
		return "voltage_outside_numeric_domain"
	if kind == "rheostat" and (value("position", 0.5) < 0.0 or value("position", 0.5) > 1.0):
		return "invalid_slider_position"
	if kind in ["ammeter", "voltmeter"] and (value("range", 3.0) < 1e-9 or value("range", 3.0) > 1e6):
		return "invalid_range"
	if kind == "lamp" and (value("failure_energy", 3.0) <= 0.0 or value("failure_energy", 3.0) > 1e12):
		return "invalid_failure_energy"
	for key: String in ["low_range", "high_range"]:
		if parameters.has(key) and (value(key, 1.0) < 1e-9 or value(key, 1.0) > 1e6):
			return "invalid_range"
	if kind == "lamp" and (value("rated_power", 1.5) < 1e-9 or value("rated_power", 1.5) > 1e12 or value("resistance", 10.0) <= 0.0):
		return "invalid_lamp_rating"
	return ""
