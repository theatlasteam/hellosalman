extends StaticBody3D
## Interactable mailbox that opens the letter overlay via the "letter_ui" group.

signal mailbox_opened()

func _ready() -> void:
	add_to_group("interactable")

func interact() -> void:
	mailbox_opened.emit()
	var letter_uis: Array[Node] = get_tree().get_nodes_in_group("letter_ui")
	for ui: Node in letter_uis:
		if ui.has_method("show_letter"):
			ui.show_letter()
