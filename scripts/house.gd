extends Node3D
## Wraps a house exterior + its Door, and advances GameState when the
## relevant door is opened for the first time.

@export var is_player_house: bool = false
@export var house_id: String = "player_house"
@export var door_path: NodePath = NodePath("Door")

@onready var door: Node = get_node_or_null(door_path)

func _ready() -> void:
	if door != null and door.has_signal("door_opened"):
		door.door_opened.connect(_on_door_opened)

func _on_door_opened() -> void:
	if is_player_house:
		GameState.advance_stage(1)
	else:
		GameState.advance_stage(2)
