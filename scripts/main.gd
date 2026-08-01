extends Node3D
## Root scene script: builds procedural ground/fence, wires UI state machine
## (START / PLAYING / PAUSED / LETTER) and connects Player <-> HUD <-> GameState.

enum GameScreenState { START, PLAYING, PAUSED, LETTER, ENDING }

const FENCE_POST_SPACING: float = 3.0
const PLOT_HALF_SIZE: float = 80.0
const POST_HEIGHT: float = 1.0

# Salman's house is ringed by a tall, gapless fence -- too tall to clear
# with the player's (deliberately short) jump alone, so getting in requires
# dragging a crate/table/sofa up against it and climbing the stack. Height
# and panel width must match PANEL_HEIGHT/PANEL_WIDTH in
# blender/fence_panel.py, which generated the visual model.
const SALMAN_FENCE_HALF: float = 7.0
const SALMAN_FENCE_HEIGHT: float = 3.2
const SALMAN_FENCE_THICKNESS: float = 0.15
const SALMAN_FENCE_PANEL_WIDTH: float = 2.0

const ROAD_LENGTH: float = PLOT_HALF_SIZE * 2.0
const ROAD_WIDTH: float = 8.0
const DASH_LENGTH: float = 2.0
const DASH_GAP: float = 2.0
const CURB_HEIGHT: float = 0.12
const CURB_WIDTH: float = 0.25

@onready var player: CharacterBody3D = $Player
@onready var hud: Control = $UI/HUD
@onready var start_screen: Control = $UI/StartScreen
@onready var pause_overlay: Control = $UI/PauseOverlay
@onready var letter_overlay: Control = $UI/LetterOverlay
@onready var ending_overlay: Control = $UI/EndingOverlay
@onready var fence_root: Node3D = $Environment/Fence
@onready var ground: StaticBody3D = $Environment/Ground
@onready var salman_house: Node3D = $SalmanHouse
@onready var salman_fence_root: Node3D = $Environment/SalmanFence
@onready var road_details_root: Node3D = $Environment/RoadDetails
@onready var salman_porch_light: OmniLight3D = $SalmanHouse/PorchLight

const WINDOW_ALERT_MESSAGES: Array[String] = [
	"💡 Свет наверху дрогнул. Кажется, теперь он знает, что вы здесь.",
	"💡 Ещё одно окно. Свет в доме стал ярче.",
	"💡 Он слышит каждый удар. Дом словно весь напрягся.",
]

var screen_state: GameScreenState = GameScreenState.START

func _ready() -> void:
	_build_fence()
	_build_salman_fence()
	_build_road_details()

	player.interactable_target_changed.connect(_on_interactable_target_changed)
	player.mouse_mode_changed.connect(_on_mouse_mode_changed)
	player.carry_state_changed.connect(_on_carry_state_changed)
	player.object_dropped.connect(_on_object_dropped)
	player.object_thrown.connect(_on_object_thrown)

	GameState.stage_changed.connect(_on_game_stage_changed)
	GameState.windows_broken_changed.connect(_on_windows_broken_changed)

	start_screen.visible = true
	pause_overlay.visible = false
	letter_overlay.visible = false
	ending_overlay.visible = false
	hud.visible = false

	get_tree().paused = true
	player.set_input_captured(false)

func _process(_delta: float) -> void:
	# Infinite-looking ground: recenter the (large but finite) ground plane
	# under the player every frame instead of using a truly unbounded mesh,
	# which would eventually hit floating-point precision issues far from
	# the origin. The plane's half-size exceeds the fog draw distance, so
	# its edge is never visible regardless of how far the player walks.
	ground.global_position.x = player.global_position.x
	ground.global_position.z = player.global_position.z

func _build_fence() -> void:
	# Procedural perimeter fence: looping is far simpler and more robust than
	# hand-placing dozens of post/rail nodes in the .tscn file.
	var post_mesh: BoxMesh = BoxMesh.new()
	post_mesh.size = Vector3(0.12, POST_HEIGHT, 0.12)
	var post_material: StandardMaterial3D = StandardMaterial3D.new()
	post_material.albedo_color = Color(0.32, 0.24, 0.18)
	post_mesh.material = post_material

	var points: Array[Vector3] = []
	var steps: int = int((PLOT_HALF_SIZE * 2.0) / FENCE_POST_SPACING)
	for i in range(steps + 1):
		var t: float = -PLOT_HALF_SIZE + i * FENCE_POST_SPACING
		points.append(Vector3(t, 0.0, -PLOT_HALF_SIZE))
		points.append(Vector3(t, 0.0, PLOT_HALF_SIZE))
		points.append(Vector3(-PLOT_HALF_SIZE, 0.0, t))
		points.append(Vector3(PLOT_HALF_SIZE, 0.0, t))

	for point: Vector3 in points:
		var post: MeshInstance3D = MeshInstance3D.new()
		post.mesh = post_mesh
		post.position = point + Vector3(0.0, POST_HEIGHT * 0.5, 0.0)
		var body: StaticBody3D = StaticBody3D.new()
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box_shape: BoxShape3D = BoxShape3D.new()
		box_shape.size = post_mesh.size
		shape.shape = box_shape
		body.add_child(shape)
		post.add_child(body)
		fence_root.add_child(post)

