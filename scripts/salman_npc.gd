extends CharacterBody3D
## Salman himself. Always knows exactly where the player is (state starts
## and stays ALERT -- no FOV/line-of-sight detection gate) and continuously
## closes distance. WANDER/waypoint code is left in place since
## _return_state can still fall back to it, but nothing currently puts him
## there from the start.
##
## ANIMATION: the source model (blender/rig_salman.py output) has no
## armature/keyframes -- it's rigid body parts on pivot Empties (HipL/HipR/
## ShoulderL/ShoulderR/Neck). Walk/idle motion is driven procedurally here
## by rotating those pivots each frame, which is far more robust than
## importing baked animation through this headless Blender pipeline.
##
## WANDER WAYPOINTS: kept on the road centerline (x near 0) well clear of
## both house footprints and Salman's own solid, gate-less fence, since
## movement here is straight-line-to-target with no obstacle avoidance --
## a waypoint on the wrong side of a wall would leave him stuck pushing
## against it forever.

const WALK_SPEED: float = 3.4
const APPROACH_SPEED: float = 3.2
const ARRIVE_DISTANCE: float = 1.0
const LEG_SWING: float = deg_to_rad(28.0)
const ARM_SWING: float = deg_to_rad(22.0)
const IDLE_BOB_HEIGHT: float = 0.03
const TURN_SPEED: float = deg_to_rad(160.0)

# Catch: once he closes to this range, he lunges (arms thrust up/forward)
# and stays locked on the player for CATCH_DURATION before backing off
# into a short cooldown and returning to wander. No hard game-over/capture
# system exists elsewhere in the project, so this is the "consequence" --
# a jump-scare beat with a toast, not a fail state.
const CATCH_DISTANCE: float = 1.4
const CATCH_DURATION: float = 1.3
const CATCH_ARM_ANGLE: float = deg_to_rad(-125.0)

const GRAVITY: float = 9.8

# Jumping: checked periodically (not every physics frame, which at ~60fps
# would turn a "35% chance" into constant hopping) rather than continuously.
# Deliberately more likely to jump near a crate/prop while chasing --
# per the design call here, the corner-collision "boost" the player can get
# by jumping into a crate corner is a real (untouched, not a scripted
# event) emergent quirk of the physics engine, not something to special-
# case in code. Biasing Salman to jump near crates just means he's exposed
# to the same physics as the player and can benefit from it too, same as
# they can.
const JUMP_VELOCITY: float = 7.0
const JUMP_CHECK_INTERVAL: float = 0.6
const JUMP_COOLDOWN: float = 0.7
const CRATE_JUMP_RADIUS: float = 2.0
const OBSTACLE_CHECK_DISTANCE: float = 1.0
const TALL_OBSTACLE_CHECK_HEIGHT: float = 2.4

# Corner-fling solve: if the low check (OBSTACLE_CHECK_DISTANCE at chest
# height) finds something AND the same ray repeated near his max jump
# height also hits, the obstacle is taller than he can just hop -- so
# instead he goes and gets a crate (reusing prop.gd's own interact()/
# drop(), the same freeze/collision toggle the player's carry system
# uses), walks it to the obstacle's base, drops it, and jumps into the
# corner where it lands. Not a scripted teleport-to-victory: the actual
# boost is still just Jolt's real corner-collision behavior, same as the
# player gets -- this only handles the "notice a wall is too tall, fetch
# a box" decision-making around it.
const CRATE_SEARCH_RADIUS: float = 20.0
const CRATE_REACH_DISTANCE: float = 1.0
const CARRY_HEIGHT: float = 1.0
const CARRY_FORWARD: float = 0.9

# Charge: after placing the crate, he backs off for a run-up and charges
# an offset point at one of the crate's corners (not its face-center) at
# high speed before jumping -- an angled, high-speed corner hit is what
# actually triggers the collision-response "fling" (a real emergent Jolt
# behavior, not scripted), so a flat walk-up-and-hop wouldn't reliably
# reproduce it.
const CHARGE_SPEED: float = 6.0
const RUNUP_DISTANCE: float = 3.0
const CRATE_HALF_SIZE: float = 0.45
const CHARGE_TIMEOUT: float = 4.0
const SOLVE_TIMEOUT: float = 10.0

