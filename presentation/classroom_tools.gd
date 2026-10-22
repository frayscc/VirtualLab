class_name ClassroomTools
extends Node
## File/history/preset workflow isolated from laboratory layout and electrical formulas.
var document_bar: HBoxContainer
var lab: Control
var history: ExperimentHistory = ExperimentHistory.new()
var save_dialog: FileDialog
var open_dialog: FileDialog
var confirm: ConfirmationDialog
var message: AcceptDialog
var pending_action: Callable
var current_path: String = ""
var saved_fingerprint: String = ""
var observed_revision: String = ""
var quiet: float = 0.0
var last_seen: String = ""
var undo_button: Button
var redo_button: Button
var file_label: Label
var pending_document: Dictionary = {}
var last_error: String = ""

func setup(host: Control) -> void:
	lab = host
	var column: VBoxContainer = lab.get_node("LayoutMargin/Layout")
	var bar: HBoxContainer = HBoxContainer.new()
	document_bar = bar
	bar.name = "DocumentBar"
	column.add_child(bar)
	column.move_child(bar, 1)
	lab.button(bar, "保存", save, "SaveExperiment").size_flags_horizontal = Control.SIZE_FILL
	lab.button(bar, "另存为", save_as, "SaveExperimentAs").size_flags_horizontal = Control.SIZE_FILL
	lab.button(bar, "打开", open, "OpenExperiment").size_flags_horizontal = Control.SIZE_FILL
	undo_button = lab.button(bar, "撤销", undo, "UndoExperiment")
	redo_button = lab.button(bar, "重做", redo, "RedoExperiment")
	undo_button.size_flags_horizontal = Control.SIZE_FILL
	redo_button.size_flags_horizontal = Control.SIZE_FILL
	var presets: OptionButton = OptionButton.new()
	presets.name = "ClassroomPresets"
	for text: String in ClassroomPresets.NAMES:
		presets.add_item(text)
	presets.item_selected.connect(func(index: int) -> void:
		presets.select(0)
		if index > 0:
			ask_replace(func() -> void: load_preset(index)))
	bar.add_child(presets)
	lab.button(bar, "模型说明", show_models, "ModelLimits").size_flags_horizontal = Control.SIZE_FILL
	file_label = lab.label("未保存", 14)
	file_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	file_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(file_label)
	save_dialog = _file_dialog(true)
	open_dialog = _file_dialog(false)
	save_dialog.file_selected.connect(save_path)
	open_dialog.file_selected.connect(_open_selected)
	confirm = ConfirmationDialog.new()
	confirm.theme = lab.theme
	confirm.title = "确认操作"
	confirm.confirmed.connect(func() -> void:
		if pending_action.is_valid():
			pending_action.call())
	add_child(confirm)
	message = AcceptDialog.new()
	message.theme = lab.theme
	add_child(message)
	lab.world.equipment_delete_requested.connect(request_delete)
	history.record(snapshot())
	saved_fingerprint = ExperimentDocument.fingerprint(snapshot())
	last_seen = saved_fingerprint
	if DisplayServer.get_name() != "headless":
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(_request_quit)

func _file_dialog(saving: bool) -> FileDialog:
	var dialog: FileDialog = FileDialog.new()
	dialog.theme = lab.theme
	dialog.title = "保存实验" if saving else "打开实验"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters = PackedStringArray(["*.vlab;VirtualLab 实验", "*.json;JSON 实验"])
	dialog.current_file = "我的实验.vlab" if saving else ""
	add_child(dialog)
	return dialog

func snapshot() -> Dictionary:
	var rig: OrbitCamera = lab.world.rig
	# Reading closeup is transient; serialize the normal table camera instead.
	var camera: Dictionary = lab.saved_camera if not lab.reading_id.is_empty() else {"target": rig.target, "distance": rig.distance, "azimuth": rig.azimuth, "elevation": rig.elevation}
	var target: Vector3 = camera.target
	return ExperimentDocument.capture(lab.session, lab.electricity, {"x": target.x, "y": target.y, "z": target.z, "distance": camera.distance, "azimuth": camera.azimuth, "elevation": camera.elevation})

func tick(delta: float) -> void:
	var revision: String = str(lab.session.revision) + ":" + str(lab.electricity.circuit.revision)
	if revision != observed_revision:
		observed_revision = revision
		quiet = 0.0
		last_seen = ExperimentDocument.fingerprint(snapshot())
	if lab.world.primary_active:
		quiet = 0.0
	elif quiet <= 0.35:
		quiet += delta
		if quiet > 0.35:
			history.record(snapshot())
	undo_button.disabled = history.cursor <= 0
	redo_button.disabled = history.cursor >= history.entries.size() - 1
	file_label.text = ("● " if last_seen != saved_fingerprint else "") + (current_path.get_file() if not current_path.is_empty() else "未保存实验")
	file_label.tooltip_text = current_path

func save() -> void:
	if current_path.is_empty():
		save_as()
	else:
		save_path(current_path)

func save_as() -> void:
	lab.world.cancel_interaction()
	save_dialog.popup_centered(Vector2i(840, 560))

func save_path(path: String) -> void:
	if path.get_extension().to_lower() not in ["vlab", "json"]:
		path += ".vlab"
	lab.world.cancel_interaction()
	lab.world.flush_slider_change()
	lab.electricity.flush()
	var document: Dictionary = snapshot()
	last_error = ExperimentDocument.write_file(path, document)
	if not last_error.is_empty():
		_show(last_error)
		return
	current_path = path
	saved_fingerprint = ExperimentDocument.fingerprint(document)
	history.record(document)
	lab.status.text = "实验已保存 · " + path.get_file()

