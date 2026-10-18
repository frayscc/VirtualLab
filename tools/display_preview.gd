extends SceneTree
## Render actual 4K pixels with Compatibility; this is separate from GUI input QA.
func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var output_path: String = ProjectSettings.globalize_path("res://").path_join("artifacts")
	DirAccess.make_dir_recursive_absolute(output_path)
	var host: SubViewport = SubViewport.new()
	host.size = Vector2i(3840, 2160)
	host.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(host)
	var scene: PackedScene = load("res://scenes/laboratory.tscn")
	var lab: Control = scene.instantiate()
	host.add_child(lab)
	await process_frame
	var meters: Dictionary = {}
	var index: int = 0
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		var item: EquipmentState = lab.session.add_equipment(definition)
		lab.session.move_equipment(item.id, Vector3(-0.42 + (index % 3) * 0.4, 0, -0.35 + floori(index / 3.0) * 0.3))
		meters[definition.kind] = item.id
		index += 1
	lab.session.select("")
	for frame: int in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	host.get_texture().get_image().save_png(output_path.path_join("classroom-4k.png"))
	lab._toggle_focus()
	for frame: int in range(20):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = host.get_texture().get_image()
	var error: Error = image.save_png(output_path.path_join("display-4k.png"))
	print("DISPLAY_PREVIEW ", image.get_size(), " 3D=", lab.subviewport.size, " saved=", error)
	lab.session.select(meters[&"voltmeter"])
	lab._enter_reading()
	lab.world.views[meters[&"voltmeter"]].set_meter(1.0, 3.0)
	lab.world.views[meters[&"voltmeter"]].advance_meter(3.0)
	for frame: int in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	error = host.get_texture().get_image().save_png(output_path.path_join("meter-4k.png"))
	print("METER_PREVIEW saved=", error)
	root.remove_child(host)
	host.queue_free()
	await process_frame
	quit(0 if error == OK and image.get_size() == Vector2i(3840, 2160) else 1)