# Throwing: infinite ammo, no stock to track -- just a cooldown. Reuses the
# same pickupable crate/trash-bin/trash-bag scenes the player can carry, so
# a thrown object that lands is itself then just an ordinary prop.
const THROW_COOLDOWN: float = 2.5
const THROW_IMPULSE: float = 14.0
const THROW_MIN_RANGE: float = 2.5
const AMMO_SCENES: Array[String] = [
	"res://scenes/Prop.tscn",
	"res://scenes/TrashBinProp.tscn",
	"res://scenes/TrashBagProp.tscn",
]

const WAYPOINTS: Array[Vector3] = [
	Vector3(0, 0, 20), Vector3(0, 0, -20), Vector3(0, 0, 50), Vector3(0, 0, -50),
	Vector3(0, 0, 0), Vector3(-2, 0, 15), Vector3(2, 0, -15), Vector3(0, 0, 35),
]

enum State { WANDER, ALERT, CATCH, FETCH_CRATE, DELIVER_CRATE, CHARGE_CRATE }

@onready var model: Node3D = $Model

# Found by name rather than a fixed $Model/HipL-style path: the exact
# nesting depth Godot's glTF importer produces for the rig (built in
# blender/rig_salman.py as SalmanRig > HipL/HipR/ShoulderL/ShoulderR/Neck)
# didn't match what a hardcoded path assumed, throwing "null instance" on
# first use. A name search is robust to that regardless of how deep the
# importer nests things.
var hip_l: Node3D
var hip_r: Node3D
var shoulder_l: Node3D
var shoulder_r: Node3D

var state: State = State.WANDER
var target_point: Vector3 = Vector3.ZERO
var walk_cycle: float = 0.0
var _player: Node3D = null
var _catch_timer: float = 0.0
var _jump_check_timer: float = 0.0
var _jump_cooldown_timer: float = 0.0
var _throw_cooldown_timer: float = 0.0
var _thrown_before: bool = false
var _carried_crate: RigidBody3D = null
var _target_crate: Node3D = null
var _obstacle_solve_target: Vector3 = Vector3.ZERO
var _return_state: State = State.WANDER
var _wall_normal: Vector3 = Vector3.FORWARD
var _wall_tangent: Vector3 = Vector3.RIGHT
var _runup_point: Vector3 = Vector3.ZERO
var _charge_target: Vector3 = Vector3.ZERO
var _placed_crate: Node3D = null
var _corner_sign: float = 1.0
var _charge_phase: int = 0
var _charge_timer: float = 0.0
var _solve_timer: float = 0.0

func _ready() -> void:
	add_to_group("salman_npc")
	_player = get_tree().get_first_node_in_group("player")
	hip_l = _find_by_name(model, "HipL")
	hip_r = _find_by_name(model, "HipR")
	shoulder_l = _find_by_name(model, "ShoulderL")
	shoulder_r = _find_by_name(model, "ShoulderR")
	# Always knows where the player is -- no FOV/line-of-sight detection to
	# pass, he's simply always tracking and closing distance from the
	# start. WANDER/detection code is left in place (harmless, just never
	# entered from here) rather than deleted, since _return_state can still
	# fall back to it in principle.
	state = State.ALERT

func _find_by_name(node: Node, target_name: String) -> Node3D:
	if node.name == target_name:
		return node as Node3D
	for child in node.get_children():
		var found: Node3D = _find_by_name(child, target_name)
		if found != null:
			return found
	return null

