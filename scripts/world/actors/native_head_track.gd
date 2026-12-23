extends Node
## Roll's head turn (ST08T 0x800E9430..0x800E9660 following, 0x800EC080..0x800EC2A0 at the pad): the head follows the player at any distance and returns to centre while she is busy.
const Facing := preload("res://scripts/world/actors/native_talk_facing.gd")
var actor: Node3D
var player: CharacterBody3D
var gameplay: Node3D
var head: SkeletonModifier3D
var yaw := 0
var pitch := 0
var pitch_step := 64
var pitch_dead := 32
var talking := false
var standing := false
var elapsed := 0.0
func configure(owner: Node3D, target: CharacterBody3D, host: Node3D) -> bool:
	actor = owner; player = target; gameplay = host
	var skeleton := actor.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null or skeleton.get_bone_count() < 2 or player == null: return false
	head = preload("res://scripts/world/actors/native_head_look.gd").new(); skeleton.add_child(head)
	return true
## Stands in for the behaviour of an actor that does not walk (the pad callback ticks every 25 Hz frame).
func stand() -> void: pitch_step = 32; pitch_dead = 16; standing = true
func begin_talk() -> void: talking = true
func end_talk() -> void: talking = false
func _physics_process(delta: float) -> void:
	if not standing or not is_instance_valid(gameplay) or not bool(gameplay.get("playable")) or bool(gameplay.get("loading")) and not talking: return
	elapsed += delta * 25.0
	while elapsed >= 1.0:
		elapsed -= 1.0
		# The talk substate 0x800EC5E0 centres the head, except between the flags its first message sets (0x681 up to 0x682), when it looks aside.
		var flags: Dictionary = gameplay.native_context.get("event_flags", {}); var aside := talking and bool(flags.get(0x681, flags.get("1665", false))) and not bool(flags.get(0x682, flags.get("1666", false)))
		step(not talking or aside, aside)
func step(track: bool, aside: bool = false) -> void:
	if head == null or not is_instance_valid(player): return
	if track:
		var bearing := Facing._heading(actor.global_position, player.global_position) - (0x180 if aside else 0)
		var yaw_error := ((roundi(-actor.global_rotation.y * 4096.0 / TAU) + yaw) & 4095) - (bearing & 4095)
		if absi(yaw_error) > 2048: yaw_error -= 4096 * signi(yaw_error)  # both ends of the half turn keep their sign (ST08T 0x800E9540..0x800E9564)
		if yaw_error < -32: yaw = mini(yaw + 64, 0x300)
		elif yaw_error > 32: yaw = maxi(yaw - 64, -0x300)
		var pitch_error := pitch + (roundi((player.global_position.y - actor.global_position.y) * 256.0) >> 1) - (0xc0 if aside else 0)
		if pitch_error < -pitch_dead: pitch = mini(pitch + pitch_step, 0x200)
		elif pitch_error > pitch_dead: pitch = maxi(pitch - pitch_step, -0x200)
	else: yaw = int(move_toward(yaw, 0, 64)); pitch = int(move_toward(pitch, 0, 64))
	head.yaw_units = yaw; head.pitch_units = pitch
