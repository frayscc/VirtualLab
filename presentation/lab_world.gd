class_name LabWorld
extends Node3D
var session: LabSession
var rig: OrbitCamera
var views: Dictionary[String, EquipmentView] = {}
var drag_id: String = ""
var drag_offset: Vector3 = Vector3.ZERO
var orbiting: bool = false
var panning: bool = false
var pointer: Vector2 = Vector2.ZERO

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

func build_table() -> void:
	LabGeometry.box(self, Vector3(1.84, 0.055, 1.04), Vector3(0, -0.03, 0), Color("b9a783"))
	LabGeometry.box(self, Vector3(1.8, 0.008, 1.0), Vector3(0, -0.004, 0), Color("426069"))
	for x: float in [-0.78, 0.78]:
		for z: float in [-0.40, 0.40]:
			LabGeometry.box(self, Vector3(0.045, 0.70, 0.045), Vector3(x, -0.40, z), Color("7b898e"))
	LabGeometry.box(self, Vector3(8, 0.04, 8), Vector3(0, -0.78, 0), Color("283e49"))
	# Centimetre grid: a placement aid, with no electrical meaning.
	for i: int in range(-8, 9):
		LabGeometry.box(self, Vector3(0.001, 0.001, 0.96), Vector3(i * 0.1, 0.0006, 0), Color("557179"))
	for i: int in range(-4, 5):
		LabGeometry.box(self, Vector3(1.76, 0.001, 0.001), Vector3(0, 0.0006, i * 0.1), Color("557179"))

func _add_view(item: EquipmentState) -> void:
	var view: EquipmentView = EquipmentView.new()
	add_child(view)
	view.setup(item)
	views[item.id] = view

func _remove_view(id: String) -> void:
	if drag_id == id:
		drag_id = ""
	if views.has(id):
		views[id].queue_free()
		views.erase(id)

func _update_view(item: EquipmentState) -> void:
	views[item.id].sync_state()

func _update_selection(id: String) -> void:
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
	if button_index == 0 or button_index == MOUSE_BUTTON_LEFT:
		drag_id = ""
	if button_index == 0 or button_index == MOUSE_BUTTON_RIGHT:
		orbiting = false
	if button_index == 0 or button_index == MOUSE_BUTTON_MIDDLE:
		panning = false

func _unhandled_input(event: InputEvent) -> void:
	if session == null:
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		pointer = button.position
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if button.pressed:
					var id: String = pick_equipment(pointer)
					session.select(id)
					var point: Variant = table_point(pointer)
					if not id.is_empty() and point is Vector3:
						drag_id = id
						drag_offset = session.equipment[id].position - point
				else:
					drag_id = ""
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
		elif not drag_id.is_empty():
			var point: Variant = table_point(pointer)
			if point is Vector3:
				session.move_equipment(drag_id, point + drag_offset)
		else:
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
				session.remove_equipment(session.selected_id)
			elif key.keycode == KEY_R:
				session.rotate_equipment(session.selected_id, PI / 12.0)
			elif key.keycode == KEY_ESCAPE:
				session.select("")