func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")

	_jump_cooldown_timer = max(0.0, _jump_cooldown_timer - delta)
	_throw_cooldown_timer = max(0.0, _throw_cooldown_timer - delta)
	_jump_check_timer -= delta
	if _jump_check_timer <= 0.0:
		_jump_check_timer = JUMP_CHECK_INTERVAL
		_maybe_jump()

	# Overall safety net for the whole fetch -> deliver -> charge sequence:
	# any individual sub-phase could in principle get stuck (fetch target
	# unreachable, delivery spot itself blocked, etc.) even with the
	# per-phase checks each already has. A single top-level timeout that
	# aborts the entire attempt (dropping the crate if still carried) is
	# simpler than trying to anticipate every way a sub-phase could stall.
	var was_solving: bool = state == State.FETCH_CRATE or state == State.DELIVER_CRATE or state == State.CHARGE_CRATE
	if was_solving:
		_solve_timer += delta
		if _solve_timer > SOLVE_TIMEOUT:
			if _carried_crate != null and _carried_crate.has_method("drop"):
				_carried_crate.drop()
			_carried_crate = null
			_target_crate = null
			state = _return_state
			_solve_timer = 0.0
	else:
		_solve_timer = 0.0

	match state:
		State.WANDER:
			_process_wander(delta)
		State.ALERT:
			_process_alert(delta)
		State.CATCH:
			_process_catch(delta)
		State.FETCH_CRATE:
			_process_fetch_crate(delta)
		State.DELIVER_CRATE:
			_process_deliver_crate(delta)
		State.CHARGE_CRATE:
			_process_charge_crate(delta)

	# Obstacle handling: look ahead in the direction he's actually moving,
	# BEFORE he ever collides with it (a forward raycast, rather than
	# reacting to a collision that already happened, which earlier
	# attempts -- is_on_wall(), velocity/position "am I stuck" checks --
	# kept missing or reacting to a beat late). A second, higher check
	# distinguishes a crate-height obstacle (just hop it) from something
	# taller than his jump can clear (go fetch a crate instead).
	var solving: bool = state == State.FETCH_CRATE or state == State.DELIVER_CRATE or state == State.CHARGE_CRATE
	if not solving and state != State.CATCH and is_on_floor() and _jump_cooldown_timer <= 0.0:
		var obstacle_point: Vector3 = _obstacle_ahead()
		if obstacle_point != Vector3.INF:
			if _obstacle_too_tall_ahead():
				_begin_crate_solve(obstacle_point)
			else:
				velocity.y = JUMP_VELOCITY
				_jump_cooldown_timer = JUMP_COOLDOWN

	move_and_slide()
	_animate(delta)

func _obstacle_ahead() -> Vector3:
	var move_dir: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if move_dir.length() < 0.3:
		return Vector3.INF
	move_dir = move_dir.normalized()
	return _raycast_ahead(move_dir, 0.5, OBSTACLE_CHECK_DISTANCE)

func _obstacle_too_tall_ahead() -> bool:
	var move_dir: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if move_dir.length() < 0.3:
		return false
	move_dir = move_dir.normalized()
	return _raycast_ahead(move_dir, TALL_OBSTACLE_CHECK_HEIGHT, OBSTACLE_CHECK_DISTANCE) != Vector3.INF

func _raycast_ahead(move_dir: Vector3, height: float, distance: float) -> Vector3:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from: Vector3 = global_position + Vector3.UP * height
	var to: Vector3 = from + move_dir * distance
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	var result: Dictionary = space_state.intersect_ray(query)
	if result.has("collider") and result["collider"] != _player:
		return result.get("position", to)
	return Vector3.INF

func _begin_crate_solve(obstacle_point: Vector3) -> void:
	var crate: Node3D = _find_nearby_crate(CRATE_SEARCH_RADIUS)
	if crate == null:
		# No crate anywhere nearby -- fall back to just trying the jump;
		# won't clear it, but better than standing frozen forever.
		velocity.y = JUMP_VELOCITY
		_jump_cooldown_timer = JUMP_COOLDOWN
		return
	_return_state = state
	_target_crate = crate
	# Place the crate a little in front of the obstacle's hit point (on
	# his side of it) rather than exactly at it, so he approaches and
	# jumps INTO its near corner instead of the wall itself.
	_wall_normal = (global_position - obstacle_point)
	_wall_normal.y = 0.0
	_wall_normal = _wall_normal.normalized() if _wall_normal.length() > 0.01 else Vector3.FORWARD
	_wall_tangent = Vector3(-_wall_normal.z, 0.0, _wall_normal.x)
	_obstacle_solve_target = obstacle_point + _wall_normal * 0.6
	state = State.FETCH_CRATE

