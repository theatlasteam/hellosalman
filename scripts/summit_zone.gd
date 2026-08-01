extends Area3D
## Marks the top of Salman's house. Stepping onto it once advances GameState
## to the ending stage (main.gd shows the ending overlay in response).

var _triggered: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if _triggered:
		return
	if body.is_in_group("player"):
		_triggered = true
		GameState.advance_stage(3)
