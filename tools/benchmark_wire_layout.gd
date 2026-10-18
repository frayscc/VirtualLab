extends SceneTree
## Dense stress case; timings are observations, never portable pass/fail thresholds.
func _initialize() -> void:
	for count: int in [16, 64, 128, 512]:
		var entries: Array[Dictionary] = []
		for index: int in range(count):
			entries.append({"id": str(index), "from_owner": "a", "to_owner": "b", "a": Vector3(-0.3,0.01,0), "b": Vector3(0.3,0.01,0)})
		var start: int = Time.get_ticks_usec()
		var paths: Dictionary = WireLayout.paths(entries)
		print("WIRE_LAYOUT ", count, " wires ", (Time.get_ticks_usec()-start)/1000.0, " ms; paths=", paths.size())
	quit()
