class_name CircuitMessages
extends RefCounted
## Teaching language and explicit priority independent of component insertion order.
const TEXT: Dictionary = {
	"ac_quasistatic": "50 Hz交流 · 周期采样准静态模型", "dc_meter_on_ac": "直流电表：指针显示平均值，非交流有效值",
	"source_short": "电源短路 · 请移除短接导线", "meter_short_hazard": "电流表短接电源 · 过载风险",
	"equipment_failed": "器材已损坏 · 排除故障后一键更换", "led_over_current": "LED过流 · 请增加串联电阻",
	"led_reverse_voltage": "LED反向电压过大", "diode_nonconvergence": "LED电路未收敛", "thermal_nonconvergence": "灯泡电热模型未收敛",
	"meter_reversed": "仪表接反", "meter_over_range": "仪表超量程", "meter_multiple_ranges": "同时连接两档 · 请保留一档",
	"measurement_undefined": "测量未确定 · 请完成接线", "lamp_burned": "灯丝已烧断 · 请更换灯泡",
	"source_short_limited": "电源短路 · 电流由内阻限制", "non_unique_solution": "电路存在未确定量"}

static func text(code: String) -> String:
	return TEXT.get(code, "电路提示：" + code)

static func priority(diagnostic: Dictionary) -> int:
	if diagnostic.code in ["source_short", "source_short_limited", "meter_short_hazard"]:
		return 0
	if diagnostic.severity == "error":
		return 1
	if diagnostic.code in ["equipment_failed", "lamp_burned"]:
		return 2
	if diagnostic.code in ["meter_over_range", "meter_reversed", "led_over_current", "led_reverse_voltage"]:
		return 3
	return 5 if diagnostic.severity == "warning" else 10

static func sorted_diagnostics(result: CircuitResult) -> Array[Dictionary]:
	var rows: Array[Dictionary] = result.diagnostics.duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left: int = priority(a)
		var right: int = priority(b)
		return left < right if left != right else str(a.component_id) + a.code < str(b.component_id) + b.code)
	return rows
