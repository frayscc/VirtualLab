class_name MeterReadoutLayer
extends Control
## Optional per-instrument dial overlays, anchored above the actual equipment.
var world: LabWorld
var readouts: Dictionary[String, MeterReadout] = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(_delta: float) -> void:
	# This sibling runs after the SubViewport world advances its needle springs.
	refresh()

func set_enabled(id: String, enabled: bool) -> void:
	if readouts.has(id):
		readouts[id].queue_free()
		readouts.erase(id)
	if enabled and world.views.has(id) and world.views[id].meter_pivot != null:
		var readout: MeterReadout = MeterReadout.new()
		readout.setup(world.views[id])
		add_child(readout)
		readouts[id] = readout

func refresh() -> void:
	if size.x < 16 or size.y < 120:
		return
	var placed: Array[Rect2] = []
	for id: String in readouts.keys():
		var readout: MeterReadout = readouts[id]
		if not world.views.has(id) or world.views[id].meter_pivot == null:
			set_enabled(id, false)
			continue
		if world.views[id] != readout.equipment:
			readout.setup(world.views[id])
		var at: Vector3 = readout.equipment.global_position + Vector3(0, readout.equipment.state.definition.height + 0.012, 0)
		readout.visible = not world.reading_mode and not world.rig.camera.is_position_behind(at)
		if not readout.visible:
			continue
		var side: float = minf(clampf(size.y * 0.45, 280.0, 640.0), minf(size.x - 8.0, size.y - 108.0))
		if readout.size != Vector2.ONE * side:
			readout.size = Vector2.ONE * side
			readout.queue_redraw()
		readout.sync_needle()
		var projected: Vector2 = world.rig.camera.unproject_position(at) * size / Vector2(world.get_viewport().size)
		var point: Vector2 = projected - Vector2(readout.size.x / 2, readout.size.y + 8)
		point = point.clamp(Vector2(4, 4), (size - readout.size - Vector2(4, 108)).max(Vector2(4, 4)))
		# Separate overlapping enlarged dials without adding another 3D render pass.
		for box: Rect2 in placed:
			if box.intersects(Rect2(point, readout.size)):
				point.x = box.end.x + 8
				if point.x + readout.size.x > size.x:
					point.x = maxf(4, box.position.x - readout.size.x - 8)
		readout.position = point
		placed.append(Rect2(point, readout.size))
