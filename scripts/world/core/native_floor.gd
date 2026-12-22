extends RefCounted
const SIMPLE_RAMP_ORIENTATION := {0x04: 0, 0x05: 1, 0x06: 2, 0x07: 3, 0x10: 0, 0x11: 1, 0x12: 2, 0x13: 3, 0x25: 0, 0x26: 2, 0x35: 2, 0x36: 1, 0x45: 1, 0x46: 3, 0x55: 3, 0x56: 0}
const DIAGONAL_ORIENTATION := {0x14: 4, 0x16: 2, 0x17: 3, 0x15: 5, 0x23: 2, 0x24: 2, 0x33: 3, 0x34: 3, 0x43: 4, 0x44: 4, 0x53: 5, 0x54: 5}
const BOX_KINDS := [0, 2, 3, 0x1C]
const WALL_KIND := 0x1B
## Triangular wall columns (GAME 0x800B4BFC after the overlap test 0x800DBA9C[kind >> 4]): the cut corners of rooms and doorways.
const WALL_PRISMS := [0x27, 0x37, 0x47, 0x57]
## Solid like kind 0 (GAME 0x800B3D24): the walls around a doorway. A placement that keeps its mesh floor gets them as boxes, because its mesh loses the faces outside the surface records.
const VOLUME_KIND := 0x1C
## Record boxes that keep no mesh faces: the 0x1C volume and the wall columns get shapes of their own.
const LIMIT_SKIP := [0x1C, 0x27, 0x37, 0x47, 0x57]
const LIMIT_MARGIN := 0.1
const DOOR_MARGIN := 0.1
static var door_panels: Dictionary = {}
const TRIANGULAR_PRISM := [0x22, 0x32, 0x42, 0x52]
static func active_boxes(source: Dictionary, area: int, native_context: Dictionary = {}) -> Array:
	var data: Dictionary = source.get(str(area), {}); var records: Array = data.get("boxes", []).duplicate()
	for variant: Dictionary in data.get("placement_variants", []):
		if not preload("res://scripts/world/actors/native_props.gd")._conditions_met(variant["predicate"]["all"], native_context, area): continue
		records = records.filter(func(record: Dictionary) -> bool: return int(record["placement"]) != int(variant["placement"])); records.append_array(variant["boxes"])
	return records
## Rebuilds one placement's boxes after a state change (the Pokte houses): the old floor body goes, the mesh collision it replaced returns, then apply() builds the new set.
static func replace_placement(level: Node3D, source: Dictionary, area: int, placement: int, native_context: Dictionary) -> void:
	var old := level.get_node_or_null("NativePlacementFloor_%03d" % placement)
	if old != null: level.remove_child(old); old.free()
	for mesh: MeshInstance3D in level.find_children("placement_%03d_model_*" % placement, "MeshInstance3D", true, false):
		_unlimit_mesh_collision(mesh)
		for child in mesh.get_children():
			if child is StaticBody3D and child.has_meta("native_floor_replaced"): child.collision_layer = 1; child.remove_meta("native_floor_replaced")
	apply(level, {str(area): {"boxes": active_boxes(source, area, native_context).filter(func(record: Dictionary) -> bool: return int(record["placement"]) == placement)}}, area, native_context)
