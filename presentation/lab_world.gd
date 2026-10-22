class_name LabWorld
extends Node3D
signal wire_selection_changed(id: String)
signal interaction_finished
signal connection_hint(text: String)
signal equipment_activated(id: String)
signal equipment_delete_requested(id: String)
signal reading_exit_requested
var restoring: bool = false
var session: LabSession
var rig: OrbitCamera
var views: Dictionary[String, EquipmentView] = {}
var drag_id: String = ""
var drag_offset: Vector3 = Vector3.ZERO
var orbiting: bool = false
var panning: bool = false
var pointer: Vector2 = Vector2.ZERO
var electricity: ElectricitySession
var wires: Dictionary[String, WireView] = {}
var pending_terminal: String = ""
var selected_wire: String = ""
var hovered_terminal: String = ""
var wire_color: String = "red"
var reading_mode: bool = false
var slider_drag: String = ""
var primary_active: bool = false
var primary_touch: bool = false
var press_position: Vector2
var pressed_terminal: String = ""
var pressed_knife: String = ""
var knife_initial: Variant
var knife_angle: float = 0.0
var knife_offset: Vector2
var knife_snap: int = 0
var pointer_moved: bool = false
var slider_axis: Vector2
var slider_start: float = 0.0
var queued_slider: String = ""
var queued_fraction: float = 0.0
var touches: Dictionary[int, Vector2] = {}
var touch_gesture: bool = false
var render_revision: int = 0
var endpoint_drag: WireEndpointDrag = WireEndpointDrag.new()
var preview_wire: WireView

func _ready() -> void:
	build_table()
	rig = OrbitCamera.new()
	rig.name = "OrbitCamera"
	add_child(rig)
	var environment_node: WorldEnvironment = WorldEnvironment.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("1c303b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c4d9e7")
	environment.ambient_light_energy = 0.4
	var studio_sky: Sky = Sky.new()
	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("bec8d0")
	sky_material.sky_horizon_color = Color("e1e3e4")
	sky_material.ground_bottom_color = Color("697782")
	sky_material.ground_horizon_color = Color("b8c0c6")
	studio_sky.sky_material = sky_material
	environment.sky = studio_sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment_node.environment = environment
	add_child(environment_node)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.light_energy = 0.85
	light.shadow_enabled = true
	add_child(light)

func bind_session(value: LabSession) -> void:
	session = value
	session.equipment_added.connect(_add_view)
	session.equipment_removed.connect(_remove_view)
	session.equipment_changed.connect(_update_view)
	session.selection_changed.connect(_update_selection)

func bind_electricity(value: ElectricitySession) -> void:
	electricity = value
	electricity.topology_changed.connect(_sync_wires)
	electricity.component_changed.connect(_apply_component)
	electricity.result_changed.connect(_apply_result)
	electricity.hazard_changed.connect(_apply_hazard)
	electricity.bell_updated.connect(_apply_bell)

func _apply_component(id: String) -> void:
	render_revision += 1
	if views.has(id) and electricity.circuit.components.has(id):
		views[id].effects_enabled = not restoring
		var c: CircuitComponent = electricity.circuit.components[id]
		if c.kind in ["source", "led"] or c.kind in EquipmentFailure.METERS:
			views[id].set_fault(c.parameters.get("failed", false))
			if c.parameters.get("failed", false) or electricity.failure.exposure.get(id, 0.0) > 0.0:
				views[id].set_hazard(electricity.failure.exposure.get(id, 1.0 if c.parameters.get("failed", false) else 0.0))
		if views[id].state.definition.kind == &"student_source":
			views[id].set_student_source(c.value("voltage", 6), c.parameters.get("ac", false), c.parameters.get("enabled", true))
		if c.kind == "source":
			views[id].set_supply_voltage(c.value("voltage", 3.0))
		if c.kind == "switch":
			views[id].set_switch_closed(c.parameters.get("closed", false))
		elif c.kind == "spdt":
			views[id].set_throw(int(c.parameters.get("throw", 0)))
		elif c.kind == "rheostat":
			views[id].set_slider(c.value("position", 0.5))
		elif c.kind == "lamp":
			views[id].set_burned(c.parameters.get("burned", false))
		if c.kind in ["resistor", "rheostat"]:
			views[id].set_nameplate(c.value("resistance", 10.0))


