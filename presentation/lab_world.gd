class_name LabWorld
extends Node3D
signal wire_selection_changed(id: String)
signal wiring_mode_changed(enabled: bool)
signal connection_hint(text: String)
signal equipment_activated(id: String)
signal reading_exit_requested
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
var wiring_mode: bool = false
var pending_terminal: String = ""
var selected_wire: String = ""
var hovered_terminal: String = ""
var wire_color: String = "red"
var reading_mode: bool = false
var slider_drag: String = ""
var slider_offset: float = 0.0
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

func _apply_component(id: String) -> void:
	if views.has(id) and electricity.circuit.components.has(id):
		var c: CircuitComponent = electricity.circuit.components[id]
		if c.kind == "switch":
			views[id].set_switch_closed(c.parameters.get("closed", false))
		elif c.kind == "rheostat":
			views[id].set_slider(c.value("position", 0.5))
		elif c.kind == "lamp":
			views[id].set_burned(c.parameters.get("burned", false))


func _apply_result(result: CircuitResult) -> void:
	for id: String in views:
		var values: Dictionary = result.component_values.get(id, {})
		match views[id].state.definition.kind:
			&"bulb":
				views[id].set_burned(electricity.circuit.components[id].parameters.get("burned", false))
				var value: Variant = values.get("brightness")
				views[id].set_brightness(float(value) if value != null else 0.0)
			&"ammeter", &"voltmeter":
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
	update_wire_endpoints()

func update_wire_endpoints() -> void:
	var terminals: Dictionary[String, TerminalView] = terminal_views()
	for view: WireView in wires.values():
		if terminals.has(view.from_terminal) and terminals.has(view.to_terminal):
			view.update_endpoints(terminals[view.from_terminal].global_position, terminals[view.to_terminal].global_position)
	if preview_wire != null:
		_update_connection_preview()

func set_wiring_mode(enabled: bool) -> void:
	wiring_mode = enabled
	drag_id = ""
	slider_drag = ""
	cancel_connection()
	select_wire("")
	for view: EquipmentView in views.values():
		view.set_wiring_enabled(enabled)
	wiring_mode_changed.emit(enabled)
	connection_hint.emit("接线模式：依次点两个接线柱；点导线后 Delete 删除。" if enabled else "摆放模式：拖动器材；单击闸刀或按空格操作。")

func select_wire(id: String) -> void:
	selected_wire = id if wires.has(id) else ""
	for key: String in wires:
		wires[key].set_feedback(key == selected_wire, false)
	if not selected_wire.is_empty():
		session.select("")
	wire_selection_changed.emit(selected_wire)

func cancel_connection() -> void:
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

func pick_terminal(screen: Vector2) -> String:
	var best: String = ""
	var distance: float = 14.0
	for terminal: TerminalView in terminal_views().values():
		if rig.camera.is_position_behind(terminal.global_position):
			continue
		var pixels: float = rig.camera.unproject_position(terminal.global_position).distance_to(screen)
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
	var view: EquipmentView = EquipmentView.new()
	add_child(view)
	view.setup(item)
	views[item.id] = view
	view.set_wiring_enabled(wiring_mode)

func _remove_view(id: String) -> void:
	if drag_id == id:
		drag_id = ""
	if slider_drag == id:
		slider_drag = ""
	if views.has(id):
		views[id].queue_free()
		views.erase(id)
	update_wire_endpoints()

func _update_view(item: EquipmentState) -> void:
	views[item.id].sync_state()
	if electricity != null:
		_apply_component(item.id)
	update_wire_endpoints()

func _update_selection(id: String) -> void:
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
	# The composition root forwards releases even when they occur over a side panel.
	if button_index == 0:
		cancel_connection()
	if button_index == 0 or button_index == MOUSE_BUTTON_LEFT:
		drag_id = ""
		slider_drag = ""
	if button_index == 0 or button_index == MOUSE_BUTTON_RIGHT:
		orbiting = false
	if button_index == 0 or button_index == MOUSE_BUTTON_MIDDLE:
		panning = false

