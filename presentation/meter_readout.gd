class_name MeterReadout
extends Control
## A screen-space enlargement of the same printed dial and animated needle.
## This adapter reads presentation state only, never computes a circuit reading.
var equipment: EquipmentView
var dial: Texture2D
var needle_angle: float = 0.0
var last_failed: bool = false
var meter_code: String = ""

func _ready() -> void:
	resized.connect(queue_redraw)

func setup(view: EquipmentView) -> void:
	equipment = view
	dial = MeterDial.texture(view.state.definition.kind)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size = Vector2(320, 160)
	needle_angle = view.meter_pivot.rotation.z
	last_failed = view.failed
	meter_code = view.meter_code
	queue_redraw()

func sync_needle() -> void:
	if equipment.meter_pivot.rotation.z != needle_angle or equipment.failed != last_failed or equipment.meter_code != meter_code:
		needle_angle = equipment.meter_pivot.rotation.z
		last_failed = equipment.failed
		meter_code = equipment.meter_code
		queue_redraw()

func needle_points() -> PackedVector2Array:
	var spec: Dictionary = MeterScale.spec
	var pivot: Vector2 = Vector2(0.5, (float(spec.face_center_y) + float(spec.height) / 2.0 - float(spec.pivot_y)) / float(spec.height)) * size
	var theta: float = deg_to_rad(90.0 if equipment.state.definition.kind == &"galvanometer" else float(spec.zero_degrees)) + needle_angle
	var tip: Vector2 = pivot + Vector2(cos(theta) * 0.041 / float(spec.width), -sin(theta) * 0.041 / float(spec.height)) * size
	return PackedVector2Array([source_point(pivot / size * 2048), source_point(tip / size * 2048)])

func source_point(point: Vector2) -> Vector2:
	return (point - MeterDial.CROP.position) * (size.x / MeterDial.CROP.size.x)

func _draw() -> void:
	if dial == null:
		return
	draw_texture_rect_region(dial, Rect2(Vector2.ZERO, size), MeterDial.CROP)
	var font_size: int = roundi(230 * size.x / 2048)
	var width: float = MeterDial.FONT.get_string_size(meter_code, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var centre: Vector2 = source_point(MeterDial.UNIT_CENTRE)
	draw_string(MeterDial.FONT, centre + Vector2(-width / 2, font_size * 0.35), meter_code, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("161b1b"))
	var points: PackedVector2Array = needle_points()
	# The hub lies below the cropped reading window. Clip the shaft at its edge.
	var start: Vector2 = points[0]
	if start.y > size.y and points[1].y < size.y:
		start = start.lerp(points[1], (size.y - start.y) / (points[1].y - start.y))
	draw_line(start, points[1], Color("c62c26"), 2.0, true)
	if equipment.state.definition.kind == &"galvanometer":
		draw_string(MeterDial.FONT, Vector2(size.x - 42, size.y - 8), "µA", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("161b1b"))
	if last_failed:
		draw_string(MeterDial.FONT, Vector2(12, size.y - 10), "已损坏 · 请更换", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("b72d24"))
