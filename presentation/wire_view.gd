class_name WireView
extends Node3D
## Curve and tube are purely visual; endpoints are stable terminal IDs in CircuitData.
const SEGMENTS: int = 24
const SIDES: int = 8
var wire_id: String = ""
var from_terminal: String = ""
var to_terminal: String = ""
var points: PackedVector3Array = PackedVector3Array()
var from_position: Vector3 = Vector3.INF
var to_position: Vector3 = Vector3.INF
var visual: MeshInstance3D
var surface: StandardMaterial3D
var color: String = "red"
var selected: bool = false
var hovered: bool = false

func _ready() -> void:
	surface = LabGeometry.material(Color("dc414a"), 0.0, 0.5)
	visual = MeshInstance3D.new()
	visual.material_override = surface
	add_child(visual)

func update_endpoints(a: Vector3, b: Vector3) -> void:
	if a.is_equal_approx(from_position) and b.is_equal_approx(to_position):
		return
	from_position = a
	to_position = b
	var delta: Vector3 = b - a
	var sideways: Vector3 = Vector3(-delta.z, 0, delta.x).normalized()
	var control: Vector3 = (a + b) * 0.5 + sideways * minf(0.10, delta.length() * 0.20)
	control.y = 0.004
	points.clear()
	for index: int in range(SEGMENTS + 1):
		var t: float = float(index) / SEGMENTS
		points.append((1.0 - t) * (1.0 - t) * a + 2.0 * (1.0 - t) * t * control + t * t * b)
	_rebuild_mesh()

func set_path(path: PackedVector3Array) -> void:
	if path == points or path.size() != SEGMENTS + 1:
		return
	points = path
	from_position = points[0]
	to_position = points[-1]
	_rebuild_mesh()

func _rebuild_mesh() -> void:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for index: int in range(points.size()):
		var tangent: Vector3 = points[mini(index + 1, SEGMENTS)] - points[maxi(index - 1, 0)]
		if tangent.length_squared() < 1e-12:
			tangent = Vector3.RIGHT
		tangent = tangent.normalized()
		var axis: Vector3 = Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var normal: Vector3 = tangent.cross(axis).normalized()
		var binormal: Vector3 = tangent.cross(normal).normalized()
		for side: int in range(SIDES):
			var angle: float = TAU * side / SIDES
			var radial: Vector3 = normal * cos(angle) + binormal * sin(angle)
			vertices.append(points[index] + radial * 0.0015)
			normals.append(radial)
			if index < SEGMENTS:
				var next_side: int = (side + 1) % SIDES
				var start: int = index * SIDES
				indices.append_array(PackedInt32Array([start + side, start + SIDES + side, start + next_side, start + next_side, start + SIDES + side, start + SIDES + next_side]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	visual.mesh = mesh

func set_feedback(is_selected: bool, is_hovered: bool) -> void:
	selected = is_selected
	hovered = is_hovered
	var base_color: Color = Color("dc414a")
	if color == "black":
		base_color = Color("202329")
	elif color == "blue":
		base_color = Color("3684ed")
	surface.albedo_color = Color("ffce57") if selected else Color("a6f3db") if hovered else base_color
