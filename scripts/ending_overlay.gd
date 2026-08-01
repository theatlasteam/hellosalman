extends Control
## Shown once when the player first reaches the top of Salman's house.
## Doesn't actually end the session -- the player can keep exploring
## afterward -- it just delivers the narrative payoff, with different text
## depending on how many windows were broken to get there.

signal clicked()

@onready var title_label: Label = $Panel/MarginContainer/VBox/TitleLabel
@onready var body_label: Label = $Panel/MarginContainer/VBox/BodyLabel

const AGGRESSIVE_TEXT: String = "Вы стоите на самом верху. За спиной — разбитые окна, распахнутые настежь, будто дом сам их выронил.
Он не сопротивлялся. Он впустил вас, этаж за этажом, свет становился всё ярче с каждым ударом.
Кажется, теперь он знает вас лучше, чем вы думали."

const QUIET_TEXT: String = "Вы стоите на самом верху дома Салмана. Отсюда видно всю улицу — пустую, тихую, неправильную с самого начала.
Вы поднялись сюда почти не потревожив дом: несколько лестниц, немного терпения.
Он всё ещё стоит здесь, молчаливый, будто ничего не заметил."

func _ready() -> void:
	visible = false

func show_ending(aggressive: bool) -> void:
	title_label.text = "Конец истории" if aggressive else "Тишина"
	body_label.text = AGGRESSIVE_TEXT if aggressive else QUIET_TEXT
	visible = true

func _gui_input(event: InputEvent) -> void:
	if visible and event is InputEventMouseButton and event.pressed:
		clicked.emit()
