extends CanvasLayer
## Draws the GPU packets of the original effect renderer: records that hold screen coordinates go over the 3D view, mapped from the 320 x 240 frame through the projection distance and the port camera's field of view; records with a world position (dropped items, shots, sparks) become depth tested quads of the 3D view, their packets placed back along the original camera's rays at the depth of each vertex's own projection so that they keep their place in the world as the port camera moves. Textures come from the stage's video memory image.

const View := preload("res://scripts/world/rendering/vr_view.gd")
const VRAM_WIDTH := 1024
## Canvas per blend: mix (opaque, and the 0.5 B + 0.5 F rate carried by the vertex alpha), add (B + F, and B + 0.25 F by the vertex alpha) and subtract (B - F).
const BLEND := [CanvasItemMaterial.BLEND_MODE_MIX, CanvasItemMaterial.BLEND_MODE_ADD, CanvasItemMaterial.BLEND_MODE_SUB]
const RATE := [0.5, 1.0, 1.0, 0.25]
const CANVAS := [0, 1, 2, 1]
## Texture pixels by their semi-transparency bit: textured semi-transparent polygons blend only the pixels that carry bit 15 and draw the others opaque.
const ALL := 0
const SOLID := 1
const BLENDED := 2
## Passes per blend rate as [canvas, texture pixels, vertex alpha]: a polygon drawn whole, or its opaque pixels and then its blended ones.
const WHOLE := [[[0, ALL, 1.0]], [[1, ALL, 1.0]], [[2, ALL, 1.0]], [[1, ALL, 1.0]]]
const SPLIT := [[[0, SOLID, 1.0], [0, BLENDED, 0.5]], [[0, SOLID, 1.0], [1, BLENDED, 1.0]], [[0, SOLID, 1.0], [2, BLENDED, 1.0]], [[0, SOLID, 1.0], [1, BLENDED, 0.25]]]
const TRIANGLE := [[0, 1, 2]]
const QUAD := [[0, 1, 2], [1, 2, 3]]

var vram := PackedByteArray()
var textures: Dictionary = {}
var canvases: Array[Control] = []
var batches: Array = [[], [], []]
var world := Node3D.new()
var instances: Array[MeshInstance3D] = []
var materials: Dictionary = {}
## Headset: the canvas batches that cover the whole frame are shown before the eyes instead (drawn names the ones left for the canvas), and the sky layer as textured tiles of a dome.
var drawn: Array = [[], [], []]
var immersed := false
var covering := false
var tiles: Array[MeshInstance3D] = []


## Without a path the layer only shows batches another one built.
func configure(path: String, depth := 0) -> void:
	layer = depth; process_mode = Node.PROCESS_MODE_ALWAYS
	if path != "": vram = FileAccess.get_file_as_bytes(path)
	for mode in 3:
		var canvas := Control.new()
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var material := CanvasItemMaterial.new()
		material.blend_mode = BLEND[mode]
		canvas.material = material
		canvas.draw.connect(_draw_mode.bind(canvas, mode))
		add_child(canvas)
		canvases.append(canvas)


## The tiles of a scrolling backdrop cover the 4:3 frame; each row goes on to both sides with its own period until it fills the view.
static func widen(packets: Array, aspect: float) -> Array:
	var rows := {}
	for packet: Dictionary in packets:
		if packet["cmd"] & 0xE4 == 0x64: rows.get_or_add(packet["vertices"][0].y, []).append(packet)
	var result := packets.duplicate()
	for row: Array in rows.values():
		var width: float = row[0]["vertices"][3].x - row[0]["vertices"][0].x
		if row.size() < 2 or width <= 0.0: continue
		for side: float in [-1.0, 1.0]:
			var edge: Dictionary = row.reduce(func(best: Dictionary, packet: Dictionary) -> Dictionary: return packet if (packet["vertices"][0].x - best["vertices"][0].x) * side > 0.0 else best)
			while (edge["vertices"][0].x + width * (0.5 + 0.5 * side) - 160.0) * side < (1220.0 if View.immersed() else 120.0 * aspect):
				var vertices: Array[Vector2] = []
				for vertex: Vector2 in edge["vertices"]: vertices.append(vertex + Vector2(width * side, 0))
				edge = edge.duplicate(); edge["vertices"] = vertices; result.append(edge)
	return result


