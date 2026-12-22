extends RefCounted
## Hit targets of the bosses that register their hit words in the joint pool (SLES 0x8003EDEC): one body for every point or segment the original registered this frame, at its position and radius.

const Machine := preload("res://scripts/runner/mips_machine.gd")
const View := preload("res://scripts/runner/runner_actor_view.gd")
const Target := preload("res://scripts/runner/runner_barriers.gd").Target
const POOL_END := View.JOINT_POOL + 32 * View.JOINT_STRIDE

var targets: Dictionary = {}


func clear() -> void:
	for target: Node in targets.values():
		if is_instance_valid(target): target.queue_free()
	targets.clear()


func rids() -> Array[RID]:
	var result: Array[RID] = []
	for target: StaticBody3D in targets.values(): result.append(target.get_rid())
	return result


func flush(machine: Machine) -> void:
	for target: Target in targets.values():
		if target.damage == 0 and target.flags == 0: continue
		var address: int = target.get_meta("hit_word"); var word := machine.u32(address)
		machine.put32(address, ((word | target.flags) & 0xFFFFF000) | mini((word & 0xFFF) + target.damage, 0xFFF))
		target.damage = 0
		target.flags = 0


## `handled` holds the hit words the actor views already write.
func sync(level: Node3D, points: Array, handled: Dictionary) -> void:
	var live := {}; var count := {}
	for point: Dictionary in points:
		var owner: int = point["owner"]
		if owner < View.JOINT_POOL or owner >= POOL_END or handled.has(owner): continue
		count[owner] = int(count.get(owner, 0)) + 1
		var key := "%x:%d" % [owner, count[owner]]; live[key] = true
		var target: Target = targets.get(key)
		if target == null:
			target = Target.new()
			target.collision_layer = 8
			target.collision_mask = 0
			target.set_meta("hit_word", owner)
			var added := CollisionShape3D.new()
			added.shape = CapsuleShape3D.new()
			target.add_child(added)
			level.add_child(target)
			targets[key] = target
		var start := Vector3(-point["start"].x, -point["start"].y, point["start"].z) / 256.0
		var along := Vector3(-point["end"].x, -point["end"].y, point["end"].z) / 256.0 - start
		var capsule := target.get_child(0).shape as CapsuleShape3D
		capsule.radius = maxf(float(point["radius"]) / 256.0, 0.01)
		capsule.height = along.length() + capsule.radius * 2.0
		target.position = start + along * 0.5
		target.basis = Basis(Quaternion(Vector3.UP, along.normalized())) if along.length() > 0.001 else Basis.IDENTITY
	for key: String in targets.keys():
		if live.has(key): continue
		targets[key].queue_free()
		targets.erase(key)
