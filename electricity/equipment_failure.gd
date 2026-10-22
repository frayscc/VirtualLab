class_name EquipmentFailure
extends RefCounted
## Bounded classroom hazard indicators, not real temperature or service-life prediction.
const METERS: Array[String] = ["ammeter", "voltmeter", "galvanometer"]
var exposure: Dictionary[String, float] = {}

func advance(c: CircuitComponent, result: CircuitResult, seconds: float) -> bool:
	if not is_finite(seconds) or seconds <= 0.0 or c.parameters.get("failed", false):
		return false
	var rate: float = 0.0
	if c.kind == "source":
		for diagnostic: Dictionary in result.diagnostics:
			if diagnostic.component_id == c.id and diagnostic.code in ["source_short", "source_short_limited"]:
				rate = 0.25 # Four seconds of continuous short circuit, independent of undefined ideal current.
	elif c.kind == "led":
		var values: Dictionary = result.component_values.get(c.id, {})
		var current: Variant = values.get("peak_current", values.get("current"))
		var voltage: Variant = values.get("reverse_voltage", values.get("voltage"))
		if current != null and is_finite(float(current)):
			rate = clampf(float(current) / c.value("rated_current", 0.02) - 1.5, 0.0, 4.0)
		if voltage != null and is_finite(float(voltage)) and float(voltage) < -5.0:
			rate = maxf(rate, clampf((-float(voltage) - 5.0) / 5.0, 0.0, 4.0))
	elif c.kind in METERS:
		var values: Dictionary = result.component_values.get(c.id, {})
		var reading: Variant = values.get("stress_reading", values.get("reading"))
		var full_scale: float = float(values.get("range", 1.0))
		if reading != null and is_finite(float(reading)) and is_finite(full_scale) and full_scale > 0.0:
			var ratio: float = float(reading) / full_scale
			var excess: float = maxf(absf(ratio) - 1.5, 0.0) if c.kind == "galvanometer" else maxf(ratio - 1.5, -ratio - 0.5)
			rate = clampf(excess, 0.0, 4.0)
		for diagnostic: Dictionary in result.diagnostics:
			if diagnostic.component_id == c.id and diagnostic.code == "meter_short_hazard":
				rate = 4.0
	else:
		return false
	var old: float = exposure.get(c.id, 0.0)
	# Compare before multiplication to support very large finite time steps safely.
	var value: float = (1.0 if seconds >= (1.0 - old) / rate else old + seconds * rate) if rate > 0.0 else (0.0 if seconds >= old / 0.15 else old - seconds * 0.15)
	exposure[c.id] = value
	return value >= 1.0

func reset(id: String) -> void:
	exposure.erase(id)
