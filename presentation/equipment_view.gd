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
var meter_pivot: Node3D
var slider: Node3D
var slider_origin: Vector3
var filament: Node3D
var burned: bool = false
var meter_target: float = 0.0
var meter_velocity: float = 0.0
var burn_effect: LampBurnEffect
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
	meter_pivot = null
	slider = null
	filament = null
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
	if item.definition.kind in [&"ammeter", &"voltmeter"]:
		meter_pivot = model.find_child("*__NeedlePivot", true, false) as Node3D
	if item.definition.kind == &"rheostat":
		slider = model.find_child("*__Slider", true, false) as Node3D
		if slider != null:
			slider_origin = slider.position
	if item.definition.kind == &"bulb":
		filament = model.find_child("*__Tungsten_Filament", true, false) as Node3D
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
		terminal.setup(state.id + "::" + key, _terminal_caption(key))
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

func _terminal_caption(key: String) -> String:
	if state.definition.kind in [&"ammeter", &"voltmeter"]:
		var unit: String = "A" if state.definition.kind == &"ammeter" else "V"
		if key == "n":
			return "负极 −"
		if key == "low":
			return ("0.6" if unit == "A" else "3") + " " + unit
		return ("3" if unit == "A" else "15") + " " + unit
	return {"p": "正极 +", "n": "负极 −", "a": "A", "b": "B", "left": "A · 电阻丝左端", "right": "B · 电阻丝右端", "rail_left": "C · 滑杆左端", "rail_right": "D · 滑杆右端"}.get(key, key)

func set_meter(reading: Variant, full_scale: float) -> void:
	if meter_pivot == null:
		return
	meter_pivot.visible = reading != null
	if reading != null and full_scale > 0.0:
		meter_target = MeterScale.rotation_for(float(reading), full_scale)
	else:
		meter_velocity = 0.0

func _process(delta: float) -> void:
	advance_meter(delta)

func advance_meter(delta: float) -> void:
	if meter_pivot == null or not meter_pivot.visible or not is_finite(delta) or delta <= 0.0:
		return
	if delta >= 3.0:
		meter_pivot.rotation.z = meter_target
		meter_velocity = 0.0
		return
	# Exact underdamped step solution, stable even at low frame rates.
	var damping: float = 10.0
	var frequency: float = 17.0
	var displacement: float = meter_pivot.rotation.z - meter_target
	var sine_term: float = (meter_velocity + damping * displacement) / frequency
	var decay: float = exp(-damping * delta)
	var cosine: float = cos(frequency * delta)
	var sine: float = sin(frequency * delta)
	var next: float = decay * (displacement * cosine + sine_term * sine)
	meter_velocity = decay * ((-damping * displacement + frequency * sine_term) * cosine + (-damping * sine_term - frequency * displacement) * sine)
	meter_pivot.rotation.z = clampf(meter_target + next, MeterScale.rotation_for(1.055, 1.0), MeterScale.rotation_for(-1.0 / 3.0, 1.0))
	if absf(next) < 0.00001 and absf(meter_velocity) < 0.0001:
		meter_pivot.rotation.z = meter_target
		meter_velocity = 0.0

func set_slider(value: float) -> void:
	if slider != null:
		slider.position = slider_origin + Vector3((clampf(value, 0.0, 1.0) - 0.5) * 0.09, 0, 0)

func set_burned(value: bool) -> void:
	if value and not burned:
		burn_effect = LampBurnEffect.new()
		add_child(burn_effect)
	elif not value and is_instance_valid(burn_effect):
		burn_effect.queue_free()
		burn_effect = null
	burned = value
	if filament != null:
		filament.visible = not value
	if value:
		set_brightness(0.0)