func _apply_result(result: CircuitResult) -> void:
	render_revision += 1
	for id: String in views:
		var values: Dictionary = result.component_values.get(id, {})
		match views[id].state.definition.kind:
			&"bulb":
				views[id].set_burned(electricity.circuit.components[id].parameters.get("burned", false))
				var value: Variant = values.get("brightness")
				views[id].set_brightness(float(value) if value != null else 0.0)
			&"led":
				views[id].set_brightness(float(values.get("brightness", 0.0)))
			&"motor":
				views[id].motor_speed = float(values.angular_speed) if values.get("angular_speed") != null else 0.0
			&"ammeter", &"voltmeter", &"galvanometer":
				views[id].set_meter(values.get("reading"), values.get("range", 3.0))

func terminal_views() -> Dictionary[String, TerminalView]:
	var result: Dictionary[String, TerminalView] = {}
	for view: EquipmentView in views.values():
		for terminal: TerminalView in view.terminals.values():
			result[terminal.terminal_id] = terminal
	return result

func terminal_caption(id: String) -> String:
	var terminals: Dictionary[String, TerminalView] = terminal_views()
	if not terminals.has(id):
		return "已移除端子"
	var equipment_id: String = id.get_slice("::", 0)
	return "%s · %s" % [session.equipment[equipment_id].definition.display_name, terminals[id].caption]

func _sync_wires() -> void:
	render_revision += 1
	if electricity == null:
		return
	for id: String in wires.keys():
		if not electricity.circuit.wires.has(id):
			wires[id].queue_free()
			wires.erase(id)
	if not selected_wire.is_empty() and not wires.has(selected_wire):
		select_wire("")
	if not pending_terminal.is_empty() and not electricity.circuit.terminals().has(pending_terminal):
		cancel_connection()
	for id: String in electricity.circuit.wires:
		if not wires.has(id):
			var view: WireView = WireView.new()
			view.wire_id = id
			view.from_terminal = electricity.circuit.wires[id]["from"]
			view.to_terminal = electricity.circuit.wires[id]["to"]
			view.color = electricity.circuit.wires[id].get("color", "red")
			add_child(view)
			view.set_feedback(false, false)
			wires[id] = view
	# Existing views must follow changed endpoints as well as newly created wires.
	for id: String in wires:
		wires[id].from_terminal = electricity.circuit.wires[id]["from"]
		wires[id].to_terminal = electricity.circuit.wires[id]["to"]
	update_wire_endpoints()

func update_wire_endpoints() -> void:
	var terminals: Dictionary[String, TerminalView] = terminal_views()
	var entries: Array[Dictionary] = []
	var ids: Array[String] = []
	ids.assign(wires.keys())
	ids.sort()
	for id: String in ids:
		var view: WireView = wires[id]
		if terminals.has(view.from_terminal) and terminals.has(view.to_terminal):
			# Canonical geometry orientation makes reverse reconnection visually identical.
			var first: String = view.from_terminal if view.from_terminal < view.to_terminal else view.to_terminal
			var last: String = view.to_terminal if view.from_terminal < view.to_terminal else view.from_terminal
			entries.append({"id": id, "a": terminals[first].global_position, "b": terminals[last].global_position, "from_owner": first.get_slice("::", 0), "to_owner": last.get_slice("::", 0)})
	var moving: String = drag_id if primary_active else ""
	if not moving.is_empty():
		entries = entries.filter(func(entry: Dictionary) -> bool: return entry.from_owner == moving or entry.to_owner == moving)
	var paths: Dictionary[String, PackedVector3Array] = WireLayout.paths(entries, moving.is_empty())
	for id: String in paths:
		var path: PackedVector3Array = paths[id]
		if wires[id].from_terminal > wires[id].to_terminal:
			path.reverse()
		wires[id].set_path(path)
	if preview_wire != null:
		_update_connection_preview()


func select_wire(id: String) -> void:
	render_revision += 1
	selected_wire = id if wires.has(id) else ""
	for key: String in wires:
		wires[key].set_feedback(key == selected_wire, false)
	if not selected_wire.is_empty():
		session.select("")
	wire_selection_changed.emit(selected_wire)

func cancel_connection() -> void:
	endpoint_drag.cancel(self)
	render_revision += 1
	pending_terminal = ""
	hovered_terminal = ""
	if preview_wire != null:
		preview_wire.queue_free()
		preview_wire = null
	_update_terminal_feedback()

