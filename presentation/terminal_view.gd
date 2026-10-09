class_name TerminalView
extends Node3D
## Visual/picking anchor attached to the imported post, never a circuit node formula.
var terminal_id: String
var caption: String
var marker: MeshInstance3D
var surface: StandardMaterial3D

func setup(id: String, text: String) -> void:
	terminal_id = id
	caption = text
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = 0.005
	mesh.outer_radius = 0.007
	mesh.rings = 12
	mesh.ring_segments = 20
	surface = LabGeometry.material(Color("58b7b0"))
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.no_depth_test = true
	marker = LabGeometry.part(self, mesh, Vector3.ZERO, surface)
	marker.visible = false

func feedback(hovered: bool, chosen: bool) -> void:
	marker.visible = hovered or chosen
	surface.albedo_color = Color("ffce57") if chosen else Color("b6ffed") if hovered else Color("58b7b0")
	marker.scale = Vector3.ONE * (1.3 if hovered or chosen else 1.0)
