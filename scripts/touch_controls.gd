extends Control
## Mobile on-screen controls overlay: left joystick for movement, a right-side
## drag zone for camera look, and tap/hold buttons for jump/interact/sprint/
## throw/pause. Only shown when a touchscreen is actually present -- desktop
## players never see it and keyboard/mouse input is completely unaffected,
## since the buttons drive the same Input actions the keyboard does.

@onready var joystick: Control = $Joystick
@onready var look_zone: Control = $LookZone
@onready var jump_button: Button = $JumpButton
@onready var interact_button: Button = $InteractButton
@onready var sprint_button: Button = $SprintButton
@onready var throw_button: Button = $ThrowButton
@onready var pause_button: Button = $PauseButton
@onready var flashlight_button: Button = $FlashlightButton

var _player: CharacterBody3D = null

func _ready() -> void:
	visible = DisplayServer.is_touchscreen_available()
	if not visible:
		set_process(false)
		return

	_player = get_tree().get_first_node_in_group("player")
	joystick.vector_changed.connect(_on_joystick_vector_changed)
	look_zone.look_delta.connect(_on_look_delta)

	jump_button.button_down.connect(_tap.bind("jump"))
	interact_button.button_down.connect(_tap.bind("interact"))
	throw_button.button_down.connect(_tap.bind("throw"))
	sprint_button.button_down.connect(func() -> void: Input.action_press("sprint"))
	sprint_button.button_up.connect(func() -> void: Input.action_release("sprint"))
	pause_button.pressed.connect(_on_pause_pressed)
	flashlight_button.pressed.connect(_on_flashlight_pressed)

func _tap(action: String) -> void:
	# A tap simulates one full press+release of the action so
	# is_action_just_pressed() sees exactly one frame of input, matching a
	# real keyboard press -- held sprint uses button_down/up instead (above).
	Input.action_press(action)
	await get_tree().process_frame
	Input.action_release(action)

func _on_joystick_vector_changed(value: Vector2) -> void:
	if _player != null:
		_player.touch_move_vector = value

func _on_look_delta(delta: Vector2) -> void:
	if _player != null:
		_player.apply_touch_look(delta)

func _on_pause_pressed() -> void:
	if _player != null and _player.input_active:
		_player.set_input_captured(false)

func _on_flashlight_pressed() -> void:
	if _player != null:
		_player.toggle_flashlight()
