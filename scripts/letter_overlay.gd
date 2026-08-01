extends Control
## Letter overlay shown when the mailbox is interacted with. Hidden by
## default; show_letter() reveals it and releases the mouse.

signal clicked()

func _ready() -> void:
	add_to_group("letter_ui")
	visible = false

func show_letter() -> void:
	visible = true

func _gui_input(event: InputEvent) -> void:
	if visible and event is InputEventMouseButton and event.pressed:
		clicked.emit()
