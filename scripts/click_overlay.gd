extends Control
## Generic full-screen click overlay used by the Start screen and Pause
## overlay. Emits `clicked` on any click; Main.gd listens and transitions
## the game state accordingly. process_mode must be ALWAYS in the scene so
## clicks register while the tree is paused.

signal clicked()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		clicked.emit()
