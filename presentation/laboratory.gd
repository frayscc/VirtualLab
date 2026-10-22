extends Control
## Composition root. UI mutates the domain through LabSession, never the 3D views.
var session: LabSession = LabSession.new()
var electricity: ElectricitySession = ElectricitySession.new()
var return_toolbar: Button
var electrical_controls: VBoxContainer
var measurement: Label
var parameter_label: Label
var parameter_input: SpinBox
var switch_button: Button
var wire_delete: Button
var reading_id: String = ""
var saved_camera: Dictionary = {}
var read_button: Button
var return_reading: Button
var show_readings: CheckButton
var motor_stall: CheckButton
var meter_readouts: MeterReadoutLayer
var show_meter_dial: CheckButton
var meter_measurement: Label
var slider_controls: VBoxContainer
var slider_resistances: Label
var ideal_controls: VBoxContainer
var ideal_check: CheckButton
var impedance_label: Label
var impedance_input: SpinBox
var slider_input: HSlider
var replace_button: Button
var thermal_check: CheckButton
var thermal_state: Label
var fault_state: Label
var parameter_key: String = ""
var world: LabWorld
var viewport_container: SubViewportContainer
var subviewport: SubViewport
var properties: Label
var counter: Label
var status: Label
var rotate_left: Button
var rotate_right: Button
var delete_button: Button
var reset_dialog: ConfirmationDialog
var cell_count: OptionButton
var cell_controls: VBoxContainer
var library_panel: Control
var inspector_panel: Control
var focus_button: Button
var focused_workspace: bool = false
var text_size_choice: OptionButton
var render_size: Label
var rendered_revision: int = -1
var rendered_camera: Transform3D
var rendered_size: Vector2i
var render_requests: int = 0
var quiet_seconds: float = 0.0
var previous_max_fps: int = 0
var classroom: ClassroomTools
var fault_focus: Button
var fault_id: String = ""
var source_controls: VBoxContainer
var source_mode: OptionButton
var source_enabled: CheckButton
var voltage_knob: HSlider
var bell_inspect_button: Button
var bell_inspection: BellInspection
var quality_choice: OptionButton

func _ready() -> void:
	previous_max_fps = Engine.max_fps
	theme = load("res://assets/classroom_theme.tres")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build_ui()
	electricity.bind_session(session)
	world.bind_electricity(electricity)
	electricity.result_changed.connect(_on_result)
	electricity.component_changed.connect(_on_component_changed)
	electricity.hazard_changed.connect(_on_hazard_changed)
	world.interaction_finished.connect(_on_interaction_finished)
	world.connection_hint.connect(_on_connection_hint)
	world.wire_selection_changed.connect(_on_wire_selection)
	world.equipment_activated.connect(electricity.toggle_switch)
	world.reading_exit_requested.connect(_exit_reading)
	session.selection_changed.connect(_refresh_properties)
	session.equipment_changed.connect(_on_equipment_changed)
	session.equipment_added.connect(_on_equipment_added)
	session.equipment_removed.connect(_on_equipment_removed)
	_refresh_properties("")
	classroom = ClassroomTools.new()
	add_child(classroom)
	classroom.setup(self)