func _process_fetch_crate(delta: float) -> void:
	if _target_crate == null or not _target_crate.is_inside_tree():
		_target_crate = null
		state = _return_state
		return
	var to_crate: Vector3 = _target_crate.global_position - global_position
	to_crate.y = 0.0
	var dist: float = to_crate.length()

	if dist < CRATE_REACH_DISTANCE:
		if _target_crate.has_method("interact"):
			_target_crate.interact()
		_carried_crate = _target_crate as RigidBody3D
		_target_crate = null
		state = State.DELIVER_CRATE
		return

	var dir: Vector3 = to_crate.normalized()
	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	_face_direction(dir, delta)

func _process_deliver_crate(delta: float) -> void:
	if _carried_crate == null or not _carried_crate.is_inside_tree():
		_carried_crate = null
		state = _return_state
		return

	var to_target: Vector3 = _obstacle_solve_target - global_position
	to_target.y = 0.0
	var dist: float = to_target.length()

	if dist < 0.5:
		# Drop it right where he's standing (the obstacle base), then set
		# up the run-up/charge instead of jumping immediately from a dead
		# stop -- a corner hit with real momentum behind it is what
		# actually produces the fling. Keep a reference to the placed
		# crate (not just a one-time position snapshot): once unfrozen it
		# can settle/shift a little under gravity/physics before he
		# reaches it, and aiming at a stale position could miss the corner
		# entirely.
		var drop_pos: Vector3 = _carried_crate.global_position
		_placed_crate = _carried_crate
		if _carried_crate.has_method("drop"):
			_carried_crate.drop()
		_carried_crate = null

		_corner_sign = 1.0 if randf() < 0.5 else -1.0
		_runup_point = drop_pos + _wall_normal * RUNUP_DISTANCE - _wall_tangent * _corner_sign * 1.2
		_charge_phase = 0
		_charge_timer = 0.0
		state = State.CHARGE_CRATE
		return

	var dir: Vector3 = to_target.normalized()
	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	_face_direction(dir, delta)

	# Carry position: held out in front, matching where the player's own
	# CARRY_FORWARD/CARRY_UP offsets put a held prop (player.gd), just
	# simpler since there's no camera basis to match here.
	_carried_crate.global_position = global_position \
		+ (-global_transform.basis.z) * CARRY_FORWARD + Vector3.UP * CARRY_HEIGHT

func _process_charge_crate(delta: float) -> void:
	_charge_timer += delta
	if _charge_timer > CHARGE_TIMEOUT or _placed_crate == null or not _placed_crate.is_inside_tree():
		# Safety net: got stuck getting into position (e.g. the run-up spot
		# itself is blocked), or the crate is gone -- give up cleanly
		# rather than loop forever.
		_placed_crate = null
		state = _return_state
		return

	# Recompute the corner target live from the crate's CURRENT position
	# every frame (not a one-time snapshot from when it was dropped) --
	# once unfrozen it can settle/roll a little under physics, and a stale
	# aim point could miss the corner it's actually sitting at by now.
	_charge_target = _placed_crate.global_position \
		+ _wall_tangent * _corner_sign * CRATE_HALF_SIZE * 0.9 \
		- _wall_normal * (CRATE_HALF_SIZE * 0.3)

	var goal: Vector3 = _runup_point if _charge_phase == 0 else _charge_target
	var to_goal: Vector3 = goal - global_position
	to_goal.y = 0.0
	var dist: float = to_goal.length()

	if _charge_phase == 0 and dist < 0.6:
		_charge_phase = 1
		return

	if _charge_phase == 1 and dist < 0.55:
		# Corner hit: jump while still carrying full charge momentum into
		# the crate's edge. Tightened from the original 0.9 trigger --
		# that fired before actual contact, turning it into a normal jump
		# near the crate rather than an actual collision with it. Whatever
		# happens next is genuine Jolt collision response, not scripted --
		# same physics the player gets.
		velocity.y = JUMP_VELOCITY
		_jump_cooldown_timer = JUMP_COOLDOWN
		_placed_crate = null
		state = _return_state
		return

	var dir: Vector3 = to_goal.normalized() if dist > 0.01 else -global_transform.basis.z
	var speed: float = WALK_SPEED if _charge_phase == 0 else CHARGE_SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	_face_direction(dir, delta)