func click_terminal(id: String) -> void:
	if electricity == null or not electricity.circuit.terminals().has(id):
		return
	select_wire("")
	if pending_terminal.is_empty():
		pending_terminal = id
		preview_wire = WireView.new()
		preview_wire.color = wire_color
		add_child(preview_wire)
		preview_wire.set_feedback(true, false)
		connection_hint.emit("已选 %s；点击另一端接线柱，Esc 取消。" % terminal_caption(id))
		_update_connection_preview()
	elif pending_terminal == id:
		cancel_connection()
		connection_hint.emit("已取消接线。")
	else:
		var wire_id: String = electricity.connect_terminals(pending_terminal, id, wire_color)
		cancel_connection()
		connection_hint.emit("导线已连接；可继续接线。" if not wire_id.is_empty() else "连接失败：检查端子或导线数量。")
	_update_terminal_feedback()

func _update_terminal_feedback() -> void:
	for terminal: TerminalView in terminal_views().values():
		terminal.feedback(terminal.terminal_id == hovered_terminal, terminal.terminal_id == pending_terminal)

func _update_connection_preview() -> void:
	var terminals: Dictionary[String, TerminalView] = terminal_views()
	if preview_wire == null or not terminals.has(pending_terminal):
		return
	var end: Variant = table_point(pointer)
	if terminals.has(hovered_terminal):
		end = terminals[hovered_terminal].global_position
	elif end is Vector3:
		end += Vector3(0, 0.012, 0)
	if end is Vector3:
		preview_wire.update_endpoints(terminals[pending_terminal].global_position, end)

func pick_terminal(screen: Vector2, touch: bool = false) -> String:
	var best: String = ""
	var distance: float = 24.0 if touch else 14.0
	# Do not let the tolerance consume a small equipment body's drag surface.
	var on_body: bool = not pick_equipment(screen).is_empty()
	for terminal: TerminalView in terminal_views().values():
		if rig.camera.is_position_behind(terminal.global_position):
			continue
		# Pick the whole post; the physical wire still ends at the metal collar.
		var stem: Vector2 = rig.camera.unproject_position(terminal.global_position)
		var cap: Vector2 = rig.camera.unproject_position(terminal.to_global(Vector3(0, 0.0156, 0)))
		var pixels: float = Geometry2D.get_closest_point_to_segment(screen, stem, cap).distance_to(screen)
		var radius: float = rig.camera.unproject_position(terminal.global_position + rig.camera.global_basis.x * 0.006).distance_to(stem)
		if on_body and pixels > maxf(7.0, radius + (4.0 if touch else 2.0)):
			continue
		if pixels < distance:
			distance = pixels
			best = terminal.terminal_id
	return best

func pick_wire(screen: Vector2) -> String:
	var best: String = ""
	var distance: float = 8.0
	for id: String in wires:
		var points: PackedVector3Array = wires[id].points
		for index: int in range(points.size() - 1):
			if rig.camera.is_position_behind(points[index]) or rig.camera.is_position_behind(points[index + 1]):
				continue
			var a: Vector2 = rig.camera.unproject_position(points[index])
			var b: Vector2 = rig.camera.unproject_position(points[index + 1])
			var pixels: float = Geometry2D.get_closest_point_to_segment(screen, a, b).distance_to(screen)
			if pixels < distance:
				distance = pixels
				best = id
	return best

func _post_distance(id: String, screen: Vector2) -> float:
	var terminal: TerminalView = terminal_views()[id]
	var stem: Vector2 = rig.camera.unproject_position(terminal.global_position)
	var cap: Vector2 = rig.camera.unproject_position(terminal.to_global(Vector3(0, 0.0156, 0)))
	return Geometry2D.get_closest_point_to_segment(screen, stem, cap).distance_to(screen)