func build_ui() -> void:
	var background: ColorRect = ColorRect.new()
	background.color = Color("101f2a")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin: MarginContainer = MarginContainer.new()
	margin.name = "LayoutMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Layout"
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.name = "Toolbar"
	toolbar.custom_minimum_size.y = 36
	column.add_child(toolbar)
	var title: Label = label("VirtualLab · 电学", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(title)
	focus_button = button(toolbar, "收起面板", _toggle_focus, "FocusWorkspace")
	focus_button.size_flags_horizontal = Control.SIZE_FILL
	button(toolbar, "全屏", _toggle_fullscreen, "Fullscreen").size_flags_horizontal = Control.SIZE_FILL
	button(toolbar, "取消接线", _cancel_connection, "CancelConnection").size_flags_horizontal = Control.SIZE_FILL
	return_toolbar = button(toolbar, "返回实验台", _exit_reading, "ReturnFromReading")
	return_toolbar.size_flags_horizontal = Control.SIZE_FILL
	return_toolbar.visible = false
	button(toolbar, "恢复视角", _reset_camera, "ResetCamera").size_flags_horizontal = Control.SIZE_FILL
	button(toolbar, "清空实验台", _request_reset, "ResetTable").size_flags_horizontal = Control.SIZE_FILL
	var workspace: HBoxContainer = HBoxContainer.new()
	workspace.name = "WorkspaceRow"
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 6)
	column.add_child(workspace)
	var library: VBoxContainer = panel(workspace, 224)
	library_panel = workspace.get_child(workspace.get_child_count() - 1)
	library.add_child(label("器材库", 22))
	library.add_child(label("点击添加 · 拖动摆放", 16))
	library.add_child(label("电源与通断", 18))
	var definitions: Dictionary = {}
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		definitions[definition.kind] = definition
	for kind: StringName in [&"supply", &"student_source", &"switch", &"spdt"]:
		_library_button(library, definitions[kind])
	library.add_child(label("负载与调节", 18))
	for kind: StringName in [&"bulb", &"led", &"motor", &"bell", &"rheostat"]:
		_library_button(library, definitions[kind])
	library.add_child(label("定值电阻 / Ω", 18))
	var presets: GridContainer = GridContainer.new()
	presets.name = "ResistancePresets"
	presets.columns = 3
	library.add_child(presets)
	for resistance: int in [5, 10, 15, 20, 25, 30]:
		var definition: EquipmentDefinition = EquipmentCatalog.resistor_definition(resistance)
		var preset: Button = button(presets, str(resistance), _add_equipment.bind(definition), "Add_resistor" if resistance == 10 else "Add_resistor_" + str(resistance))
		preset.add_theme_font_size_override("font_size", 20)
		preset.tooltip_text = "添加 %d Ω 定值电阻" % resistance
	library.add_child(label("测量仪表", 18))
	for kind: StringName in [&"ammeter", &"voltmeter", &"galvanometer"]:
		_library_button(library, definitions[kind])
	library.add_child(label("导线颜色", 18))
	var wire_choice: OptionButton = OptionButton.new()
	wire_choice.name = "WireColor"
	wire_choice.custom_minimum_size.y = 44
	wire_choice.focus_mode = Control.FOCUS_NONE
	for caption_text: String in ["红色", "黑色", "蓝色"]:
		wire_choice.add_item(caption_text)
	wire_choice.item_selected.connect(_change_wire_color)
	library.add_child(wire_choice)
	var centre: VBoxContainer = VBoxContainer.new()
	centre.name = "ViewColumn"
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace.add_child(centre)
	var viewport_header: HBoxContainer = HBoxContainer.new()
	centre.add_child(viewport_header)
	var caption: Label = label("实验台  1.4 × 1.2 m", 14)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_header.add_child(caption)
	render_size = label("", 13)
	viewport_header.add_child(render_size)
	render_size.visible = false
	counter = label("0 / 40 件", 14)
	viewport_header.add_child(counter)
	viewport_container = SubViewportContainer.new()
	viewport_container.name = "Workspace"
	viewport_container.stretch = true
	viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_container.custom_minimum_size = Vector2(340, 300)
	var view_row: HBoxContainer = HBoxContainer.new()
	view_row.name = "ExperimentAndReadouts"
	view_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(view_row)
	view_row.add_child(viewport_container)
	var guide: Label = label("键鼠：右键转视角 · 滚轮缩放 · 中键平移 · R 旋转 · Esc 取消\n触屏：单指拖器材 · 空白处单指转视角 · 双指平移/缩放\n接线：点两柱新增 · 先选导线，再点/拖端点改接\n操作：拖闸刀开合 · 拖滑片调阻 · 选器材后左右旋转", 15)
	guide.name = "OperationGuide"
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	viewport_container.add_child(guide)
	guide.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	guide.offset_left = 10
	guide.offset_right = -10
	guide.offset_top = -100
	guide.offset_bottom = -4
	guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.add_theme_color_override("font_outline_color", Color("101f2a"))
	guide.add_theme_constant_override("outline_size", 4)
	subviewport = SubViewport.new()
	subviewport.name = "LabViewport"
	subviewport.size = Vector2i(700, 600)
	subviewport.own_world_3d = true
	subviewport.msaa_3d = Viewport.MSAA_4X
	subviewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport_container.add_child(subviewport)
	subviewport.size_changed.connect(_update_render_size)
	world = LabWorld.new()
	world.name = "World"
	subviewport.add_child(world)
	world.bind_session(session)
	meter_readouts = MeterReadoutLayer.new()
	meter_readouts.name = "MeterReadouts"
	meter_readouts.world = world
	view_row.add_child(meter_readouts)
	get_window().focus_exited.connect(world.cancel_interaction)
	var inspector: VBoxContainer = panel(workspace, 260)
	inspector_panel = workspace.get_child(workspace.get_child_count() - 1)
	inspector.add_child(label("器材属性", 20))
	properties = label("", 16)
	properties.custom_minimum_size = Vector2(230, 60)
	properties.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector.add_child(properties)
	cell_controls = VBoxContainer.new()
	inspector.add_child(cell_controls)
	cell_controls.add_child(label("串联电池节数", 14))
	cell_count = _cell_selector(cell_controls, "CellCount")
	cell_count.item_selected.connect(_change_cell_count)
	electrical_controls = VBoxContainer.new()
	electrical_controls.name = "ElectricalControls"
	inspector.add_child(electrical_controls)
	measurement = label("", 14)
	measurement.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	electrical_controls.add_child(measurement)
	parameter_label = label("", 14)
	electrical_controls.add_child(parameter_label)
	parameter_input = SpinBox.new()
	parameter_input.name = "ElectricalParameter"
	parameter_input.step = 0.1
	parameter_input.max_value = 10000.0
	parameter_input.value_changed.connect(_change_parameter)
	electrical_controls.add_child(parameter_input)
	switch_button = button(electrical_controls, "闭合开关", _toggle_selected_switch, "ToggleSwitch")
	replace_button = button(electrical_controls, "一键更换", _replace_lamp, "ReplaceLamp")
	fault_state = label("", 16)
	fault_state.name = "FaultState"
	fault_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fault_state.add_theme_color_override("font_color", Color("ffb967"))
	electrical_controls.add_child(fault_state)
	slider_controls = VBoxContainer.new()
	slider_controls.name = "SliderControls"
	electrical_controls.add_child(slider_controls)
	slider_controls.add_child(label("滑片位置 · 左端 0 / 右端 1", 13))
	slider_input = HSlider.new()
	slider_input.name = "RheostatPosition"
	slider_input.min_value = 0.0
	slider_input.max_value = 1.0
	slider_input.step = 0.01
	slider_input.custom_minimum_size.y = 48
	slider_input.value_changed.connect(_change_slider)
	slider_controls.add_child(slider_input)
	slider_resistances = label("", 13)
	slider_controls.add_child(slider_resistances)
	var endpoint_row: HBoxContainer = HBoxContainer.new()
	slider_controls.add_child(endpoint_row)
	button(endpoint_row, "到左端 0", _change_slider.bind(0.0), "SliderLeft")
	button(endpoint_row, "到右端 1", _change_slider.bind(1.0), "SliderRight")
	ideal_controls = VBoxContainer.new()
	electrical_controls.add_child(ideal_controls)
	ideal_check = CheckButton.new()
	ideal_check.name = "IdealModel"
	ideal_check.focus_mode = Control.FOCUS_NONE
	ideal_check.toggled.connect(_change_ideal)
	ideal_controls.add_child(ideal_check)
	impedance_label = label("", 13)
	ideal_controls.add_child(impedance_label)
	impedance_input = SpinBox.new()
	impedance_input.name = "ModelResistance"
	impedance_input.min_value = 0.001
	impedance_input.max_value = 1e9
	impedance_input.step = 0.001
	impedance_input.value_changed.connect(_change_impedance)
	ideal_controls.add_child(impedance_input)
	source_controls = VBoxContainer.new()
	electrical_controls.add_child(source_controls)
	source_mode = OptionButton.new()
	source_mode.name = "StudentSourceMode"
	source_mode.add_item("直流 DC · 0–24 V")
	source_mode.add_item("交流 AC · 50 Hz · 0–220 V")
	source_mode.item_selected.connect(_change_source_mode)
	source_controls.add_child(source_mode)
	source_enabled = CheckButton.new()
	source_enabled.text = "电源输出"
	source_enabled.toggled.connect(func(value: bool) -> void: electricity.set_parameter(session.selected_id, "enabled", value))
	source_controls.add_child(source_enabled)
	source_controls.add_child(label("电压旋钮 · 拖动调节", 16))
	voltage_knob = HSlider.new()
	voltage_knob.custom_minimum_size.y = 44
	voltage_knob.step = 0.5
	voltage_knob.value_changed.connect(func(value: float) -> void: electricity.set_parameter(session.selected_id, "voltage", value))
	source_controls.add_child(voltage_knob)
	bell_inspect_button = button(electrical_controls, "检视电铃 · 原理 / 慢动作", _inspect_bell, "InspectBell")
	show_readings = CheckButton.new()
	show_readings.name = "ShowReferenceReadings"
	show_readings.text = "显示参考读数"
	show_readings.custom_minimum_size.y = 44
	show_readings.focus_mode = Control.FOCUS_NONE
	show_readings.toggled.connect(_change_reading_visibility)
	electrical_controls.add_child(show_readings)
	motor_stall = CheckButton.new()
	motor_stall.name = "MotorStalled"
	motor_stall.text = "堵转（固定转轴）"
	motor_stall.custom_minimum_size.y = 44
	motor_stall.toggled.connect(_change_motor_stall)
	electrical_controls.add_child(motor_stall)
	meter_measurement = label("", 18)
	meter_measurement.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	electrical_controls.add_child(meter_measurement)
	show_meter_dial = CheckButton.new()
	show_meter_dial.name = "ShowFloatingDial"
	show_meter_dial.text = "显示右侧放大表盘"
	show_meter_dial.custom_minimum_size.y = 44
	show_meter_dial.focus_mode = Control.FOCUS_NONE
	show_meter_dial.tooltip_text = "在属性菜单左侧显示2:1读数视图，与实物指针同步；不直接给出数值。"
	show_meter_dial.toggled.connect(_change_meter_dial)
	electrical_controls.add_child(show_meter_dial)
	read_button = button(electrical_controls, "表盘读数特写", _enter_reading, "ReadMeter")
	thermal_check = CheckButton.new()
	thermal_check.name = "TemperatureDependent"
	thermal_check.text = "电阻随温度变化"
	thermal_check.custom_minimum_size.y = 44
	thermal_check.focus_mode = Control.FOCUS_NONE
	thermal_check.toggled.connect(_change_thermal)
	electrical_controls.add_child(thermal_check)
	thermal_state = label("", 13)
	electrical_controls.add_child(thermal_state)
	return_reading = button(electrical_controls, "返回实验台 [Esc]", _exit_reading, "ReturnReading")
	return_reading.visible = false
	wire_delete = button(inspector, "删除选中导线", _delete_wire, "DeleteWire")
	wire_delete.visible = false
	var rotate_row: HBoxContainer = HBoxContainer.new()
	inspector.add_child(rotate_row)
	rotate_left = button(rotate_row, "↶ 左旋", _rotate.bind(-PI / 4.0), "RotateLeft")
	rotate_right = button(rotate_row, "↷ 右旋", _rotate.bind(PI / 4.0), "RotateRight")
	button(inspector, "近看器材", _inspect_selected, "InspectEquipment")
	delete_button = button(inspector, "删除器材", _delete_selected, "DeleteEquipment")
	var footer: HBoxContainer = HBoxContainer.new()
	column.add_child(footer)
	status = label("右键转视角 · 滚轮缩放 · 双指平移/缩放", 16)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(status)
	fault_focus = button(footer, "定位提示", _focus_fault, "FocusFault")
	fault_focus.size_flags_horizontal = Control.SIZE_FILL
	fault_focus.visible = false
	quality_choice = OptionButton.new()
	quality_choice.name = "RenderQuality"
	for caption_text: String in ["省电", "均衡", "精细"]:
		quality_choice.add_item(caption_text)
	quality_choice.select(1)
	quality_choice.tooltip_text = "保留原生清晰度；省电：2×抗锯齿/无阴影，均衡：4×，精细：8×。静止时自动停止三维重绘。"
	quality_choice.item_selected.connect(_change_quality)
	footer.add_child(quality_choice)
	text_size_choice = OptionButton.new()
	text_size_choice.name = "TextSizeChoice"
	text_size_choice.add_item("标准字号")
	text_size_choice.add_item("大字号")
	text_size_choice.custom_minimum_size.y = 36
	text_size_choice.item_selected.connect(_change_text_size)
	footer.add_child(text_size_choice)
	var author: Label = label("fray@SMS", 16)
	author.name = "AuthorCredit"
	footer.add_child(author)
	reset_dialog = ConfirmationDialog.new()
	reset_dialog.theme = theme
	reset_dialog.title = "清空实验台"
	reset_dialog.dialog_text = "清空当前实验台？请先保存需要保留的实验；清空后可撤销。"
	reset_dialog.ok_button_text = "清空"
	reset_dialog.cancel_button_text = "取消"
	reset_dialog.confirmed.connect(session.reset)
	add_child(reset_dialog)

