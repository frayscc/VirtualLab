extends SceneTree
## Developer QA fixture. Run without --capture for native interaction review.
## --view=table|ammeter|voltmeter|burned; --capture=/absolute/file.png.
var lab: Control
var capture_path: String = ""
var review_view: String = "table"

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
		elif arg.begins_with("--view="):
			review_view = arg.trim_prefix("--view=")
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
	root.size = Vector2i(1280, 800)
	lab = load("res://scenes/laboratory.tscn").instantiate()
	root.add_child(lab)
	var source: EquipmentState = _add(&"supply", Vector3(-0.20, 0, -0.15))
	var knife: EquipmentState = _add(&"switch", Vector3(0.04, 0, -0.15))
	var rheostat: EquipmentState = _add(&"rheostat", Vector3(0.22, 0, -0.10))
	var resistor: EquipmentState = _add(&"resistor", Vector3(0.22, 0, 0.10))
	var lamp: EquipmentState = _add(&"bulb", Vector3(0, 0, 0.13))
	var ammeter: EquipmentState = _add(&"ammeter", Vector3(-0.20, 0, 0.13))
	var voltmeter: EquipmentState = _add(&"voltmeter", Vector3(-0.03, 0, -0.03))
	_wire(source, "p", knife, "a")
	_wire(knife, "b", rheostat, "left")
	_wire(rheostat, "rail_left", resistor, "a")
	_wire(resistor, "b", lamp, "a")
	_wire(lamp, "b", ammeter, "high")
	_wire(ammeter, "n", source, "n")
	_wire(voltmeter, "low", lamp, "a")
	_wire(voltmeter, "n", lamp, "b")
	lab.electricity.toggle_switch(knife.id)
	lab.world.rig.distance = 0.95
	lab.world.rig.azimuth = 0.0
	lab.world.rig.elevation = 0.95
	lab.world.rig.update_pose()
	lab.session.select(lamp.id)
	lab.electricity.flush()
	if review_view == "calibration":
		lab.electricity.set_parameter(source.id, "voltage", 6.0)
		lab.electricity.set_parameter(rheostat.id, "position", 1.0)
		lab.electricity.flush()
	if review_view in ["ammeter", "voltmeter", "calibration"]:
		lab.session.select(ammeter.id if review_view == "ammeter" else voltmeter.id)
		lab.find_child("ReadMeter", true, false).pressed.emit()
	elif review_view in ["rheostat", "resistor", "supply", "lamp"]:
		var item: EquipmentState = {"rheostat": rheostat, "resistor": resistor, "supply": source, "lamp": lamp}[review_view]
		lab.session.select(item.id)
		if review_view in ["rheostat", "resistor"]:
			lab.electricity.set_parameter(item.id, "resistance", 47.5)
		lab._inspect_selected()
	elif review_view in ["burned", "burn-smoke"]:
		lab._inspect_selected()
		lab.electricity.set_parameter(source.id, "voltage", 24.0)
		lab.electricity.flush()
		lab.electricity.advance(1.0)
		if review_view == "burn-smoke":
			lab.world.views[lamp.id].burn_effect.advance(0.35)
	if review_view in ["ammeter", "voltmeter", "calibration"]:
		await create_timer(1.2).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	print("QA view=", review_view, " A=", lab.electricity.latest.component_values[ammeter.id], " V=", lab.electricity.latest.component_values[voltmeter.id], " lamp=", lab.electricity.latest.component_values[lamp.id])
	if not capture_path.is_empty():
		var error: Error = root.get_texture().get_image().save_png(capture_path)
		quit(0 if error == OK else 1)
