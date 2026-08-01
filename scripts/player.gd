extends CharacterBody3D
## First-person player controller: movement, mouse-look, ladder climbing,
## interaction raycast and a simple carry system.
##
## ARCHITECTURE NOTE: carry logic lives here (in player.gd) rather than in
## prop.gd. The player already owns the camera basis needed to position a
## carried object every physics frame, so keeping the positioning math here
## avoids a two-way dependency between player and prop scripts. prop.gd only
## needs to expose interact()/drop() and stays a passive RigidBody3D.
##
## HUD COUPLING NOTE: the player does not hold a reference to the HUD/crosshair
## directly. Instead it emits signals (interactable_target_changed, mouse_mode_changed)
## that Main/HUD connect to. This keeps player.gd decoupled from UI scene structure.

signal interactable_target_changed(has_target: bool)
signal mouse_mode_changed(captured: bool)
signal carry_state_changed(carrying: bool)
signal object_dropped()
signal object_thrown()

const WALK_SPEED: float = 3.6
const SPRINT_SPEED: float = 6.5
const JUMP_VELOCITY: float = 4.5
const MOUSE_SENSITIVITY: float = 0.0025
const TOUCH_LOOK_SENSITIVITY: float = 0.004
const MAX_LOOK_UP: float = deg_to_rad(80.0)
const INTERACT_RANGE: float = 2.6
const LADDER_CLIMB_SPEED: float = 2.4
const LADDER_SNAP_SPEED: float = 6.0
const CARRY_FORWARD: float = 1.15
const CARRY_RIGHT: float = 0.62
const CARRY_UP: float = -0.42
const THROW_IMPULSE: float = 15.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray_origin: Node3D = $Head/Camera3D
@onready var flashlight: SpotLight3D = $Head/Camera3D/Flashlight

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))

var current_target: Node = null
var carried_object: RigidBody3D = null

# Master "gameplay is active" flag, decoupled from Input.mouse_mode. On
# desktop the two track each other 1:1 (captured cursor == playing). On
# touchscreens, MOUSE_MODE_CAPTURED is a desktop-only concept (cursor lock)
# that was found to break touch hit-testing entirely -- every on-screen
# button and drag zone stopped registering once gameplay set it -- so on
# touch platforms mouse_mode is left alone (always VISIBLE) and this flag
# alone gates input/physics instead.
var input_active: bool = false

# Set each frame by the on-screen joystick (TouchControls/touch_joystick.gd)
# on mobile; zero on desktop where it's simply never touched. Blended with
# the keyboard axis in _process_ground_movement rather than replacing it, so
# the same code path drives movement on both platforms.
var touch_move_vector: Vector2 = Vector2.ZERO

# Ladder state
var overlapping_ladders: Array[Area3D] = []
var current_ladder: Area3D = null
var is_on_ladder: bool = false

func _ready() -> void:
	add_to_group("player")
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	input_active = true
	mouse_mode_changed.emit(true)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		rotate_y(-motion.relative.x * MOUSE_SENSITIVITY)
		head.rotate_x(-motion.relative.y * MOUSE_SENSITIVITY)
		head.rotation.x = clamp(head.rotation.x, -MAX_LOOK_UP, MAX_LOOK_UP)

	if event.is_action_pressed("ui_cancel"):
		if input_active:
			set_input_captured(false)

func apply_touch_look(delta: Vector2) -> void:
	# Mirrors the mouse-look branch in _unhandled_input, driven by the
	# right-side touch-drag zone (TouchControls/touch_look_zone.gd) instead
	# of InputEventMouseMotion -- kept as a separate entry point since touch
	# drag deltas arrive via InputEventScreenDrag, a different event type,
	# and tend to want their own sensitivity tuning.
	if not input_active:
		return
	rotate_y(-delta.x * TOUCH_LOOK_SENSITIVITY)
	head.rotate_x(-delta.y * TOUCH_LOOK_SENSITIVITY)
	head.rotation.x = clamp(head.rotation.x, -MAX_LOOK_UP, MAX_LOOK_UP)

func set_input_captured(captured: bool) -> void:
	# Called externally (Main) after start/letter/pause overlays resolve.
	input_active = captured
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	mouse_mode_changed.emit(captured)

func toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible

func register_ladder_enter(area: Area3D) -> void:
	if area.is_in_group("ladder_zone") and not overlapping_ladders.has(area):
		overlapping_ladders.append(area)

func register_ladder_exit(area: Area3D) -> void:
	overlapping_ladders.erase(area)

