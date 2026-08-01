extends Label
## Self-contained progress readout shown on the pause screen -- reads
## GameState directly rather than being pushed data, since it only needs to
## refresh while paused and shouldn't need PauseOverlay's shared
## click_overlay.gd script to know anything about game state.

func _ready() -> void:
	_refresh()
	GameState.windows_broken_changed.connect(func(_c: int) -> void: _refresh())

func _refresh() -> void:
	text = "💥 Разбито окон: %d" % GameState.windows_broken
