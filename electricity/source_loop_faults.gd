class_name SourceLoopFaults
extends RefCounted
## Detect additive source-only loops, including finite series internal resistance.
## Unequal opposing ideal parallel sources remain conflicting_constraints, not shorts.
static func diagnose(data: CircuitData, graph: CircuitTopology, result: CircuitResult) -> void:
	var edges: Array[Dictionary] = []
	for branch: Dictionary in graph.branches:
		if branch.kind == "v" and branch.value == 0.0 and data.components[branch.owner].kind != "source":
			edges.append({"a": branch.a, "b": branch.b, "e": 0.0, "r": 0.0, "owner": branch.owner})
	for c: CircuitComponent in data.components.values():
		if c.kind == "source" and not c.parameters.get("failed", false) and c.parameters.get("enabled", true):
			edges.append({"a": graph.find_node(c.terminal("p")), "b": graph.find_node(c.terminal("n")), "e": c.value("voltage", 1.5), "r": c.value("internal_resistance", 0), "owner": c.id})
	for source: Dictionary in edges:
		if data.components[source.owner].kind != "source" or source.e == 0.0:
			continue
		var pending: Array[Dictionary] = [{"node": source.a, "e": 0.0, "r": source.r, "owners": [source.owner]}]
		var seen: Dictionary = {source.a: true}
		var cursor: int = 0
		while cursor < pending.size():
			var at: Dictionary = pending[cursor]
			cursor += 1
			if at.node == source.b:
				if float(at.e) * float(source.e) <= 0.0 and absf(float(at.e) - float(source.e)) > 1e-9:
					for owner: String in at.owners:
						if data.components[owner].kind == "source":
							_report(result, "source_short" if at.r == 0.0 else "source_short_limited", "error" if at.r == 0.0 else "warning", owner)
						elif data.components[owner].kind == "ammeter" and at.r == 0.0:
							_report(result, "meter_short_hazard", "warning", owner)
				break
			for edge: Dictionary in edges:
				if edge == source or (edge.a != at.node and edge.b != at.node):
					continue
				var next: String = edge.b if edge.a == at.node else edge.a
				if seen.has(next):
					continue
				seen[next] = true
				pending.append({"node": next, "e": float(at.e) + float(edge.e) * (1 if edge.a == at.node else -1), "r": float(at.r) + float(edge.r), "owners": at.owners + [edge.owner]})

static func _report(result: CircuitResult, code: String, severity: String, owner: String) -> void:
	for diagnostic: Dictionary in result.diagnostics:
		if diagnostic.code == code and diagnostic.component_id == owner:
			return
	result.diagnose(code, severity, owner, "source_chain_loop")
