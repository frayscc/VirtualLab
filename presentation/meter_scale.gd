class_name MeterScale
extends RefCounted
## Shared physical coordinates used by Blender, texture builder and pointer display.
static var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/meter_scale.json"))

static func rotation_for(reading: float, full_scale: float, symmetric: bool = false) -> float:
	return -deg_to_rad(60.0 if symmetric else float(spec.sweep_degrees)) * clampf(reading / full_scale, -1.055 if symmetric else -1.0 / 3.0, 1.055)
