extends "res://scripts/ui/menus/development_menu.gd"
# Roll's diary (scene 0x74 of ST05T, started by dialogue flag 0x690): the list of entries (0x800E78C8) and the reading window (0x800E7AC4).
# The entry list is the 32 byte block at 0x8009C874 (0xFF free, bit 7 unread), filled by SLES 0x80051710 at every area start; it is kept in native_context["native_diary"].
const DIARY_STAGE := "ST05"
const OPEN_FLAG := 0x690
const FIRST_FLAG := 0x220
const SLOTS := 32
const UNREAD := 0x80
const UNREAD_COLOUR := 0xE0F2
const ROWS := 6
const LIST_ORIGIN := Vector2(97, 92)
const LIST_FRAME := Rect2(75, 87, 171, 103)  # window command of message 40: origin (82, 90), width 84, 6 lines
const HAND_X := 81
# Entries 1..12 (SLES 0x800104C8): the event that unlocks them; 7 and 9 have a second condition and 10 is unused.
const EVENTS := {1: 0xDA, 2: 0xD8, 3: 0xD9, 4: 0x3D6, 5: 0x3D5, 6: 0x128, 8: 0xDE, 11: 0x69, 12: 0x3F9}
# Entries bound to one story step (SLES 0x800104F8): [slot, entry code, required event or 0].
const STORY := {1: [[0x0E, 0x15, 0x593]], 2: [[0x0F, 0x16, 0x5A0]], 4: [[0x10, 0x17, 0], [0x11, 0x18, 0x5B5]], 5: [[0x12, 0x19, 0]], 7: [[0x13, 0x1A, 0x582]], 9: [[0x14, 0x1B, 0]], 10: [[0x15, 0x1C, 0], [0x16, 0x1D, 0x3D1]], 11: [[0x17, 0x1E, 0]], 13: [[0x18, 0x1F, 0], [0x19, 0x20, 0x3D2]], 14: [[0x1A, 0x21, 0]], 16: [[0x1B, 0x22, 0], [0x1C, 0x23, 0x3D3]], 18: [[0x1D, 0x24, 0], [0x1E, 0x25, 0]]}
var diary: Dictionary = {}
static func open(gameplay: Node) -> void:
	var menu := new(); gameplay.get_node("HUD").add_child(menu)
	await menu.read_diary(gameplay)
	if is_instance_valid(menu): menu.queue_free()
static func unlock(context: Dictionary) -> void:
	var flags: Dictionary = context.get("event_flags", {}); var entries: Array = context.get("native_diary", []).duplicate(); var story := int(context.get("native_save_byte14", 0))
	var event := func(id: int) -> bool: return bool(flags.get(id, flags.get(str(id), false)))
	var add := func(slot: int, code: int) -> void:
		if event.call(FIRST_FLAG + slot) or entries.size() >= SLOTS: return
		flags[FIRST_FLAG + slot] = true; entries.append(code | UNREAD)
	for slot in range(1, 13):
		if EVENTS.has(slot) and event.call(EVENTS[slot]) or slot == 7 and (story != 0 or event.call(0x5F0)) and not event.call(0xD1) or slot == 9 and not event.call(0x100) and event.call(0x164): add.call(slot, slot)
	if story == 0 and event.call(0x5F0): add.call(0x0D, 0x13 if event.call(0x129) else 0x14)
	if story == 1: add.call(0, 0x12 if event.call(0x89) else 0x11 if event.call(0x88) else 0x10)
	for entry: Array in STORY.get(story, []):
		if int(entry[2]) == 0 or event.call(entry[2]): add.call(entry[0], entry[1])
	context["event_flags"] = flags; context["native_diary"] = entries
