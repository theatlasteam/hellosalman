extends Node3D
## Minimal ladder scene. All climbing logic lives in player.gd; this script
## just ensures the Area3D is correctly tagged for the player to detect and
## wires the player's enter/exit registration via signals.

@onready var ladder_zone: Area3D = $LadderZone

func _ready() -> void:
	ladder_zone.add_to_group("ladder_zone")
	ladder_zone.body_entered.connect(_on_body_entered)
	ladder_zone.body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node3D) -> void:
	if body.has_method("register_ladder_enter"):
		body.register_ladder_enter(ladder_zone)

func _on_body_exited(body: Node3D) -> void:
	if body.has_method("register_ladder_exit"):
		body.register_ladder_exit(ladder_zone)
