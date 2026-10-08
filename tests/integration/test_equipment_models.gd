extends GutTest
## Asset contract: physical extents, terminal layouts and preserved moving parts.
func test_every_glb_fits_its_catalog_footprint_and_rests_on_table() -> void:
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		var scene: PackedScene = EquipmentCatalog.model_scene(definition.kind)
		assert_not_null(scene, str(definition.kind))
		var root: Node3D = scene.instantiate() as Node3D
		add_child_autofree(root)
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		assert_gt(meshes.size(), 0)
		var low: Vector3 = Vector3(INF, INF, INF)
		var high: Vector3 = Vector3(-INF, -INF, -INF)
		for node: Node in meshes:
			var mesh: MeshInstance3D = node as MeshInstance3D
			var bounds: AABB = mesh.get_aabb()
			var relative: Transform3D = root.global_transform.affine_inverse() * mesh.global_transform
			for corner: int in range(8):
				var point: Vector3 = relative * bounds.get_endpoint(corner)
				low = low.min(point)
				high = high.max(point)
		assert_gte(low.y, -0.001, "%s does not extend below table" % definition.kind)
		assert_lte(absf(low.x), definition.footprint.x * 0.5 + 0.002)
		assert_lte(high.x, definition.footprint.x * 0.5 + 0.002)
		assert_lte(absf(low.z), definition.footprint.y * 0.5 + 0.002)
		assert_lte(high.z, definition.footprint.y * 0.5 + 0.002)
		assert_lte(high.y, definition.height + 0.002)
		assert_gt(high.y, 0.04)

func test_meter_common_and_two_range_posts_and_independent_pointer() -> void:
	for kind: StringName in [&"ammeter", &"voltmeter"]:
		var root: Node3D = EquipmentCatalog.model_scene(kind).instantiate() as Node3D
		add_child_autofree(root)
		for key: String in ["common", "low", "high"]:
			assert_not_null(root.find_child(str(kind) + "__Terminal_" + key, true, false))
		assert_not_null(root.find_child(str(kind) + "__NeedlePivot", true, false))
		assert_eq(_terminal_count(root), 3)

func test_rheostat_has_four_posts_and_preserved_slider() -> void:
	var root: Node3D = EquipmentCatalog.model_scene(&"rheostat").instantiate() as Node3D
	add_child_autofree(root)
	for key: String in ["coil_left", "coil_right", "rail_left", "rail_right"]:
		assert_not_null(root.find_child("rheostat__Terminal_" + key, true, false))
	assert_not_null(root.find_child("rheostat__Slider", true, false))
	assert_eq(_terminal_count(root), 4)

func test_knife_switch_preserves_hinge_and_imported_meshes_are_shared() -> void:
	var scene: PackedScene = EquipmentCatalog.model_scene(&"switch")
	var first: Node3D = scene.instantiate() as Node3D
	var second: Node3D = scene.instantiate() as Node3D
	add_child_autofree(first)
	add_child_autofree(second)
	var hinge: Node3D = first.find_child("switch__KnifePivot", true, false) as Node3D
	assert_not_null(hinge)
	assert_gt(hinge.get_child_count(), 0)
	var a: MeshInstance3D = first.find_children("*", "MeshInstance3D", true, false)[0]
	var b: MeshInstance3D = second.find_children("*", "MeshInstance3D", true, false)[0]
	assert_same(a.mesh, b.mesh, "multiple equipment instances reuse immutable imported geometry")

func test_terminal_manifest_is_consistent_with_imported_anchor_positions() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/manifest.json"))
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		var root: Node3D = EquipmentCatalog.model_scene(definition.kind).instantiate() as Node3D
		add_child_autofree(root)
		var terminals: Dictionary = manifest[str(definition.kind)]["terminals"]
		for key: String in terminals:
			var node: Node3D = root.find_child(str(definition.kind) + "__Terminal_" + key, true, false) as Node3D
			assert_not_null(node)
			var actual: Vector3 = root.global_transform.affine_inverse() * (node.global_transform * Vector3(0, 0.0196, 0))
			var numbers: Array = terminals[key]
			var expected: Vector3 = Vector3(numbers[0], numbers[1], numbers[2])
			assert_lt(actual.distance_to(expected), 0.0001)

func _terminal_count(root: Node3D) -> int:
	var count: int = 0
	for node: Node in root.find_children("*Terminal_*", "Node3D", true, false):
		if node.get_class() == "Node3D":
			count += 1
	return count
