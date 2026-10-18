class_name LampBurnEffect
extends Node3D
## Exaggerated classroom feedback only; no electrical or thermal calculations.
const SOUND: AudioStream = preload("res://assets/audio/lamp_burn.wav")
var kind: String = "lamp"
var age: float = 0.0
var sparks: Array[MeshInstance3D] = []
var smoke: Array[MeshInstance3D] = []
var flash: MeshInstance3D
var light: OmniLight3D
var caption: Label3D
var audio: AudioStreamPlayer3D

func _ready() -> void:
	position = Vector3(0, 0.043 if kind == "lamp" else 0.07 if kind == "meter" else 0.035, 0)
	flash = _sphere(0.022, Color("fff5c9"), true)
	light = OmniLight3D.new()
	light.omni_range = 0.4
	light.light_color = Color("ffbf46")
	add_child(light)
	for i: int in range(16):
		var spark: MeshInstance3D = LabGeometry.box(self, Vector3(0.0015, 0.006, 0.0015), Vector3.ZERO, Color("ffb82b"))
		spark.material_override = _surface(Color("ffb82b"), true)
		sparks.append(spark)
	for i: int in range(7):
		smoke.append(_sphere(0.005, Color(0.3, 0.3, 0.32, 0.6), false))
	caption = Label3D.new()
	caption.text = {"lamp": "灯丝烧断！", "battery": "电池过热失效 · 教学示意", "meter": "表头损坏！", "led": "LED已损坏！"}[kind]
	caption.font = load("res://assets/fonts/NotoSansSC.ttf")
	caption.font_size = 64
	caption.pixel_size = 0.00025
	caption.modulate = Color("ffbd55")
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(caption)
	audio = AudioStreamPlayer3D.new()
	audio.stream = SOUND if kind == "lamp" else load("res://assets/audio/" + ("battery_fault.wav" if kind == "battery" else "meter_fault.wav"))
	audio.unit_size = 2.0
	audio.volume_db = -6.0
	add_child(audio)
	audio.play()
	advance(0.0)

func _surface(color: Color, glowing: bool) -> StandardMaterial3D:
	var surface: StandardMaterial3D = LabGeometry.material(color)
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.emission_enabled = glowing
	surface.emission = color
	surface.emission_energy_multiplier = 3.0 if glowing else 0.0
	return surface

func _sphere(radius: float, color: Color, glowing: bool) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return LabGeometry.part(self, mesh, Vector3.ZERO, _surface(color, glowing))

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	age += delta
	flash.visible = age < 0.18 and kind == "lamp"
	var flash_surface: StandardMaterial3D = flash.material_override
	flash_surface.albedo_color.a = maxf(0.0, 0.75 * (1.0 - age / 0.18))
	flash.scale = Vector3.ONE * (1.0 + age * 8.0)
	light.light_energy = maxf(0.0, 1.0 - age / 0.18) * (4.0 if kind == "lamp" else 0.0)
	for i: int in range(sparks.size()):
		var angle: float = float(i) * TAU / float(sparks.size())
		var velocity: Vector3 = Vector3(cos(angle) * 0.09, 0.08 + float(i % 4) * 0.025, sin(angle) * 0.09)
		sparks[i].position = velocity * age + Vector3(0, -0.16 * age * age, 0)
		sparks[i].visible = age < 0.65 and kind == "lamp"
	for i: int in range(smoke.size()):
		var offset: float = float(i) / 7.0
		smoke[i].position = Vector3(sin(offset * 12.0 + age * 3.0) * age * 0.007, age * 0.04 + offset * 0.012, cos(offset * 12.0) * age * 0.007)
		smoke[i].scale = Vector3.ONE * (1.0 + age * 3.0)
		var surface: StandardMaterial3D = smoke[i].material_override
		surface.albedo_color.a = maxf(0.0, 0.6 * (1.0 - age / 1.4))
	caption.position.y = (0.035 if kind == "lamp" else 0.065) + age * 0.02
	if age >= 1.4:
		queue_free()