static func apply(level: Node3D, source: Dictionary, area: int, native_context: Dictionary = {}, stage: String = "") -> int:
	if not stage.is_empty(): level.set_meta("native_door_keep", door_keep(stage, area))
	var groups := {}; var automatic := {}; var manual := {}; var elevators := {}; var count := 0
	for terrain: MeshInstance3D in level.find_children("terrain", "MeshInstance3D", true, false):
		for child in terrain.get_children():
			if child is StaticBody3D and child.name == "RoomCollision_1": child.set_meta("native_ledge_floor", true)
	for record: Dictionary in active_boxes(source, area, native_context):
		var placement := int(record["placement"])
		if not groups.has(placement): groups[placement] = []
		if int(record["kind"]) >> 8 == 15 and (int(record["mask"]) & 0x8000) == 0: automatic[placement] = true
		if int(record["kind"]) >= 0x100 and int(record["kind"]) >> 8 not in [1, 15, 16]: manual[placement] = true
		if int(record["kind"]) >> 8 == 4: elevators[placement] = true
		if int(record["kind"]) < 0x100 and (int(record["mask"]) & 1) != 0: groups[placement].append(record)
	for placement: int in groups:
		var records: Array = groups[placement]; var ramp := false; var unported := false; var kept := false
		for record: Dictionary in records:
			var kind := int(record["kind"]); ramp = ramp or (SIMPLE_RAMP_ORIENTATION.has(kind) and kind not in [0x04, 0x05, 0x06, 0x07]) or DIAGONAL_ORIENTATION.has(kind)
			if kind not in BOX_KINDS and kind not in TRIANGULAR_PRISM and not SIMPLE_RAMP_ORIENTATION.has(kind) and not DIAGONAL_ORIENTATION.has(kind): unported = true
		if not elevators.has(placement) and not ramp and not automatic.has(placement) and (unported or records.is_empty()):
			if unported and not records.is_empty(): _limit_mesh_collision(level, placement, records)
			records = records.filter(func(record: Dictionary) -> bool: return int(record["kind"]) == VOLUME_KIND); kept = true
			if records.is_empty(): continue
		var meshes := level.find_children("placement_%03d_model_*" % placement, "MeshInstance3D", true, false)
		if meshes.is_empty(): continue
		var body := StaticBody3D.new(); body.name = "NativePlacementFloor_%03d" % placement; body.collision_layer = 1; body.collision_mask = 0; body.set_meta("native_ledge_floor", true)
		for record: Dictionary in records:
			var kind := int(record["kind"]); var x: Array = record["x"]; var y: Array = record["y"]; var z: Array = record["z"]
			if kind == 0x1C and (elevators.has(placement) or not _volume_enabled(native_context)): continue
			if kind not in BOX_KINDS and kind not in TRIANGULAR_PRISM and not SIMPLE_RAMP_ORIENTATION.has(kind) and not DIAGONAL_ORIENTATION.has(kind): continue
			var shape := CollisionShape3D.new()
			if kind in BOX_KINDS:
				var box := BoxShape3D.new(); box.size = Vector3(float(x[1]) - float(x[0]), float(y[1]) - float(y[0]), float(z[1]) - float(z[0])) / 256.0
				if box.size.x <= 0.0 or box.size.y <= 0.0 or box.size.z <= 0.0: continue
				shape.shape = box; shape.position = Vector3(-float(x[0]) - float(x[1]), -float(y[0]) - float(y[1]), float(z[0]) + float(z[1])) / 512.0; shape.set_meta("native_volume", kind == 0x1C)
			elif kind in TRIANGULAR_PRISM:
				shape.shape = _prism(kind, x, y, z)
			elif SIMPLE_RAMP_ORIENTATION.has(kind):
				var orientation := int(SIMPLE_RAMP_ORIENTATION[kind]); var footprint := _footprint(kind, x, z); var points := PackedVector3Array(); var flat_top := kind in [0x04, 0x05, 0x06, 0x07]
				for corner: Vector2 in footprint:
					var surface := _axis_height(orientation, corner.x, corner.y, x, y, z)
					points.append(_point(corner.x, float(y[0]) if flat_top else surface, corner.y)); points.append(_point(corner.x, surface if flat_top else float(y[1]), corner.y))
				var wedge := ConvexPolygonShape3D.new(); wedge.points = points; shape.shape = wedge
			else:
				var footprint := _footprint(kind, x, z); var points := PackedVector3Array(); var orientation := int(DIAGONAL_ORIENTATION[kind]); var reverse := kind in [0x23, 0x33, 0x43, 0x53]
				for corner: Vector2 in footprint:
					var surface := _diagonal_height(orientation, reverse, corner.x, corner.y, x, y, z)
					points.append(_point(corner.x, surface, corner.y)); points.append(_point(corner.x, float(y[1]), corner.y))
				var wedge := ConvexPolygonShape3D.new(); wedge.points = points; shape.shape = wedge
			shape.set_meta("native_floor_record", record); body.add_child(shape)
		if body.get_child_count() > 0:
			if kept: pass
			elif not unported and not elevators.has(placement):
				if _near_door(level, meshes): _limit_mesh_collision(level, placement, [])
				else:
					for mesh: MeshInstance3D in meshes:
						for child in mesh.get_children():
							if child is StaticBody3D and (child.collision_layer == 1 or child.name == "RoomCollision_1"): child.collision_layer = 0; child.set_meta("native_floor_replaced", true)
			elif unported and not elevators.has(placement): _limit_mesh_collision(level, placement, records)
			level.add_child(body); count += 1
		else: body.free()
	var walls: Array = source.get(str(area), {}).get("walls", [])
	var wall_boxes: Array = active_boxes(source, area, native_context).filter(func(record: Dictionary) -> bool: return (int(record["kind"]) == WALL_KIND or int(record["kind"]) in WALL_PRISMS) and (int(record["mask"]) & 1) != 0)
	if not walls.is_empty() or not wall_boxes.is_empty():
		var wall_body := StaticBody3D.new(); wall_body.name = "NativeWallCells"; wall_body.collision_layer = 0; wall_body.collision_mask = 0; wall_body.set_script(preload("res://scripts/world/core/native_wall_cells.gd"))
		for rect: Array in walls:
			var shape := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3(float(rect[1]) - float(rect[0]), 0x8000, float(rect[3]) - float(rect[2])) / 256.0; shape.shape = box; shape.position = Vector3(-float(rect[0]) - float(rect[1]), 0.0, float(rect[2]) + float(rect[3])) / 512.0; wall_body.add_child(shape)
		for record: Dictionary in wall_boxes:
			var x: Array = record["x"]; var y: Array = record["y"]; var z: Array = record["z"]; var shape := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3(float(x[1]) - float(x[0]), float(y[1]) - float(y[0]), float(z[1]) - float(z[0])) / 256.0
			if box.size.x <= 0.0 or box.size.y <= 0.0 or box.size.z <= 0.0: continue
			if int(record["kind"]) in WALL_PRISMS: shape.shape = _prism(int(record["kind"]), x, y, z); wall_body.add_child(shape); continue
			shape.shape = box; shape.position = Vector3(-float(x[0]) - float(x[1]), -float(y[0]) - float(y[1]), float(z[0]) + float(z[1])) / 512.0; wall_body.add_child(shape)
		level.add_child(wall_body)
	return count
