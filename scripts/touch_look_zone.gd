extends Control
## Right-side full-height drag zone for camera look on touch devices. Tracks
## its own touch index (see touch_joystick.gd for why) and emits the raw
## per-event drag delta -- player.gd applies the same rotation math it uses
## for mouse motion via apply_touch_look().

signal look_delta(delta: Vector2)

var _touch_index: int = -1

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		var local: Vector2 = touch.position - global_position
		var inside: bool = local.x >= 0.0 and local.y >= 0.0 and local.x <= size.x and local.y <= size.y
		if touch.pressed:
			if _touch_index == -1 and inside:
				_touch_index = touch.index
		elif touch.index == _touch_index:
			_touch_index = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _touch_index:
			look_delta.emit(drag.relative)
