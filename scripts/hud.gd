extends Control
## In-game HUD: chapter title, objective text, toast messages, carry hint,
## legend and crosshair. Pure presentation — state changes are pushed in by
## Main.gd / GameState signals.

@onready var objective_label: Label = $ObjectiveLabel
@onready var toast_label: Label = $ToastLabel
@onready var hold_hint_label: Label = $HoldHintLabel
@onready var crosshair: Control = $Crosshair

var _toast_tween: Tween = null

func _ready() -> void:
	add_to_group("toast_ui")
	toast_label.modulate.a = 0.0
	hold_hint_label.visible = false
	_on_stage_changed(GameState.stage)
	GameState.stage_changed.connect(_on_stage_changed)

func _on_stage_changed(new_stage: int) -> void:
	match new_stage:
		0:
			objective_label.text = "🎯 Задача: осмотрите свой новый дом, затем проверьте странный дом через дорогу."
		1:
			objective_label.text = "🎯 Задача: проверьте странный дом через дорогу."
		2:
			objective_label.text = "🎯 Задача: залезьте по внешним лестницам и осмотрите все этажи."
		3:
			objective_label.text = "🎯 Вы добрались до вершины. Дом молчит."
		_:
			objective_label.text = ""

func show_toast(text: String) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_label.text = text
	toast_label.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_label, "modulate:a", 1.0, 0.25)
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.5)

func set_carrying(is_carrying: bool) -> void:
	hold_hint_label.visible = is_carrying

func set_interactable(active: bool) -> void:
	crosshair.set_active(active)
