extends RigidBody3D
## A carryable wooden crate. Picked up via player.gd's interact() call
## (this script's interact() is the duck-typed hook the raycast looks for).

var stored_collision_layer: int = 1
var stored_collision_mask: int = 1

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("carryable")
	stored_collision_layer = collision_layer
	stored_collision_mask = collision_mask

func interact() -> void:
	# Freeze kinematically so the player can carry it without physics fighting
	# the hand-position transform set every frame in player.gd.
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	collision_layer = 0
	collision_mask = 0

func drop() -> void:
	freeze = false
	collision_layer = stored_collision_layer
	collision_mask = stored_collision_mask
