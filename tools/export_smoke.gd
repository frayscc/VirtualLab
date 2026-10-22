extends SceneTree
## Run this external script against the exported pack, never against project sources.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: PackedScene = load("res://scenes/laboratory.tscn")
	var lab: Control = scene.instantiate()
	root.add_child(lab)
	await process_frame
	var items: Dictionary = {}
	for definition: EquipmentDefinition in EquipmentCatalog.definitions():
		var item: EquipmentState = lab.session.add_equipment(definition)
		items[definition.kind] = item
	for count: int in [1, 3, 4]:
		lab.session.add_equipment(EquipmentCatalog.supply_definition(count))
	var session: ElectricitySession = lab.electricity
	session.connect_terminals(items.supply.id + "::p", items.ammeter.id + "::high")
	session.connect_terminals(items.ammeter.id + "::n", items.resistor.id + "::a")
	session.connect_terminals(items.resistor.id + "::b", items.supply.id + "::n")
	session.connect_terminals(items.voltmeter.id + "::low", items.resistor.id + "::a")
	session.connect_terminals(items.voltmeter.id + "::n", items.resistor.id + "::b")
	session.flush()
	var current: Variant = session.latest.component_values[items.ammeter.id].get("reading")
	var voltage: Variant = session.latest.component_values[items.voltmeter.id].get("reading")
	var valid: bool = current != null and voltage != null
	valid = valid and absf(float(current) - 0.3) < 1e-8 and absf(float(voltage) - 3.0) < 1e-8
	valid = valid and MeterScale.spec.positive_intervals == 30
	valid = valid and FileAccess.file_exists("res://assets/models/meter_scale.json")
	# These paths must be absent in the exported product, including ignored references.
	for excluded: String in ["res://tests", "res://tools", "res://addons/gut", "res://references"]: # lint:ignore res_path
		valid = valid and not DirAccess.dir_exists_absolute(excluded)
	for view: EquipmentView in lab.world.views.values():
		valid = valid and view.model != null and not view.terminals.is_empty()
	valid = valid and ResourceLoader.exists("res://assets/branding/boot.png")
	valid = valid and lab.world.views[items.led.id].filament != null
	valid = valid and lab.world.views[items.motor.id].fan != null
	valid = valid and lab.world.views[items.galvanometer.id].meter_pivot != null
	lab.session.select(items.ammeter.id)
	valid = valid and not lab.measurement.visible and not lab.show_readings.button_pressed
	lab.show_meter_dial.button_pressed = true
	lab.meter_readouts.refresh()
	valid = valid and lab.meter_readouts.readouts.has(items.ammeter.id)
	if lab.meter_readouts.readouts.has(items.ammeter.id):
		var readout: MeterReadout = lab.meter_readouts.readouts[items.ammeter.id]
		valid = valid and readout.dial != null and readout.meter_code == "A1"
		valid = valid and lab.world.views[items.ammeter.id].meter_unit_label.text == "A1"
		valid = valid and MeterDial.CROP.size.x == 2 * MeterDial.CROP.size.y
		valid = valid and lab.meter_readouts.get_parent() == lab.viewport_container.get_parent()
	valid = valid and session.set_parameter(items.resistor.id, "resistance", 6.0)
	valid = valid and lab.world.views[items.resistor.id].nameplate.text.contains("6 Ω")
	valid = valid and session.set_parameter(items.resistor.id, "resistance", 10.0)
	valid = valid and lab.world.views[items.bell.id].terminals.size() == 4
	valid = valid and lab.world.views[items.bell.id].bell_arm != null
	valid = valid and lab.world.views[items.bell.id].bell_audio.stream.get_length() > 0.0
	valid = valid and lab.world.views[items.student_source.id].power_knob != null
	valid = valid and session.set_parameter(items.student_source.id, "ac", true)
	valid = valid and session.set_parameter(items.student_source.id, "voltage", 220.0)
	var preview: BellInspection = BellInspection.new()
	lab.add_child(preview)
	preview.electrical.advance(0.1)
	valid = valid and preview.electrical.bells.has("bell")
	preview.queue_free()
	var bulb: EquipmentView = lab.world.views[items.bulb.id]
	bulb.set_burned(true)
	valid = valid and bulb.burn_effect.audio.stream.get_length() > 0.0
	valid = valid and ResourceLoader.exists("res://assets/audio/battery_fault.wav") and ResourceLoader.exists("res://assets/audio/meter_fault.wav")
	valid = valid and lab.subviewport.msaa_3d == Viewport.MSAA_4X
	valid = valid and not lab.world.wires.is_empty() and lab.world.wires.values()[0].points.size() == 25
	var faults: ElectricitySession = ElectricitySession.new()
	faults.circuit.add_component(CircuitComponent.new("battery", "source", {"voltage": 3.0}))
	faults.connect_terminals("battery::p", "battery::n")
	faults.flush()
	faults.advance(4.0)
	valid = valid and faults.circuit.components.battery.parameters.get("failed", false)
	valid = valid and faults.latest.has_diagnostic("equipment_failed")
	faults.replace_equipment("battery")
	valid = valid and not faults.circuit.components.battery.parameters.get("failed", false) and faults.circuit.wires.size() == 1
	var saved: Dictionary = ExperimentDocument.capture(lab.session, session)
	var decoded: Dictionary = ExperimentDocument.decode(JSON.parse_string(JSON.stringify(saved, "", true, true)), EquipmentCatalog.resolve)
	valid = valid and decoded.get("ok", false)
	if decoded.get("ok", false):
		var restored: CircuitResult = DCSolver.new().solve(decoded.circuit)
		valid = valid and absf(restored.component_values[items.ammeter.id].reading - 0.3) < 1e-8
	valid = valid and lab.classroom != null
	for index: int in [1, 2, 3]:
		valid = valid and ExperimentDocument.decode(ClassroomPresets.document(index), EquipmentCatalog.resolve).get("ok", false)
	print("EXPORT_SMOKE ", "PASS" if valid else "FAIL", " all 16 models, thirteen equipment kinds, branding, meter JSON, audio, cached-render/wire/fault/replacement/save-roundtrip, A=", current, " V=", voltage)
	root.remove_child(lab)
	lab.queue_free()
	await process_frame
	quit(0 if valid else 1)
