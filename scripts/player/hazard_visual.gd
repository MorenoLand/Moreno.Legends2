extends Node3D
## Flames or frost on the body (GAME 0x800D5E94): one additive 32x32 sprite per joint listed for the effect's age, and the body colour of the same handlers (player +0x2A8).
const NEUTRAL := 128.0
const FRAMES := 8
const JOINT_ROWS := 16
var player: Node
var hazards: RefCounted
var data: Dictionary = {}
var ages := [0, 0]
var jam_level := 0
var arcs := 0
var arc_slots := 0
var shapes: MeshInstance3D
var tint := Vector3(NEUTRAL, NEUTRAL, NEUTRAL)
var ticks := 0
var sprites: Array[MeshInstance3D] = []
var materials: Array[ShaderMaterial] = []
func configure(owner_player: Node, state: RefCounted) -> void:
	player = owner_player; hazards = state; top_level = true
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/effects/manifest.json"))
	data = manifest.get("status", {}) if manifest is Dictionary else {}
	if data.is_empty(): return
	var quad := QuadMesh.new(); quad.size = Vector2.ONE * float(data["half_size_raw"]) * 2.0 / 256.0
	shapes = preload("res://scripts/player/status_shapes.gd").new(); add_child(shapes); shapes.configure("res://assets/effects/" + str(data["arc"]))
	for kind in 2:
		var material := ShaderMaterial.new(); material.shader = preload("res://shaders/status_sprite.gdshader")
		material.set_shader_parameter("strip", load("res://assets/effects/" + str(data["cold" if kind == hazards.COLD else "fire"]))); material.set_shader_parameter("shade", (40.0 if kind == hazards.COLD else 56.0) / NEUTRAL); materials.append(material)
	for slot in 2 * JOINT_ROWS:
		var sprite := MeshInstance3D.new(); sprite.mesh = quad; sprite.material_override = materials[slot / JOINT_ROWS]; sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; sprite.visible = false; add_child(sprite); sprites.append(sprite)
func tick() -> void:
	ticks += 1; var color := Vector3(NEUTRAL, NEUTRAL, NEUTRAL)
	for kind in 2:
		var on: bool = hazards.active(kind)
		var age := int(ages[kind])
		if on: age = mini(age + 1, 15) if age < 16 else clampi(30 - age, 1, 15)
		elif age > 0: age = (30 - age if age < 16 else age) + 2
		ages[kind] = age if age < 32 else 0
		if int(ages[kind]) > 0:
			var level := age if age < 16 else maxi(30 - age, 0)
			if on and ticks % 24 == 0: player.special_sound_requested.emit(0x144)
			color = Vector3(126 - 2 * level, 126 - 2 * level, 131 + 4 * level) if kind == hazards.COLD else Vector3(135 + 8 * level, 120 - 8 * level, 120 - 8 * level)
	jam_level = mini(jam_level + 1, 16) if hazards.jammed() else maxi(jam_level - 1, 0)
	var shocked: bool = hazards.active(hazards.SHOCK); var lit: Array[int] = []
	arc_slots = 8 if shocked else maxi(arc_slots - 2, 0)
	for arc in arc_slots:
		if randi() & 3 == 0: lit.append(arc)
	arcs = lit.size() if shocked else 0
	# GAME 0x800D6444, 0x800D7750: the jam's yellow gives way to fire and cold, the shock's flash to all three; four lit arcs flash and sound, three glow.
	if color == Vector3(NEUTRAL, NEUTRAL, NEUTRAL):
		if jam_level > 0: color = Vector3(120 + 8 * jam_level, 120 + 8 * jam_level, 136 - 8 * jam_level)
		elif arcs >= 4: color = Vector3(255, 192, 0); player.special_sound_requested.emit(0x143)
		elif arcs == 3: color = Vector3(192, 160, 0)
	if color != tint: tint = color; player.set_body_tint(tint / NEUTRAL)
	if shapes != null: shapes.draw(player.body_skeleton() if player.player_model.is_visible_in_tree() else null, lit, arcs >= 4, hazards.jammed(), ticks)
func _process(_delta: float) -> void:
	if sprites.is_empty(): return
	var skeleton: Skeleton3D = player.body_skeleton()
	for kind in 2:
		var row: Array = data["joints"][int(ages[kind]) >> 1]; var live: bool = int(ages[kind]) > 0 and skeleton != null and player.player_model.is_visible_in_tree()
		for slot in JOINT_ROWS:
			var sprite := sprites[kind * JOINT_ROWS + slot]; var joint := int(row[slot]) if live and slot < _count(row) else -1
			sprite.visible = joint >= 0 and joint < skeleton.get_bone_count() and not _sunk(joint) if joint >= 0 else false
			if sprite.visible: sprite.global_position = (skeleton.global_transform * skeleton.get_bone_global_pose(joint)).origin; sprite.set_instance_shader_parameter("frame", float((ticks + slot) % FRAMES))
func _count(row: Array) -> int:
	var end := row.find(-1.0); return end if end >= 0 else row.size()
## Joints under the lava carry no flame: the feet from depth 0x19, the shins from 0x31.
func _sunk(joint: int) -> bool: return joint in [10, 13] and hazards.depth > 0x30 or joint in [11, 14] and hazards.depth > 0x18
