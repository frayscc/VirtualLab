class_name LampThermal
extends RefCounted
## Rated-point normalized classroom steady-state electrothermal approximation, not a lifetime model.
## Radiative heat loss P/Pr = (T^4-Ta^4)/(Tr^4-Ta^4), linear positive R(T).
const AMBIENT: float = 293.15
const RATED: float = 2700.0
const HOT_COLD_RATIO: float = 10.0

static func temperature(power: float, rated_power: float) -> float:
	return pow(pow(AMBIENT, 4.0) + maxf(power, 0.0) / rated_power * (pow(RATED, 4.0) - pow(AMBIENT, 4.0)), 0.25)

static func resistance(component: CircuitComponent, power: float) -> float:
	var fraction: float = (temperature(power, component.value("rated_power", 1.5)) - AMBIENT) / (RATED - AMBIENT)
	return component.value("resistance", 6.0) / HOT_COLD_RATIO * (1.0 + (HOT_COLD_RATIO - 1.0) * fraction)
