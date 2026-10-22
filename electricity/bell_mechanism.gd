class_name BellMechanism
extends RefCounted
## Normalised spring/armature teaching model, driven by solved coil current squared.
## Electrical contact uses hysteresis, not a preset looping animation.
var displacement: float = 0.0
var velocity: float = 0.0
var closed: bool = true
var strikes: int = 0
var energised: bool = false

func advance(current_rms: float, seconds: float) -> void:
	if not is_finite(current_rms) or not is_finite(seconds) or seconds <= 0:
		return
	var remaining: float = minf(seconds, 0.25)
	while remaining > 1e-9:
		var dt: float = minf(remaining, 1.0 / 960.0)
		remaining -= dt
		energised = absf(current_rms) >= 0.06
		var force: float = clampf(pow(current_rms / 0.1, 2), 0, 2.0)
		var previous: float = displacement
		velocity += (16000 * (force - displacement) - 90 * velocity) * dt
		displacement = clampf(displacement + velocity * dt, 0, 1)
		if displacement == 0 and velocity < 0 or displacement == 1 and velocity > 0:
			velocity = 0
		if previous < 0.72 and displacement >= 0.72:
			strikes += 1
		if displacement >= 0.55:
			closed = false
		elif displacement <= 0.18:
			closed = true