## Batches of the flat pictures of the 320 x 240 frame, which fills the view's height; the rest of the view is black.
func build_pictures(pictures: Array, size: Vector2) -> Array:
	var corners: Array[Vector2] = [Vector2(-640, 0), Vector2(960, 0), Vector2(-640, 240), Vector2(960, 240)]
	var black: Array[Color] = [Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK]
	var none: Array[Vector2] = []
	return build([{"textured": false, "translucent": false, "abr": 0, "vertices": corners, "colors": black, "uvs": none}] + pictures, 120, 90.0, size)


## Triangle batches per canvas, consecutive packets of one texture sharing a batch; safe off the main thread. packets: the frame's GPU packets; projection: the GTE projection distance; fov: the port camera's vertical field of view in degrees; size: the viewport size.
func build(frame_packets: Array, projection: int, fov: float, size: Vector2) -> Array:
	var factor := size.y / (2.0 * float(maxi(projection, 1)) * tan(deg_to_rad(fov) * 0.5))
	var center := size * 0.5
	var result: Array = [[], [], []]
	for packet: Dictionary in frame_packets:
		var textured: bool = packet["textured"]
		var translucent: bool = packet["translucent"]
		var abr: int = int(packet["abr"]) if translucent else 0
		var vertices: Array[Vector2] = packet["vertices"]
		var packet_colors: Array[Color] = packet["colors"]
		var points := PackedVector2Array()
		for index in vertices.size():
			points.append(center + (vertices[index] - Vector2(160, 120)) * factor)
		var packet_uvs: Array[Vector2] = packet["uvs"]
		var passes: Array = [[CANVAS[abr], ALL, 1.0]]
		if translucent and textured:
			passes = [[0, SOLID, 1.0], [CANVAS[abr], BLENDED, RATE[abr]]]
		for step: Array in passes:
			var colors := PackedColorArray()
			for index in vertices.size():
				var color := packet_colors[index]
				colors.append(Color(minf(color.r * 2.0, 1.0), minf(color.g * 2.0, 1.0), minf(color.b * 2.0, 1.0), step[2]) if textured else Color(color.r, color.g, color.b, RATE[abr] if translucent else 1.0))
			var key := -1
			var texture: Texture2D = null
			if textured:
				key = int(packet["tpage"]) | (int(packet["clut"]) << 16) | (int(step[1]) << 32)
				texture = _texture(int(packet["tpage"]), int(packet["clut"]), int(step[1]))
				if texture == null: continue
			var list: Array = result[step[0]]
			if list.is_empty() or list[-1]["key"] != key:
				list.append({"key": key, "texture": texture, "points": PackedVector2Array(), "colors": PackedColorArray(), "uvs": PackedVector2Array(), "indices": PackedInt32Array()})
			var batch: Dictionary = list[-1]
			for triangle: Array in [[0, 1, 2], [1, 2, 3]] if points.size() == 4 else [[0, 1, 2]]:
				if absf((points[triangle[1]] - points[triangle[0]]).cross(points[triangle[2]] - points[triangle[0]])) < 1.0:
					continue
				var base: int = batch["points"].size()
				for corner: int in triangle:
					batch["points"].append(points[corner])
					batch["colors"].append(colors[corner])
					if textured:
						batch["uvs"].append(packet_uvs[corner] / 256.0)
				batch["indices"].append_array(PackedInt32Array([base, base + 1, base + 2]))
	return result


