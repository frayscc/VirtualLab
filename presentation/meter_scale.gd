class_name MeterScale
extends RefCounted
## Shared physical coordinates used by Blender, texture builder and pointer display.
static var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/meter_scale.json"))

static func rotation_for(reading: float, full_scale: float) -> float:
	return -deg_to_rad(float(spec.sweep_degrees)) * clampf(reading / full_scale, -1.0 / 3.0, 1.055)
