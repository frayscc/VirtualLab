class_name EquipmentView
extends Node3D
## Imported GLB adapter. Applies solver outputs without calculating circuit formulas.
var model: Node3D
var state: EquipmentState
var selection_ring: MeshInstance3D
var hover_ring: MeshInstance3D
var built_definition: EquipmentDefinition
var selected: bool = false
var hovered: bool = false
var terminals: Dictionary[String, TerminalView] = {}
var switch_pivot: Node3D
var switch_open_rotation: Vector3
var lamp_light: OmniLight3D
var lamp_surface: StandardMaterial3D
var lamp_glow: MeshInstance3D
var brightness: float = 0.0
var wiring_enabled: bool = false

func setup(item: EquipmentState) -> void:
	state = item
	name = "Equipment_" + item.id
	_rebuild()
	sync_state()

func _rebuild() -> void:
	terminals.clear()
	switch_pivot = null
	lamp_light = null
	lamp_surface = null
	lamp_glow = null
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
	_build_terminals()
	if item.definition.kind == &"switch":
		switch_pivot = model.find_child("switch__KnifePivot", true, false) as Node3D
		if switch_pivot != null:
			switch_open_rotation = switch_pivot.rotation
	if item.definition.kind == &"bulb":
		var sphere: SphereMesh = SphereMesh.new()
		sphere.radius = 0.0045
		sphere.height = 0.009
		lamp_surface = LabGeometry.material(Color("40271a"))
		lamp_surface.emission_enabled = true
		lamp_surface.emission = Color("ffbf54")
		lamp_glow = LabGeometry.part(self, sphere, Vector3(0, 0.042, 0), lamp_surface)
		lamp_light = OmniLight3D.new()
		lamp_light.position = Vector3(0, 0.043, 0)
		lamp_light.light_color = Color("ffd28a")
		lamp_light.omni_range = 0.12
		add_child(lamp_light)
		set_brightness(brightness)

func _build_terminals() -> void:
	var mapping: Dictionary = ElectricitySession.terminal_map(state.definition.kind)
	for visual_key: String in mapping:
		var anchor: Node3D = model.find_child("*__Terminal_" + visual_key, true, false) as Node3D
		if anchor == null:
			continue
		var key: String = mapping[visual_key]
		var terminal: TerminalView = TerminalView.new()
		terminal.name = "Connection_" + key
		anchor.add_child(terminal)
		terminal.position = Vector3(0, 0.0196, 0)
		terminal.setup(state.id + "::" + key, "正极 +" if key == "p" else "负极 −" if key == "n" else "A" if key == "a" else "B")
		terminal.visible = wiring_enabled
		terminals[key] = terminal

func set_wiring_enabled(value: bool) -> void:
	wiring_enabled = value
	for terminal: TerminalView in terminals.values():
		terminal.visible = value

func set_switch_closed(closed: bool) -> void:
	if switch_pivot != null:
		switch_pivot.rotation = Vector3.ZERO if closed else switch_open_rotation

func set_brightness(value: float) -> void:
	brightness = clampf(value, 0.0, 1.0)
	if lamp_surface == null:
		return
	lamp_surface.albedo_color = Color("ffcf7e") if brightness > 0.0 else Color("40271a")
	lamp_surface.emission_energy_multiplier = brightness * 5.0
	lamp_glow.visible = brightness > 0.001
	lamp_light.light_energy = brightness * 0.4
	lamp_light.visible = brightness > 0.001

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