## Depth tested batches for the records with a world position (run by RunnerSession.render_world), in the level's local coordinates: each packet vertex is carried back along its camera ray at the depth the original's projection gave that vertex (the frame's depths by screen position; a vertex the projection did not produce, such as the far corners of a billboard, takes the mean of its packet, then the record's own depth), then through the camera matrix to the game's world. Safe off the main thread.
func build_world(data: Dictionary) -> Array:
	var camera: Dictionary = data["camera"]
	var rows: Array = camera["rows"]
	var translation: Vector3 = camera["translation"]
	var projection := float(maxi(int(camera["projection"]), 1))
	var centre: Vector2 = camera["centre"]
	var depths: Dictionary = data["depths"]
	var result := []
	for entry: Dictionary in data["world"]:
		var fallback: float = entry.get("depth", -1.0)
		if entry.has("position"):
			fallback = (rows[2] as Vector3).dot(entry["position"]) + translation.z
		for packet: Dictionary in entry["packets"]:
			var textured: bool = packet["textured"]
			var translucent: bool = packet["translucent"]
			var abr: int = int(packet["abr"]) if translucent else 0
			var vertices: Array[Vector2] = packet["vertices"]
			var packet_colors: Array[Color] = packet["colors"]
			var packet_uvs: Array[Vector2] = packet["uvs"]
			var vertex_depths := PackedFloat32Array()
			var known := 0.0
			var count := 0
			for vertex in vertices:
				var depth: float = depths.get((int(vertex.x) & 0xFFFF) | ((int(vertex.y) & 0xFFFF) << 16), -1)
				vertex_depths.append(depth)
				if depth >= 1.0:
					known += depth
					count += 1
			if packet.has("slot"):  # a quad the pass 0x800390EC faced to the screen (type 0x2C) or a glow placed on it (0xF1 to 0xF3): one depth, that of its ordering table slot; another point on the same pixel must not bend a corner
				vertex_depths.fill(-1.0)
				count = 0
				fallback = float(int(packet["slot"]) * 4)
			var mean := known / count if count > 0 else fallback
			if mean < 1.0:
				continue
			var points := PackedVector3Array()
			for index in vertices.size():
				var depth := vertex_depths[index] if vertex_depths[index] >= 1.0 else mean
				var view := Vector3((vertices[index].x - centre.x) * depth / projection, (vertices[index].y - centre.y) * depth / projection, depth) - translation
				var raw: Vector3 = (rows[0] as Vector3) * view.x + (rows[1] as Vector3) * view.y + (rows[2] as Vector3) * view.z
				points.append(Vector3(-raw.x, -raw.y, raw.z) / 256.0)
			var corners := PackedInt32Array()
			for triangle: Array in QUAD if points.size() == 4 else TRIANGLE:
				if absf((vertices[triangle[1]] - vertices[triangle[0]]).cross(vertices[triangle[2]] - vertices[triangle[0]])) >= 1.0: corners.append_array(PackedInt32Array(triangle))
			if corners.is_empty(): continue
			var positions := PackedVector3Array()
			var uvs := PackedVector2Array()
			for corner in corners:
				positions.append(points[corner])
				if textured: uvs.append(packet_uvs[corner] / 256.0)
			for step: Array in SPLIT[abr] if translucent and textured else WHOLE[abr]:
				var blend: int = step[0] + 1 if step[0] > 0 else int(step[2] < 1.0 or translucent and not textured)
				var key := -1
				var texture: Texture2D = null
				if textured:
					key = int(packet["tpage"]) | (int(packet["clut"]) << 16) | (int(step[1]) << 32)
					texture = _texture(int(packet["tpage"]), int(packet["clut"]), int(step[1]))
					if texture == null: continue
				if result.is_empty() or result[-1]["key"] != key or result[-1]["blend"] != blend:
					result.append({"key": key, "blend": blend, "texture": texture, "positions": PackedVector3Array(), "colors": PackedColorArray(), "uvs": PackedVector2Array(), "indices": PackedInt32Array()})
				var batch: Dictionary = result[-1]
				var tints := PackedColorArray()
				for color in packet_colors:
					tints.append(Color(minf(color.r * 2.0, 1.0), minf(color.g * 2.0, 1.0), minf(color.b * 2.0, 1.0), step[2]) if textured else Color(color.r, color.g, color.b, RATE[abr] if translucent else 1.0))
				var base: int = batch["positions"].size()
				batch["positions"].append_array(positions)
				batch["uvs"].append_array(uvs)
				for index in corners.size():
					batch["colors"].append(tints[corners[index]])
					batch["indices"].append(base + index)
	return result.filter(func(batch: Dictionary) -> bool: return not batch["positions"].is_empty())


## Shows the batches of build_world under the level's transform; the mesh instances are reused from frame to frame.
func show_world(built: Array, level: Transform3D) -> void:
	world.global_transform = level
	for index in built.size():
		if index == instances.size():
			var added := MeshInstance3D.new()
			added.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(added)
			instances.append(added)
		var batch: Dictionary = built[index]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = batch["positions"]
		arrays[Mesh.ARRAY_COLOR] = batch["colors"]
		if batch["texture"] != null:
			arrays[Mesh.ARRAY_TEX_UV] = batch["uvs"]
		arrays[Mesh.ARRAY_INDEX] = batch["indices"]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		instances[index].mesh = mesh
		instances[index].material_override = _material(batch)
		instances[index].visible = true
	for index in range(built.size(), instances.size()):
		instances[index].visible = false


