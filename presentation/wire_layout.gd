class_name WireLayout
extends RefCounted
## Deterministic visual relaxation. No electrical nodes, currents or solver mutations.
const CELL: float = 0.055
const SAMPLES: int = 12

static func paths(entries: Array[Dictionary], relax: bool = true) -> Dictionary[String, PackedVector3Array]:
	var parent: Dictionary[String, String] = {}
	for entry: Dictionary in entries:
		for key: String in [entry.from_owner, entry.to_owner]:
			parent[key] = key
	for entry: Dictionary in entries:
		var a: String = _root(parent, entry.from_owner)
		var b: String = _root(parent, entry.to_owner)
		if a != b:
			parent[b if a < b else a] = a if a < b else b
	var centres: Dictionary = {}
	var counts: Dictionary = {}
	for entry: Dictionary in entries:
		var group: String = _root(parent, entry.from_owner)
		centres[group] = centres.get(group, Vector3.ZERO) + entry.a + entry.b
		counts[group] = int(counts.get(group, 0)) + 2
	var controls: Array[Vector3] = []
	var bases: Array[Vector3] = []
	for entry: Dictionary in entries:
		var a: Vector3 = entry.a
		var b: Vector3 = entry.b
		var delta: Vector3 = b - a
		var side: Vector3 = Vector3(-delta.z, 0, delta.x).normalized()
		if side.length_squared() < 0.01:
			side = Vector3.RIGHT
		var group: String = _root(parent, entry.from_owner)
		var centre: Vector3 = centres[group] / float(counts[group])
		var middle: Vector3 = (a + b) * 0.5
		if side.dot(middle - centre) < -0.000001:
			side = -side
		elif absf(side.dot(middle - centre)) <= 0.000001 and (side.x < 0.0 or (is_zero_approx(side.x) and side.z < 0.0)):
			side = -side
		var control: Vector3 = middle + side * clampf(delta.length() * 0.45, 0.045, 0.18)
		control.y = 0.0035
		controls.append(control)
		bases.append(control)
	# Spatial buckets bound neighbour search; endpoint pinning permits multiple wires per post.
	for iteration: int in range(6 if relax and entries.size() <= 24 else 0):
		var buckets: Dictionary = {}
		for i: int in range(entries.size()):
			for sample: int in range(1, SAMPLES):
				var t: float = float(sample) / SAMPLES
				var p: Vector3 = _point(entries[i].a, controls[i], entries[i].b, t)
				var cell: Vector2i = _cell(p)
				if not buckets.has(cell):
					buckets[cell] = []
				if buckets[cell].size() < 48:
					buckets[cell].append({"wire": i, "p": p})
		var next: Array[Vector3] = controls.duplicate()
		for i: int in range(entries.size()):
			var force: Vector3 = Vector3.ZERO
			for sample: int in range(2, SAMPLES - 1):
				var t: float = float(sample) / SAMPLES
				var p: Vector3 = _point(entries[i].a, controls[i], entries[i].b, t)
				var cell: Vector2i = _cell(p)
				for x: int in range(-1, 2):
					for y: int in range(-1, 2):
						for other: Dictionary in buckets.get(cell + Vector2i(x, y), []):
							if other.wire == i:
								continue
							var difference: Vector3 = p - (other.p as Vector3)
							difference.y = 0.0
							var distance: float = difference.length()
							if distance < 0.025:
								var direction: Vector3 = difference / distance if distance > 0.00001 else Vector3.RIGHT * (1.0 if i > int(other.wire) else -1.0)
								force += direction * (0.025 - distance) * (4.0 * t * (1.0 - t)) * 0.05
			next[i] = controls[i] + force.limit_length(0.018) + (bases[i] - controls[i]) * 0.08
			next[i] = bases[i] + (next[i] - bases[i]).limit_length(0.09)
			next[i].x = clampf(next[i].x, -0.68, 0.68)
			next[i].z = clampf(next[i].z, -0.58, 0.58)
		controls = next
	var result: Dictionary[String, PackedVector3Array] = {}
	for i: int in range(entries.size()):
		var points: PackedVector3Array = []
		for sample: int in range(WireView.SEGMENTS + 1):
			points.append(_point(entries[i].a, controls[i], entries[i].b, float(sample) / WireView.SEGMENTS))
		result[entries[i].id] = points
	return result

static func _point(a: Vector3, control: Vector3, b: Vector3, t: float) -> Vector3:
	return (1.0 - t) * (1.0 - t) * a + 2.0 * (1.0 - t) * t * control + t * t * b

static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

static func _root(parent: Dictionary[String, String], key: String) -> String:
	while parent[key] != key:
		key = parent[key]
	return key
