extends MeshInstance3D
## Bubbles under water (GAME 0x800CCAE8, stage class 0x48, ST50 0x800F70EC): one emitter per step and jump, six per landing; each lets one bubble go per tick until its limit, and the bubbles drift, rise and dim. The skate jets (GAME 0x800CCC0C, variant 0x80) let eight go from each foot, thrown backwards at 0x20 raw per tick.
const FRAMES := 4
var player: Node3D
var shapes := ImmediateMesh.new()
var emitters: Array[Dictionary] = []
var bubbles: Array[Dictionary] = []
var elapsed := 0.0
func configure(owner_player: Node3D) -> void:
	player = owner_player; top_level = true; mesh = shapes; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; extra_cull_margin = 4.0
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/effects/manifest.json"))
	if not manifest is Dictionary or not manifest.get("status", {}).has("bubble"): return
	var material := ShaderMaterial.new(); material.shader = preload("res://shaders/status_shape.gdshader"); material.set_shader_parameter("textured", true); material.set_shader_parameter("strip", load("res://assets/effects/" + str(manifest["status"]["bubble"]))); material_override = material
	player.footstep.connect(release.bind(1)); player.jumped.connect(release.bind(1)); player.landed.connect(release.bind(6))
func release(count: int) -> void:
	if not player.underwater: return
	for index in count: emitters.append({"left": 4 + (randi() & 3), "life": 24 + (randi() & 15)})
func jet(skeleton: Skeleton3D, yaw: float) -> void:
	for joint: int in [11, 14]: emitters.append({"left": 8, "life": 16 + (randi() & 3), "skeleton": skeleton, "joint": joint, "yaw": yaw})
func _physics_process(delta: float) -> void:
	if emitters.is_empty() and bubbles.is_empty(): return
	elapsed += delta * 25.0
	while elapsed >= 1.0: elapsed -= 1.0; _tick()
func _tick() -> void:
	for emitter in emitters:
		var origin := player.global_position; var drift := Vector3.ZERO
		if emitter.has("joint"):
			var skeleton: Skeleton3D = emitter["skeleton"]; origin = skeleton.global_transform * skeleton.get_bone_global_pose(int(emitter["joint"])).origin - Vector3.UP * 16.0 / 256.0
			drift = Basis.from_euler(Vector3(float((randi() & 511) - 256) * TAU / 4096.0, float(emitter["yaw"]) + float((randi() & 511) - 256) * TAU / 4096.0, 0.0)) * Vector3(0, 0, 32.0 / 256.0)
		bubbles.append({"drift": drift, "at": origin + Vector3((randi() & 31) - 16, (randi() & 31) - 16, (randi() & 31) - 16) / 256.0, "life": emitter["life"], "size": 1 + (randi() & 7)}); emitter["left"] -= 1
	emitters = emitters.filter(func(emitter: Dictionary) -> bool: return int(emitter["left"]) > 0)
	bubbles = bubbles.filter(func(bubble: Dictionary) -> bool: return int(bubble["life"]) > 0)
	shapes.clear_surfaces(); global_transform = Transform3D.IDENTITY; var camera: Camera3D = preload("res://scripts/world/rendering/vr_view.gd").camera(self)
	if bubbles.is_empty() or camera == null: return
	var turn: Basis = preload("res://scripts/world/rendering/vr_view.gd").facing(camera, bubbles[0]["at"]); var right := turn.x; var up := turn.y
	shapes.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for bubble in bubbles:
		bubble["at"] += bubble["drift"] + Vector3((randi() & 255) - 128 >> 4, -((randi() & 63) - 256 >> 4), (randi() & 255) - 128 >> 4) / 256.0
		var life := int(bubble["life"]); var half := float(bubble["size"]) / 256.0; var shade := Color8(mini(life * 16, 128), mini(life * 16, 128), mini(life * 16, 128)); shapes.surface_set_color(shade)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			shapes.surface_set_uv(Vector2((float(life & 3) + corner.x) / FRAMES, corner.y)); shapes.surface_add_vertex(bubble["at"] + right * (corner.x * 2.0 - 1.0) * half + up * (1.0 - corner.y * 2.0) * half)
		bubble["life"] = life - 1
	shapes.surface_end()