func label(text: String, font_size: int) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	return result

func _change_text_size(index: int) -> void:
	var multiplier: float = 1.25 if index == 1 else 1.0
	for child: Node in find_children("*", "Control", true, false):
		var control: Control = child as Control
		if not control.has_meta("base_font_size"):
			control.set_meta("base_font_size", control.get_theme_font_size("font_size"))
		control.add_theme_font_size_override("font_size", roundi(float(control.get_meta("base_font_size")) * multiplier))
	library_panel.custom_minimum_size.x = 224.0 * multiplier
	inspector_panel.custom_minimum_size.x = 260.0 * multiplier

func _library_button(parent: Node, definition: EquipmentDefinition) -> void:
	var item: Button = button(parent, "+  " + definition.display_name, _add_equipment.bind(definition), "Add_" + str(definition.kind))
	item.add_theme_font_size_override("font_size", 20)
	item.alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.custom_minimum_size.y = 50
	item.tooltip_text = "添加" + definition.display_name

func button(parent: Node, text: String, callback: Callable, node_name: String) -> Button:
	var result: Button = Button.new()
	result.name = node_name
	result.text = text
	result.custom_minimum_size.y = 44
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Keep 3D keyboard shortcuts usable after clicking toolbar/library controls.
	result.focus_mode = Control.FOCUS_NONE
	result.pressed.connect(callback)
	parent.add_child(result)
	return result

