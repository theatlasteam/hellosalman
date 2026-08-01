extends Control
## On-screen virtual joystick for movement. Tracks its own touch index so it
## works simultaneously with the separate look-drag zone (two-thumb control
## scheme) -- raw InputEventScreenTouch/Drag are used instead of Godot's
## touch-to-mouse emulation, since that emulation only tracks one pointer
## and can't distinguish "left thumb" from "right thumb".

signal vector_changed(value: Vector2)

const RADIUS: float = 55.0
const TOUCH_CATCH_RADIUS: float = 90.0

@onready var knob: Control = $Knob

var _touch_index: int = -1
var _center: Vector2 = Vector2.ZERO
var _value: Vector2 = Vector2.ZERO

func _ready() -> void:
	_center = size * 0.5
	_reset_knob()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _touch_index == -1 and _local_point(touch.position).distance_to(_center) <= TOUCH_CATCH_RADIUS:
				_touch_index = touch.index
				_update(touch.position)
		elif touch.index == _touch_index:
			_touch_index = -1
			_value = Vector2.ZERO
			_reset_knob()
			vector_changed.emit(_value)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _touch_index:
			_update(drag.position)

func _local_point(global_pos: Vector2) -> Vector2:
	return global_pos - global_position

func _update(global_pos: Vector2) -> void:
	var offset: Vector2 = (_local_point(global_pos) - _center).limit_length(RADIUS)
	knob.position = _center + offset - knob.size * 0.5
	_value = offset / RADIUS
	vector_changed.emit(_value)

func _reset_knob() -> void:
	knob.position = _center - knob.size * 0.5
