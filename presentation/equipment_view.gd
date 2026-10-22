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
var meter_code: String = ""
var meter_unit_label: Label3D
var meter_pivot: Node3D
var slider: Node3D
var slider_origin: Vector3
var filament: Node3D
var burned: bool = false
var meter_target: float = 0.0
var meter_velocity: float = 0.0
var meter_elapsed: float = 0.0
var burn_effect: LampBurnEffect
var rotor: Node3D
var fan: Node3D
var motor_speed: float = 0.0
var bell_arm: Node3D
var bell_audio: AudioStreamPlayer
var bell_strikes: int = 0
var bell_moving: bool = false
var bell_muted: bool = false
var power_knob: Node3D
var power_label: Label3D
var effects_enabled: bool = true
var failed: bool = false
var fault_effect: LampBurnEffect
var hazard_label: Label3D
var heat_surfaces: Array[StandardMaterial3D] = []
var cell_captions: Array[Label3D] = []
var supply_caption: Label3D
var nameplate: Label3D

func setup(item: EquipmentState) -> void:
	state = item
	name = "Equipment_" + item.id
	_rebuild()
	sync_state()

func _rebuild() -> void:
	terminals.clear()
	heat_surfaces.clear()
	hazard_label = null
	switch_pivot = null
	lamp_light = null
	lamp_surface = null
	lamp_glow = null
	bell_arm = null
	power_knob = null
	power_label = null
	meter_unit_label = null
	meter_pivot = null
	slider = null
	filament = null
	nameplate = null
	supply_caption = null
	cell_captions.clear()
	rotor = null
	fan = null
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
	if item.definition.kind in [&"switch", &"spdt"]:
		switch_pivot = model.find_child("*__KnifePivot", true, false) as Node3D
		if switch_pivot != null:
			switch_open_rotation = switch_pivot.rotation
	if item.definition.kind in [&"ammeter", &"voltmeter", &"galvanometer"]:
		meter_pivot = model.find_child("*__NeedlePivot", true, false) as Node3D
		_build_meter_unit()
	if item.definition.kind == &"rheostat":
		slider = model.find_child("*__Slider", true, false) as Node3D
		if slider != null:
			slider_origin = slider.position
	if item.definition.kind == &"bulb":
		filament = model.find_child("*__Tungsten_Filament", true, false) as Node3D
		lamp_surface = LabGeometry.material(Color("40271a"))
		lamp_surface.emission_enabled = true
		lamp_surface.emission = Color("ffbf54")
		if filament is MeshInstance3D:
			(filament as MeshInstance3D).material_override = lamp_surface
		lamp_light = OmniLight3D.new()
		lamp_light.position = Vector3(0, 0.043, 0)
		lamp_light.light_color = Color("ffd28a")
		lamp_light.omni_range = 0.12
		add_child(lamp_light)
		set_brightness(brightness)
	if item.definition.kind == &"led":
		filament = model.find_child("*__LED_Emitter", true, false) as Node3D
		lamp_surface = LabGeometry.material(Color("24543b"))
		lamp_surface.emission_enabled = true
		lamp_surface.emission = Color("52ff8a")
		if filament is MeshInstance3D:
			(filament as MeshInstance3D).material_override = lamp_surface
		lamp_light = OmniLight3D.new()
		lamp_light.position = Vector3(0, 0.022, 0)
		lamp_light.light_color = Color("6bffa4")
		lamp_light.omni_range = 0.035
		add_child(lamp_light)
		set_brightness(0.0)
	if item.definition.kind == &"bell":
		bell_arm = model.find_child("*__ArmaturePivot", true, false) as Node3D
		if bell_audio == null:
			bell_audio = AudioStreamPlayer.new()
			bell_audio.stream = load("res://assets/audio/bell_strike.wav")
			bell_audio.volume_db = -18.0
			bell_audio.max_polyphony = 4
			add_child(bell_audio)
	if item.definition.kind == &"student_source":
		power_knob = model.find_child("*__VoltageKnob", true, false) as Node3D
		power_label = Label3D.new()
		power_label.font = MeterDial.FONT
		power_label.font_size = 56
		power_label.pixel_size = 0.000065
		power_label.position = Vector3(-0.040, 0.078, 0.057)
		power_label.outline_size = 0
		add_child(power_label)
	if item.definition.kind == &"motor":
		rotor = model.find_child("*__Rotor", true, false) as Node3D
		fan = model.find_child("*__FanPivot", true, false) as Node3D
	if item.definition.kind == &"supply":
		for node: Node in model.find_children("*__Cell_*__battery_label", "MeshInstance3D", true, false):
			var mesh: MeshInstance3D = node as MeshInstance3D
			var source: StandardMaterial3D = mesh.get_active_material(0) as StandardMaterial3D
			if source != null:
				var warm_surface: StandardMaterial3D = source.duplicate() as StandardMaterial3D
				mesh.material_override = warm_surface
				heat_surfaces.append(warm_surface)
	_prepare_materials(model)
	if item.definition.kind in [&"resistor", &"rheostat"]:
		_build_nameplate()

