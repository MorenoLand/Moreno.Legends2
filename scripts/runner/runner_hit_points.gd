extends RefCounted
## Hit targets of the bosses that register their hit words in the joint pool (SLES 0x8003EDEC) and of the objects that keep them in their own record without a body the view can stand for (the turrets of ST13, class 38: +0x15C and +0x164): one body for every point or segment the original registered this frame, at its position and radius.

const Machine := preload("res://scripts/runner/mips_machine.gd")
const View := preload("res://scripts/runner/runner_actor_view.gd")
const Target := preload("res://scripts/runner/runner_barriers.gd").Target
const POOL_END := View.JOINT_POOL + 32 * View.JOINT_STRIDE
const OBJECTS := 0x8007A140
const OBJECT_STRIDE := 0x16C
const OBJECT_COUNT := 24
const EFFECTS := 0x80098B08
const EFFECT_STRIDE := 0xCC
const EFFECT_COUNT := 128

var targets: Dictionary = {}
## The bodies of the last tick for the hose: hit word address and capsule in stage space, and the hit words water has reached since.
var capsules: Array = []
var sprayed: Dictionary = {}


func clear() -> void:
	for target: Node in targets.values():
		if is_instance_valid(target): target.queue_free()
	targets.clear()
	capsules.clear()
	sprayed.clear()


func rids() -> Array[RID]:
	var result: Array[RID] = []
	for target: StaticBody3D in targets.values(): result.append(target.get_rid())
	return result


## Water of the Hydro Hose: the word goes to the first body the segment's sphere touches.
func spray(point: Vector3, radius: float, word: int) -> bool:
	for capsule: Dictionary in capsules:
		if Geometry3D.get_closest_point_to_segment(point, capsule["start"], capsule["end"]).distance_to(point) > radius + float(capsule["radius"]): continue
		sprayed[capsule["owner"]] = word
		return true
	return false


func flush(machine: Machine) -> void:
	for address: int in sprayed: machine.put32(address, machine.u32(address) | int(sprayed[address]))
	sprayed.clear()
	for target: Target in targets.values():
		if target.damage == 0 and target.flags == 0: continue
		var address: int = target.get_meta("hit_word"); var word := machine.u32(address)
		machine.put32(address, ((word | target.flags) & 0xFFFFF000) | mini((word & 0xFFF) + target.damage, 0xFFF))
		target.damage = 0
		target.flags = 0


## Whether the word belongs to the joint pool or to an object of either pool whose view takes no hits itself (the fires of ST1E have no model, so no view).
static func _served(owner: int, handled: Dictionary) -> bool:
	if owner >= View.JOINT_POOL and owner < POOL_END: return not handled.has(owner)
	if owner >= EFFECTS and owner < EFFECTS + EFFECT_COUNT * EFFECT_STRIDE: return not handled.has(owner - (owner - EFFECTS) % EFFECT_STRIDE)
	var slot := (owner - OBJECTS) / OBJECT_STRIDE
	return owner >= OBJECTS and slot < OBJECT_COUNT and not handled.has(OBJECTS + slot * OBJECT_STRIDE)


## `handled` holds the hit words the actor views already write and the objects of those views.
func sync(level: Node3D, points: Array, handled: Dictionary) -> void:
	var live := {}; var count := {}
	capsules.clear()
	for point: Dictionary in points:
		var owner: int = point["owner"]
		capsules.append({"owner": owner, "start": Vector3(-point["start"].x, -point["start"].y, point["start"].z) / 256.0, "end": Vector3(-point["end"].x, -point["end"].y, point["end"].z) / 256.0, "radius": float(point["radius"]) / 256.0})
		if not _served(owner, handled): continue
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
			target.add_to_group("lock_targets")
			level.add_child(target)
			targets[key] = target
		target.set_meta("native_lock_on", {"mask": point["mask"], "point_offset_raw": [0, 0, 0]})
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
