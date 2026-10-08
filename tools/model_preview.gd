extends SceneTree
## Run windowed: godot --path . --script tools/model_preview.gd -- --capture=/absolute/path.png
## Optional --kind=ammeter (or any catalog kind); --view=side/back/top.
var camera: Camera3D
var capture_path: String = ""

func _initialize() -> void:
	call_deferred("_build")

func _build() -> void:
	root.title = "VirtualLab · Model Review"
	root.size = Vector2i(1920, 1200)
	root.msaa_3d = Viewport.MSAA_4X
	var chosen: String = ""
	var view: String = "front"
	var cells: StringName = &"2"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
		elif arg.begins_with("--kind="):
			chosen = arg.trim_prefix("--kind=")
		elif arg.begins_with("--cells="):
			cells = StringName(arg.trim_prefix("--cells="))
		elif arg.begins_with("--view="):
			view = arg.trim_prefix("--view=")
	var world: Node3D = Node3D.new()
	root.add_child(world)
	var environment_node: WorldEnvironment = WorldEnvironment.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("172733")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("d7e3ed")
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
	world.add_child(environment_node)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -35, 0)
	light.light_energy = 0.85
	light.shadow_enabled = true
	world.add_child(light)
	LabGeometry.box(world, Vector3(2, 0.025, 1.6), Vector3(0, -0.014, 0), Color("334b55"))
	camera = Camera3D.new()
	camera.near = 0.005
	camera.fov = 40
	world.add_child(camera)
	camera.current = true
	if chosen.is_empty():
		var placements: Dictionary[StringName, Vector3] = {
			&"ammeter": Vector3(-0.13, 0, -0.07), &"voltmeter": Vector3(0.0, 0, -0.07),
			&"rheostat": Vector3(0.16, 0, -0.06), &"supply": Vector3(-0.13, 0, 0.10),
			&"switch": Vector3(-0.025, 0, 0.075), &"bulb": Vector3(0.075, 0, 0.075),
			&"resistor": Vector3(0.19, 0, 0.075),
		}
		for kind: StringName in placements:
			var model: Node3D = EquipmentCatalog.model_scene(kind).instantiate() as Node3D
			world.add_child(model)
			model.position = placements[kind]
		camera.position = Vector3(0.34, 0.34, 0.64)
		camera.look_at(Vector3(0.02, 0.03, 0.02))
	else:
		var model: Node3D = EquipmentCatalog.model_scene(StringName(chosen), cells).instantiate() as Node3D
		world.add_child(model)
		var definitions: Array[EquipmentDefinition] = EquipmentCatalog.definitions()
		var extent: float = 0.12
		var target: Vector3 = Vector3(0, 0.04, 0)
		for definition: EquipmentDefinition in definitions:
			if definition.kind == StringName(chosen):
				extent = maxf(definition.footprint.x, definition.height)
				target.y = definition.height * 0.45
		if chosen == "supply":
			extent = 0.09 * int(str(cells))
		match view:
			"side": camera.position = Vector3(0.40, 0.20, 0.20)
			"profile": camera.position = Vector3(0.48, 0.09, 0)
			"back": camera.position = Vector3(0.20, 0.23, -0.40)
			"top": camera.position = Vector3(0.015, 0.52, 0.02)
			_: camera.position = Vector3(0.17, 0.23, 0.45)
		camera.position = target + (camera.position - target).normalized() * extent * 2.8
		camera.look_at(target)
	for frame: int in range(20):
		await process_frame
	await RenderingServer.frame_post_draw
	if not capture_path.is_empty():
		var result: Error = root.get_texture().get_image().save_png(capture_path)
		print("CAPTURE_RESULT ", result, " ", capture_path)
		quit(0 if result == OK else 1)
