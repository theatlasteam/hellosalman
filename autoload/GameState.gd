extends Node
## Global game progress tracker. Stage only ever moves forward.

signal stage_changed(new_stage: int)

var stage: int = 0

signal windows_broken_changed(count: int)
var windows_broken: int = 0

func advance_stage(new_stage: int) -> void:
	# Guard against re-triggering earlier stages (e.g. re-opening a door already opened).
	if new_stage > stage:
		stage = new_stage
		stage_changed.emit(stage)

func register_window_broken() -> void:
	windows_broken += 1
	windows_broken_changed.emit(windows_broken)
