extends RefCounted
## The scroll bar beside the diary and item development lists (ST05 0x800E8438, the same routine at ST04 0x800ED7F8 and ST19 0x800F2CF4): caps, track, the arrow that lights while the list moves, and the thumb.
static var texture: Texture2D
static func draw(canvas: CanvasItem, origin: Vector2, list: Dictionary) -> void:
	if texture == null: texture = load("res://assets/menu/list_scroll_bar.png") as Texture2D
	var rows := int(list["rows"]); var count := int(list["count"]); var track := (rows - 2) * 16 + 8; var moving := int(list["move"]) + int(list["scrolling"]); var top := 16; var height := track
	canvas.draw_texture_rect_region(texture, Rect2(origin, Vector2(8, 16)), Rect2(0, 0, 8, 16))
	canvas.draw_texture_rect_region(texture, Rect2(origin + Vector2(0, 16), Vector2(8, track)), Rect2(0, 16, 8, 1))
	canvas.draw_texture_rect_region(texture, Rect2(origin + Vector2(0, 16 + track), Vector2(8, 16)), Rect2(0, 24, 8, 16))
	if moving < 0: canvas.draw_texture_rect_region(texture, Rect2(origin + Vector2(0, 8), Vector2(8, 8)), Rect2(8, 0, 8, 8))
	elif moving > 0: canvas.draw_texture_rect_region(texture, Rect2(origin + Vector2(0, 16 + track), Vector2(8, 8)), Rect2(8, 8, 8, 8))
	if count > rows: top += track * int(list["scroll"]) / count; height = (track * rows + count - 1) / count
	canvas.draw_texture_rect_region(texture, Rect2(origin + Vector2(0, top), Vector2(7, height)), Rect2(8, 16, 7, 1))