## The door panel regions of an area (every route's source panel, room-local, grown by DOOR_MARGIN). The original's door actor makes them solid, and the map's own faces there are the only closed-door collision, so the limit below never drops them.
static func door_keep(stage: String, area: int) -> Array[AABB]:
	if not door_panels.has(stage):
		var path := "res://assets/levels/%s/doors.json" % stage; var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		door_panels[stage] = data.get("area_transitions", []) if data is Dictionary else []
	var boxes: Array[AABB] = []
	for route: Dictionary in door_panels[stage]:
		if int(route.get("source_area", -1)) != area: continue
		var panel: Variant = route.get("source_panel", null)
		if not panel is Dictionary: panel = route.get("native_door", {}).get("source_panel", null)
		if not panel is Dictionary or not panel.has("bounds"): continue
		var low: Array = panel["bounds"]["min"]; var high: Array = panel["bounds"]["max"]
		var grown := Vector3(DOOR_MARGIN, 0.02, DOOR_MARGIN); grown[int(panel["axis"])] = 0.01; boxes.append(AABB(Vector3(float(low[0]), float(low[1]), float(low[2])) - grown, Vector3(float(high[0]) - float(low[0]), float(high[1]) - float(low[1]), float(high[2]) - float(low[2])) + grown * 2.0))
	return boxes
