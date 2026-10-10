extends SceneTree
## Reproducible native performance/interaction fixture; no injected mouse events.
var lab: Control
var switches: Dictionary = {}
var battery: EquipmentState
var meter: EquipmentState
var short_wire: String = ""

func _initialize() -> void:
	call_deferred("_run")

func _add(kind: StringName, point: Vector3) -> EquipmentState:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		if definition.kind == kind:
			var item: EquipmentState = lab.session.add_equipment(definition)
			lab.session.move_equipment(item.id, point)
			return item
	return null

func _run() -> void:
	root.size = Vector2i(1600, 900)
	root.window_input.connect(_input)
	lab = load("res://scenes/laboratory.tscn").instantiate()
	root.add_child(lab)
	battery = _add(&"supply", Vector3(-0.23, 0, -0.16))
	meter = _add(&"voltmeter", Vector3(-0.22, 0, 0.12))
	var resistor: EquipmentState = _add(&"resistor", Vector3(0.22, 0, 0.13))
	switches.spdt = _add(&"spdt", Vector3(0.20, 0, -0.13))
	switches.spst = _add(&"switch", Vector3(0, 0, -0.12))
	for pair: Array in [[battery.id + "::p", switches.spdt.id + "::common"], [switches.spdt.id + "::two", resistor.id + "::a"], [resistor.id + "::b", battery.id + "::n"], [meter.id + "::low", resistor.id + "::a"], [meter.id + "::n", resistor.id + "::b"]]:
		lab.electricity.connect_terminals(pair[0], pair[1])
	lab.world.rig.distance = 0.85
	lab.world.rig.azimuth = 0.0
	lab.world.rig.update_pose()
	lab.session.select(switches.spdt.id)
	lab.electricity.flush()
	await create_timer(4.0).timeout
	RenderingServer.viewport_set_measure_render_time(lab.subviewport.get_viewport_rid(), true)
	await _measure("optimized_idle")
	lab.set_process(false)
	lab.subviewport.msaa_3d = Viewport.MSAA_8X
	lab.subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	Engine.max_fps = 0
	await _measure("baseline_8x_always")
	lab.subviewport.msaa_3d = Viewport.MSAA_4X
	lab.subviewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	lab.set_process(true)
	print("QA_READY S=short battery, M=overload meter, B=clear fault wiring, 1=SPST closeup, 2=SPDT closeup, T=table")

func _measure(caption: String) -> void:
	var start: int = Time.get_ticks_usec()
	var frames: int = 0
	var requests: int = lab.render_requests
	var cpu: float = 0.0
	var gpu: float = 0.0
	while Time.get_ticks_usec() - start < 2000000:
		await process_frame
		frames += 1
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(lab.subviewport.get_viewport_rid())
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(lab.subviewport.get_viewport_rid())
	print("PERFORMANCE ", JSON.stringify({"mode": caption, "native_3d_size": lab.subviewport.size, "seconds": (Time.get_ticks_usec() - start) / 1e6, "root_frames": frames, "3d_requests": lab.render_requests - requests if caption == "optimized_idle" else frames, "mean_cpu_ms": cpu / maxi(frames, 1), "mean_gpu_ms": gpu / maxi(frames, 1)}))

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F12:
			var path: String = "res://artifacts/performance-qa-%d.png" % Time.get_ticks_usec()
			print("QA_CAPTURE ", path, " ", root.get_texture().get_image().save_png(path))
		KEY_S:
			short_wire = lab.electricity.connect_terminals(battery.id + "::p", battery.id + "::n")
			lab.session.select(battery.id)
		KEY_M:
			lab.electricity.set_parameter(battery.id, "voltage", 12.0)
			lab.electricity.connect_terminals(battery.id + "::p", meter.id + "::low")
			lab.electricity.connect_terminals(battery.id + "::n", meter.id + "::n")
			lab.session.select(meter.id)
		KEY_B:
			for id: String in lab.electricity.circuit.wires.keys(): lab.electricity.remove_wire(id)
		KEY_1, KEY_2:
			lab.session.select(switches.spst.id if event.keycode == KEY_1 else switches.spdt.id)
			lab._inspect_selected()
		KEY_T:
			lab._exit_reading()
			lab.world.rig.target = Vector3.ZERO
			lab.world.rig.distance = 0.85
			lab.world.rig.update_pose()
