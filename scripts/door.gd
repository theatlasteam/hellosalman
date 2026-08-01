extends StaticBody3D
## Hinged door. The mesh/collision live on this StaticBody3D; a sibling
## Node3D pivot (parent of this node) rotates to swing the door open.

signal opened()
signal door_opened()

const OPEN_ANGLE: float = deg_to_rad(90.0)
const SWING_TIME: float = 0.3

@export var pivot_path: NodePath
@onready var pivot: Node3D = get_node(pivot_path) if pivot_path != NodePath() else get_parent()
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var is_open: bool = false
var _tween: Tween = null

func _ready() -> void:
	add_to_group("interactable")

func interact() -> void:
	is_open = not is_open
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()

	var target_angle: float = OPEN_ANGLE if is_open else 0.0

	if is_open:
		# Disable collision as soon as the door starts opening so the player
		# doesn't get stuck mid-swing; the tween is purely visual, so the
		# logical collision state must be updated immediately to match intent.
		collision_shape.disabled = true
		_tween.tween_property(pivot, "rotation:y", target_angle, SWING_TIME)
		opened.emit()
		door_opened.emit()
	else:
		_tween.tween_property(pivot, "rotation:y", target_angle, SWING_TIME)
		# Only restore collision once the door has fully swung shut, otherwise
		# the player could clip the closing door and get pushed oddly.
		_tween.tween_callback(func() -> void: collision_shape.disabled = false)
