extends SceneTree
## Native GUI review fixture for the four additional classroom instruments.
var lab: Control
var review_view: String = "table"
var capture_path: String = ""

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--view="): review_view = arg.trim_prefix("--view=")
		if arg.begins_with("--capture="): capture_path = arg.trim_prefix("--capture=")
	call_deferred("_run")

func _add(kind: StringName, position: Vector3) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			var item: EquipmentState = lab.session.add_equipment(definition)
			lab.session.move_equipment(item.id, position)
			return item
	return null

func _wire(a: EquipmentState, first: String, b: EquipmentState, last: String) -> void:
	lab.electricity.connect_terminals(a.id + "::" + first, b.id + "::" + last)

func _run() -> void:
	root.size = Vector2i(1600, 900)
	lab = load("res://scenes/laboratory.tscn").instantiate()
	root.add_child(lab)
	var source: EquipmentState = _add(&"supply", Vector3(-0.20, 0, -0.16))
	var selector: EquipmentState = _add(&"spdt", Vector3(0.04, 0, -0.14))
	var led: EquipmentState = _add(&"led", Vector3(0.23, 0, -0.12))
	var limiter: EquipmentState = _add(&"resistor", Vector3(0.23, 0, 0.00))
	var motor: EquipmentState = _add(&"motor", Vector3(0.21, 0, 0.16))
	var sensitive: EquipmentState = _add(&"galvanometer", Vector3(-0.19, 0, 0.15))
	var protection: EquipmentState = _add(&"resistor", Vector3(-0.19, 0, -0.02))
	lab.electricity.set_parameter(limiter.id, "resistance", 30.0)
	lab.electricity.set_parameter(protection.id, "resistance", 19900.0)
	_wire(source, "p", selector, "common")
	_wire(selector, "one", limiter, "a")
	_wire(limiter, "b", led, "a")
	_wire(led, "b", source, "n")
	_wire(selector, "two", motor, "a")
	_wire(motor, "b", source, "n")
	_wire(source, "p", protection, "a")
	_wire(protection, "b", sensitive, "low")
	_wire(sensitive, "n", source, "n")
	lab.electricity.set_parameter(selector.id, "throw", 2 if review_view == "motor" else 1)
	lab.electricity.flush()
	lab.world.rig.distance = 0.95
	lab.world.rig.azimuth = 0.0
	lab.world.rig.elevation = 0.95
	lab.world.rig.update_pose()
	var selected: EquipmentState = {"galvanometer": sensitive, "spdt": selector, "led": led, "motor": motor}.get(review_view, selector)
	lab.session.select(selected.id)
	if review_view == "galvanometer": lab._enter_reading()
	elif review_view != "table": lab._inspect_selected()
	await create_timer(3.1).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	print("EXTENDED_QA view=", review_view, " G=", lab.electricity.latest.component_values[sensitive.id], " LED=", lab.electricity.latest.component_values[led.id], " motor=", lab.electricity.latest.component_values[motor.id])
	if not capture_path.is_empty():
		quit(0 if root.get_texture().get_image().save_png(capture_path) == OK else 1)
