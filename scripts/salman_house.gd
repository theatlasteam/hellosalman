extends "res://scripts/house.gd"
## Extends house.gd's door-stage logic (inherited via super._ready()) and
## additionally builds real per-tier wall collision at runtime -- replacing
## the single solid BoxShape3D each tier used to have, which made the whole
## building's interior physically inaccessible no matter what was visually
## open (door, window). Collision is generated with the SAME gap math
## blender/salman_house.py uses for the visual mesh (mirrored here in
## GDScript), so walls block the player everywhere except the actual door
## and window openings.

const WALL_T: float = 0.2
const DOOR_W: float = 0.95
const WIN_W: float = 1.1
const WIN_H: float = 1.4
const SILL_H: float = 1.0

# Must mirror TIERS in blender/salman_house.py (footprint/height/door/window
# counts) so this lines up with the actual mesh.
const TIERS: Array[Dictionary] = [
	{"name": "Tier1", "w": 9.0, "d": 8.0, "h": 3.4, "door": true, "win_front": 2, "win_side": 3},
	{"name": "Tier2", "w": 7.5, "d": 7.0, "h": 3.2, "door": false, "win_front": 2, "win_side": 2},
	{"name": "Tier3", "w": 6.5, "d": 6.0, "h": 3.0, "door": false, "win_front": 2, "win_side": 2},
	{"name": "Tier4", "w": 5.5, "d": 5.0, "h": 2.8, "door": false, "win_front": 1, "win_side": 2},
	{"name": "Tier5", "w": 4.0, "d": 4.0, "h": 2.6, "door": false, "win_front": 1, "win_side": 1},
]

func _ready() -> void:
	super._ready()
	for tier_data: Dictionary in TIERS:
		_build_tier_collision(tier_data)

func _wall_gaps(length: float, height: float, door_w: float, windows: int, win_w: float, sill_h: float, win_h: float) -> Array[Vector4]:
	# Vector4 as (center_u, width, bottom, top) -- mirrors _wall_gaps() in
	# blender/salman_house.py exactly, so collision gaps line up with the
	# visual mesh's actual door/window holes.
	var gaps: Array[Vector4] = []
	if door_w > 0.0:
		gaps.append(Vector4(0.0, door_w, 0.0, height * 0.78))
	if windows > 0:
		var bay: float = length / float(windows + 1)
		var half: float = length / 2.0
		for i in range(windows):
			var u: float = -half + bay * (i + 1)
			if door_w > 0.0 and abs(u) < door_w / 2.0 + win_w / 2.0 + 0.2:
				continue
			gaps.append(Vector4(u, win_w, sill_h, sill_h + win_h))
	return gaps

func _build_wall_run(parent: Node3D, axis: String, length: float, height: float, thickness: float, pos_perp: float, gaps: Array[Vector4], h_offset: float) -> void:
	var half: float = length / 2.0
	var sorted_gaps: Array[Vector4] = gaps.duplicate()
	sorted_gaps.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x < b.x)
	var cursor: float = -half

	var segments: Array[Dictionary] = []
	for gap: Vector4 in sorted_gaps:
		var gc: float = gap.x
		var gw: float = gap.y
		var gb: float = gap.z
		var gt: float = gap.w
		var gl: float = gc - gw / 2.0
		var gr: float = gc + gw / 2.0
		segments.append({"u": (cursor + gl) / 2.0, "w": gl - cursor, "y": h_offset + height / 2.0, "h": height})  # pillar before gap
		segments.append({"u": gc, "w": gw, "y": h_offset + gb / 2.0, "h": gb})  # sill band
		segments.append({"u": gc, "w": gw, "y": h_offset + gt + (height - gt) / 2.0, "h": height - gt})  # header band
		cursor = gr
	segments.append({"u": (cursor + half) / 2.0, "w": half - cursor, "y": h_offset + height / 2.0, "h": height})  # trailing pillar

	for seg: Dictionary in segments:
		var w: float = seg["w"]
		var h: float = seg["h"]
		if w <= 0.01 or h <= 0.01:
			continue
		var body: StaticBody3D = StaticBody3D.new()
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		if axis == "x":
			box.size = Vector3(w, h, thickness)
			body.position = Vector3(seg["u"], seg["y"], pos_perp)
		else:
			box.size = Vector3(thickness, h, w)
			body.position = Vector3(pos_perp, seg["y"], seg["u"])
		shape.shape = box
		body.add_child(shape)
		parent.add_child(body)

func _build_tier_collision(tier_data: Dictionary) -> void:
	var tier_node: Node3D = get_node_or_null(tier_data["name"])
	if tier_node == null:
		return
	# Defensive cleanup in case a static single-box collision is still
	# present (SalmanHouse.tscn has already been updated to not include
	# one, but this keeps the script correct even if that ever drifts).
	for child in tier_node.get_children():
		if child is CollisionShape3D:
			child.queue_free()

	var w: float = tier_data["w"]
	var d: float = tier_data["d"]
	var h: float = tier_data["h"]
	var hw: float = w / 2.0
	var hd: float = d / 2.0
	# TierN's own origin is at that tier's CENTER height (see the
	# coordinate note in SalmanHouse.tscn) -- walls need to be built
	# starting from the base, i.e. offset down by h/2.
	var h_offset: float = -h / 2.0

	var door_w: float = DOOR_W if tier_data["door"] else 0.0
	var front_gaps: Array[Vector4] = _wall_gaps(w, h, door_w, tier_data["win_front"], WIN_W, SILL_H, WIN_H)
	var back_gaps: Array[Vector4] = _wall_gaps(w, h, 0.0, tier_data["win_front"], WIN_W, SILL_H, WIN_H)
	var side_gaps: Array[Vector4] = _wall_gaps(d, h, 0.0, tier_data["win_side"], WIN_W, SILL_H, WIN_H)

	_build_wall_run(tier_node, "x", w, h, WALL_T, hd - WALL_T / 2.0, front_gaps, h_offset)
	_build_wall_run(tier_node, "x", w, h, WALL_T, -hd + WALL_T / 2.0, back_gaps, h_offset)
	_build_wall_run(tier_node, "z", d, h, WALL_T, -hw + WALL_T / 2.0, side_gaps, h_offset)
	_build_wall_run(tier_node, "z", d, h, WALL_T, hw - WALL_T / 2.0, side_gaps, h_offset)

	# Floor -- also the walkable surface the player stands on when climbing
	# up via the exterior ladders (each tier's floor doubles as the tier
	# below's "roof").
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var floor_box: BoxShape3D = BoxShape3D.new()
	floor_box.size = Vector3(w, 0.15, d)
	floor_shape.shape = floor_box
	floor_body.position = Vector3(0.0, h_offset - 0.05, 0.0)
	floor_body.add_child(floor_shape)
	tier_node.add_child(floor_body)

	# Roof cap (closes the top so the player can't fall through from
	# above into a tier they haven't broken into -- it's the same surface
	# the NEXT tier up is stacked on, and matches the visual roof slab).
	var roof_body: StaticBody3D = StaticBody3D.new()
	var roof_shape: CollisionShape3D = CollisionShape3D.new()
	var roof_box: BoxShape3D = BoxShape3D.new()
	roof_box.size = Vector3(w, 0.15, d)
	roof_shape.shape = roof_box
	roof_body.position = Vector3(0.0, h_offset + h + 0.05, 0.0)
	roof_body.add_child(roof_shape)
	tier_node.add_child(roof_body)