func _unhandled_input(event: InputEvent) -> void:
	if session == null:
		return
	if reading_mode:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			reading_exit_requested.emit()
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		pointer = button.position
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if button.pressed:
					if wiring_mode:
						var terminal: String = pick_terminal(pointer)
						if not terminal.is_empty():
							click_terminal(terminal)
						else:
							cancel_connection()
							select_wire(pick_wire(pointer))
						return
					var id: String = pick_equipment(pointer)
					select_wire("")
					session.select(id)
					if not id.is_empty() and session.equipment[id].definition.kind == &"switch" and pick_knife(id, pointer):
						if not button.double_click:
							equipment_activated.emit(id)
						return
					if not id.is_empty() and session.equipment[id].definition.kind == &"rheostat" and pick_slider(id, pointer):
						slider_drag = id
						var hit: Variant = _slider_point(pointer, id)
						if hit is Vector3:
							slider_offset = views[id].slider.position.x - views[id].to_local(hit).x
						return
					var point: Variant = table_point(pointer)
					if not id.is_empty() and point is Vector3:
						drag_id = id
						drag_offset = session.equipment[id].position - point
				else:
					drag_id = ""
					slider_drag = ""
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
		elif not slider_drag.is_empty():
			var hit: Variant = _slider_point(pointer, slider_drag)
			if hit is Vector3:
				var position_x: float = views[slider_drag].to_local(hit).x + slider_offset
				var fraction: float = clampf((position_x + 0.045) / 0.09, 0.0, 1.0)
				fraction = 0.0 if fraction <= 0.015 else 1.0 if fraction >= 0.985 else fraction
				electricity.set_parameter(slider_drag, "position", fraction)
		elif not drag_id.is_empty():
			var point: Variant = table_point(pointer)
			if point is Vector3:
				session.move_equipment(drag_id, point + drag_offset)
		else:
			if wiring_mode:
				hovered_terminal = pick_terminal(pointer)
				_update_terminal_feedback()
				_update_connection_preview()
				var hovered_wire: String = pick_wire(pointer) if hovered_terminal.is_empty() else ""
				for id: String in wires:
					wires[id].set_feedback(id == selected_wire, id == hovered_wire)
				if not hovered_terminal.is_empty():
					connection_hint.emit("%s · 点击连接" % terminal_caption(hovered_terminal))
				return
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
					session.remove_equipment(session.selected_id)
			elif key.keycode == KEY_R:
				session.rotate_equipment(session.selected_id, PI / 12.0)
			elif key.keycode == KEY_ESCAPE:
				cancel_connection()
				select_wire("")
				session.select("")
			elif key.keycode == KEY_W:
				set_wiring_mode(not wiring_mode)
			elif key.keycode == KEY_SPACE:
				equipment_activated.emit(session.selected_id)

func pick_knife(id: String, screen: Vector2) -> bool:
	var pivot: Node3D = views[id].switch_pivot
	if pivot == null:
		return false
	var a: Vector2 = rig.camera.unproject_position(pivot.to_global(Vector3(0.005, 0, 0)))
	var b: Vector2 = rig.camera.unproject_position(pivot.to_global(Vector3(0.072, 0, 0)))
	return Geometry2D.get_closest_point_to_segment(screen, a, b).distance_to(screen) < 7.0

func pick_slider(id: String, screen: Vector2) -> bool:
	return views[id].slider != null and rig.camera.unproject_position(views[id].slider.to_global(Vector3(0, 0.007, 0))).distance_to(screen) < 12.0

func _slider_point(screen: Vector2, id: String) -> Variant:
	var plane: Plane = Plane(Vector3.UP, views[id].slider.global_position.y + 0.007)
	return plane.intersects_ray(rig.camera.project_ray_origin(screen), rig.camera.project_ray_normal(screen))