func panel(parent: Node, width: float) -> VBoxContainer:
	var background: PanelContainer = PanelContainer.new()
	background.custom_minimum_size.x = width
	parent.add_child(background)
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	background.add_child(margin)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	var contents: VBoxContainer = VBoxContainer.new()
	contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contents.add_theme_constant_override("separation", 6)
	scroll.add_child(contents)
	return contents

func _add_equipment(definition: EquipmentDefinition) -> void:
	_exit_reading()
	var chosen: EquipmentDefinition = definition
	if definition.kind == &"supply":
		chosen = EquipmentCatalog.supply_definition(2)
	if session.add_equipment(chosen) == null:
		status.text = "已达到 40 件器材上限，请删除一些器材。"

func _rotate(radians: float) -> void:
	session.rotate_equipment(session.selected_id, radians)

func _delete_selected() -> void:
	classroom.request_delete(session.selected_id)

func _reset_camera() -> void:
	_exit_reading()
	world.rig.reset_view()

func _request_reset() -> void:
	reset_dialog.popup_centered(Vector2i(380, 160))

func _on_equipment_changed(item: EquipmentState) -> void:
	if item.id == reading_id:
		_focus_meter(item.id)
	if item.id == session.selected_id:
		_refresh_properties(item.id)

func _on_equipment_added(_item: EquipmentState) -> void:
	counter.text = "%d / 40 件" % session.equipment.size()
	status.text = "器材已添加 · 左键拖动摆放，R 旋转，Delete 删除。"

func _on_equipment_removed(_id: String) -> void:
	if _id == reading_id:
		_exit_reading()
	counter.text = "%d / 40 件" % session.equipment.size()
	status.text = "器材已移除。"

