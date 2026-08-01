extends StaticBody3D
## A purely decorative object (trash bin, discarded board, etc.) made
## interactable with a one-line flavor toast -- no collection, no state,
## just texture for the "abandoned street" atmosphere. Broadcasts through
## the same "toast_ui" group HUD registers itself in, rather than routing
## through Main.gd, since there's no game state to update here.

@export var flavor_text: String = ""

func _ready() -> void:
	add_to_group("interactable")

func interact() -> void:
	var uis: Array[Node] = get_tree().get_nodes_in_group("toast_ui")
	for ui: Node in uis:
		if ui.has_method("show_toast"):
			ui.show_toast(flavor_text)