## Opaque (alpha tested texels, writes depth), the 0.5 mix, add and subtract blends (read depth only).
func _material(batch: Dictionary) -> StandardMaterial3D:
	var texture: Texture2D = batch["texture"]
	var blend: int = batch["blend"]
	var key := int(batch["key"]) * 8 + blend
	if materials.has(key):
		return materials[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.disable_fog = true
	material.albedo_texture = texture
	if blend == 0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if texture != null else BaseMaterial3D.TRANSPARENCY_DISABLED
	else:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		material.blend_mode = [BaseMaterial3D.BLEND_MODE_MIX, BaseMaterial3D.BLEND_MODE_MIX, BaseMaterial3D.BLEND_MODE_ADD, BaseMaterial3D.BLEND_MODE_SUB][blend]
	materials[key] = material
	return material


func show_batches(built: Array) -> void:
	batches = built; immersed = View.immersed(); drawn = built
	if immersed and layer < 0: drawn = [[], [], []]; _show_sky()
	elif immersed: drawn = _split_covers()
	elif covering: covering = false; VR.set_fade(self, Color(0, 0, 0, 0))
	if not immersed or layer >= 0:
		for tile in tiles: tile.visible = false
	for canvas in canvases:
		canvas.queue_redraw()


func _process(_delta: float) -> void:
	if View.immersed() != immersed: show_batches(batches)


func _exit_tree() -> void:
	if covering: covering = false; VR.set_fade(self, Color(0, 0, 0, 0))


## Takes the flat batches over the whole 4:3 frame (flashes and fades) out of the canvas and turns them into the headset's fade colour. An opaque cover with pictures on it is a page and stays.
func _split_covers() -> Array:
	var size := get_viewport().get_visible_rect().size; var frame := Rect2((size.x - size.y * 1.2) * 0.5, size.y * 0.05, size.y * 1.2, size.y * 0.9); var left: Array = [[], [], []]; var fade := Color(0, 0, 0, 0)
	for mode in batches.size():
		var list: Array = batches[mode]
		for index in list.size():
			var batch: Dictionary = list[index]; var points: PackedVector2Array = batch["points"]; var area := 0.0; var whole := 0.0
			if batch["texture"] == null:
				for start in range(0, points.size(), 3): whole += absf((points[start + 1] - points[start]).cross(points[start + 2] - points[start])) * 0.5
			if whole >= frame.get_area() * 0.95:
				for start in range(0, points.size(), 3):
					var shape := Geometry2D.intersect_polygons(PackedVector2Array([points[start], points[start + 1], points[start + 2]]), PackedVector2Array([frame.position, Vector2(frame.end.x, frame.position.y), frame.end, Vector2(frame.position.x, frame.end.y)]))
					for polygon: PackedVector2Array in shape:
						var sum := 0.0
						for corner in polygon.size(): sum += polygon[corner].cross(polygon[(corner + 1) % polygon.size()])
						area += absf(sum) * 0.5
			var color := Color(0, 0, 0, 0)
			for tint: Color in batch["colors"] if area >= frame.get_area() * 0.95 else PackedColorArray(): color += tint / float((batch["colors"] as PackedColorArray).size())
			if area < frame.get_area() * 0.95 or mode == 0 and color.a > 0.99 and index < list.size() - 1: left[mode].append(batch); continue
			var strength := maxf(color.r, maxf(color.g, color.b)) * color.a
			var cover := Color(color, color.a) if mode == 0 else Color(0, 0, 0, strength) if mode == 2 else Color(color.r * color.a / maxf(strength, 0.001), color.g * color.a / maxf(strength, 0.001), color.b * color.a / maxf(strength, 0.001), strength)
			fade = fade.blend(cover)
	if covering or fade.a > 0.0: VR.set_fade(self, fade)
	covering = fade.a > 0.0
	return left


## The backdrop tiles by angle: one pixel of the frame is 1 / 384 radian from where the flat camera looks, up to half a turn to both sides; the outer rows run on to the poles.
func _show_sky() -> void:
	var camera := get_viewport().get_camera_3d(); var used := 0
	if camera != null:
		var size := get_viewport().get_visible_rect().size; var forward := -camera.global_basis.z.normalized(); var yaw := atan2(forward.x, -forward.z); var pitch := asin(clampf(forward.y, -1.0, 1.0)); var ratio := 2.0 * tan(deg_to_rad(camera.fov) * 0.5) / size.y
		var top := INF; var bottom := -INF
		for list: Array in batches:
			for batch: Dictionary in list:
				for point: Vector2 in batch["points"]: top = minf(top, point.y); bottom = maxf(bottom, point.y)
		for mode in batches.size():
			for batch: Dictionary in batches[mode]:
				if used == tiles.size(): tiles.append(View.sky_surface(self, -110, mode))
				var tile := tiles[used]; used += 1; var points: PackedVector2Array = batch["points"]; var colors: PackedColorArray = batch["colors"]; var uvs: PackedVector2Array = batch["uvs"]; var surface := SurfaceTool.new(); surface.begin(Mesh.PRIMITIVE_TRIANGLES)
				View.set_sky_blend(tile, mode); View.set_sky_texture(tile, batch["texture"]); (tile.material_override as ShaderMaterial).render_priority = mini(used - 111, -1)
				var place := func(index: int, elevation: float) -> void:
					surface.set_color(colors[index])
					if not uvs.is_empty(): surface.set_uv(uvs[index])
					surface.add_vertex(View.direction(yaw + clampf((points[index].x - size.x * 0.5) * ratio, -PI, PI), elevation))
				for start in range(0, points.size(), 3):
					for index in range(start, start + 3): place.call(index, clampf(pitch - (points[index].y - size.y * 0.5) * ratio, -1.5, 1.5))
					for edge: Array in [[top, 1.5], [bottom, -1.5]]:
						var ends := range(start, start + 3).filter(func(index: int) -> bool: return absf(points[index].y - float(edge[0])) < 0.5)
						if ends.size() != 2: continue
						var low := clampf(pitch - (float(edge[0]) - size.y * 0.5) * ratio, -1.5, 1.5)
						for corner: Array in [[ends[0], low], [ends[1], low], [ends[0], edge[1]], [ends[1], low], [ends[0], edge[1]], [ends[1], edge[1]]]: place.call(corner[0], corner[1])
				tile.mesh = surface.commit(); tile.visible = true
	for index in range(used, tiles.size()): tiles[index].visible = false


func _draw_mode(canvas: Control, mode: int) -> void:
	for batch: Dictionary in drawn[mode]:
		var texture: Texture2D = batch["texture"]
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), batch["indices"], batch["points"], batch["colors"], batch["uvs"], PackedInt32Array(), PackedFloat32Array(), texture.get_rid() if texture != null else RID())