func _build_salman_fence() -> void:
	# A closed ring (no gate) of tiled metal fence-panel models around
	# Salman's house -- too tall to clear with the player's (deliberately
	# short) jump alone, so getting in requires dragging a crate/table/sofa
	# up against it and climbing the stack. The visible geometry is the
	# fence_panel.glb model (bars with real peek-through gaps); collision
	# stays a separate plain solid box per side underneath it, same as the
	# houses -- decoupled from the visual so gaps between bars can't
	# actually be squeezed through.
	var half: float = SALMAN_FENCE_HALF
	var t: float = SALMAN_FENCE_THICKNESS
	var h: float = SALMAN_FENCE_HEIGHT
	var panel_width: float = SALMAN_FENCE_PANEL_WIDTH
	var center: Vector3 = salman_house.position
	var panel_scene: PackedScene = load("res://assets/models/fence_panel.glb")

	var side_length: float = half * 2.0
	var panel_count: int = int(round(side_length / panel_width))

	# Each side: 2D start corner (x,z), 2D run direction, yaw so the panel's
	# local X (width) axis lies along that direction.
	var sides: Array[Dictionary] = [
		{"start": Vector2(-half, half), "dir": Vector2(1.0, 0.0), "yaw": 0.0},
		{"start": Vector2(-half, -half), "dir": Vector2(1.0, 0.0), "yaw": 0.0},
		{"start": Vector2(half, -half), "dir": Vector2(0.0, 1.0), "yaw": PI * 0.5},
		{"start": Vector2(-half, -half), "dir": Vector2(0.0, 1.0), "yaw": PI * 0.5},
	]

	# The custom-built models (this pipeline's Blender export) all need this
	# same fixed correction for Blender's Z-up vs. Godot's Y-up -- baked
	# directly into every other model's .tscn transform, but the fence
	# panels are instanced procedurally here instead of placed in a .tscn,
	# so it has to be applied in code. Composed as (yaw * fix) so the panel
	# is corrected upright first, then rotated to face along its wall.
	var axis_fix: Basis = Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, -4.371139e-08, 1.0), Vector3(0.0, -1.0, -4.371139e-08))

	for side: Dictionary in sides:
		var start: Vector2 = side["start"]
		var dir: Vector2 = side["dir"]
		for i in range(panel_count):
			var pos2: Vector2 = start + dir * panel_width * (i + 0.5)
			var panel: Node3D = panel_scene.instantiate()
			var panel_basis: Basis = Basis(Vector3.UP, side["yaw"]) * axis_fix
			var panel_origin: Vector3 = center + Vector3(pos2.x, 0.0, pos2.y)
			panel.transform = Transform3D(panel_basis, panel_origin)
			salman_fence_root.add_child(panel)

	var segments: Array[Dictionary] = [
		{"size": Vector3(half * 2.0 + t, h, t), "offset": Vector3(0.0, h * 0.5, half)},
		{"size": Vector3(half * 2.0 + t, h, t), "offset": Vector3(0.0, h * 0.5, -half)},
		{"size": Vector3(t, h, half * 2.0 + t), "offset": Vector3(half, h * 0.5, 0.0)},
		{"size": Vector3(t, h, half * 2.0 + t), "offset": Vector3(-half, h * 0.5, 0.0)},
	]

	for seg: Dictionary in segments:
		var size: Vector3 = seg["size"]
		var body: StaticBody3D = StaticBody3D.new()
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box_shape: BoxShape3D = BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.add_child(shape)
		body.position = center + seg["offset"]
		salman_fence_root.add_child(body)