func _process_wander(delta: float) -> void:
	var to_target: Vector3 = target_point - global_position
	to_target.y = 0.0
	if to_target.length() < ARRIVE_DISTANCE:
		_pick_new_waypoint()
		return

	var dir: Vector3 = to_target.normalized()
	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	_face_direction(dir, delta)

func _process_alert(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if _player == null:
		return
	var to_player: Vector3 = _player.global_position - global_position
	to_player.y = 0.0
	var dist: float = to_player.length()

	# No LOSE_RANGE give-up anymore -- he always knows where the player is
	# and never stops closing distance, regardless of how far away/behind
	# walls they are.
	var dir: Vector3 = to_player.normalized() if dist > 0.01 else Vector3.FORWARD
	_face_direction(dir, delta)

	if dist < CATCH_DISTANCE:
		state = State.CATCH
		_catch_timer = 0.0
		velocity.x = 0.0
		velocity.z = 0.0
		var uis: Array[Node] = get_tree().get_nodes_in_group("toast_ui")
		for ui: Node in uis:
			if ui.has_method("show_toast"):
				ui.show_toast("😱 Он вас поймал!")
		return

	# Otherwise close the distance -- fast enough that standing still or
	# just walking away isn't safe, but a sprinting player can still outrun
	# him (APPROACH_SPEED is comfortably below the player's sprint speed).
	velocity.x = dir.x * APPROACH_SPEED
	velocity.z = dir.z * APPROACH_SPEED

	if dist >= THROW_MIN_RANGE:
		_maybe_throw()

func _process_catch(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if _player != null:
		var to_player: Vector3 = _player.global_position - global_position
		to_player.y = 0.0
		if to_player.length() > 0.01:
			_face_direction(to_player.normalized(), delta)

	_catch_timer += delta
	if _catch_timer >= CATCH_DURATION:
		_restart_game()

func _restart_game() -> void:
	# Getting caught restarts the run. GameState is an autoload and
	# survives reload_current_scene() on its own, so it needs an explicit
	# reset -- otherwise stage/windows_broken would carry over into what's
	# supposed to be a fresh attempt.
	GameState.reset()
	get_tree().reload_current_scene()

func _maybe_jump() -> void:
	if not is_on_floor() or _jump_cooldown_timer > 0.0:
		return
	if state == State.CATCH:
		return
	var near_crate: bool = _find_nearby_crate(CRATE_JUMP_RADIUS) != null
	var chance: float = 0.03
	if state == State.ALERT:
		chance = 0.9 if near_crate else 0.35
	if randf() < chance:
		velocity.y = JUMP_VELOCITY
		_jump_cooldown_timer = JUMP_COOLDOWN

func _find_nearby_crate(max_dist: float) -> Node3D:
	# Prefers an actual crate (Prop.tscn, tagged "crate_prop") over any
	# other carryable prop -- a uniform cube gives a clean, predictable
	# corner to aim the charge at for the fling attempt, unlike a trash
	# bin/bag's rounder collision shape. Falls back to anything carryable
	# if no crate is in range (still needed for a normal jump nearby, or
	# if this obstacle attempt just has no crate around at all).
	var crate: Node3D = _find_nearest_in_group("crate_prop", max_dist)
	if crate != null:
		return crate
	return _find_nearest_in_group("carryable", max_dist)

func _find_nearest_in_group(group: String, max_dist: float) -> Node3D:
	var closest: Node3D = null
	var closest_dist: float = max_dist
	for node in get_tree().get_nodes_in_group(group):
		if node is Node3D:
			var d: float = global_position.distance_to((node as Node3D).global_position)
			if d < closest_dist:
				closest_dist = d
				closest = node
	return closest

func _maybe_throw() -> void:
	if _throw_cooldown_timer > 0.0 or _player == null:
		return
	_throw_cooldown_timer = THROW_COOLDOWN

	var ammo_path: String = AMMO_SCENES[randi() % AMMO_SCENES.size()]
	var ammo_scene: PackedScene = load(ammo_path)
	var proj: RigidBody3D = ammo_scene.instantiate()
	get_parent().add_child(proj)

	var spawn_pos: Vector3 = global_position + Vector3.UP * 1.4 + (-global_transform.basis.z) * 0.6
	proj.global_position = spawn_pos

	var to_player: Vector3 = (_player.global_position + Vector3.UP * 0.9) - spawn_pos
	var horizontal: Vector3 = Vector3(to_player.x, 0.0, to_player.z)
	var horiz_dist: float = horizontal.length()
	var dir: Vector3 = horizontal.normalized() if horiz_dist > 0.01 else -global_transform.basis.z
	proj.linear_velocity = dir * THROW_IMPULSE + Vector3.UP * clamp(horiz_dist * 0.35, 2.0, 6.0)
	proj.angular_velocity = Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))

	if not _thrown_before:
		_thrown_before = true
		var uis: Array[Node] = get_tree().get_nodes_in_group("toast_ui")
		for ui: Node in uis:
			if ui.has_method("show_toast"):
				ui.show_toast("📦 Он бросил в вас что-то!")