func build_table() -> void:
	var tabletop: Vector2 = LabSession.TABLE_HALF * 2.0
	LabGeometry.box(self, Vector3(tabletop.x + 0.04, 0.055, tabletop.y + 0.04), Vector3(0, -0.03, 0), Color("b9a783"))
	LabGeometry.box(self, Vector3(tabletop.x, 0.008, tabletop.y), Vector3(0, -0.004, 0), Color("426069"))
	for x: float in [-0.58, 0.58]:
		for z: float in [-0.50, 0.50]:
			LabGeometry.box(self, Vector3(0.045, 0.70, 0.045), Vector3(x, -0.40, z), Color("7b898e"))
	LabGeometry.box(self, Vector3(8, 0.04, 8), Vector3(0, -0.78, 0), Color("283e49"))
	# Centimetre grid: a placement aid, with no electrical meaning.
	for i: int in range(-6, 7):
		LabGeometry.box(self, Vector3(0.001, 0.001, tabletop.y - 0.04), Vector3(i * 0.1, 0.0006, 0), Color("557179"))
	for i: int in range(-5, 6):
		LabGeometry.box(self, Vector3(tabletop.x - 0.04, 0.001, 0.001), Vector3(0, 0.0006, i * 0.1), Color("557179"))

func _add_view(item: EquipmentState) -> void:
	render_revision += 1
	var view: EquipmentView = EquipmentView.new()
	add_child(view)
	view.setup(item)
	views[item.id] = view
	_number_meters()

func _remove_view(id: String) -> void:
	render_revision += 1
	if drag_id == id:
		drag_id = ""
	if slider_drag == id:
		slider_drag = ""
	if views.has(id):
		views[id].queue_free()
		views.erase(id)
	_number_meters()
	update_wire_endpoints()

func _number_meters() -> void:
	var counts: Dictionary = {}
	for id: String in session.equipment:
		if not views.has(id):
			continue
		var kind: StringName = session.equipment[id].definition.kind
		var prefix: String = MeterDial.prefix(kind)
		if prefix.is_empty():
			continue
		counts[kind] = int(counts.get(kind, 0)) + 1
		views[id].set_meter_code(prefix + str(counts[kind]))

func _update_view(item: EquipmentState) -> void:
	render_revision += 1
	views[item.id].sync_state()
	if electricity != null:
		_apply_component(item.id)
	update_wire_endpoints()

func _update_selection(id: String) -> void:
	render_revision += 1
	if not id.is_empty() and not selected_wire.is_empty():
		select_wire("")
	for key: String in views:
		views[key].set_selected(key == id)

func table_point(screen: Vector2) -> Variant:
	var plane: Plane = Plane(Vector3.UP, 0.0)
	return plane.intersects_ray(rig.camera.project_ray_origin(screen), rig.camera.project_ray_normal(screen))

func pick_equipment(screen: Vector2) -> String:
	var origin: Vector3 = rig.camera.project_ray_origin(screen)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin,
		origin + rig.camera.project_ray_normal(screen) * 20.0, 2)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	var collider: Object = hit["collider"]
	return str(collider.get_meta("equipment_id", ""))

func cancel_interaction(button_index: int = 0) -> void:
	render_revision += 1
	# The composition root forwards releases even when they occur over a side panel.
	if button_index == 0:
		var was_gesture: bool = touch_gesture
		cancel_connection()
		touches.clear()
		touch_gesture = false
		if was_gesture:
			interaction_finished.emit()
	if button_index == 0 or button_index == MOUSE_BUTTON_LEFT:
		_end_primary(false)
	if button_index == 0 or button_index == MOUSE_BUTTON_RIGHT:
		orbiting = false
	if button_index == 0 or button_index == MOUSE_BUTTON_MIDDLE:
		panning = false

