extends StaticBody3D
## A glass pane that can be broken two ways: interact with it directly (E),
## or throw a carryable prop at it hard enough (ImpactZone child Area3D
## watches for fast-moving "carryable" bodies passing through). Breaking
## hides the pane, disables its collision so the opening becomes passable,
## and scatters a few small shard RigidBody3Ds for visual payoff.

signal broken()

const IMPACT_SPEED_THRESHOLD: float = 3.0
const SHARD_COUNT: int = 6
const SHARD_LIFETIME: float = 4.0

@onready var pane: MeshInstance3D = $Pane
@onready var pane_collision: CollisionShape3D = $CollisionShape3D
@onready var impact_zone: Area3D = $ImpactZone

var _broken: bool = false

func _ready() -> void:
	add_to_group("interactable")
	impact_zone.body_entered.connect(_on_impact_body_entered)

func interact() -> void:
	_trigger_break()

func _on_impact_body_entered(body: Node3D) -> void:
	if _broken:
		return
	if body is RigidBody3D and body.is_in_group("carryable"):
		var speed: float = (body as RigidBody3D).linear_velocity.length()
		if speed >= IMPACT_SPEED_THRESHOLD:
			_trigger_break()

func _trigger_break() -> void:
	if _broken:
		return
	_broken = true
	# Area3D.body_entered fires mid-physics-step while the physics server is
	# still flushing; reading global_position/global_transform or touching
	# the tree synchronously from inside that callback hit
	# "Condition !is_inside_tree()" errors. Fix: capture this node's world
	# transform HERE (while it's definitely valid, from either call site --
	# interact() is called from _physics_process, also safe) and pass it
	# through explicitly, so the deferred call never needs to read `self`'s
	# tree-dependent state again -- eliminates the crash class entirely
	# rather than just papering over one timing case.
	var origin: Vector3 = global_position
	var outward: Vector3 = -global_transform.basis.z
	call_deferred("_do_break", origin, outward)

func _do_break(origin: Vector3, outward: Vector3) -> void:
	if not is_inside_tree():
		return
	pane_collision.set_deferred("disabled", true)
	_play_shatter_animation()
	_spawn_shards(origin, outward)
	broken.emit()
	GameState.register_window_broken()

	var uis: Array[Node] = get_tree().get_nodes_in_group("toast_ui")
	for ui: Node in uis:
		if ui.has_method("show_toast"):
			ui.show_toast("💥 Стекло разбито.")

func _play_shatter_animation() -> void:
	# Quick burst-and-fade instead of an instant disappear: the pane snaps
	# slightly outward and shrinks while fading out, reading as a crack/
	# shatter over a couple of frames before the flying shard pieces (below)
	# take over selling the effect. Uses local transform on the Pane child,
	# which doesn't require tree membership.
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(pane, "scale", Vector3(1.4, 1.4, 1.4), 0.12)
	tween.tween_property(pane, "position", pane.position - pane.transform.basis.z * 0.15, 0.12)
	var mat: StandardMaterial3D = pane.get_surface_override_material(0)
	if mat != null:
		tween.tween_property(mat, "albedo_color:a", 0.0, 0.15)
	tween.chain().tween_callback(func() -> void: pane.visible = false)

func _spawn_shards(origin: Vector3, outward: Vector3) -> void:
	var shard_mesh: BoxMesh = BoxMesh.new()
	shard_mesh.size = Vector3(0.1, 0.1, 0.01)
	var shard_material: StandardMaterial3D = StandardMaterial3D.new()
	shard_material.albedo_color = Color(0.6, 0.75, 0.8, 0.55)
	shard_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_mesh.material = shard_material

	var parent: Node = get_parent()
	if parent == null:
		return

	for i in range(SHARD_COUNT):
		var shard: RigidBody3D = RigidBody3D.new()
		var mesh_instance: MeshInstance3D = MeshInstance3D.new()
		mesh_instance.mesh = shard_mesh
		shard.add_child(mesh_instance)

		var shape: CollisionShape3D = CollisionShape3D.new()
		var box_shape: BoxShape3D = BoxShape3D.new()
		box_shape.size = shard_mesh.size
		shape.shape = box_shape
		shard.add_child(shape)

		parent.add_child(shard)
		shard.global_position = origin + Vector3(
			randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.05, 0.05)
		)
		shard.linear_velocity = outward.normalized() * randf_range(1.0, 2.5) \
			+ Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 1.0), randf_range(-1.0, 1.0))
		shard.angular_velocity = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))

		var timer: Timer = Timer.new()
		timer.wait_time = SHARD_LIFETIME
		timer.one_shot = true
		shard.add_child(timer)
		timer.timeout.connect(shard.queue_free)
		timer.start()
