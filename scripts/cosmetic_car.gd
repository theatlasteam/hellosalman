extends MeshInstance3D
## Purely decorative car that ping-pongs between two points. Uses _process
## with a time accumulator instead of a physics body, since these cars never
## collide with anything and don't need the physics engine's overhead.

@export var point_a: Vector3 = Vector3.ZERO
@export var point_b: Vector3 = Vector3(0.0, 0.0, 10.0)
@export var cycle_seconds: float = 8.0

var _time: float = 0.0

func _process(delta: float) -> void:
	_time += delta
	var t: float = (sin(_time * TAU / cycle_seconds) + 1.0) * 0.5
	global_position = point_a.lerp(point_b, t)

	var dir: Vector3 = (point_b - point_a).normalized()
	if dir.length_squared() > 0.0:
		look_at(global_position + dir, Vector3.UP)