func open() -> void:
	lab.world.cancel_interaction()
	open_dialog.popup_centered(Vector2i(840, 560))

func _open_selected(path: String) -> void:
	# Parse and validate first; current experiment is untouched on any read failure.
	var decoded: Dictionary = ExperimentDocument.read_file(path, EquipmentCatalog.resolve)
	if not decoded.ok:
		_show(decoded.error)
		return
	ask_replace(func() -> void:
		_restore(decoded)
		current_path = path
		saved_fingerprint = ExperimentDocument.fingerprint(snapshot())
		lab.status.text = "实验已恢复 · " + path.get_file())

func load_path(path: String) -> bool:
	var decoded: Dictionary = ExperimentDocument.read_file(path, EquipmentCatalog.resolve)
	if not decoded.ok:
		last_error = decoded.error
		return false
	_restore(decoded)
	current_path = path
	saved_fingerprint = ExperimentDocument.fingerprint(snapshot())
	return true

func ask_replace(action: Callable) -> void:
	if ExperimentDocument.fingerprint(snapshot()) == saved_fingerprint:
		action.call()
	else:
		pending_action = action
		confirm.dialog_text = "当前实验有未保存的修改。继续替换？可取消后先保存；替换也可撤销。"
		confirm.popup_centered(Vector2i(440, 180))

func _restore(decoded: Dictionary) -> void:
	history.record(snapshot())
	lab._exit_reading()
	lab.world.cancel_interaction()
	lab.world.select_wire("")
	lab.world.restoring = true
	ExperimentDocument.apply(decoded, lab.session, lab.electricity)
	lab.world.restoring = false
	for view: EquipmentView in lab.world.views.values():
		view.effects_enabled = true
	var camera: Dictionary = decoded.camera
	if not camera.is_empty():
		var rig: OrbitCamera = lab.world.rig
		rig.target = Vector3(camera.x, camera.get("y", 0.0), camera.z)
		rig.distance = camera.distance
		rig.azimuth = camera.azimuth
		rig.elevation = camera.elevation
		rig.update_pose()
	history.record(snapshot())
	last_seen = ExperimentDocument.fingerprint(snapshot())

func undo() -> void:
	lab.world.cancel_interaction()
	history.record(snapshot())
	_restore_history(-1)

func redo() -> void:
	lab.world.cancel_interaction()
	_restore_history(1)

func _restore_history(direction: int) -> void:
	var document: Dictionary = history.step(direction)
	if document.is_empty():
		return
	var decoded: Dictionary = ExperimentDocument.decode(document, EquipmentCatalog.resolve)
	if not decoded.ok:
		_show(decoded.error)
		return
	lab._exit_reading()
	lab.world.restoring = true
	ExperimentDocument.apply(decoded, lab.session, lab.electricity)
	lab.world.restoring = false
	for view: EquipmentView in lab.world.views.values():
		view.effects_enabled = true
	last_seen = ExperimentDocument.fingerprint(snapshot())
	quiet = 0.0
	lab.status.text = "已撤销" if direction < 0 else "已重做"

func request_delete(id: String) -> void:
	if not lab.session.equipment.has(id):
		return
	pending_action = func() -> void:
		history.record(snapshot())
		lab.session.remove_equipment(id)
		history.record(snapshot())
	confirm.dialog_text = "删除器材及其连接导线？若只想改线，请长按线头拖动。删除后可撤销。"
	confirm.popup_centered(Vector2i(440, 180))

func _request_quit() -> void:
	if ExperimentDocument.fingerprint(snapshot()) == saved_fingerprint:
		get_tree().quit()
	else:
		pending_action = func() -> void: get_tree().quit()
		confirm.dialog_text = "实验尚未保存，仍要退出？取消后可点击保存。"
		confirm.popup_centered(Vector2i(440, 180))

func show_models() -> void:
	_show("直流 / 50 Hz交流教学模型\n\n交流：旋钮为有效值，32相位准静态采样，未模拟电容/电感相位及电机交流瞬态。直流表显示平均值，过载按有效值评估。\n学生电源：直流0–24 V、交流0–220 V；虚拟扩展范围，非商品实物额定值；未模拟3 A限流。\n电铃：线圈A/B与触点C/D独立引出；电流平方驱动弹簧衔铁，无线圈电感/触点火花。检视为独立6 V演示。\n灯泡：可选稳态温变近似，无完整升温过程。\nLED：分段线性模型；过流/严重反偏可损坏。\n电机：线性黏性负载，无启动惯量/电感或外力发电。\n电池、电表故障阈值为教学近似，不预测真实温度或寿命。\n导线交叉不相连；外观避让不是机械绳索仿真。")

func _show(text: String) -> void:
	last_error = text
	message.dialog_text = text
	message.popup_centered(Vector2i(560, 300))

func load_preset(index: int) -> void:
	var document: Dictionary = ClassroomPresets.document(index)
	var decoded: Dictionary = ExperimentDocument.decode(document, EquipmentCatalog.resolve)
	if not decoded.ok:
		_show(decoded.error)
		return
	_restore(decoded)
	current_path = ""
	lab.status.text = "课堂预设已加载 · 可自由改线、调参并另存为"