func _pick_new_waypoint() -> void:
	target_point = WAYPOINTS[randi() % WAYPOINTS.size()]

func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(dir.x, dir.z) + PI
	rotation.y = _rotate_yaw_toward(rotation.y, target_yaw, TURN_SPEED * delta)

func _animate(delta: float) -> void:
	if hip_l == null or hip_r == null or shoulder_l == null or shoulder_r == null:
		# Limb pivots weren't found by name (unexpected import structure) --
		# skip limb animation rather than crash; he'll still walk around
		# and detect the player, just without the walk cycle.
		return
	if state == State.CATCH:
		# Snap (not lerp) into the lunge pose for a sharp, startling beat
		# rather than a smooth wind-up.
		shoulder_l.rotation.x = CATCH_ARM_ANGLE
		shoulder_r.rotation.x = CATCH_ARM_ANGLE
		hip_l.rotation.x = lerp(hip_l.rotation.x, 0.0, delta * 10.0)
		hip_r.rotation.x = lerp(hip_r.rotation.x, 0.0, delta * 10.0)
		return

	var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
	if horizontal_speed > 0.05:
		walk_cycle += delta * horizontal_speed * 2.2
		var swing: float = sin(walk_cycle)
		hip_l.rotation.x = swing * LEG_SWING
		hip_r.rotation.x = -swing * LEG_SWING
		shoulder_l.rotation.x = -swing * ARM_SWING
		shoulder_r.rotation.x = swing * ARM_SWING
		model.position.y = abs(sin(walk_cycle)) * IDLE_BOB_HEIGHT
	else:
		hip_l.rotation.x = lerp(hip_l.rotation.x, 0.0, delta * 6.0)
		hip_r.rotation.x = lerp(hip_r.rotation.x, 0.0, delta * 6.0)
		shoulder_l.rotation.x = lerp(shoulder_l.rotation.x, 0.0, delta * 6.0)
		shoulder_r.rotation.x = lerp(shoulder_r.rotation.x, 0.0, delta * 6.0)
		walk_cycle += delta * 1.4
		model.position.y = abs(sin(walk_cycle)) * IDLE_BOB_HEIGHT * 0.4

func _rotate_yaw_toward(from: float, to: float, max_delta: float) -> float:
	var diff: float = wrapf(to - from, -PI, PI)
	if abs(diff) <= max_delta:
		return from + diff
	return from + sign(diff) * max_delta
