extends GutTest

func _entry(id: String, a: Vector3, b: Vector3, first: String, last: String) -> Dictionary:
	return {"id": id, "a": a, "b": b, "from_owner": first, "to_owner": last}

func test_closed_loop_spreads_out_and_endpoints_are_pinned() -> void:
	var entries: Array[Dictionary] = [
		_entry("one", Vector3(-0.2, 0.02, -0.2), Vector3(0.2, 0.02, -0.2), "a", "b"),
		_entry("two", Vector3(0.2, 0.02, -0.2), Vector3(0.2, 0.02, 0.2), "b", "c"),
		_entry("three", Vector3(0.2, 0.02, 0.2), Vector3(-0.2, 0.02, 0.2), "c", "d"),
		_entry("four", Vector3(-0.2, 0.02, 0.2), Vector3(-0.2, 0.02, -0.2), "d", "a")]
	var paths: Dictionary[String, PackedVector3Array] = WireLayout.paths(entries)
	assert_eq(paths, WireLayout.paths(entries), "relaxation is deterministic")
	assert_lt(paths.one[12].z, -0.2)
	assert_gt(paths.two[12].x, 0.2)
	assert_gt(paths.three[12].z, 0.2)
	assert_lt(paths.four[12].x, -0.2)
	for e: Dictionary in entries:
		assert_eq(paths[e.id][0], e.a)
		assert_eq(paths[e.id][-1], e.b)
		for p: Vector3 in paths[e.id]:
			assert_true(p.is_finite())
			assert_gte(p.y, 0.0035)

func test_duplicate_wires_repel_and_zero_length_is_safe() -> void:
	var entries: Array[Dictionary] = [_entry("one", Vector3(-0.2, 0.02, 0), Vector3(0.2, 0.02, 0), "a", "b"), _entry("two", Vector3(-0.2, 0.02, 0), Vector3(0.2, 0.02, 0), "a", "b")]
	var paths: Dictionary[String, PackedVector3Array] = WireLayout.paths(entries)
	assert_gt(paths.one[12].distance_to(paths.two[12]), 0.005)
	entries = [_entry("zero", Vector3.ZERO, Vector3.ZERO, "a", "a")]
	paths = WireLayout.paths(entries)
	for p: Vector3 in paths.zero:
		assert_true(p.is_finite())
	assert_eq(paths.zero[0], Vector3.ZERO)
	assert_eq(paths.zero[-1], Vector3.ZERO)

func test_dense_fallback_and_drag_preview_keep_all_endpoints_without_solver_state() -> void:
	var entries: Array[Dictionary] = []
	for index: int in range(512):
		entries.append(_entry(str(index), Vector3(-0.3,0.01,0), Vector3(0.3,0.01,0), "a", "b"))
	var paths: Dictionary = WireLayout.paths(entries)
	assert_eq(paths.size(), 512)
	assert_eq(paths, WireLayout.paths(entries, false), "dense fallback skips relaxation as drag preview does")
	for entry: Dictionary in entries:
		assert_eq(paths[entry.id][0], entry.a)
		assert_eq(paths[entry.id][-1], entry.b)
		assert_true(paths[entry.id][12].is_finite())
