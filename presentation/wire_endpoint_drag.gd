class_name WireEndpointDrag
extends RefCounted
## Long press arms an endpoint; actual circuit mutation happens once, on valid drop.
const HOLD: float = 0.45
var candidate: String = ""
var endpoint: String = ""
var elapsed: float = 0.0
var active: bool = false
var origin: Vector2

func begin(world: LabWorld, screen: Vector2, touch: bool) -> bool:
	if not world.pending_terminal.is_empty():
		return false
	var best: float = 20.0 if touch else 12.0
	var ids: Array = world.wires.keys()
	ids.sort()
	if ids.has(world.selected_wire):
		ids.erase(world.selected_wire)
		ids.push_front(world.selected_wire)
	for id: String in ids:
		var points: PackedVector3Array = world.wires[id].points
		for end: String in ["from", "to"]:
			var start: int = 0 if end == "from" else points.size() - 1
			var step: int = 1 if end == "from" else -1
			var a: Vector2 = world.rig.camera.unproject_position(points[start])
			var b: Vector2 = world.rig.camera.unproject_position(points[start + step * 3])
			if world.rig.camera.is_position_behind(points[start]):
				continue
			var distance: float = Geometry2D.get_closest_point_to_segment(screen, a, b).distance_to(screen)
			if distance < best:
				best = distance
				candidate = id
				endpoint = end
	if candidate.is_empty():
		return false
	origin = screen
	elapsed = 0.0
	world.connection_hint.emit("短按接线；长按线头后拖动改接，松手确认。")
	return true

func advance(world: LabWorld, delta: float) -> void:
	if candidate.is_empty() or active or not world.primary_active:
		return
	elapsed += delta
	if elapsed < HOLD:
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
	world.connection_hint.emit("拖到新接线柱松手；落空、Esc或双指取消会恢复原线。")

func move(world: LabWorld, screen: Vector2) -> bool:
	if candidate.is_empty():
		return false
	if not active:
		if screen.distance_to(origin) > (12.0 if world.primary_touch else 6.0):
			# Moving before the hold threshold must never move/delete the equipment.
			world.pointer_moved = true
			elapsed = -1000.0
		return true
	world.pointer_moved = true
	world.hovered_terminal = world.pick_terminal(screen, world.primary_touch)
	world._update_terminal_feedback()
	world._update_connection_preview()
	world.render_revision += 1
	return true

func finish(world: LabWorld, commit: bool) -> bool:
	var handled: bool = active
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
	elapsed = 0.0
