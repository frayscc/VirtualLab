class_name EquipmentView
extends Node3D
## Imported GLB adapter. No circuit equations or electrical readings here.
var model: Node3D
var state: EquipmentState
var selection_ring: MeshInstance3D
var hover_ring: MeshInstance3D
var built_definition: EquipmentDefinition
var selected: bool = false
var hovered: bool = false

func setup(item: EquipmentState) -> void:
	state = item
	name = "Equipment_" + item.id
	_rebuild()
	sync_state()

func _rebuild() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	built_definition = state.definition
	var item: EquipmentState = state
	var size: Vector2 = item.definition.footprint
	var model_scene: PackedScene = EquipmentCatalog.model_scene(item.definition.kind, item.definition.variant)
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
	selection_ring.visible = selected
	hover_ring.visible = hovered

func sync_state() -> void:
	if built_definition != state.definition:
		_rebuild()
	position = state.position
	rotation.y = state.yaw

func set_selected(value: bool) -> void:
	selected = value
	selection_ring.visible = value

func set_hovered(value: bool) -> void:
	hovered = value
	hover_ring.visible = value
