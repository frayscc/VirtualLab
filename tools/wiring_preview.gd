extends SceneTree
## Developer-only rendered QA fixture; does not add product presets or save data.
## godot --path . --script tools/wiring_preview.gd -- --capture=/absolute/file.png [--parallel]
var lab: Control
var capture_path: String = ""
var parallel: bool = false

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
		parallel = parallel or arg == "--parallel"
	call_deferred("_run")

func _add(kind: StringName, position: Vector3) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			var item: EquipmentState = lab.session.add_equipment(definition)
			lab.session.move_equipment(item.id, position)
			return item
	return null

func _connect(first: EquipmentState, a: String, second: EquipmentState, b: String) -> void:
	for endpoint: String in [first.id + "::" + a, second.id + "::" + b]:
		var position: Vector2 = lab.world.rig.camera.unproject_position(lab.world.terminal_views()[endpoint].global_position)
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = position
		lab.subviewport.push_input(click)
		click.pressed = false
		lab.subviewport.push_input(click)

func _run() -> void:
	root.size = Vector2i(1280, 800)
	lab = load("res://scenes/laboratory.tscn").instantiate()
	root.add_child(lab)
	var source: EquipmentState = _add(&"supply", Vector3(-0.15, 0, -0.1))
	var one: EquipmentState = _add(&"bulb", Vector3(-0.1, 0, 0.12))
	var two: EquipmentState = _add(&"bulb", Vector3(0.12, 0, 0.12))
	var knife: EquipmentState = _add(&"switch", Vector3(0.17, 0, -0.1))
	lab.world.rig.distance = 0.85
	lab.world.rig.elevation = 0.95
	lab.world.rig.azimuth = 0.0
	lab.world.rig.update_pose()
	await process_frame
	await physics_frame
	lab.world.set_wiring_mode(true)
	_connect(source, "p", knife, "a")
	_connect(knife, "b", one, "a")
	if parallel:
		_connect(knife, "b", two, "a")
		_connect(one, "b", source, "n")
		_connect(two, "b", source, "n")
	else:
		_connect(one, "b", two, "a")
		_connect(two, "b", source, "n")
	lab.world.set_wiring_mode(false)
	lab.session.select(knife.id)
	lab.find_child("ToggleSwitch", true, false).pressed.emit()
	lab.session.select(one.id)
	await process_frame
	await RenderingServer.frame_post_draw
	print("QA ", "parallel" if parallel else "series", " wires=", lab.electricity.circuit.wires.size(), " lamp=", lab.electricity.latest.component_values[one.id])
	if not capture_path.is_empty():
		var error: Error = root.get_texture().get_image().save_png(capture_path)
		quit(0 if error == OK else 1)
