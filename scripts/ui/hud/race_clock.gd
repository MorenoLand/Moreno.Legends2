extends Control
## The running time of a circuit race: the window of message 20 (ST59, ST5A, ST5B), whose FB 23 the original formats again every frame from the window's time word.
const FRAME = preload("res://scripts/ui/common/native_menu_frame.gd")
var layout: Dictionary = {}
var font: Font
var origin := Vector2.ZERO
var frame := Rect2()
var read_text: Callable
func configure(dialogue: Control, window_layout: Array, text: Callable) -> void:
	layout = dialogue.layout; font = dialogue.font; read_text = text; mouse_filter = Control.MOUSE_FILTER_IGNORE; set_anchors_preset(Control.PRESET_FULL_RECT)
	origin = Vector2((int(window_layout[0]) << 8) | int(window_layout[1]), (int(window_layout[2]) << 8) | int(window_layout[3])); frame = Rect2(origin - Vector2(7, 3), Vector2(2 * int(window_layout[4]) + 3, 16 * (int(window_layout[5]) & 15) + 7))
func _process(_delta: float) -> void: queue_redraw()
func _draw() -> void:
	if font == null or layout.is_empty() or size.y <= 0: return
	var factor := size.y / 240.0; draw_set_transform(Vector2((size.x - 320.0 * factor) * 0.5, 0), 0, Vector2.ONE * factor)
	FRAME.draw(self, layout, "prompt", frame); draw_string(font, origin + Vector2(0, 3.0 + font.get_ascent(12)), str(read_text.call()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
