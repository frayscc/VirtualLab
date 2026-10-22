class_name MeterReadout
extends Control
## A screen-space enlargement of the same printed dial and animated needle.
## This adapter reads presentation state only, never computes a circuit reading.
const DIALS: Dictionary = {
	&"ammeter": preload("res://assets/textures/equipment/ammeter_dial.png"),
	&"voltmeter": preload("res://assets/textures/equipment/voltmeter_dial.png"),
	&"galvanometer": preload("res://assets/textures/equipment/galvanometer_dial.png")
}
var equipment: EquipmentView
var dial: Texture2D
var needle_angle: float = 0.0
var last_failed: bool = false

func setup(view: EquipmentView) -> void:
	equipment = view
	dial = DIALS[view.state.definition.kind]
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(320, 320)
	needle_angle = view.meter_pivot.rotation.z
	last_failed = view.failed
	queue_redraw()

func sync_needle() -> void:
	if equipment.meter_pivot.rotation.z != needle_angle or equipment.failed != last_failed:
		needle_angle = equipment.meter_pivot.rotation.z
		last_failed = equipment.failed
		queue_redraw()

func needle_points() -> PackedVector2Array:
	var spec: Dictionary = MeterScale.spec
	var pivot: Vector2 = Vector2(0.5, (float(spec.face_center_y) + float(spec.height) / 2.0 - float(spec.pivot_y)) / float(spec.height)) * size
	var theta: float = deg_to_rad(90.0 if equipment.state.definition.kind == &"galvanometer" else float(spec.zero_degrees)) + needle_angle
	var tip: Vector2 = pivot + Vector2(cos(theta) * 0.041 / float(spec.width), -sin(theta) * 0.041 / float(spec.height)) * size
	return PackedVector2Array([pivot, tip])

func _draw() -> void:
	if dial == null:
		return
	draw_rect(Rect2(Vector2(-3, -3), size + Vector2(6, 6)), Color("263e4c"))
	draw_texture_rect(dial, Rect2(Vector2.ZERO, size), false)
	var points: PackedVector2Array = needle_points()
	draw_line(points[0], points[1], Color("c62c26"), 2.0, true)
	draw_circle(points[0], 3.0, Color("3c4445"), true, -1.0, true)
	if last_failed:
		draw_string(get_theme_default_font(), Vector2(12, size.y - 10), "已损坏 · 请更换", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("b72d24"))
