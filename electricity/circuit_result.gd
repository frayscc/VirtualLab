class_name CircuitResult
extends RefCounted
## Voltages relative to each island's reference. Null means not determined.

var status: String = "ok"
var revision: int = 0
var terminal_nodes: Dictionary = {}
var terminal_voltages: Dictionary = {}
var terminal_islands: Dictionary = {}
var component_values: Dictionary = {}
var diagnostics: Array[Dictionary] = []
var max_kcl_residual: float = 0.0
var max_power_residual: float = 0.0
var max_kcl_relative_residual: float = 0.0
var max_power_relative_residual: float = 0.0

func diagnose(code: String, severity: String, component_id: String = "", detail: String = "") -> void:
	diagnostics.append({"code": code, "severity": severity, "component_id": component_id, "detail": detail})
	if severity == "error":
		status = "error"
	elif severity == "warning" and status != "error":
		status = "warning"

func has_diagnostic(code: String) -> bool:
	for diagnostic: Dictionary in diagnostics:
		if diagnostic["code"] == code:
			return true
	return false
