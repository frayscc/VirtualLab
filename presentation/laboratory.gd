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
var supply_choice: OptionButton
var cell_count: OptionButton
var cell_controls: VBoxContainer
var library_panel: Control
var inspector_panel: Control
var focus_button: Button
var focused_workspace: bool = false
var render_size: Label

func _ready() -> void:
	theme = load("res://assets/classroom_theme.tres")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build_ui()
	electricity.bind_session(session)
	world.bind_electricity(electricity)
	electricity.result_changed.connect(_on_result)
	electricity.component_changed.connect(_on_component_changed)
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
	var title: Label = label("VirtualLab · 电学", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(title)
	focus_button = button(toolbar, "收起面板 [Tab]", _toggle_focus, "FocusWorkspace")
	focus_button.size_flags_horizontal = Control.SIZE_FILL
	button(toolbar, "全屏 [F11]", _toggle_fullscreen, "Fullscreen").size_flags_horizontal = Control.SIZE_FILL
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
	var library: VBoxContainer = panel(workspace, 166)
	library_panel = workspace.get_child(workspace.get_child_count() - 1)
	library.add_child(label("器材库", 20))
	library.add_child(label("电源电池节数", 13))
	supply_choice = _cell_selector(library, "SupplyCellChoice")
	var library_scroll: ScrollContainer = ScrollContainer.new()
	library_scroll.custom_minimum_size.y = 352
	library_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	library.add_child(library_scroll)
	var equipment_list: VBoxContainer = VBoxContainer.new()
	equipment_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_scroll.add_child(equipment_list)
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		button(equipment_list, "+  " + definition.display_name, _add_equipment.bind(definition), "Add_" + str(definition.kind))
	library.add_child(label("导线颜色", 13))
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
	counter = label("0 / 40 件", 14)
	viewport_header.add_child(counter)
	viewport_container = SubViewportContainer.new()
	viewport_container.name = "Workspace"
	viewport_container.stretch = true
	viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_container.custom_minimum_size = Vector2(340, 300)
	centre.add_child(viewport_container)
	subviewport = SubViewport.new()
	subviewport.name = "LabViewport"
	subviewport.size = Vector2i(700, 600)
	subviewport.own_world_3d = true
	subviewport.msaa_3d = Viewport.MSAA_8X
	subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport_container.add_child(subviewport)
	subviewport.size_changed.connect(_update_render_size)
	world = LabWorld.new()
	world.name = "World"
	subviewport.add_child(world)
	world.bind_session(session)
	get_window().focus_exited.connect(world.cancel_interaction)
	var inspector: VBoxContainer = panel(workspace, 228)
	inspector_panel = workspace.get_child(workspace.get_child_count() - 1)
	inspector.add_child(label("器材属性", 20))
	properties = label("", 14)
	properties.custom_minimum_size = Vector2(198, 88)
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
	replace_button = button(electrical_controls, "更换烧坏的灯泡", _replace_lamp, "ReplaceLamp")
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
	meter_measurement = label("", 22)
	meter_measurement.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	electrical_controls.add_child(meter_measurement)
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
	rotate_left = button(rotate_row, "↶ 15°", _rotate.bind(-PI / 12.0), "RotateLeft")
	rotate_right = button(rotate_row, "↷ 15°", _rotate.bind(PI / 12.0), "RotateRight")
	button(inspector, "近看器材", _inspect_selected, "InspectEquipment")
	delete_button = button(inspector, "删除器材", _delete_selected, "DeleteEquipment")
	status = label("点接线柱接线 · 拖器材摆放 · 触屏空白处单指转视角、双指平移/缩放", 13)
	column.add_child(status)
	reset_dialog = ConfirmationDialog.new()
	reset_dialog.title = "清空实验台"
	reset_dialog.dialog_text = "删除当前所有器材？本阶段尚未提供撤销。"
	reset_dialog.ok_button_text = "清空"
	reset_dialog.cancel_button_text = "取消"
	reset_dialog.confirmed.connect(session.reset)
	add_child(reset_dialog)

func label(text: String, font_size: int) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	return result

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
		chosen = EquipmentCatalog.supply_definition(supply_choice.selected + 1)
	if session.add_equipment(chosen) == null:
		status.text = "已达到 40 件器材上限，请删除一些器材。"

func _rotate(radians: float) -> void:
	session.rotate_equipment(session.selected_id, radians)

func _delete_selected() -> void:
	session.remove_equipment(session.selected_id)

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
	properties.text = "%s\n\n位置 X  %.3f m\n位置 Z  %.3f m\n旋转     %.0f°\n\n尺寸     %.0f × %.0f cm" % [
		item.definition.display_name, item.position.x, item.position.z, rad_to_deg(item.yaw),
		item.definition.footprint.x * 100, item.definition.footprint.y * 100]

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_TAB and not get_viewport().gui_get_focus_owner() is LineEdit:
			_toggle_focus()
			get_viewport().set_input_as_handled()
	if world != null and event is InputEventMouseButton:
		var button_event: InputEventMouseButton = event
		if not button_event.pressed and button_event.device != InputEvent.DEVICE_ID_EMULATION:
			world.cancel_interaction.call_deferred(button_event.button_index)
	if world != null and event is InputEventScreenTouch and not event.pressed:
		world.cancel_touch.call_deferred(event.index)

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
	library_panel.visible = not focused_workspace
	focus_button.text = "展开面板 [Tab]" if focused_workspace else "收起面板 [Tab]"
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
	world.flush_slider_change()
	electricity.flush()
	electricity.advance(_delta)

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
	var is_switch: bool = component.kind == "switch"
	var is_meter: bool = component.kind in ["ammeter", "voltmeter"]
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
	replace_button.visible = component.kind == "lamp" and component.parameters.get("burned", false)
	switch_button.visible = is_switch
	switch_button.text = "断开开关" if component.parameters.get("closed", false) else "闭合开关"
	parameter_input.visible = not is_switch and not is_meter
	parameter_label.visible = not is_switch and not is_meter
	if not is_switch and not is_meter:
		parameter_input.min_value = 0.1 if component.kind == "lamp" else 0.0
		parameter_input.max_value = 24.0 if component.kind == "source" else 10000.0
		parameter_label.text = ("电动势 / V" if component.value("internal_resistance", 0.0) > 0.0 else "电压 / V") if component.kind == "source" else "仿真电阻 / Ω"
		if component.kind == "lamp" and component.parameters.get("temperature_dependent", false):
			parameter_label.text = "额定热态电阻 / Ω"
		var key: String = "voltage" if component.kind == "source" else "resistance"
		parameter_input.set_value_no_signal(float(component.parameters.get(key, 0.0)))
		parameter_key = key
	var values: Dictionary = electricity.latest.component_values.get(id, {})
	thermal_state.visible = component.kind == "lamp" and component.parameters.get("temperature_dependent", false)
	if thermal_state.visible:
		thermal_state.text = "稳态电热近似\n当前电阻 %s Ω\n估算灯丝 %s K" % [_number(values.get("resistance")), _number(values.get("temperature_kelvin"))]
	if is_meter:
		var unit: String = "A" if component.kind == "ammeter" else "V"
		meter_measurement.text = "%s %s\n量程 %s %s" % [_number(values.get("reading")), unit, _number(values.get("range")), unit]
		if values.get("range") != null:
			meter_measurement.text += "\n分度值 %s %s" % [_number(float(values.range) / 30.0), unit]
		for diagnostic: Dictionary in electricity.latest.diagnostics:
			if diagnostic.get("component_id") == id:
				meter_measurement.text += "\n" + _diagnostic_text(diagnostic.get("code", ""))
	measurement.text = "%s\nU  %s V\nI  %s A\nP  %s W" % ["量程柱 → 负极" if is_meter else "正极 → 负极" if component.kind == "source" else "A → B", _number(values.get("voltage")), _number(values.get("current")), _number(values.get("power"))]

func _number(value: Variant) -> String:
	return "未确定" if value == null else "%.4f" % float(value)

func _on_result(result: CircuitResult) -> void:
	_refresh_electrical(session.selected_id)
	counter.text = "%d 件 · %d 条线" % [session.equipment.size(), electricity.circuit.wires.size()]
	status.text = "点击接线柱连接 · 拖动器材摆放 · 点击闸刀开合。"
	for diagnostic: Dictionary in result.diagnostics:
		if diagnostic.get("severity") == "error":
			var code: String = diagnostic.get("code", "")
			status.text = "电源短路 · 请移除短接导线。" if code == "source_short" else "电路无法求解 · 请检查连接与电源。"
			return
	for diagnostic: Dictionary in result.diagnostics:
		if diagnostic.get("severity") == "warning":
			status.text = _diagnostic_text(diagnostic.get("code", ""))
			return

func _diagnostic_text(code: String) -> String:
	return {"meter_reversed": "仪表接反", "meter_over_range": "仪表超量程", "meter_multiple_ranges": "同时连接两档 · 请保留一档", "measurement_undefined": "测量未确定 · 请完成接线", "lamp_burned": "灯丝已烧断 · 请更换灯泡", "source_short_limited": "电源短路 · 电流由内阻限制", "non_unique_solution": "电路存在未确定量"}.get(code, "电路提示：" + code)

func _change_slider(value: float) -> void:
	electricity.set_parameter(session.selected_id, "position", value)

func _change_thermal(enabled: bool) -> void:
	electricity.set_parameter(session.selected_id, "temperature_dependent", enabled)

func _replace_lamp() -> void:
	electricity.replace_lamp(session.selected_id)

func _enter_reading() -> void:
	var id: String = session.selected_id
	if not reading_id.is_empty() or not session.equipment.has(id) or session.equipment[id].definition.kind not in [&"ammeter", &"voltmeter"]:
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
