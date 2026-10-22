class_name MeterReadoutLayer
extends ScrollContainer
## Fixed reading column immediately left of the inspector. Keep legible cards and scroll.
var world: LabWorld
var readouts: Dictionary[String, MeterReadout] = {}
var stack: VBoxContainer

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size.x = 320
	stack = VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 8)
	add_child(stack)
	visible = false

func _process(_delta: float) -> void:
	refresh()

func set_enabled(id: String, enabled: bool) -> void:
	if readouts.has(id):
		readouts[id].hide()
		readouts[id].queue_free()
		readouts.erase(id)
	if enabled and world.views.has(id) and world.views[id].meter_pivot != null:
		var readout: MeterReadout = MeterReadout.new()
		readout.setup(world.views[id])
		stack.add_child(readout)
		readouts[id] = readout

func refresh() -> void:
	for id: String in readouts.keys():
		if not world.views.has(id) or world.views[id].meter_pivot == null:
			set_enabled(id, false)
	visible = not readouts.is_empty() and not world.reading_mode
	if not visible:
		return
	var preferred: float = minf(clampf(get_parent_control().size.y * 0.45, 280.0, 640.0), maxf(220, get_parent_control().size.x - 360))
	custom_minimum_size.x = preferred
	var order: int = 0
	# Session order is the same order used for A1/A2/V1/V2 and for saved equipment.
	for id: String in world.session.equipment:
		if not readouts.has(id):
			continue
		var readout: MeterReadout = readouts[id]
		if world.views[id] != readout.equipment:
			readout.setup(world.views[id])
		stack.move_child(readout, order)
		order += 1
		readout.sync_needle()
		var width: float = maxf(2, floorf((preferred - get_v_scroll_bar().size.x) / 2) * 2)
		var dimensions: Vector2 = Vector2(width, width / 2)
		if readout.custom_minimum_size != dimensions:
			readout.custom_minimum_size = dimensions
			readout.queue_redraw()
