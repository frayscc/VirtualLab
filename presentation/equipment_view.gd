class_name EquipmentView
extends Node3D
## Replaceable geometry adapter. No circuit equations or electrical readings here.
var state: EquipmentState
var selection_ring: MeshInstance3D
var hover_ring: MeshInstance3D

func setup(item: EquipmentState) -> void:
	state = item
	name = "Equipment_" + item.id
	var size: Vector2 = item.definition.footprint
	LabGeometry.box(self, Vector3(size.x, 0.02, size.y), Vector3(0, 0.01, 0), Color("263842"))
	match item.definition.kind:
		&"bulb":
			LabGeometry.cylinder(self, 0.034, 0.04, Vector3(0, 0.04, 0), Color("c1b398"))
			var globe: SphereMesh = SphereMesh.new()
			globe.radius = 0.04
			globe.height = 0.08
			LabGeometry.part(self, globe, Vector3(0, 0.10, 0), LabGeometry.material(Color("e4e9e5"), 0.1, 0.18))
		&"switch":
			LabGeometry.box(self, Vector3(0.10, 0.016, 0.025), Vector3(0, 0.045, 0), Color("bbc6c7"))
			LabGeometry.box(self, Vector3(0.025, 0.028, 0.04), Vector3(0.055, 0.046, 0), item.definition.color)
		&"resistor", &"rheostat":
			var rod: MeshInstance3D = LabGeometry.cylinder(self, 0.025, size.x * 0.64, Vector3(0, 0.06, 0), item.definition.color)
			rod.rotation.z = PI / 2.0
			if item.definition.kind == &"rheostat":
				LabGeometry.box(self, Vector3(size.x * 0.74, 0.008, 0.008), Vector3(0, 0.10, 0), Color("b8c1c3"))
				LabGeometry.box(self, Vector3(0.025, 0.025, 0.045), Vector3(0, 0.10, 0), Color("303e46"))
		_:
			LabGeometry.box(self, Vector3(size.x * 0.94, item.definition.height - 0.02, size.y * 0.88),
				Vector3(0, item.definition.height * 0.5, 0), item.definition.color)
			LabGeometry.box(self, Vector3(size.x * 0.7, 0.004, size.y * 0.52),
				Vector3(0, item.definition.height + 0.003, -0.015), Color("e4e6d8"))
	var count: int = 4 if item.definition.kind == &"rheostat" else 2
	for i: int in range(count):
		var x: float = (-0.35 if i % 2 == 0 else 0.35) * size.x
		var z: float = (0.34 if i < 2 else -0.34) * size.y
		LabGeometry.cylinder(self, 0.008, 0.024, Vector3(x, 0.029, z), Color("d74e41") if i % 2 else Color("1b252c"))
	var label: Label3D = Label3D.new()
	label.text = "A" if item.definition.kind == &"ammeter" else "V" if item.definition.kind == &"voltmeter" else item.definition.display_name
	var classroom_theme: Theme = load("res://assets/classroom_theme.tres")
	label.font = classroom_theme.default_font
	label.font_size = 40
	label.pixel_size = 0.00065
	label.position = Vector3(0, item.definition.height + 0.016, 0)
	label.rotation.x = -PI / 2.0
	label.modulate = Color("132832")
	label.outline_size = 0
	add_child(label)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("equipment_id", item.id)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var bounds: BoxShape3D = BoxShape3D.new()
	bounds.size = Vector3(size.x, maxf(item.definition.height, 0.06), size.y)
	shape.shape = bounds
	shape.position.y = bounds.size.y * 0.5
	body.add_child(shape)
	add_child(body)
	selection_ring = LabGeometry.box(self, Vector3(size.x + 0.012, 0.003, size.y + 0.012), Vector3(0, 0.002, 0), Color("52dbc5"))
	hover_ring = LabGeometry.box(self, Vector3(size.x + 0.006, 0.002, size.y + 0.006), Vector3(0, 0.003, 0), Color("e8c57b"))
	selection_ring.visible = false
	hover_ring.visible = false
	sync_state()

func sync_state() -> void:
	position = state.position
	rotation.y = state.yaw

func set_selected(value: bool) -> void:
	selection_ring.visible = value

func set_hovered(value: bool) -> void:
	hover_ring.visible = value
