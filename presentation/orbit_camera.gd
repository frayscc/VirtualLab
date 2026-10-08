class_name OrbitCamera
extends Node3D
## Orbit, zoom and table-plane pan; no subject-specific state.
var camera: Camera3D
var target: Vector3 = Vector3.ZERO
var distance: float = 2.15
var azimuth: float = 0.35
var elevation: float = 0.85

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 48.0
	camera.near = 0.01
	camera.far = 30.0
	camera.current = true
	add_child(camera)
	update_pose()

func orbit(delta: Vector2) -> void:
	azimuth -= delta.x * 0.008
	elevation = clampf(elevation + delta.y * 0.008, 0.25, 1.45)
	update_pose()

func zoom(steps: float) -> void:
	distance = clampf(distance * pow(0.90, steps), 0.65, 4.0)
	update_pose()

func pan(delta: Vector2) -> void:
	var right: Vector3 = camera.global_basis.x
	var forward: Vector3 = Vector3(right.z, 0, -right.x)
	target += (-right * delta.x + forward * delta.y) * distance * 0.0015
	target.x = clampf(target.x, -0.8, 0.8)
	target.z = clampf(target.z, -0.5, 0.5)
	target.y = 0.0
	update_pose()

func reset_view() -> void:
	target = Vector3.ZERO
	distance = 2.15
	azimuth = 0.35
	elevation = 0.85
	update_pose()

func update_pose() -> void:
	camera.position = target + Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation)) * distance
	camera.look_at(target)
