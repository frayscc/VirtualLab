class_name EquipmentView
extends Node3D
## Imported GLB adapter. No circuit equations or electrical readings here.
var model: Node3D
var state: EquipmentState
var selection_ring: MeshInstance3D
var hover_ring: MeshInstance3D

func setup(item: EquipmentState) -> void:
	state = item
	name = "Equipment_" + item.id
	var size: Vector2 = item.definition.footprint
	var model_scene: PackedScene = EquipmentCatalog.model_scene(item.definition.kind)
	if model_scene != null:
		model = model_scene.instantiate() as Node3D
		model.name = "Model"
		add_child(model)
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
