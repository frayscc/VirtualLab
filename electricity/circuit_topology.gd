class_name CircuitTopology
extends RefCounted
## Union-find merges ideal conductors, not geometry. Internal keys cannot collide with IDs.

var parent: Dictionary[String, String] = {}
var branches: Array[Dictionary] = []
var component_branches: Dictionary = {}
var meter_inputs: Dictionary = {}

func add_node(key: String) -> void:
	parent[key] = key

func find_node(key: String) -> String:
	var root: String = key
	while parent[root] != root:
		root = parent[root]
	var current: String = key
	while parent[current] != current:
		var next: String = parent[current]
		parent[current] = root
		current = next
	return root

func merge(a: String, b: String) -> void:
	var left: String = find_node(a)
	var right: String = find_node(b)
	# Canonical root makes results independent of wire insertion order.
	if left != right:
		if left < right:
			parent[right] = left
		else:
			parent[left] = right

func branch(owner: String, suffix: String, a: String, b: String, kind: String, value: float) -> void:
	var key: String = owner + "/" + suffix
	branches.append({"id": key, "owner": owner, "a": a, "b": b, "kind": "v" if kind == "r" and value == 0.0 else kind, "value": value})
	if not component_branches.has(owner):
		component_branches[owner] = []
	component_branches[owner].append(key)

static func build(data: CircuitData, diode_states: Dictionary = {}) -> CircuitTopology:
	var graph: CircuitTopology = CircuitTopology.new()
	for terminal_id: String in data.terminals():
		graph.add_node(terminal_id)
	for wire: Dictionary in data.wires.values():
		graph.merge(wire["from"], wire["to"])
	var ids: Array = data.components.keys()
	ids.sort()
	for id: String in ids:
		var c: CircuitComponent = data.components[id]
		if c.kind == "galvanometer" or (c.kind in ["ammeter", "voltmeter"] and c.parameters.get("three_terminal", false)):
			graph.meter_inputs[id] = _connected_ports(c, data)
		if c.parameters.get("failed", false) or (c.kind == "source" and not c.parameters.get("enabled", true)):
			continue
		match c.kind:
			"resistor", "lamp":
				if not c.parameters.get("burned", false):
					graph.branch(id, "main", c.terminal("a"), c.terminal("b"), "r", c.value("resistance", 10.0))
			"spdt":
				var selected: int = int(c.parameters.get("throw", 0))
				if selected > 0:
					graph.branch(id, "main", c.terminal("common"), c.terminal("one" if selected == 1 else "two"), "v", 0.0)
			"galvanometer":
				var coil: String = id + "::@coil"
				graph.add_node(coil)
				graph.branch(id, "main", coil, c.terminal("n"), "r", c.value("resistance", 100.0))
				graph.branch(id, "low", c.terminal("low"), coil, "v", 0.0)
				graph.branch(id, "high", c.terminal("high"), coil, "r", c.value("series_resistance", 2400.0))
			"motor":
				var equivalent: float = c.value("resistance", 4.0)
				if not c.parameters.get("stalled", false):
					equivalent += pow(c.value("constant", 0.02), 2.0) / c.value("drag", 0.00004)
				graph.branch(id, "main", c.terminal("a"), c.terminal("b"), "r", equivalent)
			"led":
				if diode_states.get(id, true):
					var junction: String = id + "::@junction"
					graph.add_node(junction)
					graph.branch(id, "main", c.terminal("a"), junction, "v", c.value("forward_voltage", 2.0))
					graph.branch(id, "slope", junction, c.terminal("b"), "r", c.value("resistance", 20.0))
			"bell":
				graph.branch(id, "main", c.terminal("coil_a"), c.terminal("coil_b"), "r", c.value("resistance", 30.0))
				if c.parameters.get("contact_closed", true):
					graph.branch(id, "contact", c.terminal("contact_a"), c.terminal("contact_b"), "v", 0.0)
			"source":
				var p: String = c.terminal("p")
				var internal_r: float = c.value("internal_resistance", 0.0)
				if internal_r > 0.0:
					p = id + "::@source_internal"
					graph.add_node(p)
					graph.branch(id, "internal", p, c.terminal("p"), "r", internal_r)
				graph.branch(id, "main", p, c.terminal("n"), "v", c.value("voltage", 1.5))
			"ammeter":
				var resistance: float = c.value("resistance", 0.0)
				for port: String in ["low", "high"] if c.parameters.get("three_terminal", false) else ["p"]:
					graph.branch(id, port if port != "p" else "main", c.terminal(port), c.terminal("n"), "v" if resistance == 0.0 else "r", resistance)
			"switch":
				if c.parameters.get("closed", false):
					var resistance: float = c.value("on_resistance", 0.0)
					graph.branch(id, "main", c.terminal("a"), c.terminal("b"), "v" if resistance == 0.0 else "r", resistance)
			"voltmeter":
				var resistance: float = c.value("input_resistance", 0.0)
				if resistance > 0.0:
					for port: String in ["low", "high"] if c.parameters.get("three_terminal", false) else ["p"]:
						graph.branch(id, port if port != "p" else "main", c.terminal(port), c.terminal("n"), "r", resistance)
			"rheostat":
				var wiper: String = c.terminal("rail_left")
				graph.merge(wiper, c.terminal("rail_right"))
				var total: float = c.value("resistance", 20.0)
				var position: float = c.value("position", 0.5)
				graph.branch(id, "left", c.terminal("left"), wiper, "r", total * position)
				graph.branch(id, "right", wiper, c.terminal("right"), "r", total * (1.0 - position))
	for item: Dictionary in graph.branches:
		item["a"] = graph.find_node(item["a"])
		item["b"] = graph.find_node(item["b"])
	return graph

static func _connected_ports(c: CircuitComponent, data: CircuitData) -> Array[String]:
	var used: Array[String] = []
	for port: String in ["low", "high", "n"]:
		for wire: Dictionary in data.wires.values():
			if wire["from"] == c.terminal(port) or wire["to"] == c.terminal(port):
				used.append(port)
				break
	return used