func _refresh_properties(id: String) -> void:
	if not reading_id.is_empty() and id != reading_id:
		_exit_reading()
	var selected: bool = session.equipment.has(id)
	if not world.primary_active and not world.touch_gesture:
		inspector_panel.visible = not focused_workspace and (selected or not world.selected_wire.is_empty())
	rotate_left.disabled = not selected
	rotate_right.disabled = not selected
	delete_button.disabled = not selected
	cell_controls.visible = selected and session.equipment[id].definition.kind == &"supply"
	_refresh_electrical(id)
	if not selected:
		properties.text = "未选择器材\n\n点击实验台上的器材，\n查看位置并调整方向。"
		return
	var item: EquipmentState = session.equipment[id]
	if item.definition.kind == &"supply":
		cell_count.select(int(str(item.definition.variant)) - 1)
	properties.text = "%s\n尺寸 %.0f × %.0f cm" % [item.definition.display_name, item.definition.footprint.x * 100, item.definition.footprint.y * 100]

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if classroom != null and (event.ctrl_pressed or event.meta_pressed):
			match event.keycode:
				KEY_S:
					if event.shift_pressed:
						classroom.save_as()
					else:
						classroom.save()
				KEY_O: classroom.open()
				KEY_Z:
					if event.shift_pressed:
						classroom.redo()
					else:
						classroom.undo()
				KEY_Y: classroom.redo()
				_: return
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F11:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_TAB and not get_viewport().gui_get_focus_owner() is LineEdit:
			_toggle_focus()
			get_viewport().set_input_as_handled()
	if world != null and event is InputEventMouseButton:
		var button_event: InputEventMouseButton = event
		if not button_event.pressed and button_event.device != InputEvent.DEVICE_ID_EMULATION:
			_release_pointer.call_deferred(button_event.position, button_event.button_index)
	if world != null and event is InputEventScreenTouch and not event.pressed:
		_release_touch.call_deferred(event.position, event.index, event.canceled)

func _workspace_point(at: Vector2) -> Vector2:
	return (at - viewport_container.global_position) * Vector2(subviewport.size) / viewport_container.size

func _release_pointer(at: Vector2, button_index: int) -> void:
	# The root also receives releases swallowed by GUI controls. Commit only inside
	# the workspace, otherwise retain the established cancellation fallback.
	if button_index == MOUSE_BUTTON_LEFT and world.primary_active and not world.endpoint_drag.candidate.is_empty() and viewport_container.get_global_rect().has_point(at):
		world.pointer = _workspace_point(at)
		world._end_primary(true)
	elif not (button_index == MOUSE_BUTTON_LEFT and not world.primary_active and world.endpoint_drag.awaiting_target):
		world.cancel_interaction(button_index)

func _release_touch(at: Vector2, index: int, canceled: bool) -> void:
	if world.touches.has(index) and world.primary_active and not world.endpoint_drag.candidate.is_empty() and viewport_container.get_global_rect().has_point(at) and not canceled:
		var event: InputEventScreenTouch = InputEventScreenTouch.new()
		event.index = index
		event.position = _workspace_point(at)
		world._touch_button(event)
	else:
		world.cancel_touch(index)

func _update_endpoint_cursor() -> void:
	viewport_container.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not world.reading_mode and (world.endpoint_drag.active or not world.endpoint_drag.hit(world, world.pointer).is_empty()) else Control.CURSOR_ARROW

func _on_interaction_finished() -> void:
	if world.selected_wire.is_empty():
		_refresh_properties(session.selected_id)
	else:
		_on_wire_selection(world.selected_wire)

func _cancel_connection() -> void:
	world.cancel_connection()

func _update_render_size() -> void:
	render_size.text = "原生渲染 %d × %d  ·  " % [subviewport.size.x, subviewport.size.y]

func _toggle_focus() -> void:
	world.cancel_interaction()
	focused_workspace = not focused_workspace
	if classroom != null:
		classroom.document_bar.visible = not focused_workspace
	library_panel.visible = not focused_workspace
	focus_button.text = "展开面板 [Tab]" if focused_workspace else "收起面板"
	_refresh_properties(session.selected_id)

func _toggle_fullscreen() -> void:
	world.cancel_interaction()
	var window: Window = get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

func _inspect_selected() -> void:
	_exit_reading()
	if not session.equipment.has(session.selected_id):
		status.text = "请先选择一件器材。"
		return
	var item: EquipmentState = session.equipment[session.selected_id]
	world.rig.target = item.position + Vector3(0, item.definition.height * 0.5, 0)
	world.rig.distance = clampf(maxf(item.definition.height, item.definition.footprint.x) * 2.6, 0.18, 1.0)
	world.rig.azimuth = 0.18
	world.rig.elevation = 0.50
	world.rig.update_pose()

func _cell_selector(parent: Node, node_name: String) -> OptionButton:
	var choice: OptionButton = OptionButton.new()
	choice.name = node_name
	choice.custom_minimum_size.y = 44
	choice.focus_mode = Control.FOCUS_NONE
	for count: int in range(1, 5):
		choice.add_item("%d 节串联" % count, count)
	choice.select(1)
	parent.add_child(choice)
	return choice

