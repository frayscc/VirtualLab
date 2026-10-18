class_name WireEndpointDrag
extends RefCounted
## Selected wire endpoints support immediate drag or click-then-click reconnection.
var awaiting_target: bool = false
var candidate: String = ""
var endpoint: String = ""
var active: bool = false
var origin: Vector2

func hit(world: LabWorld, screen: Vector2, touch: bool = false) -> String:
	# Only the explicitly selected wire can be edited. Other posts create wires.
	if not world.wires.has(world.selected_wire) or not world.pending_terminal.is_empty():
		return ""
	var terminal: String = world.pick_terminal(screen, touch)
	var row: Dictionary = world.electricity.circuit.wires[world.selected_wire]
	for end: String in ["from", "to"]:
		if row[end] == terminal:
			return end
	return ""

func begin(world: LabWorld, screen: Vector2, touch: bool) -> bool:
	endpoint = hit(world, screen, touch)
	if endpoint.is_empty():
		return false
	candidate = world.selected_wire
	origin = screen
	world.connection_hint.emit("拖动线头，或点击线头后再点新接线柱。")
	return true

func activate(world: LabWorld) -> void:
	if candidate.is_empty() or active or not world.primary_active:
		return
	if not world.electricity.circuit.wires.has(candidate):
		cancel(world)
		return
	active = true
	var row: Dictionary = world.electricity.circuit.wires[candidate]
	world.pending_terminal = row["to" if endpoint == "from" else "from"]
	world.preview_wire = WireView.new()
	world.preview_wire.color = row.color
	world.add_child(world.preview_wire)
	world.preview_wire.set_feedback(true, false)
	world.wires[candidate].visible = false
	world.hovered_terminal = ""
	world._update_terminal_feedback()
	world._update_connection_preview()
	world.render_revision += 1
	world.connection_hint.emit("拖到新柱松手，或再点击新柱；落空、Esc或双指取消恢复。")

func move(world: LabWorld, screen: Vector2) -> bool:
	if candidate.is_empty():
		return false
	if not active:
		if screen.distance_to(origin) <= (10.0 if world.primary_touch else 4.0):
			return true
		activate(world)
	world.pointer_moved = true
	world.hovered_terminal = world.pick_terminal(screen, world.primary_touch)
	world._update_terminal_feedback()
	world._update_connection_preview()
	world.render_revision += 1
	return true

func finish(world: LabWorld, commit: bool) -> bool:
	if not candidate.is_empty() and not active and commit:
		activate(world)
		if world.pointer.distance_to(origin) <= (10.0 if world.primary_touch else 4.0):
			awaiting_target = true
			return true
		world.pointer_moved = true
	var handled: bool = active
	# Release coordinates are authoritative; the final motion may be coalesced.
	if active and commit:
		world.hovered_terminal = world.pick_terminal(world.pointer, world.primary_touch)
	if active and commit and not world.hovered_terminal.is_empty():
		var changed: bool = world.electricity.reconnect_wire(candidate, endpoint, world.hovered_terminal)
		world.connection_hint.emit("线头已改接。" if changed else "无法连接，已恢复原线。")
	elif active:
		world.connection_hint.emit("已恢复原连接。")
	cancel(world)
	return handled

func cancel(world: LabWorld) -> void:
	if active:
		world.pending_terminal = ""
		world.hovered_terminal = ""
		if world.preview_wire != null:
			world.preview_wire.queue_free()
			world.preview_wire = null
		if world.wires.has(candidate):
			world.wires[candidate].visible = true
		world._update_terminal_feedback()
		world.render_revision += 1
	candidate = ""
	endpoint = ""
	active = false
	awaiting_target = false
