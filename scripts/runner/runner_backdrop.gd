extends CanvasLayer
## The backdrop of the original frame (GAME 0x800BEFB8): flat strips 32 rows high of the area's colour table, anchored to the camera pitch. They are drawn behind the 3D view through the environment's canvas background; screen rows of the 320 x 240 frame map through the projection distance and the port camera's field of view as in RunnerEffects.

const View := preload("res://scripts/world/rendering/vr_view.gd")
var bands: Array = []
var canvas: Control
var factor := 1.0
var center := Vector2.ZERO
var dome: MeshInstance3D
var immersed := false
var distance := 1


func configure() -> void:
	layer = -10; process_mode = Node.PROCESS_MODE_ALWAYS
	canvas = Control.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_bands)
	add_child(canvas)


func show_bands(packets: Array, projection: int, fov: float, size: Vector2) -> void:
	bands = packets
	factor = size.y / (2.0 * float(maxi(projection, 1)) * tan(deg_to_rad(fov) * 0.5))
	center = size * 0.5
	distance = projection; _draw_dome(projection)
	canvas.queue_redraw()


## In the headset the strips close into a dome: each screen row keeps the elevation it had for the flat camera, and the first and last colour go on to the poles.
func _draw_dome(projection: int) -> void:
	immersed = View.immersed()
	var camera := get_viewport().get_camera_3d()
	if dome != null: dome.visible = immersed and not bands.is_empty() and camera != null
	if not immersed or bands.is_empty() or camera == null: return
	if dome == null: dome = View.sky_surface(self, -120, 0)
	View.set_sky_texture(dome, null); dome.visible = true
	var pitch := asin(clampf(-camera.global_basis.z.normalized().y, -1.0, 1.0)); var rings: Array = []
	for index in bands.size():
		var vertices: Array[Vector2] = bands[index]["vertices"]; var colors: Array[Color] = bands[index]["colors"]
		for corner: int in [0, 2]:
			var shown := Color8(_display(colors[corner].r8), _display(colors[corner].g8), _display(colors[corner].b8)); var elevation := clampf(pitch - atan((vertices[corner].y - 120.0) / float(maxi(projection, 1))), -1.5, 1.5)
			if index == 0 and corner == 0: elevation = clampf(maxf(elevation, pitch + deg_to_rad(camera.fov) * 0.5), -1.5, 1.5)
			if rings.is_empty(): rings.append([PI * 0.5, shown])
			rings.append([elevation, shown])
	rings.append([-PI * 0.5, rings[-1][1]])
	var surface := SurfaceTool.new(); surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in rings.size() - 1:
		if is_equal_approx(rings[index][0], rings[index + 1][0]): continue
		for segment in 24:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]: surface.set_color(rings[index + corner.y][1]); surface.add_vertex(View.direction(TAU * float(segment + corner.x) / 24.0, rings[index + corner.y][0]))
	dome.mesh = surface.commit()


func _process(_delta: float) -> void:
	if View.immersed() == immersed: return
	_draw_dome(distance); canvas.queue_redraw()


func _draw_bands() -> void:
	if immersed: return
	var width := canvas.size.x
	for index in bands.size():
		var packet: Dictionary = bands[index]
		var vertices: Array[Vector2] = packet["vertices"]
		var colors: Array[Color] = packet["colors"]
		var top := center.y + (vertices[0].y - 120.0) * factor
		var bottom := center.y + (vertices[2].y - 120.0) * factor
		if index == 0:
			top = -1.0
		if index == bands.size() - 1:
			bottom = canvas.size.y + 1.0
		var shown := PackedColorArray()
		for color in colors:
			shown.append(Color8(_display(color.r8), _display(color.g8), _display(color.b8)))
		canvas.draw_polygon(PackedVector2Array([Vector2(0.0, top), Vector2(width, top), Vector2(width, bottom), Vector2(0.0, bottom)]), PackedColorArray([shown[0], shown[1], shown[3], shown[2]]))


## The framebuffer keeps 5 bits per channel.
func _display(channel: int) -> int:
	return ((channel >> 3) * 255 + 15) / 31