func _build_road_details() -> void:
	# Dashed center line + curbs generated procedurally along the whole
	# (now much longer) road, rather than hand-placed segments -- matches
	# the same reasoning as _build_fence: a 160m road would need dozens of
	# hand-authored dash nodes otherwise.
	var dash_mesh: BoxMesh = BoxMesh.new()
	dash_mesh.size = Vector3(0.15, 0.02, DASH_LENGTH)
	var dash_material: StandardMaterial3D = StandardMaterial3D.new()
	dash_material.albedo_color = Color(0.9, 0.9, 0.85)
	dash_mesh.material = dash_material

	var step: float = DASH_LENGTH + DASH_GAP
	var half_len: float = ROAD_LENGTH * 0.5
	var z: float = -half_len + DASH_LENGTH * 0.5
	while z < half_len:
		var dash: MeshInstance3D = MeshInstance3D.new()
		dash.mesh = dash_mesh
		dash.position = Vector3(0.0, 0.03, z)
		road_details_root.add_child(dash)
		z += step

	var curb_mesh: BoxMesh = BoxMesh.new()
	curb_mesh.size = Vector3(CURB_WIDTH, CURB_HEIGHT, ROAD_LENGTH)
	var curb_material: StandardMaterial3D = StandardMaterial3D.new()
	curb_material.albedo_color = Color(0.55, 0.54, 0.5)
	curb_mesh.material = curb_material

	for side in [-1.0, 1.0]:
		var curb: MeshInstance3D = MeshInstance3D.new()
		curb.mesh = curb_mesh
		curb.position = Vector3(side * (ROAD_WIDTH * 0.5 + CURB_WIDTH * 0.5), CURB_HEIGHT * 0.5, 0.0)
		road_details_root.add_child(curb)

func _on_interactable_target_changed(has_target: bool) -> void:
	hud.set_interactable(has_target)

func _on_carry_state_changed(carrying: bool) -> void:
	hud.set_carrying(carrying)
	if carrying:
		hud.show_toast("🫳 В руках: ящик.")

func _on_object_dropped() -> void:
	hud.show_toast("Ящик опущен.")

func _on_object_thrown() -> void:
	hud.show_toast("💥 Брошено.")

func _on_mouse_mode_changed(captured: bool) -> void:
	if captured:
		return
	# Mouse became visible mid-game (Escape pressed): show pause overlay,
	# unless a more specific overlay (start/letter) is already in control.
	if screen_state == GameScreenState.PLAYING:
		screen_state = GameScreenState.PAUSED
		pause_overlay.visible = true
		get_tree().paused = true

func _on_mailbox_opened() -> void:
	screen_state = GameScreenState.LETTER
	player.set_input_captured(false)
	get_tree().paused = true

func _on_windows_broken_changed(count: int) -> void:
	# Salman's porch light escalates from its dim "off" green-grey toward an
	# angry red as more windows break -- a light-touch reactive cue (no full
	# AI/pathfinding neighbor in scope) that the house is "noticing" the
	# player, in the spirit of Hello Neighbor's escalating alertness.
	var t: float = clamp(float(count) / 4.0, 0.0, 1.0)
	salman_porch_light.light_color = Color(0.55, 0.65, 0.6).lerp(Color(0.9, 0.1, 0.08), t)
	salman_porch_light.light_energy = lerp(0.5, 2.2, t)

	var message_index: int = clamp(count - 1, 0, WINDOW_ALERT_MESSAGES.size() - 1)
	hud.show_toast(WINDOW_ALERT_MESSAGES[message_index])

func _on_game_stage_changed(new_stage: int) -> void:
	if new_stage == 3:
		# Ending text varies on how aggressively the player broke in --
		# GameState.windows_broken (out of the 6 breakable panes on Salman's
		# house) replaces the old lore-note-completion check as the ending's
		# branching condition.
		var aggressive: bool = GameState.windows_broken >= 4
		ending_overlay.show_ending(aggressive)
		screen_state = GameScreenState.ENDING
		player.set_input_captured(false)
		get_tree().paused = true

func _on_start_screen_clicked() -> void:
	if screen_state != GameScreenState.START:
		return
	screen_state = GameScreenState.PLAYING
	start_screen.visible = false
	hud.visible = true
	get_tree().paused = false
	player.set_input_captured(true)

func _on_pause_overlay_clicked() -> void:
	if screen_state != GameScreenState.PAUSED:
		return
	screen_state = GameScreenState.PLAYING
	pause_overlay.visible = false
	get_tree().paused = false
	player.set_input_captured(true)

func _on_letter_overlay_clicked() -> void:
	if screen_state != GameScreenState.LETTER:
		return
	screen_state = GameScreenState.PLAYING
	letter_overlay.visible = false
	get_tree().paused = false
	player.set_input_captured(true)

func _on_ending_overlay_clicked() -> void:
	if screen_state != GameScreenState.ENDING:
		return
	# Ending doesn't end the game -- the player can keep exploring
	# afterward, so this just resumes play like any other overlay.
	screen_state = GameScreenState.PLAYING
	ending_overlay.visible = false
	get_tree().paused = false
	player.set_input_captured(true)