static func _to_level(level: Node3D, mesh: Node) -> Transform3D:
	var to_level := Transform3D.IDENTITY; var node: Node = mesh
	while node != null and node != level: to_level = (node as Node3D).transform * to_level; node = node.get_parent()
	return to_level
## Whether a placement whose records replace its mesh collision holds a door panel: the records never cover the doorway, so its panel faces stay as the closed door's collision (only those; everything else of the mesh is dropped as before).
static func _near_door(level: Node3D, meshes: Array) -> bool:
	var keep: Array = level.get_meta("native_door_keep", [])
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null: continue
		var box := _to_level(level, mesh) * mesh.mesh.get_aabb()
		for door: AABB in keep:
			if box.intersects(door): return true
	return false
## A placement that keeps its mesh collision (it holds a kind the port has no shape for) is solid only where the original's records are: mesh faces outside every record box (the grass layer over the floor, vine and moss decoration) are dropped from the player's collision (GAME 0x800B36E8 only tests the records).
static func _limit_mesh_collision(level: Node3D, placement: int, records: Array) -> void:
	var boxes: Array[AABB] = []
	for record: Dictionary in records:
		if int(record["kind"]) in LIMIT_SKIP: continue
		var x: Array = record["x"]; var y: Array = record["y"]; var z: Array = record["z"]
		boxes.append(AABB(Vector3(-float(x[1]), -float(y[1]), float(z[0])) / 256.0, Vector3(float(x[1]) - float(x[0]), float(y[1]) - float(y[0]), float(z[1]) - float(z[0])) / 256.0).grow(LIMIT_MARGIN))
	for mesh: MeshInstance3D in level.find_children("placement_%03d_model_*" % placement, "MeshInstance3D", true, false):
		mesh.set_meta("native_collision_limit", {"boxes": boxes, "keep": level.get_meta("native_door_keep", []), "transform": _to_level(level, mesh), "cache": {}})
		for child in mesh.get_children():
			if child is StaticBody3D and child.name == "RoomCollision_1":
				for item in child.get_children():
					if item is CollisionShape3D: item.shape = filter_shape(mesh, item.shape)
## Gives a mesh node its unfiltered collision shapes back and drops its limit (the placement's records changed).
static func _unlimit_mesh_collision(mesh: Node) -> void:
	if not mesh.has_meta("native_collision_limit"): return
	var cache: Dictionary = (mesh.get_meta("native_collision_limit") as Dictionary)["cache"]
	var originals := {}
	for source: Shape3D in cache: originals[cache[source]] = source
	for child in mesh.get_children():
		if child is StaticBody3D and child.name == "RoomCollision_1":
			for item in child.get_children():
				if item is CollisionShape3D and originals.has(item.shape): item.shape = originals[item.shape]
	mesh.remove_meta("native_collision_limit")
## The map's collapsed quads leave zero-area triangles; the capsule's depenetration against one cancels its motion, so collision shapes are built without them.
static func solid_faces(faces: PackedVector3Array) -> PackedVector3Array:
	var kept := PackedVector3Array()
	for index in range(0, faces.size() - 2, 3):
		if (faces[index + 1] - faces[index]).cross(faces[index + 2] - faces[index]).length_squared() > 1e-12: kept.append(faces[index]); kept.append(faces[index + 1]); kept.append(faces[index + 2])
	return kept
## A ladder or post is no wall for the camera of a player standing against it.
static func slender(mesh: Mesh) -> bool:
	var extent := mesh.get_aabb().size
	return maxf(extent.x, extent.z) <= 0.5 and extent.y >= 1.5
static func trimesh(mesh: Mesh) -> ConcavePolygonShape3D:
	var faces := solid_faces(mesh.get_faces())
	if faces.is_empty(): return null
	var shape := ConcavePolygonShape3D.new(); shape.set_faces(faces); return shape