func _physics_process(delta: float) -> void:
	if not input_active:
		# Gameplay input suspended while a UI overlay is in control.
		return

	if Input.is_action_just_pressed("flashlight"):
		toggle_flashlight()

	_process_ladder_state()

	if is_on_ladder:
		_process_ladder_movement(delta)
	else:
		_process_ground_movement(delta)

	move_and_slide()

	_process_interaction_raycast()
	_process_carry(delta)

func _process_ladder_state() -> void:
	var wants_climb: bool = Input.is_action_pressed("move_forward") or Input.is_action_pressed("move_back")
	if overlapping_ladders.size() > 0 and wants_climb:
		is_on_ladder = true
		current_ladder = overlapping_ladders[0]
	elif overlapping_ladders.size() == 0:
		is_on_ladder = false
		current_ladder = null
	elif is_on_ladder and not wants_climb and is_on_floor():
		# Reached the bottom and let go of movement keys: exit cleanly.
		is_on_ladder = false
		current_ladder = null

func _process_ladder_movement(delta: float) -> void:
	# Ladder mode overrides gravity entirely: while climbing, the player moves
	# along the ladder's local "up" instead of falling, and snaps toward the
	# ladder's centerline so the player doesn't drift off the rungs.
	var input_dir: float = 0.0
	if Input.is_action_pressed("move_forward"):
		input_dir += 1.0
	if Input.is_action_pressed("move_back"):
		input_dir -= 1.0

	var ladder_up: Vector3 = current_ladder.global_transform.basis.y
	velocity = ladder_up * input_dir * LADDER_CLIMB_SPEED

	var to_centerline: Vector3 = current_ladder.global_position - global_position
	to_centerline.y = 0.0
	velocity.x += to_centerline.x * LADDER_SNAP_SPEED
	velocity.z += to_centerline.z * LADDER_SNAP_SPEED

	if Input.is_action_just_pressed("jump"):
		# Jump off the ladder: push up and away from the wall.
		var away: Vector3 = -current_ladder.global_transform.basis.z
		velocity = Vector3.UP * JUMP_VELOCITY * 0.6 + away * 3.0
		is_on_ladder = false
		current_ladder = null

func _process_ground_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var input_vector: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back") + touch_move_vector
	if input_vector.length() > 1.0:
		input_vector = input_vector.normalized()
	var forward: Vector3 = -transform.basis.z
	var right: Vector3 = transform.basis.x
	var move_dir: Vector3 = (forward * -input_vector.y + right * input_vector.x)
	if move_dir.length_squared() > 0.0:
		move_dir = move_dir.normalized()

	var speed: float = SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed

func _process_interaction_raycast() -> void:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from: Vector3 = camera.global_position
	var to: Vector3 = from + (-camera.global_transform.basis.z) * INTERACT_RANGE
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	query.collision_mask = 0xFFFFFFFF
	var result: Dictionary = space_state.intersect_ray(query)

	var new_target: Node = null
	if result.has("collider"):
		var collider: Node = result["collider"]
		if collider.is_in_group("interactable") and collider.has_method("interact"):
			new_target = collider

	if new_target != current_target:
		current_target = new_target
		interactable_target_changed.emit(current_target != null)

	if Input.is_action_just_pressed("interact"):
		if carried_object != null:
			_drop_carried(false)
		elif current_target != null:
			current_target.interact()
			if current_target is RigidBody3D and current_target.has_method("interact") and current_target.is_in_group("carryable"):
				carried_object = current_target
				carry_state_changed.emit(true)

func _process_carry(delta: float) -> void:
	if carried_object == null:
		if Input.is_action_just_pressed("throw"):
			pass
		return

	var cam_basis: Basis = camera.global_transform.basis
	var target_pos: Vector3 = camera.global_position \
		+ (-cam_basis.z) * CARRY_FORWARD \
		+ cam_basis.x * CARRY_RIGHT \
		+ cam_basis.y * CARRY_UP
	carried_object.global_transform = Transform3D(cam_basis, target_pos)

	if Input.is_action_just_pressed("throw"):
		_drop_carried(true)

func _drop_carried(with_impulse: bool) -> void:
	if carried_object == null:
		return
	var obj: RigidBody3D = carried_object
	carried_object = null
	carry_state_changed.emit(false)
	if obj.has_method("drop"):
		obj.drop()
	if with_impulse:
		var cam_basis: Basis = camera.global_transform.basis
		var impulse: Vector3 = (-cam_basis.z) * THROW_IMPULSE + Vector3.UP * 1.5
		obj.linear_velocity = impulse
		obj.angular_velocity = Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
		object_thrown.emit()
	else:
		object_dropped.emit()
