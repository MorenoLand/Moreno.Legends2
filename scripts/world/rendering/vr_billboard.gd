extends Node
## Turns its parent sprite to the head without the head's roll while the headset is on; the sprite's own billboard mode returns afterwards.
var turned := false
func _ready() -> void: process_priority = 1000; process_mode = Node.PROCESS_MODE_ALWAYS; _process(0.0)
func _process(_delta: float) -> void:
	var node := get_parent() as GeometryInstance3D; var view: Camera3D = preload("res://scripts/world/rendering/vr_view.gd").camera(self); var turn := VR.active and view != null and view == VR.head
	if node == null or not turn and not turned: return
	var material := node.material_override as BaseMaterial3D; var mode := BaseMaterial3D.BILLBOARD_DISABLED if turn else BaseMaterial3D.BILLBOARD_ENABLED
	if turn != turned:
		turned = turn
		if node is SpriteBase3D: (node as SpriteBase3D).billboard = mode
		if material != null: material.billboard_mode = mode
	var size := node.scale if material == null or material.billboard_keep_scale else Vector3.ONE
	if turn: node.global_basis = preload("res://scripts/world/rendering/vr_view.gd").facing(view, node.global_position) * Basis.from_scale(size)
	else: node.basis = Basis.from_scale(size)
