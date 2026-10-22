class_name BellInspection
extends PanelContainer
## Isolated 6 V demonstration. Slow motion scales this private circuit, never the experiment.
signal closed
var electrical: ElectricitySession = ElectricitySession.new()
var view: EquipmentView
var rig: OrbitCamera
var running: bool = true
var speed: float = 1.0
var explanation: Label
var viewport: SubViewport
var last_pointer: Vector2
var orbiting: bool = false
var rendered_camera: Transform3D

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var title: Label = Label.new()
	title.text = "电铃检视 · 独立6 V原理演示（不改变实验接线）"
	column.add_child(title)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	var pause: Button = Button.new()
	pause.text = "暂停 / 播放"
	pause.custom_minimum_size.y = 44
	pause.pressed.connect(func() -> void: running = not running)
	row.add_child(pause)
	var speeds: ButtonGroup = ButtonGroup.new()
	for index: int in range(3):
		var rate: Button = Button.new()
		rate.text = ["正常 ×1", "慢放 ×0.2", "慢放 ×0.1"][index]
		rate.custom_minimum_size.y = 44
		rate.toggle_mode = true
		rate.button_group = speeds
		rate.button_pressed = index == 0
		rate.pressed.connect(func() -> void: speed = [1.0, 0.2, 0.1][index])
		row.add_child(rate)
	var exit: Button = Button.new()
	exit.text = "返回实验台 [Esc]"
	exit.custom_minimum_size.y = 44
	exit.pressed.connect(func() -> void: closed.emit())
	row.add_child(exit)
	var hint: Label = Label.new()
	hint.text = "线圈 A/B · 触点 C/D；演示接法：电源+→A，B→C，D→电源−。右键/单指转动，滚轮缩放。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	var host: SubViewportContainer = SubViewportContainer.new()
	host.stretch = true
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.custom_minimum_size = Vector2(600, 300)
	column.add_child(host)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	host.add_child(viewport)
	host.gui_input.connect(_input_view)
	var scene: Node3D = Node3D.new()
	viewport.add_child(scene)
	rig = OrbitCamera.new()
	scene.add_child(rig)
	rig.target = Vector3(0, 0.11, 0)
	rig.distance = 0.36
	rig.azimuth = 0.15
	rig.elevation = 0.25
	rig.update_pose()
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-30, -20, 0)
	scene.add_child(light)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("1c303b")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.65
	scene.add_child(environment)
	view = EquipmentView.new()
	scene.add_child(view)
	view.setup(EquipmentState.new(EquipmentCatalog.resolve("bell", ""), "bell"))
	# Labels stay attached to actual mechanical parts; nothing is removed from the model.
	for entry: Array in [["双线圈电磁铁", Vector3(-0.10, 0.11, 0.025)], ["衔铁与弹簧片", Vector3(0.10, 0.125, 0.025)], ["断续触点", Vector3(0.10, 0.16, 0.025)], ["锤头 → 铃碗", Vector3(0.10, 0.064, 0.025)]]:
		var label: Label3D = Label3D.new()
		label.text = entry[0]
		label.position = entry[1]
		label.font = MeterDial.FONT
		label.font_size = 40
		label.pixel_size = 0.00018
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		scene.add_child(label)
	explanation = Label.new()
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(explanation)
	electrical.circuit.add_component(CircuitComponent.new("source", "source", {"voltage": 6.0}))
	electrical.circuit.add_component(CircuitComponent.new("bell", "bell", {"resistance": 30.0, "contact_closed": true}))
	electrical.connect_terminals("source::p", "bell::coil_a")
	electrical.connect_terminals("bell::coil_b", "bell::contact_a")
	electrical.connect_terminals("bell::contact_b", "source::n")
	electrical.bell_updated.connect(func(_id: String, mechanism: BellMechanism) -> void: view.set_bell(mechanism))
	electrical.flush()

func _process(delta: float) -> void:
	if not visible:
		return
	if running or rendered_camera != rig.camera.global_transform:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	rendered_camera = rig.camera.global_transform
	if running:
		electrical.advance(minf(delta, 0.1) * speed)
	if electrical.bells.has("bell"):
		var bell: BellMechanism = electrical.bells.bell
		explanation.text = ("速度 ×%.1f · " % speed) + ("播放中 · " if running else "已暂停 · ") + ("触点闭合 → 线圈通电，吸引衔铁" if bell.closed else "触点断开 → 线圈断电，弹簧使衔铁复位") + " → 触点再次闭合，循环敲铃。\n教学近似：电磁吸力按电流平方驱动，未模拟线圈电感和触点火花。"

func _input_view(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			orbiting = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			rig.zoom(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	elif event is InputEventMouseMotion and orbiting:
		rig.orbit(event.relative)
	elif event is InputEventScreenTouch:
		orbiting = event.pressed
		last_pointer = event.position
	elif event is InputEventScreenDrag and orbiting:
		rig.orbit(event.position - last_pointer)
		last_pointer = event.position

func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