func read_diary(gameplay: Node) -> bool:
	host = gameplay; stage = DIARY_STAGE
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/diary/diary.json"))
	if not source is Dictionary: push_error("Missing diary data"); return false
	diary = source; layout = host.dialogue_box.layout; font = host.dialogue_box.font; colour_fonts = host.dialogue_box.colour_fonts
	messages = Node.new(); messages.set_script(EVENT_SCRIPT); add_child(messages)
	if not messages.configure(self, "res://assets/diary/manifest.json", message_context) or not messages.prepare_stage(stage): push_error("Missing diary message bank"); return false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; z_index = 20
	surface = Control.new(); surface.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(surface)
	list_hand = HAND.new(); list_hand.configure(Vector2.ZERO); list_hand.hide(); surface.add_child(list_hand); choice_hand = HAND.new(); choice_hand.configure(Vector2.ZERO); choice_hand.hide(); surface.add_child(choice_hand)
	resized.connect(_layout); _layout(); message_context["event_flags"] = {}
	list = {"cursor": 0, "scroll": 0, "count": 1, "rows": ROWS, "move": 0, "scrolling": 0, "sound": ""}
	while true:
		var code := await _pick_entry()
		if code < 0: break
		_say(3, code); await _wait_closed(3); _mark_read(code)
	_set_flag(OPEN_FLAG, false); return true
func _entries() -> Array: return host.native_context.get("native_diary", [])
func _mark_read(code: int) -> void:
	var entries := _entries()
	for index in range(entries.size()):
		if int(entries[index]) & 0x7F == code: entries[index] = code; break
func _pick_entry() -> int:
	list_codes.clear(); var entries := _entries()
	for index in range(entries.size() - 1, -1, -1): list_codes.append(int(entries[index]))
	list_codes.append(int(diary["cancel"])); list["count"] = list_codes.size(); list.erase("step"); RULES.cursor_step(list, {})
	_say(4, 41); _open_frame(1, LIST_FRAME); list_active = true; var picked := 0
	while picked == 0:
		await _tick()
		picked = int(list.get("step", 0)); list.erase("step")
	list_active = false; _close(4); _close(1)
	var code := list_codes[int(list["scroll"]) + int(list["cursor"])] & 0x7F
	return -1 if picked < 0 or code == int(diary["cancel"]) else code
func _draw() -> void:
	if layout.is_empty() or size.y <= 0: return
	var factor := size.y / 240.0; draw_set_transform(Vector2((size.x - 320.0 * factor) * 0.5, 0), 0, Vector2.ONE * factor)
	for id in [4, 1, 3]:
		if not windows.has(id): continue
		var window: Dictionary = windows[id]; FRAME.draw(self, layout, "prompt", window["frame"])
		var origin: Vector2 = window["layouts"][window["page"]]["origin"]; var remaining := int(window["glyphs"]); var y := origin.y + 3.0 + font.get_ascent(12)
		for line in str(window["pages"][window["page"]]).split("\n"):
			var shown := mini(remaining, line.length())
			if shown > 0: _draw_text(Vector2(origin.x, y), line.substr(0, shown), Color.WHITE)
			remaining = maxi(remaining - line.length() - 1, 0); y += 16.0
	list_hand.visible = list_active
	if list_active: _draw_list()
func _draw_list() -> void:
	var scroll := int(list["scroll"]); var shifting := int(list["scrolling"]); var offset := 0
	if shifting != 0 and absi(shifting) < 3:
		var phase := absi(shifting) % 3
		if shifting > 0: offset = 10 if phase == 1 else 5
		else: offset = 5 if phase == 1 else 10
	var base := scroll - (1 if shifting < 0 else 0)
	for row in range(ROWS + 1):
		var index := base + row; var y := LIST_ORIGIN.y - offset + 16 * row
		if index < 0 or index >= list_codes.size() or y < LIST_ORIGIN.y - 6 or y > LIST_ORIGIN.y + 16 * (ROWS - 1): continue
		var title := str(diary["titles"][list_codes[index] & 0x7F]); _draw_text(Vector2(LIST_ORIGIN.x, y + 3.0 + font.get_ascent(12)), (String.chr(UNREAD_COLOUR) + title) if list_codes[index] & UNREAD else title, Color.WHITE)
	if scroll > 0: _draw_arrow(PackedVector2Array([Vector2(233, 100), Vector2(243, 100), Vector2(238, 93)]))
	if list_codes.size() - scroll > ROWS: _draw_arrow(PackedVector2Array([Vector2(233, 177), Vector2(243, 177), Vector2(238, 184)]))
	var bob: int = [2, 2, 2, 1, 1, 0, -1, -1, -2, -2, -2, -1, -1, 0, 1, 1][(ticks >> 1) & 15]; list_hand.select_at(Vector2(HAND_X + bob, LIST_ORIGIN.y + 16 * int(list["cursor"])))