func _change_cell_count(index: int) -> void:
	if not session.equipment.has(session.selected_id):
		return
	if session.equipment[session.selected_id].definition.kind != &"supply":
		return
	session.reconfigure_equipment(session.selected_id, EquipmentCatalog.supply_definition(index + 1))

func _process(_delta: float) -> void:
	_update_endpoint_cursor()
	world.flush_slider_change()
	electricity.flush()
	electricity.advance(_delta)
	if classroom != null:
		classroom.tick(_delta)
	var changed: bool = rendered_revision != world.render_revision or rendered_camera != world.rig.camera.global_transform or rendered_size != subviewport.size
	var active: bool = changed or world.has_animation() or (is_instance_valid(bell_inspection) and bell_inspection.running)
	quiet_seconds = 0.0 if active else quiet_seconds + _delta
	if active or quiet_seconds < 0.15:
		subviewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		render_requests += 1
	rendered_revision = world.render_revision
	rendered_camera = world.rig.camera.global_transform
	rendered_size = subviewport.size
	if DisplayServer.get_name() != "headless":
		var target_fps: int = (60 if active else 30) if get_window().has_focus() else 15
		Engine.max_fps = mini(previous_max_fps, target_fps) if previous_max_fps > 0 else target_fps

func _change_wire_color(index: int) -> void:
	world.wire_color = ["red", "black", "blue"][index]

func _on_connection_hint(text: String) -> void:
	status.text = text

func _on_wire_selection(id: String) -> void:
	if not world.primary_active and not world.touch_gesture:
		inspector_panel.visible = not focused_workspace and (not id.is_empty() or not session.selected_id.is_empty())
	wire_delete.visible = not id.is_empty()
	if id.is_empty():
		_refresh_properties(session.selected_id)
	if not id.is_empty():
		properties.text = "已选中导线\n\n%s\n↔ %s" % [world.terminal_caption(world.wires[id].from_terminal), world.terminal_caption(world.wires[id].to_terminal)]

func _delete_wire() -> void:
	electricity.remove_wire(world.selected_wire)

func _toggle_selected_switch() -> void:
	electricity.toggle_switch(session.selected_id)

func _change_meter_dial(enabled: bool) -> void:
	meter_readouts.set_enabled(session.selected_id, enabled)

func _change_parameter(value: float) -> void:
	if not parameter_key.is_empty():
		electricity.set_parameter(session.selected_id, parameter_key, value)

func _on_component_changed(id: String) -> void:
	if id == session.selected_id:
		_refresh_electrical(id)