func _build_meter_unit() -> void:
	var face: MeshInstance3D = model.find_child("*__" + str(state.definition.kind) + "_dial", true, false) as MeshInstance3D
	if face == null:
		return
	var surface: StandardMaterial3D = face.get_active_material(0).duplicate() as StandardMaterial3D
	surface.albedo_texture = MeterDial.texture(state.definition.kind)
	face.material_override = surface
	meter_unit_label = Label3D.new()
	meter_unit_label.name = "MeterUnit"
	meter_unit_label.font = MeterDial.FONT
	meter_unit_label.font_size = 96
	meter_unit_label.pixel_size = 0.00009
	meter_unit_label.modulate = Color("161b1b")
	meter_unit_label.outline_size = 0
	meter_unit_label.position = Vector3((MeterDial.UNIT_CENTRE.x / 2048 - 0.5) * float(MeterScale.spec.width), (0.5 - MeterDial.UNIT_CENTRE.y / 2048) * float(MeterScale.spec.height), 0.00008)
	face.add_child(meter_unit_label)
	meter_unit_label.text = meter_code if not meter_code.is_empty() else MeterDial.prefix(state.definition.kind)

func set_meter_code(value: String) -> void:
	meter_code = value
	if meter_unit_label != null:
		meter_unit_label.text = value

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
		terminal.position = Vector3(0, 0.004, 0)
		terminal.setup(state.id + "::" + key, _terminal_caption(key))
		terminals[key] = terminal

func set_switch_closed(closed: bool) -> void:
	if switch_pivot != null:
		switch_pivot.rotation = Vector3.ZERO if closed else switch_open_rotation

func set_throw(value: int) -> void:
	if switch_pivot != null:
		switch_pivot.rotation = switch_open_rotation if value == 0 else Vector3(0, 0, PI if value == 1 else 0.0)

func advance_motor(delta: float) -> void:
	if fan != null and rotor != null and is_finite(motor_speed) and is_finite(delta) and delta > 0.0:
		var angle: float = fmod(motor_speed * minf(delta, 0.1), TAU)
		fan.rotate_x(angle)
		rotor.rotate_x(angle)

func set_brightness(value: float) -> void:
	brightness = clampf(value, 0.0, 1.0)
	if lamp_surface == null:
		return
	lamp_surface.albedo_color = (Color("82ffad") if brightness > 0.0 else Color("24543b")) if state.definition.kind == &"led" else (Color("ffcf7e") if brightness > 0.0 else Color("40271a"))
	lamp_surface.emission_energy_multiplier = brightness * 5.0
	lamp_light.light_energy = brightness * (0.04 if state.definition.kind == &"led" else 0.4)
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
	if state.definition.kind in [&"ammeter", &"voltmeter", &"galvanometer"]:
		if state.definition.kind == &"galvanometer":
			return {"n": "负极 −", "low": "G₀ · 100 Ω", "high": "G₁ · 2.5 kΩ"}[key]
		var unit: String = "A" if state.definition.kind == &"ammeter" else "V"
		if key == "n":
			return "负极 −"
		if key == "low":
			return ("0.6" if unit == "A" else "3") + " " + unit
		return ("3" if unit == "A" else "15") + " " + unit
	return {"coil_a": "线圈 A", "coil_b": "线圈 B", "contact_a": "触点 C", "contact_b": "触点 D", "common": "公共端 C", "one": "接点 1", "two": "接点 2", "p": "正极 +", "n": "负极 −", "a": "A", "b": "B", "left": "A · 电阻丝左端", "right": "B · 电阻丝右端", "rail_left": "C · 滑杆左端", "rail_right": "D · 滑杆右端"}.get(key, key)