func _unhandled_input(event: InputEvent) -> void:
	render_revision += 1
	if session == null:
		return
	if reading_mode:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			reading_exit_requested.emit()
		return
	# Godot also generates mouse events for touch-operated Control widgets.
	# The 3D viewport handles native touch exactly once.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_touch_button(event)
		return
	if event is InputEventScreenDrag:
		_touch_motion(event)
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		pointer = button.position
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if button.pressed:
					_begin_primary(pointer, false)
				else:
					_end_primary(true)
			MOUSE_BUTTON_RIGHT:
				orbiting = button.pressed
			MOUSE_BUTTON_MIDDLE:
				panning = button.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					rig.zoom(1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					rig.zoom(-1.0)
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		pointer = motion.position
		if orbiting:
			rig.orbit(motion.relative)
		elif panning:
			rig.pan(motion.relative)
		elif primary_active:
			_move_primary(pointer, motion.relative)
		else:
			hovered_terminal = pick_terminal(pointer)
			_update_terminal_feedback()
			_update_connection_preview()
			var hovered_wire: String = pick_wire(pointer) if hovered_terminal.is_empty() else ""
			for id: String in wires:
				wires[id].set_feedback(id == selected_wire, id == hovered_wire)
			if not hovered_terminal.is_empty():
				connection_hint.emit("%s · 拖动或点击改接所选导线" % terminal_caption(hovered_terminal) if not endpoint_drag.hit(self, pointer).is_empty() else "%s · 点击连接" % terminal_caption(hovered_terminal))
			var hovered: String = pick_equipment(pointer)
			for id: String in views:
				views[id].set_hovered(id == hovered)
	elif event is InputEventPanGesture:
		var gesture: InputEventPanGesture = event
		rig.zoom(-gesture.delta.y * 0.25)
	elif event is InputEventMagnifyGesture:
		var gesture: InputEventMagnifyGesture = event
		if gesture.factor > 0.0:
			rig.zoom(log(gesture.factor) / log(1.0 / 0.90))
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo:
			if key.keycode == KEY_DELETE or key.keycode == KEY_BACKSPACE:
				if not selected_wire.is_empty():
					electricity.remove_wire(selected_wire)
				else:
					equipment_delete_requested.emit(session.selected_id)
			elif key.keycode == KEY_R:
				session.rotate_equipment(session.selected_id, PI / 4.0)
			elif key.keycode == KEY_ESCAPE:
				cancel_connection()
				select_wire("")
				session.select("")
			elif key.keycode == KEY_SPACE:
				equipment_activated.emit(session.selected_id)

func pick_knife(id: String, screen: Vector2, touch: bool = false) -> bool:
	return _knife_distance(id, screen) < (20.0 if touch else 7.0)

func _knife_distance(id: String, screen: Vector2) -> float:
	var pivot: Node3D = views[id].switch_pivot
	if pivot == null:
		return 1e10
	var a: Vector2 = rig.camera.unproject_position(pivot.to_global(Vector3(0.005, 0, 0)))
	var b: Vector2 = rig.camera.unproject_position(pivot.to_global(Vector3(_knife_length(id), 0, 0)))
	return Geometry2D.get_closest_point_to_segment(screen, a, b).distance_to(screen)

func pick_slider(id: String, screen: Vector2, touch: bool = false) -> bool:
	var handle: Node3D = views[id].slider
	if handle == null:
		return false
	# The entire moving assembly is a target, including the exposed metal wiper.
	# Fixed pixel padding supplements geometry instead of replacing it at close range.
	if rig.camera.unproject_position(handle.to_global(Vector3(0, 0.007, 0))).distance_to(screen) < (36.0 if touch else 28.0):
		return true
	for node: Node in handle.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		var bounds: AABB = mesh.get_aabb()
		var points: PackedVector2Array = []
		for index: int in range(8):
			var world: Vector3 = mesh.to_global(bounds.get_endpoint(index))
			if not rig.camera.is_position_behind(world):
				points.append(rig.camera.unproject_position(world))
		if points.size() < 3:
			continue
		var polygon: PackedVector2Array = Geometry2D.convex_hull(points)
		if Geometry2D.is_point_in_polygon(screen, polygon):
			return true
		for index: int in range(polygon.size() - 1):
			if Geometry2D.get_closest_point_to_segment(screen, polygon[index], polygon[index + 1]).distance_to(screen) <= (12.0 if touch else 6.0):
				return true
	return false

func _begin_primary(screen: Vector2, touch: bool) -> void:
	if endpoint_drag.active and endpoint_drag.awaiting_target:
		primary_active = true
		primary_touch = touch
		pointer = screen
		pointer_moved = false
		press_position = screen
		return
	_end_primary(false)
	primary_active = true
	primary_touch = touch
	pointer = screen
	press_position = screen
	pointer_moved = false
	pressed_terminal = pick_terminal(screen, touch)
	if endpoint_drag.begin(self, screen, touch):
		return
	var body: String = pick_equipment(screen)
	for candidate: String in views:
		if views[candidate].switch_pivot != null and pick_knife(candidate, screen, touch):
			body = candidate
			break
	if not body.is_empty() and views[body].switch_pivot != null:
		if pick_knife(body, screen, touch) and (pressed_terminal.is_empty() or _knife_distance(body, screen) + 0.5 < _post_distance(pressed_terminal, screen)):
			pressed_terminal = ""
			cancel_connection()
			select_wire("")
			session.select(body)
			_begin_knife(body, screen)
			return
	if not pressed_terminal.is_empty():
		hovered_terminal = pressed_terminal
		_update_terminal_feedback()
		return
	cancel_connection()
	# Expanded handle targets may extend outside the equipment's body collider.
	for id: String in views:
		if pick_slider(id, screen, touch):
			slider_drag = id
			select_wire("")
			session.select(id)
			var left: Vector2 = rig.camera.unproject_position(views[id].to_global(Vector3(-0.045, 0.053, 0)))
			var right: Vector2 = rig.camera.unproject_position(views[id].to_global(Vector3(0.045, 0.053, 0)))
			slider_axis = right - left
			slider_start = electricity.circuit.components[id].value("position", 0.5)
			return
	var id: String = pick_equipment(screen)
	select_wire(pick_wire(screen) if id.is_empty() else "")
	if not selected_wire.is_empty():
		return
	session.select(id)
	if not id.is_empty() and views[id].switch_pivot != null and pick_knife(id, screen, touch):
		_begin_knife(id, screen)
		return
	var point: Variant = table_point(screen)
	if not id.is_empty() and point is Vector3:
		drag_id = id
		drag_offset = session.equipment[id].position - point

func _move_primary(screen: Vector2, relative: Vector2) -> void:
	pointer = screen
	if endpoint_drag.move(self, screen):
		return
	pointer_moved = pointer_moved or screen.distance_to(press_position) > (10.0 if primary_touch else 4.0)
	if not pressed_knife.is_empty() and pointer_moved and views.has(pressed_knife):
		_drag_knife(screen)
	elif not slider_drag.is_empty() and views.has(slider_drag):
		# Project onto a fixed screen-space axis: stable even at grazing camera angles.
		queued_fraction = clampf(slider_start + (screen - press_position).dot(slider_axis.normalized()) / maxf(slider_axis.length(), 1.0), 0.0, 1.0)
		queued_fraction = 0.0 if queued_fraction <= 0.015 else 1.0 if queued_fraction >= 0.985 else queued_fraction
		queued_slider = slider_drag
		views[slider_drag].set_slider(queued_fraction)
	elif pointer_moved and not drag_id.is_empty():
		var point: Variant = table_point(screen)
		if point is Vector3:
			session.move_equipment(drag_id, point + drag_offset)
	elif primary_touch and pointer_moved and pressed_terminal.is_empty() and pressed_knife.is_empty() and selected_wire.is_empty():
		rig.orbit(relative)

func flush_slider_change() -> void:
	if not queued_slider.is_empty():
		var id: String = queued_slider
		queued_slider = ""
		if electricity.circuit.components.has(id) and electricity.circuit.components[id].value("position", 0.5) != queued_fraction:
			electricity.set_parameter(id, "position", queued_fraction)

func _end_primary(commit: bool) -> void:
	var reconnected: bool = false
	if primary_active or not commit:
		reconnected = endpoint_drag.finish(self, commit)
	if reconnected:
		pressed_terminal = ""
	flush_slider_change()
	if commit and primary_active and not pointer_moved:
		if not pressed_terminal.is_empty():
			click_terminal(pressed_terminal)
		elif not pressed_knife.is_empty():
			equipment_activated.emit(pressed_knife)
	if not pressed_knife.is_empty() and pointer_moved and views.has(pressed_knife) and electricity.circuit.components.has(pressed_knife):
		var c: CircuitComponent = electricity.circuit.components[pressed_knife]
		if not commit:
			electricity.set_parameter(pressed_knife, "throw" if c.kind == "spdt" else "closed", knife_initial)
		_apply_component(pressed_knife)
	var was_active: bool = primary_active
	primary_active = false
	drag_id = ""
	slider_drag = ""
	pressed_terminal = ""
	pressed_knife = ""
	if was_active:
		update_wire_endpoints()
		interaction_finished.emit()

func cancel_touch(index: int) -> void:
	# Deferred root fallback for releases over menus or outside the 3D region.
	if touches.has(index):
		touches.erase(index)
		_end_primary(false)
		touch_gesture = not touches.is_empty()
		if not touch_gesture:
			interaction_finished.emit()

func _touch_button(event: InputEventScreenTouch) -> void:
	pointer = event.position
	if event.pressed:
		touches[event.index] = event.position
		if touches.size() == 1 and not touch_gesture:
			_begin_primary(event.position, true)
		else:
			touch_gesture = true
			_end_primary(false)
	elif touches.has(event.index):
		touches.erase(event.index)
		if not touch_gesture:
			_end_primary(not event.canceled)
		if touches.is_empty():
			touch_gesture = false
			interaction_finished.emit()

func _touch_motion(event: InputEventScreenDrag) -> void:
	if not touches.has(event.index):
		return
	if touches.size() >= 2:
		var indices: Array[int] = touches.keys()
		var before: Vector2 = touches[indices[1]] - touches[indices[0]]
		var center: Vector2 = (touches[indices[0]] + touches[indices[1]]) * 0.5
		touches[event.index] = event.position
		var after: Vector2 = touches[indices[1]] - touches[indices[0]]
		rig.pan((touches[indices[0]] + touches[indices[1]]) * 0.5 - center)
		if before.length() > 8.0 and after.length() > 8.0:
			rig.zoom(log(after.length() / before.length()) / log(1.0 / 0.9))
	else:
		touches[event.index] = event.position
		if primary_active and not touch_gesture:
			_move_primary(event.position, event.relative)

func _apply_hazard(id: String, level: float) -> void:
	if views.has(id):
		views[id].set_hazard(level)
		render_revision += 1

func has_animation() -> bool:
	if primary_active or orbiting or panning or touch_gesture:
		return true
	for view: EquipmentView in views.values():
		if view.has_animation():
			return true
	return false

func _knife_length(id: String) -> float:
	return 0.047 if views[id].state.definition.kind == &"spdt" else 0.072

func _begin_knife(id: String, screen: Vector2) -> void:
	pressed_knife = id
	var c: CircuitComponent = electricity.circuit.components[id]
	knife_initial = c.parameters.get("throw", 0) if c.kind == "spdt" else c.parameters.get("closed", false)
	knife_angle = views[id].switch_pivot.rotation.z
	knife_offset = screen - _knife_screen(id, knife_angle)
	connection_hint.emit("拖动闸刀 · 接点附近自动吸附 · 单击切换")

func _knife_screen(id: String, angle: float) -> Vector2:
	var pivot: Node3D = views[id].switch_pivot
	var tip: Vector3 = pivot.position + Vector3(cos(angle), sin(angle), 0) * _knife_length(id)
	return rig.camera.unproject_position((pivot.get_parent() as Node3D).to_global(tip))

func _drag_knife(screen: Vector2) -> void:
	var id: String = pressed_knife
	var c: CircuitComponent = electricity.circuit.components[id]
	var maximum: float = PI if c.kind == "spdt" else PI / 2.0
	var target: Vector2 = screen - knife_offset
	var best: float = INF
	var angle: float = knife_angle
	# Project the full swing arc: stable in closeup, rotated views and on touch screens.
	for step: int in range(181):
		var candidate: float = maximum * float(step) / 180.0
		var score: float = _knife_screen(id, candidate).distance_squared_to(target) + absf(candidate - knife_angle) * 0.001
		if score < best:
			best = score
			angle = candidate
	knife_snap = 2 if angle <= deg_to_rad(10.0) else 1 if c.kind == "spdt" and angle >= PI - deg_to_rad(10.0) else 0
	if knife_snap > 0:
		angle = 0.0 if knife_snap == 2 else PI
	knife_angle = angle
	var key: String = "throw" if c.kind == "spdt" else "closed"
	var value: Variant = knife_snap
	if c.kind != "spdt":
		value = knife_snap == 2
	if c.parameters.get(key) != value:
		electricity.set_parameter(id, key, value)
	views[id].switch_pivot.rotation.z = angle
	connection_hint.emit("接点 %s · 已吸附" % (str(knife_snap) if c.kind == "spdt" else "闭合") if knife_snap > 0 else "闸刀已断开 · 拖向接点吸附")

func _apply_bell(id: String, mechanism: BellMechanism) -> void:
	if views.has(id):
		var previous: float = views[id].bell_arm.rotation.z if views[id].bell_arm != null else 0.0
		views[id].set_bell(mechanism)
		if views[id].bell_arm != null and not is_equal_approx(previous, views[id].bell_arm.rotation.z):
			render_revision += 1