func _refresh_electrical(id: String) -> void:
	parameter_key = ""
	electrical_controls.visible = electricity.circuit.components.has(id)
	if not electrical_controls.visible:
		return
	var component: CircuitComponent = electricity.circuit.components[id]
	var student: bool = session.equipment[id].definition.kind == &"student_source"
	source_controls.visible = student
	bell_inspect_button.visible = component.kind == "bell"
	if student:
		source_mode.select(1 if component.parameters.get("ac", false) else 0)
		source_enabled.set_pressed_no_signal(component.parameters.get("enabled", true))
		voltage_knob.max_value = 220 if component.parameters.get("ac", false) else 24
		voltage_knob.set_value_no_signal(component.value("voltage", 6))
	var is_switch: bool = component.kind in ["switch", "spdt"]
	var is_meter: bool = component.kind in ["ammeter", "voltmeter", "galvanometer"]
	show_meter_dial.visible = is_meter
	show_meter_dial.set_pressed_no_signal(meter_readouts.readouts.has(id))
	show_readings.visible = is_meter
	measurement.visible = not is_meter or show_readings.button_pressed
	motor_stall.visible = component.kind == "motor"
	motor_stall.set_pressed_no_signal(component.parameters.get("stalled", false))
	thermal_check.visible = component.kind == "lamp"
	thermal_check.set_pressed_no_signal(component.parameters.get("temperature_dependent", false))
	thermal_check.tooltip_text = "稳态电热近似；电阻值为额定热态电阻。取消后使用恒定电阻。"
	read_button.visible = is_meter and reading_id.is_empty()
	return_reading.visible = is_meter and not reading_id.is_empty()
	meter_measurement.visible = is_meter
	slider_controls.visible = component.kind == "rheostat"
	if slider_controls.visible:
		var fraction: float = component.value("position", 0.5)
		slider_input.set_value_no_signal(fraction)
		slider_resistances.text = "A–滑片 %.2f Ω\nB–滑片 %.2f Ω" % [component.value("resistance", 20.0) * fraction, component.value("resistance", 20.0) * (1.0 - fraction)]
	var impedance_key: String = electricity.resistance_key(id)
	ideal_controls.visible = not impedance_key.is_empty()
	if ideal_controls.visible:
		var ideal: bool = component.value(impedance_key, 0.0) == 0.0
		ideal_check.text = {"source": "理想电源（无内阻）", "ammeter": "理想电流表", "voltmeter": "理想电压表"}[component.kind]
		ideal_check.set_pressed_no_signal(ideal)
		impedance_label.text = {"source": "电源组总内阻 / Ω", "ammeter": "电表串联内阻 / Ω", "voltmeter": "电表输入电阻 / Ω"}[component.kind]
		impedance_label.visible = not ideal
		impedance_input.visible = not ideal
		impedance_input.set_value_no_signal(component.value(impedance_key, 0.001) if not ideal else 0.001)
	replace_button.visible = component.parameters.get("burned", false) or component.parameters.get("failed", false)
	var exposure: float = electricity.failure.exposure.get(id, 0.0)
	fault_state.visible = component.parameters.get("failed", false) or exposure > 0.0
	fault_state.text = "已损坏 · 先排除故障，再更换" if component.parameters.get("failed", false) else ("温升风险 %d%%\n教学示意，非真实温度" if component.kind == "source" else "过载风险 %d%%\n减小电流或改接合适量程") % roundi(exposure * 100.0)
	replace_button.tooltip_text = "更换同规格器材，保留接线。请先排除短路或过载，否则仍会再次损坏。"
	switch_button.visible = is_switch
	switch_button.text = "断开开关" if component.parameters.get("closed", false) else "闭合开关"
	if component.kind == "spdt":
		switch_button.text = ["断开 → 接点 1", "接点 1 → 接点 2", "接点 2 → 断开"][int(component.parameters.get("throw", 0))]
	parameter_input.visible = not is_switch and not is_meter
	parameter_label.visible = not is_switch and not is_meter
	if not is_switch and not is_meter:
		parameter_input.min_value = 0.1 if component.kind == "lamp" else 0.0
		parameter_input.max_value = (220.0 if student and component.parameters.get("ac", false) else 24.0) if component.kind == "source" else 10000.0
		parameter_label.text = ("电动势 / V" if component.value("internal_resistance", 0.0) > 0.0 else "电源组电压 / V（可调教学模型）") if component.kind == "source" else "仿真电阻 / Ω"
		if student:
			parameter_label.text = "交流有效值 / V" if component.parameters.get("ac", false) else "直流输出 / V"
		if component.kind == "lamp" and component.parameters.get("temperature_dependent", false):
			parameter_label.text = "额定热态电阻 / Ω"
		var key: String = "voltage" if component.kind == "source" else "forward_voltage" if component.kind == "led" else "resistance"
		if component.kind == "led":
			parameter_label.text = "LED阈值 / V · 需串联限流"
			parameter_input.min_value = 0.1
			parameter_input.max_value = 5.0
		elif component.kind == "motor":
			parameter_label.text = "电枢电阻 / Ω"
		parameter_input.set_value_no_signal(float(component.parameters.get(key, 0.0)))
		parameter_key = key
	var values: Dictionary = electricity.latest.component_values.get(id, {})
	if component.parameters.get("failed", false):
		values = values.duplicate()
		values["reading"] = null
		values["current"] = 0.0
		values["power"] = 0.0
	thermal_state.visible = component.kind == "lamp" and component.parameters.get("temperature_dependent", false)
	if thermal_state.visible:
		thermal_state.text = "稳态电热近似\n当前电阻 %s Ω\n估算灯丝 %s K" % [_number(values.get("resistance")), _number(values.get("temperature_kelvin"))]
	if is_meter:
		var sensitive: bool = component.kind == "galvanometer"
		var unit: String = "µA" if sensitive else "A" if component.kind == "ammeter" else "V"
		var unit_multiplier: float = 1e6 if sensitive else 1.0
		var full_scale: float = float(values.get("range", 0.0003 if sensitive else 3.0))
		meter_measurement.text = "%s量程 %s %s\n分度值 %s %s" % ["±" if sensitive else "", _number(full_scale * unit_multiplier), unit, _number(full_scale * unit_multiplier / 30.0), unit]
		if show_readings.button_pressed:
			var reference_value: Variant = null
			if values.get("reading") != null:
				reference_value = float(values.reading) * unit_multiplier
			meter_measurement.text = "参考 %s %s\n" % [_number(reference_value), unit] + meter_measurement.text
		if sensitive:
			meter_measurement.text += "\nG₀ 100 Ω · G₁ 2.5 kΩ"
		for diagnostic: Dictionary in electricity.latest.diagnostics:
			if diagnostic.get("component_id") == id:
				meter_measurement.text += "\n" + _diagnostic_text(diagnostic.get("code", ""))
	var direction: String = "C → " + ("断开" if int(component.parameters.get("throw", 0)) == 0 else str(component.parameters["throw"])) if component.kind == "spdt" else "量程柱 → 负极" if is_meter else "正极 → 负极" if component.kind == "source" else "A → B"
	measurement.text = "%s\nU  %s V\nI  %s A\nP  %s W" % [direction, _number(values.get("voltage")), _number(values.get("current")), _number(values.get("power"))]
	if student and component.parameters.get("ac", false):
		measurement.text = "交流 50 Hz\nU有效值 %s V\nI有效值 %s A\n平均功率 %s W" % [_number(values.get("voltage_rms", values.get("voltage"))), _number(values.get("current_rms", values.get("current"))), _number(values.get("power"))]
	if component.kind == "bell":
		measurement.text = "线圈 A → B\nU %s V · I %s A\n触点 C–D：%s" % [_number(values.get("voltage")), _number(values.get("current")), "闭合" if component.parameters.get("contact_closed", true) else "断开"]