func set_meter(reading: Variant, full_scale: float) -> void:
	if meter_pivot == null or failed:
		return
	var previous_target: float = meter_target
	# A mechanical pointer remains present at rest; unknown numeric readings stay null.
	meter_pivot.visible = true
	if reading != null and full_scale > 0.0:
		meter_target = MeterScale.rotation_for(float(reading), full_scale, state.definition.kind == &"galvanometer")
	else:
		meter_target = MeterScale.rotation_for(0.0, 1.0)
	if meter_target != previous_target:
		meter_elapsed = 0.0

func _prepare_materials(root: Node3D) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		for index: int in range(mesh.mesh.get_surface_count()):
			var source: Material = mesh.get_active_material(index)
			if source is StandardMaterial3D:
				(source as StandardMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

func _build_nameplate() -> void:
	var rheostat: bool = state.definition.kind == &"rheostat"
	# Mesh names describe geometry, not its material/texture name.
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		if node.name.ends_with("__ResistanceLabel") or node.name.ends_with("__resistor_label") or node.name.ends_with("__rheostat_label"):
			(node as Node3D).visible = false
	var mount: Node3D = slider if rheostat else self
	var plate: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.019, 0.013) if rheostat else Vector2(0.055, 0.008)
	plate.mesh = quad
	plate.material_override = LabGeometry.material(Color("efeee3"))
	mount.add_child(plate)
	plate.position = Vector3(0, 0.0069, 0) if rheostat else Vector3(0, 0.015, 0.0181)
	plate.rotation.x = -PI / 2.0 if rheostat else 0.0
	nameplate = Label3D.new()
	nameplate.name = "LiveNameplate"
	nameplate.font = load("res://assets/fonts/NotoSansSC.ttf")
	nameplate.font_size = 48
	nameplate.pixel_size = 0.000045 if rheostat else 0.00010
	nameplate.modulate = Color("202525")
	nameplate.outline_size = 0
	plate.add_child(nameplate)
	nameplate.position.z = 0.0002
	# Keep the edited value readable from the normal elevated classroom view.
	if not rheostat:
		plate.position = Vector3(0, 0.0185, 0.012)
		plate.rotation.x = -PI / 2.0
	set_nameplate(20.0 if rheostat else 10.0)

func set_nameplate(resistance: float) -> void:
	if nameplate != null:
		var value: String = "%.3f" % resistance
		while value.ends_with("0"):
			value = value.left(-1)
		value = value.trim_suffix(".")
		nameplate.text = ("" if state.definition.kind == &"rheostat" else "定值电阻  ") + value + " Ω"

func _process(delta: float) -> void:
	advance_meter(delta)
	advance_motor(delta)

func advance_meter(delta: float) -> void:
	if failed or meter_pivot == null or not meter_pivot.visible or not is_finite(delta) or delta <= 0.0:
		return
	meter_elapsed += minf(delta, 3.0)
	if meter_elapsed >= 3.0:
		meter_pivot.rotation.z = meter_target
		meter_velocity = 0.0
		return
	# Exact underdamped step solution, stable even at low frame rates.
	var damping: float = 3.5
	var frequency: float = 13.0
	var displacement: float = meter_pivot.rotation.z - meter_target
	var sine_term: float = (meter_velocity + damping * displacement) / frequency
	var decay: float = exp(-damping * delta)
	var cosine: float = cos(frequency * delta)
	var sine: float = sin(frequency * delta)
	var next: float = decay * (displacement * cosine + sine_term * sine)
	meter_velocity = decay * ((-damping * displacement + frequency * sine_term) * cosine + (-damping * sine_term - frequency * displacement) * sine)
	meter_pivot.rotation.z = clampf(meter_target + next, MeterScale.rotation_for(1.055, 1.0, state.definition.kind == &"galvanometer"), MeterScale.rotation_for(-1.055 if state.definition.kind == &"galvanometer" else -1.0 / 3.0, 1.0, state.definition.kind == &"galvanometer"))
	if absf(next) < 0.00001 and absf(meter_velocity) < 0.0001:
		meter_pivot.rotation.z = meter_target
		meter_velocity = 0.0

func set_slider(value: float) -> void:
	if slider != null:
		slider.position = slider_origin + Vector3((clampf(value, 0.0, 1.0) - 0.5) * 0.09, 0, 0)

func set_burned(value: bool) -> void:
	if value and not burned and effects_enabled:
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