## The player collision shape of a mesh node limited to its placement's records (see _limit_mesh_collision); null when no face lies inside one. Other shapes pass through.
static func filter_shape(mesh: Node, shape: Shape3D) -> Shape3D:
	if not mesh.has_meta("native_collision_limit"): return shape
	var limit: Dictionary = mesh.get_meta("native_collision_limit")
	if shape is not ConcavePolygonShape3D: return shape
	var cache: Dictionary = limit["cache"]
	if cache.has(shape): return cache[shape]
	var faces := (shape as ConcavePolygonShape3D).get_faces(); var kept := PackedVector3Array(); var regions: Array = limit["keep"] + limit["boxes"]
	for index in range(0, faces.size() - 2, 3):
		var centre: Vector3 = (limit["transform"] as Transform3D) * ((faces[index] + faces[index + 1] + faces[index + 2]) / 3.0)
		for box: AABB in regions:
			if box.has_point(centre): kept.append(faces[index]); kept.append(faces[index + 1]); kept.append(faces[index + 2]); break
	var result: ConcavePolygonShape3D = null
	if not kept.is_empty():
		result = ConcavePolygonShape3D.new(); result.set_faces(kept); result.backface_collision = (shape as ConcavePolygonShape3D).backface_collision
	cache[shape] = result
	return result
static func _volume_enabled(native_context: Dictionary) -> bool:
	if int(native_context.get("native_engine_active_7cec0", 0)) == 0: return true
	var flags: Variant = native_context.get("event_flags", null)
	if not flags is Dictionary: return true
	return bool(flags.get("1795", flags.get(0x703, false)))
static func _footprint(kind: int, x: Array, z: Array) -> Array[Vector2]:
	var x0 := float(x[0]); var x1 := float(x[1]); var z0 := float(z[0]); var z1 := float(z[1]); var corners: Array[Vector2] = []
	match kind >> 4:
		2: corners = [Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
		3: corners = [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1)]
		4: corners = [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1)]
		5: corners = [Vector2(x0, z0), Vector2(x0, z1), Vector2(x1, z1)]
		_: corners = [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]
	return corners
static func _prism(kind: int, x: Array, y: Array, z: Array) -> ConvexPolygonShape3D:
	var points := PackedVector3Array(); var prism := ConvexPolygonShape3D.new()
	for corner: Vector2 in _footprint(kind, x, z): points.append(_point(corner.x, float(y[0]), corner.y)); points.append(_point(corner.x, float(y[1]), corner.y))
	prism.points = points; return prism
static func _axis_height(orientation: int, x_value: float, z_value: float, x: Array, y: Array, z: Array) -> float:
	var start := float(y[0]); var span := float(y[1]) - start; var progress := 0.0
	if orientation < 2:
		var length := float(z[1]) - float(z[0]); if length == 0.0: return start
		progress = (z_value - float(z[0])) / length if orientation == 0 else (float(z[1]) - z_value) / length
	else:
		var length := float(x[1]) - float(x[0]); if length == 0.0: return start
		progress = (x_value - float(x[0])) / length if orientation == 2 else (float(x[1]) - x_value) / length
	return start + span * progress
static func _diagonal_height(orientation: int, reverse: bool, x_value: float, z_value: float, x: Array, y: Array, z: Array) -> float:
	var x0 := float(x[0]); var x1 := float(x[1]); var z0 := float(z[0]); var z1 := float(z[1]); var y0 := float(y[0]); var y1 := float(y[1]); var width := x1 - x0
	if width == 0.0: return y0
	var distance := 0.0
	match orientation:
		2: distance = (x1 - x_value) + (z1 - z_value)
		3: distance = (x1 - x_value) + (z_value - z0)
		4: distance = (x_value - x0) + (z_value - z0)
		5: distance = (x_value - x0) + (z1 - z_value)
	var height := y1 - (y1 - y0) * distance / width if reverse else y0 + (y1 - y0) * distance / width
	return maxf(y0, height)
static func _point(x: float, y: float, z: float) -> Vector3: return Vector3(-x, -y, z) / 256.0