func _number(value: Variant) -> String:
	return "未确定" if value == null else "%.4f" % float(value)

func _on_result(result: CircuitResult) -> void:
	_refresh_electrical(session.selected_id)
	counter.text = "%d 件 · %d 条线" % [session.equipment.size(), electricity.circuit.wires.size()]
	status.text = "点接线柱连接 · 选线后拖线头改接 · 拖闸刀开合"
	fault_id = ""
	fault_focus.visible = false
	var rows: Array[Dictionary] = CircuitMessages.sorted_diagnostics(result)
	if not rows.is_empty() and rows[0].severity != "info":
		var diagnostic: Dictionary = rows[0]
		fault_id = diagnostic.component_id
		var prefix: String = session.equipment[fault_id].definition.display_name + " · " if session.equipment.has(fault_id) else ""
		status.text = prefix + _diagnostic_text(diagnostic.code)
		fault_focus.visible = session.equipment.has(fault_id)
		if rows.size() > 1:
			status.tooltip_text = "\n".join(rows.map(func(row: Dictionary) -> String: return _diagnostic_text(row.code)))

func _focus_fault() -> void:
	if session.equipment.has(fault_id):
		session.select(fault_id)
		_inspect_selected()

func _diagnostic_text(code: String) -> String:
	return CircuitMessages.text(code)

func _change_reading_visibility(_enabled: bool) -> void:
	_refresh_electrical(session.selected_id)

func _change_motor_stall(enabled: bool) -> void:
	electricity.set_parameter(session.selected_id, "stalled", enabled)

func _change_slider(value: float) -> void:
	electricity.set_parameter(session.selected_id, "position", value)

func _change_thermal(enabled: bool) -> void:
	electricity.set_parameter(session.selected_id, "temperature_dependent", enabled)

func _replace_lamp() -> void:
	electricity.replace_equipment(session.selected_id)

func _enter_reading() -> void:
	var id: String = session.selected_id
	if not reading_id.is_empty() or not session.equipment.has(id) or session.equipment[id].definition.kind not in [&"ammeter", &"voltmeter", &"galvanometer"]:
		return
	var rig: OrbitCamera = world.rig
	saved_camera = {"target": rig.target, "distance": rig.distance, "azimuth": rig.azimuth, "elevation": rig.elevation, "fov": rig.camera.fov}
	reading_id = id
	world.cancel_interaction()
	world.reading_mode = true
	return_toolbar.visible = true
	_focus_meter(id)
	_refresh_electrical(id)

func _focus_meter(id: String) -> void:
	var rig: OrbitCamera = world.rig
	var dial: Node3D = world.views[id].model.find_child("*__DialMount", true, false) as Node3D
	rig.target = dial.to_global(Vector3(0, 0.04, 0.008))
	rig.distance = 0.19
	rig.camera.fov = 32.0
	rig.azimuth = session.equipment[id].yaw
	rig.elevation = deg_to_rad(20.0)
	rig.update_pose()

func _exit_reading() -> void:
	if reading_id.is_empty():
		return
	reading_id = ""
	world.reading_mode = false
	return_toolbar.visible = false
	world.rig.target = saved_camera.target
	world.rig.distance = saved_camera.distance
	world.rig.azimuth = saved_camera.azimuth
	world.rig.elevation = saved_camera.elevation
	world.rig.camera.fov = saved_camera.fov
	world.rig.update_pose()
	_refresh_electrical(session.selected_id)

func _change_ideal(ideal: bool) -> void:
	electricity.set_ideal(session.selected_id, ideal)

func _change_impedance(value: float) -> void:
	var key: String = electricity.resistance_key(session.selected_id)
	if not key.is_empty() and not ideal_check.button_pressed:
		electricity.set_parameter(session.selected_id, key, value)

func _change_quality(index: int) -> void:
	subviewport.msaa_3d = [Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X][clampi(index, 0, 2)]
	for child: Node in world.get_children():
		if child is DirectionalLight3D:
			(child as DirectionalLight3D).shadow_enabled = index != 0
	world.render_revision += 1

func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = previous_max_fps

func _on_hazard_changed(id: String, _level: float) -> void:
	if id == session.selected_id:
		_refresh_electrical(id)

func _change_source_mode(index: int) -> void:
	var id: String = session.selected_id
	if not electricity.circuit.components.has(id):
		return
	var c: CircuitComponent = electricity.circuit.components[id]
	# Atomic update: switching from 220 V AC never briefly enables 220 V DC.
	var parameters: Dictionary = c.parameters.duplicate(true)
	parameters.ac = index == 1
	parameters.voltage = minf(c.value("voltage", 6), 220 if index == 1 else 24)
	if electricity.circuit.set_parameters(id, parameters):
		electricity.dirty = true
		electricity.component_changed.emit(id)

func _inspect_bell() -> void:
	if is_instance_valid(bell_inspection):
		return
	bell_inspection = BellInspection.new()
	add_child(bell_inspection)
	for view: EquipmentView in world.views.values():
		view.bell_muted = true
	bell_inspection.closed.connect(func() -> void:
		bell_inspection.queue_free()
		for view: EquipmentView in world.views.values():
			view.bell_muted = false)