func set_fault(value: bool) -> void:
	if value == failed:
		return
	failed = value
	if failed:
		if effects_enabled:
			fault_effect = LampBurnEffect.new()
			fault_effect.kind = "battery" if state.definition.kind == &"supply" else "led" if state.definition.kind == &"led" else "meter"
			add_child(fault_effect)
		meter_velocity = 0.0
		meter_elapsed = 3.0
		if meter_pivot != null:
			# Freeze visibly against the stop reached by the last true overload reading.
			meter_pivot.rotation.z = meter_target
	else:
		if is_instance_valid(fault_effect):
			fault_effect.queue_free()
		fault_effect = null
		meter_elapsed = 0.0
	set_hazard(1.0 if failed else 0.0)

func set_hazard(level: float) -> void:
	if hazard_label == null:
		hazard_label = Label3D.new()
		hazard_label.font = load("res://assets/fonts/NotoSansSC.ttf")
		hazard_label.font_size = 48
		hazard_label.pixel_size = 0.00022
		hazard_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hazard_label.no_depth_test = true
		add_child(hazard_label)
		hazard_label.position.y = state.definition.height + 0.02
	for surface: StandardMaterial3D in heat_surfaces:
		surface.albedo_color = Color.WHITE.lerp(Color("f07549"), level * 0.7)
		surface.emission_enabled = level > 0.0
		surface.emission = Color("ff632c")
		surface.emission_energy_multiplier = level * 0.25
	hazard_label.visible = level > 0.0 or failed
	hazard_label.modulate = Color("ff6152") if failed else Color("ffc46a")
	hazard_label.text = "已损坏 · 请更换" if failed else ("温升风险 %d%% · 教学示意" if state.definition.kind == &"supply" else "过载风险 %d%%") % roundi(level * 100.0)

func has_animation() -> bool:
	return bell_moving or (meter_pivot != null and not failed and meter_elapsed < 3.0) or absf(motor_speed) > 0.0001 or (is_instance_valid(burn_effect) and not burn_effect.is_queued_for_deletion()) or (is_instance_valid(fault_effect) and not fault_effect.is_queued_for_deletion())

func set_supply_voltage(voltage: float) -> void:
	if state.definition.kind != &"supply":
		return
	var nominal: float = 1.5 * int(str(state.definition.variant))
	var custom: bool = absf(voltage - nominal) > 0.00001
	for node: Node in model.find_children("*__Cell_*__WarmWhite_Dial", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visible = not custom
	if supply_caption == null:
		supply_caption = Label3D.new()
		supply_caption.font = load("res://assets/fonts/NotoSansSC.ttf")
		supply_caption.font_size = 48
		supply_caption.pixel_size = 0.00006
		supply_caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		supply_caption.position = Vector3(0, 0.056, 0)
		add_child(supply_caption)
	if cell_captions.is_empty():
		for cell: Node in model.find_children("*__Cell_?", "Node3D", true, false):
			var caption: Label3D = Label3D.new()
			caption.font = supply_caption.font
			caption.font_size = 48
			caption.pixel_size = 0.00005
			caption.position = Vector3(0, 0.045, 0)
			caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			cell.add_child(caption)
			cell_captions.append(caption)
	for caption: Label3D in cell_captions:
		caption.visible = custom
		caption.text = "−  %.2f V  +" % (voltage / maxi(1, cell_captions.size()))
	supply_caption.visible = custom
	supply_caption.text = "%.2f V · 自定义教学电源" % voltage

func set_bell(mechanism: BellMechanism) -> void:
	if bell_arm != null:
		bell_arm.rotation.z = bell_arm_angle(mechanism.displacement)
		bell_moving = absf(mechanism.velocity) > 0.01
	if mechanism.strikes > bell_strikes and bell_audio != null and not bell_muted:
		bell_audio.play()
	bell_strikes = mechanism.strikes

func set_student_source(voltage: float, ac: bool, enabled: bool) -> void:
	if power_label != null:
		power_label.text = ("AC ~ " if ac else "DC ⎓ ") + ("%.1f V" % voltage if enabled else "关闭")
	if power_knob != null:
		power_knob.rotation.z = lerpf(-2.3, 2.3, voltage / (220.0 if ac else 24.0))

static func bell_arm_angle(displacement: float) -> float:
	# Mechanical stop: hammer centre remains x >= 35.5 mm; gong radius is 32 mm.
	# The 3 mm hammer and 1 mm elbow/stem therefore never enter the gong mesh.
	return -0.117 * clampf(displacement / 0.72, 0.0, 1.0)

func _exit_tree() -> void:
	# Release all overlapping gong voices before removing the player and its stream.
	if is_instance_valid(bell_audio):
		bell_audio.stop()
		bell_audio.stream = null
