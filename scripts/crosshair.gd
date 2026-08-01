extends Control
## Draws a simple circular crosshair (instead of a square dot) that grows
## and changes color when an interactable is in range. Custom-drawn rather
## than a texture so it stays crisp at any resolution.

const RADIUS_DEFAULT: float = 3.0
const RADIUS_ACTIVE: float = 5.0
const COLOR_DEFAULT: Color = Color(1.0, 1.0, 1.0, 0.75)
const COLOR_ACTIVE: Color = Color(1.0, 0.85, 0.2, 0.9)

var _active: bool = false

func set_active(active: bool) -> void:
	if _active == active:
		return
	_active = active
	queue_redraw()

func _draw() -> void:
	var radius: float = RADIUS_ACTIVE if _active else RADIUS_DEFAULT
	var color: Color = COLOR_ACTIVE if _active else COLOR_DEFAULT
	var center: Vector2 = size * 0.5
	draw_arc(center, radius, 0.0, TAU, 24, color, 2.0, true)