## The page through one palette; null when no texel of the kind is on it, so its pass draws nothing.
func _texture(tpage: int, clut: int, kind: int) -> Texture2D:
	var key := tpage | (clut << 16) | (kind << 32)
	if textures.has(key):
		return textures[key]
	var base_x := (tpage & 15) * 64
	var base_y := ((tpage >> 4) & 1) * 256
	var depth := (tpage >> 7) & 3
	var palette_x := (clut & 63) * 16
	var palette_y := clut >> 6
	var data := PackedByteArray()
	data.resize(256 * 256 * 4)
	var filled := false
	for v in 256:
		var row := ((base_y + v) * VRAM_WIDTH + base_x) * 2
		for u in 256:
			var word := 0
			if depth == 0:
				var index := (vram.decode_u16(row + (u >> 2) * 2) >> ((u & 3) * 4)) & 15
				word = vram.decode_u16(((palette_y * VRAM_WIDTH) + palette_x + index) * 2)
			elif depth == 1:
				var index := (vram.decode_u16(row + (u >> 1) * 2) >> ((u & 1) * 8)) & 255
				word = vram.decode_u16(((palette_y * VRAM_WIDTH) + palette_x + index) * 2)
			else:
				word = vram.decode_u16(row + u * 2) if base_x + u < VRAM_WIDTH else 0
			var offset := (v * 256 + u) * 4
			if word != 0 and (kind == ALL or kind == BLENDED == (word & 0x8000 != 0)):
				data[offset] = (word & 31) << 3
				data[offset + 1] = ((word >> 5) & 31) << 3
				data[offset + 2] = ((word >> 10) & 31) << 3
				data[offset + 3] = 255
				filled = true
	var texture: Texture2D = null if not filled else ImageTexture.create_from_image(Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, data))
	textures[key] = texture
	return texture
