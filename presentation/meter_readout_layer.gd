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
	var entries: Array[Dictionary] = []
	var side: float = minf(clampf(size.y * 0.45, 280.0, 640.0), minf(size.x - 8.0, size.y - 108.0))
	var overlapping: bool = false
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
		readout.sync_needle()
		var projected: Vector2 = world.rig.camera.unproject_position(at) * size / Vector2(world.get_viewport().size)
		var point: Vector2 = projected - Vector2(side / 2, side + 8)
		point = point.clamp(Vector2(4, 4), (size - Vector2(side + 4, side + 108)).max(Vector2(4, 4)))
		for entry: Dictionary in entries:
			overlapping = overlapping or Rect2(entry.point, Vector2.ONE * side).grow(4).intersects(Rect2(point, Vector2.ONE * side))
		entries.append({"readout": readout, "point": point, "x": projected.x})
	if overlapping:
		# Repack the entire set, so moving the third dial cannot cover the first.
		# Use only the space above the permanent lower-left instructions.
		var available: Vector2 = size - Vector2(8, 108)
		var columns: int = mini(entries.size(), maxi(1, ceili(sqrt(entries.size() * available.x / available.y))))
		var rows: int = ceili(float(entries.size()) / columns)
		side = minf(side, minf((available.x - (columns - 1) * 8) / columns, (available.y - (rows - 1) * 8) / rows))
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x < b.x)
		var left: float = (size.x - (columns * side + (columns - 1) * 8)) / 2
		for index: int in entries.size():
			entries[index].point = Vector2(left + (index % columns) * (side + 8), 4 + floorf(float(index) / columns) * (side + 8))
	for entry: Dictionary in entries:
		var readout: MeterReadout = entry.readout
		if readout.size != Vector2.ONE * side:
			readout.size = Vector2.ONE * side
			readout.queue_redraw()
		readout.position = entry.point
