extends RefCounted
## One running instance of the original game code for a stage: loads the generated units and the stage images, performs the original stage and area set-up and advances the original gameplay frame.

const Machine := preload("res://scripts/runner/mips_machine.gd")
const Hle := preload("res://scripts/runner/hle.gd")
const Gpu := preload("res://scripts/runner/runner_gpu.gd")
const DIRECTORY := "res://assets/runner/"
const GAME_BLOCK := 0x8009C7E8
const REQUEST := 0x80078D08
## The stage load state (GAME 0x800AFD88) leaves block byte 0 at 3 when it finishes; GAME 0x800BE39C ignores message requests in any other state.
const PLAYING := 3
const STAGE_BYTE := 0x8009C7F8
const AREA_BYTE := 0x8009C7F9
const STORY_PENDING := 0x8009C7FC
const STORY_COMMITTED := 0x8009C7FD
const ARCHIVE_IDS := 0x800DBAB4
const OVERLAY_IDS := 0x800DBB70
const PLAYER := 0x8008C0A0
const CAMERA_SCRATCH := 0x801F0000
const GEOMETRY := {24: 160 << 16, 25: 120 << 16, 26: 0x180, 27: -0x1062, 28: 0x1400000, 29: 0x155, 30: 0x100}
const RECORD_LIST := 0x8009C2E8
const RECORD_END := 0x1F80006C
const RECORD_BYTES := 20
const RECORD_SLOTS := 64
const PRIMITIVE_RECORDS := 0x801F2800
const PRIMITIVE_END := 0x1F800050
const PRIMITIVE_CURSOR := 0x1F80004C
const RECORD_SHIFT := 0x1F8000B5
const CAMERA_MATRIX := 0x1F800014
## Words of the primitive record types the renderer pass 0x800390EC knows (it stops at any other); 0xF4 holds screen coordinates, the others world positions (0xF0 and 0xF8 scaled by the shift byte).
const PRIMITIVE_WORDS := {0x2C: 10, 0xF0: 6, 0xF4: 6, 0xF8: 8}
const FLAG_BASE := 0x80098538
const FLAG_BYTES := 256
const POOL_BASE := 0x8007A140
const POOL_STRIDE := 0x16C
const POOL_SLOTS := 24
const EFFECT_BASE := 0x80098B08
const EFFECT_STRIDE := 0xCC
const EFFECT_SLOTS := 128
## The body list GAME 0x800B8AA0 appends to (12 byte entries: actor, kind s16, parameter s16, extra) and the hit pass 0x800B8B0C consumes; the entries stay in memory after the pass, so the frame starts them zeroed and the actors that registered a body this frame are the nonzero ones.
const BODY_LIST := 0x80096950
const BODY_SLOTS := 64
const BODY_BYTES := 12
## The disc command queue of the original: sixteen 16 byte commands (type 1 reads the file id at +2, type 3 seeks a stream) at the address SLES 0x8001790C stores in the write pointer. The runner has no drive, so each frame ends by serving the reads of the stage's sub-stage packs ("bank_loads" of the manifest) and emptying the queue as 0x8001B0A4 does; a looping stream (0x8001BF64) files a seek every frame.
const READ_QUEUE := 0x80078D64
const READ_COMMANDS := 0x8009EA48
const STREAM_CLOCK := 0x8019E20C
const STREAM_LEAD := 3
const MODEL_BANK_USED := 0x1F80000C
const MODEL_BANKS := [0x80124800, 0x8013C800]
const NEW_GAME := [[0x8003D1EC, 1], [0x800B8A7C], [0x800390C4], [0x800160EC], [0x800AE328, 0], [0x800C0284, 0], [0x800C256C, 0], [0x800BB0F0, 0], [0x800C35B0, 0]]
const DIFFICULTY_BYTE := 0x8009C7FE

var machine: Machine
var hle := Hle.new()
var stage := ""
var manifest := {}
## The event flags as the stage load found them; what the stage set-up changed (door locks such as ST3D 0x711) is the difference to the flags after begin().
var entry_flags := PackedByteArray()
var frame_count := 0
var directory := DIRECTORY
var loaded_module := ""
var stream_start := -1
var archive: Dictionary = {}


func open(stage_name: String, source := DIRECTORY) -> bool:
	directory = source
	var text := FileAccess.get_file_as_string(directory + "manifest.json")
	if text.is_empty():
		return false
	manifest = JSON.parse_string(text)
	if not manifest["stages"].has(stage_name):
		return false
	stage = stage_name
	var entry: Dictionary = manifest["stages"][stage]
	machine = Machine.new(directory)
	machine.set_hle(hle)
	machine.load_image(directory + str(manifest["ram"]), 0x80000000)
	machine.load_image(directory + str(entry["image"]), int(entry["base"]))
	for kind in ["models", "root", "bank1"]:
		if entry.has(kind):
			machine.load_image(directory + str(entry[kind]["file"]), int(entry[kind]["address"]))
	if not machine.load_unit_file("engine", directory + "engine.gd") or not machine.load_unit_file("ovl", directory + str(entry["unit"])):
		return false
	if stage == Hle.Tube.STAGE:
		machine.fn[Hle.Tube.ADDRESS] = hle.tube_wall
	return true


## Runs the new-game initialisers, then the original stage set-up (GAME 0x800BA374) and area set-up (GAME 0x800BA48C) for the given stage number and area.
func begin(stage_number: int, area: int, story: int, flags := {}, difficulty := 1) -> void:
	select_archive(stage_number, area, story, flags)
	machine.put8(0x1F80000D, 0)
	machine.put32(READ_QUEUE, READ_COMMANDS)
	machine.put8(DIFFICULTY_BYTE, difficulty)  # the player initialiser 0x800C35B0 picks the kit and license flags by it
	for call in NEW_GAME:
		machine.call_function(call[0], call[1] if call.size() > 1 else 0)
	set_difficulty(difficulty)
	for section: Dictionary in manifest.get("player", []):
		machine.load_image(directory + str(section["file"]), int(section["address"]))
	for index in 64:
		machine.put16(0x800965D8 + 2 * index, machine.s16(0x80073E4E + 4 * index * 64))
		machine.put16(0x800968D0 + 2 * index, machine.s16(0x80073E4C + 4 * index * 64))
	for register in GEOMETRY:
		machine.gte.ctc2(register, GEOMETRY[register])
	machine.put8(STAGE_BYTE, stage_number)
	machine.put8(AREA_BYTE, area)
	machine.put8(STORY_PENDING, story)
	machine.put8(STORY_COMMITTED, story)
	for id in flags:
		if flags[id]:
			set_flag(int(id))
	entry_flags = read_flags()
	machine.call_function(0x800BA374)
	machine.call_function(0x800BA48C, 0)
	machine.put8(GAME_BLOCK, PLAYING)
	machine.put32(READ_QUEUE, READ_COMMANDS)


## The difficulty of the game block and the hit point and damage tables GAME 0x800D97B4 picks for it.
func set_difficulty(value: int) -> void:
	machine.put8(DIFFICULTY_BYTE, value)
	machine.call_function(0x800D97B4, value)


## The original's walk through a door to another area of the stage: GAME 0x800B7BB4 files request type 1 and the state at 0x800AF074 clears it, places the player and changes the area (0x800B0420), and runs the area set-up 0x800BA48C(1), which first frees every object not marked persistent (SLES 0x8003D658(0x1FFE, 0x80) and the pool sweep), then 0x800BF22C; request type 0xFF, the streaming hand-over, keeps every object.
func walk_to_area(area: int, position: Array, yaw: int) -> void:
	machine.put8(REQUEST, 0)
	machine.put8(REQUEST + 1, 0)
	machine.put8(REQUEST + 4, machine.u8(STAGE_BYTE))
	machine.put8(REQUEST + 5, area)
	for index in 3:
		machine.put16(REQUEST + 0x10 + 2 * index, position[index])
	machine.put16(REQUEST + 0x16, yaw)
	machine.call_function(0x800B0420, GAME_BLOCK)
	for address in [0x800C0478, 0x800C0FF0]:
		machine.call_function(address)
	machine.call_function(0x800BA48C, 1)
	machine.call_function(0x800BF22C)


## Before a stage loads, GAME 0x800BA7B0 runs the stage's own function, which picks its archive and overlay by story byte and flags; a pair other than the default replaces the model archive, the textures and, where it differs, the stage root. The host switches its model directory on the "bank" event.
func select_archive(stage_number: int, area: int, story: int, flags := {}) -> void:
	var archives: Dictionary = manifest["stages"][stage].get("archives", {})
	if archives.is_empty():
		return
	machine.put8(STAGE_BYTE, stage_number)
	machine.put8(AREA_BYTE, area)
	machine.put8(STORY_PENDING, story)
	for id in flags:
		if flags[id]:
			set_flag(int(id))
	machine.call_function(0x800BA7B0, stage_number)
	var wanted: Dictionary = archives.get("%x_%x" % [machine.u16(ARCHIVE_IDS + 2 * stage_number), machine.u16(OVERLAY_IDS + 2 * stage_number)], {})
	if wanted == archive:
		return
	archive = wanted
	for kind in ["models", "root"]:
		if archive.has(kind):
			machine.load_image(directory + str(archive[kind]["file"]), int(archive[kind]["address"]))
	hle.bridge.log.append(["bank", {"bank": 0, "models_directory": archive["models_directory"], "vram": archive["vram"]}])


## Re-creates the per-frame renderer bookkeeping of the original main loop (SLES 0x80011000..0x800110B0) that the update code writes through: buffer parity, the primitive list pointers and the two record lists the renderer drains (GAME 0x800390C4 resets them; the renderer itself only does so when the frame drew primitives, which the original's HUD always guarantees: without it the 64 slot list at 0x8009C2E8 that every dropped item appends to overflows into the game block).
func begin_frame() -> void:
	machine.gte.depths = {}
	Gpu.clear_pictures(machine)
	machine.call_function(0x800390C4)
	for word in BODY_SLOTS * (BODY_BYTES >> 2):
		machine.put32(BODY_LIST + word * 4, 0)
	var parity := (machine.u8(0x1F800004) ^ 1) & 1
	machine.put8(0x1F800004, parity)
	machine.put16(0x1F800006, machine.u16(0x1F800006) + 1)
	machine.put32(0x1F800048, 0x8007D120 + (parity << 14))
	machine.put32(0x1F800050, 0x801F2800 + parity * 0x6000)
	machine.put32(0x1F80004C, machine.u32(0x80068088 + parity * 4 + machine.u8(0x1F80000B) * 8))
	direct_start = machine.u32(PRIMITIVE_CURSOR)
	direct_end = direct_start


## The part of the primitive buffer the update code of the last frame filled itself (actors such as class 0x0E of ST11 write their packets without an effect record).
## A slot of the ordering table is a quarter of the view depth. Whole-screen effects use the first slots, so those packets stay on the canvas.
const DIRECT_SLOT := 0x10
var direct_start := 0
var direct_end := 0


## Drops the packets a handler writes itself because the port draws that effect; the rest of the handler still runs.
func leave_out(address: int) -> void:
	if not machine.fn.has(address):
		return
	var original: Callable = machine.fn[address]
	machine.fn[address] = func() -> void:
		var cursor := machine.u32(PRIMITIVE_CURSOR)
		original.call()
		machine.put32(PRIMITIVE_CURSOR, cursor)


## One original gameplay frame: the game state function (stage hook, update pass, area and stage requests), then the main loop's pool sweep (SLES 0x8003EC04 clears the pool bits that actor and object frees only queue; without it every spawn keeps its slot and the 24 actor slots run out).
func frame() -> void:
	begin_frame()
	_tick_stream()
	hle.tick()
	machine.call_function(0x8001D858)
	machine.call_function(0x800AEB30, GAME_BLOCK)
	direct_end = machine.u32(PRIMITIVE_CURSOR)
	machine.call_function(0x8003EC04)
	_serve_reads()
	frame_count += 1


## The clock of the credits stream is the number of the last chunk read (SLES 0x800191E8 stores the number in the chunk's header at 0x8019E20C). Two chunks fit into sound memory and two into RAM, so with full buffers it is three ahead of the chunk that plays; the time of the disc reads themselves is not modelled.
func _tick_stream() -> void:
	if not hle.bridge.stream_active:
		return
	var stream: Dictionary = manifest["stages"][stage]["stream"]
	var playing := int(float(frame_count - stream_start) / (25.0 * Engine.time_scale) / float(stream["chunk_seconds"]))
	machine.put32(STREAM_CLOCK, mini(playing + STREAM_LEAD, int(stream["chunks"]) - 1))
	hle.bridge.stream_active = playing < int(stream["chunks"])


## The loader (SLES 0x80018B04) puts a pack's model archive in the bank the scratch byte does not name; the stage code flips the byte and points the model pointer at the archive's table (0x80023040).
func _serve_reads() -> void:
	var loads: Dictionary = manifest["stages"][stage].get("bank_loads", {})
	for command in range(READ_COMMANDS, machine.u32(READ_QUEUE), 0x10):
		var entry: Dictionary = loads.get(str(machine.u16(command + 2)), {})
		if machine.u8(command) == 1 and not entry.is_empty():
			var bank := 1 if machine.u8(MODEL_BANK_USED) == 0 else 0
			var base: int = MODEL_BANKS[bank]
			if not entry.has("file") or machine.load_image(directory + str(entry["file"]), base):
				hle.bridge.log.append(["bank", entry.merged({"bank": bank, "address": base + int(entry.get("table", 0))})])
		elif machine.u8(command) == 9 and machine.u16(command + 2) == int(manifest["stages"][stage].get("stream", {}).get("file", -1)):
			stream_start = frame_count + 1
			hle.bridge.stream_active = true
			hle.bridge.log.append(["stream", machine.u16(command + 2)])
		machine.put8(command, 0)
	machine.put32(READ_QUEUE, READ_COMMANDS)


## Rebuilds the camera matrix the frame's later code overwrote in the scratchpad, runs the effect record renderer (SLES 0x800390EC) on the records of the frame just played and returns its GPU packets.
func render() -> Array:
	prepare_camera()
	return draw()


## Rebuilds the camera matrix in the scratchpad from the frame's last camera call.
func prepare_camera() -> void:
	var view: Array = hle.bridge.camera_last
	if view.is_empty():
		return
	machine.put32(CAMERA_SCRATCH, view[0].x)
	machine.put32(CAMERA_SCRATCH + 4, view[0].y)
	machine.put32(CAMERA_SCRATCH + 8, view[0].z)
	var stack: int = machine.R[29]
	machine.R[29] = CAMERA_SCRATCH + 0x100
	machine.put32(CAMERA_SCRATCH + 0x110, view[4])
	machine.call_function(0x80015B6C, CAMERA_SCRATCH, view[1], view[2], view[3])
	machine.R[29] = stack


## The frame's effect records drawn one at a time (the list pass 0x8003A2D4 over the 20 byte records of dropped items and their shadows, which GAME 0x800B0314 runs before the primitive pass 0x800390EC), so that each record's GPU packets stay tied to its world position: {"world": [{position (game units; absent for the prebuilt quads), packets}], "depths" (screen position to projection depth of the frame), "screen": packets of the records that hold screen coordinates, "camera": {rows, translation, projection, centre}}. The renderer is single record by moving the record to the start of its buffer and ending the list after it.
func render_world() -> Dictionary:
	var world := []
	var screen := []
	var behind := Gpu.backdrop(machine) if not manifest["stages"][stage].has("stream") else {}
	var slots := Gpu.slots(machine, direct_start, direct_end) if direct_end > direct_start else {}
	for packet: Dictionary in Gpu.span(machine, direct_start, direct_end, {}):
		if behind.has(packet["address"]):
			continue
		var slot: int = slots.get(packet["address"], 0)
		if slot >= DIRECT_SLOT:
			world.append({"depth": slot * 4.0, "packets": [packet]})
		else:
			screen.append(packet)
	prepare_camera()
	if machine.u8(0x1F80000A) == 0:
		var state := {}
		var cursor := machine.u32(PRIMITIVE_CURSOR)
		var list_end := machine.u32(RECORD_END)
		var primitive_end := machine.u32(PRIMITIVE_END)
		var start := PRIMITIVE_RECORDS + machine.u8(0x1F800004) * 0x6000
		var shift := machine.u8(RECORD_SHIFT)
		machine.call_function(0x800158D4)
		var count := clampi((list_end - RECORD_LIST) / RECORD_BYTES, 0, RECORD_SLOTS)
		var listed := []
		for slot in count:
			var base := RECORD_LIST + slot * RECORD_BYTES
			listed.append([_words(base, RECORD_BYTES / 4), Vector3(machine.s16(base + 4), machine.s16(base + 6), machine.s16(base + 8)) * float(1 << shift)])
		var primitives := []
		var address := start
		while address < primitive_end:
			var type := machine.u8(address + 7)
			var words: int = PRIMITIVE_WORDS.get(type & 0xFC, 0)
			if words == 0:
				break
			var scale := 1.0 if type & 0xFC == 0x2C else float(1 << shift)
			# Types 0xF1 to 0xF3 (the glow of an enemy's eye) hold no world point: +8 is the centre on the screen, already projected, and the low 12 bits of +0x10 its ordering table slot (SLES 0x800393F4).
			primitives.append([_words(address, words), Vector3(machine.s16(address + 8), machine.s16(address + 10), machine.s16(address + 0x10)) * scale, type & 0xFC == 0xF4, machine.u16(address + 0x10) & 0xFFF if type > 0xF0 and type < 0xF4 else 0])
			address += words * 4
		for record: Array in listed:
			_put_words(RECORD_LIST, record[0])
			machine.put32(RECORD_END, RECORD_LIST + RECORD_BYTES)
			var packets := _record_packets(0x8003A2D4, cursor, state)
			if not packets.is_empty():
				world.append({"position": record[1], "packets": packets})
		var index := 0
		while index < primitives.size():
			var record: Array = primitives[index]
			var run: Array = [record]
			if int(record[0][1]) >> 24 & 0xFC == 0x2C:  # the quads of one effect (the lightning of a pylon pair) are drawn as one run: a lone quad record emits nothing
				while index + run.size() < primitives.size() and int(primitives[index + run.size()][0][1]) >> 24 & 0xFC == 0x2C:
					run.append(primitives[index + run.size()])
			index += run.size()
			var words := []
			for part: Array in run:
				words.append_array(part[0])
			_put_words(start, words)
			machine.put32(PRIMITIVE_END, start + words.size() * 4)
			var linked: bool = int(record[0][1]) >> 24 & 0xFC == 0x2C  # these records are the packets themselves: the pass finishes them in place and links them into the ordering table without allocating primitives
			if linked:
				Gpu.clear(machine)
			var packets := _record_packets(0x800390EC, cursor, state)
			if linked:
				packets = Gpu.read(machine)
			if record[2]:
				screen.append_array(packets)
			elif not packets.is_empty():
				if record[3] > 0:
					for packet: Dictionary in packets:
						packet["slot"] = record[3]
				world.append({"packets": packets} if linked or record[3] > 0 else {"position": record[1], "packets": packets})
		machine.call_function(0x800158F8)
		machine.put32(RECORD_END, list_end)
		machine.put32(PRIMITIVE_END, primitive_end)
		machine.put32(PRIMITIVE_CURSOR, cursor)
	var rows := []
	for row in 3:
		rows.append(Vector3(machine.s16(CAMERA_MATRIX + row * 6), machine.s16(CAMERA_MATRIX + row * 6 + 2), machine.s16(CAMERA_MATRIX + row * 6 + 4)) / 4096.0)
	return {"world": world, "screen": screen, "backdrop": behind.values().filter(func(packet: Dictionary) -> bool: return not packet.is_empty()), "depths": machine.gte.depths, "camera": {"rows": rows, "translation": Vector3(machine.s32(CAMERA_MATRIX + 0x14), machine.s32(CAMERA_MATRIX + 0x18), machine.s32(CAMERA_MATRIX + 0x1C)), "projection": gte_projection(), "centre": Vector2(machine.gte.c[24] >> 16, machine.gte.c[25] >> 16)}}


func _words(address: int, count: int) -> Array:
	var result := []
	for index in count:
		result.append(machine.u32(address + index * 4))
	return result


func _put_words(address: int, words: Array) -> void:
	for index in words.size():
		machine.put32(address + index * 4, words[index])


## Runs one renderer pass on the record in place and returns the packets it wrote after the buffer cursor, which is then reset.
func _record_packets(pass_address: int, cursor: int, state: Dictionary) -> Array:
	machine.put32(PRIMITIVE_CURSOR, cursor)
	machine.call_function(pass_address)
	return Gpu.span(machine, cursor, machine.u32(PRIMITIVE_CURSOR), state)


func draw() -> Array:
	Gpu.clear(machine)
	machine.call_function(0x800158D4)
	machine.call_function(0x800390EC)
	machine.call_function(0x800158F8)
	return Gpu.read(machine)


## The backdrop strips of the area's colour table for the camera of the frame just rendered (empty when the area has no backdrop).
func background() -> Array:
	machine.call_function(0x800158D4)
	var packets: Array = Gpu.bands(machine)
	machine.call_function(0x800158F8)
	return packets


## The credits of the frame just played: ST57 draws the backdrop (0x800E7BC8) and the pages (0x800E7900) as flat pictures, not through the effect records.
func pages() -> Array:
	return Gpu.pictures(machine) if manifest["stages"][stage].has("stream") else []


## The GTE projection plane distance (control register 26) of the last render.
func gte_projection() -> int:
	return machine.gte.c[26] & 0xFFFF


## Loads the module of the original code for a special weapon (PL00R(weapon - 1)) and its animation sections.
func equip_weapon(weapon: int) -> bool:
	var module := "PL00R%02X" % (weapon - 1)
	var entry: Dictionary = manifest.get("modules", {}).get(module, {})
	if entry.is_empty():
		return false
	# Weapons without a sequence handler in the table at 0x800DCD08 (the Shield Arm) would jump to address 0; the empty handler 0x800CE808 stands in.
	var handler := 0x800DCD08 + 4 * weapon
	if machine.u32(handler) == 0:
		machine.put32(handler, 0x800CE808)
	if loaded_module != module:
		for section: Dictionary in entry["sections"]:
			machine.load_image(directory + str(section["file"]), int(section["address"]))
		if not machine.load_unit_file("module", directory + str(entry["unit"])):
			return false
		loaded_module = module
	return true


func set_flag(id: int) -> void:
	machine.call_function(0x800C0558, id)


func clear_flag(id: int) -> void:
	machine.call_function(0x800C0584, id)


func flag(id: int) -> bool:
	return machine.call_function(0x800C05B4, id) != 0


func read_flags() -> PackedByteArray:
	return machine.ram.slice(FLAG_BASE & 0x9FFFFF, (FLAG_BASE & 0x9FFFFF) + FLAG_BYTES)


func faults() -> Array:
	var result := []
	for unit in machine.units.values():
		for address in unit.faults:
			if not result.has(address):
				result.append(address)
	return result


## The solid bodies the original registered this frame: actor address to [kind, parameter] (GAME 0x800B8B0C sends kinds 0 and 2 to 0x800B927C and 1 and 3 to 0x800B8CAC, which both push the target out of the body's box list).
func solid_bodies() -> Dictionary:
	var result := {}
	for slot in BODY_SLOTS:
		var entry := BODY_LIST + slot * BODY_BYTES
		var actor := machine.u32(entry)
		if actor != 0:
			result[actor] = [machine.s16(entry + 4), machine.s16(entry + 6)]
	return result


func actor_slots() -> Array:
	var result := []
	for slot in POOL_SLOTS:
		var actor := POOL_BASE + slot * POOL_STRIDE
		if machine.u8(actor) & machine.u8(actor + 1) & 1 == 1:
			result.append(actor)
	return result


## Live objects of the effect pool (debris and other short-lived objects); their models are drawn by the port, their records are not actors.
func effect_slots() -> Array:
	var result := []
	for slot in EFFECT_SLOTS:
		var object := EFFECT_BASE + slot * EFFECT_STRIDE
		if machine.u8(object) & machine.u8(object + 1) & 1 == 1:
			result.append(object)
	return result


## Playback keyframes (scene_playback.gd): the machine as the 4 KB pages that differ from the first keyframe's image (found by 64 KB blocks), plus the registers, the GTE and the engine services' counters. Only two windows of the array are ever written, the 2 MB of RAM and the scratchpad with the I/O registers behind it (the 0x9FFFFF mask folds every address into them); restoring a keyframe and running the same frames again replays the original run.
const KEY_BLOCK := 65536
const KEY_PAGE := 4096
const KEY_WINDOWS := [[0, 0x200000], [0x800000, 0x804000]]
var key_base: Array = []
var key_last := {}


func keyframe() -> Dictionary:
	var ram := machine.ram
	if key_base.is_empty():
		for window: Array in KEY_WINDOWS:
			key_base.append(ram.slice(window[0], window[1]))
	var pages := {}
	for index in KEY_WINDOWS.size():
		var window: Array = KEY_WINDOWS[index]
		var base: PackedByteArray = key_base[index]
		for block in range(window[0], window[1], KEY_BLOCK):
			var end := mini(block + KEY_BLOCK, window[1])
			if ram.slice(block, end) == base.slice(block - window[0], end - window[0]):
				continue
			for page in range(block, end, KEY_PAGE):
				var piece := ram.slice(page, page + KEY_PAGE)
				if piece != base.slice(page - window[0], page - window[0] + KEY_PAGE):
					pages[page] = key_last[page] if key_last.has(page) and key_last[page] == piece else piece  # a page that did not change since the last keyframe is shared with it
	key_last = pages
	var bridge = hle.bridge
	return {"pages": pages, "R": machine.R.duplicate(), "d": machine.gte.d.duplicate(), "c": machine.gte.c.duplicate(), "frame": hle.frame, "fades": hle.fades.duplicate(true), "rand": hle.rand_seed,
		"bridge": [bridge.frame, bridge.windows.duplicate(true), bridge.transition_until, bridge.xa_active, bridge.camera_override.duplicate(), bridge.camera_last.duplicate()],
		"frame_count": frame_count, "archive": archive, "loaded_module": loaded_module, "stream_start": stream_start, "stream_active": bridge.stream_active}


func restore(state: Dictionary) -> void:
	var offsets: Array = state["pages"].keys()
	offsets.sort()
	var image := PackedByteArray()
	for index in KEY_WINDOWS.size():
		var window: Array = KEY_WINDOWS[index]
		var base: PackedByteArray = key_base[index]
		var at: int = window[0]
		var part := PackedByteArray()
		for page: int in offsets:
			if page < window[0] or page >= window[1]:
				continue
			part.append_array(base.slice(at - window[0], page - window[0]))
			part.append_array(state["pages"][page])
			at = page + KEY_PAGE
		part.append_array(base.slice(at - window[0]))
		image.resize(window[0])
		image.append_array(part)
	image.resize(machine.ram.size())
	machine.ram = image
	machine._bind()
	for index in machine.R.size():
		machine.R[index] = state["R"][index]
	for index in machine.gte.d.size():
		machine.gte.d[index] = state["d"][index]
		machine.gte.c[index] = state["c"][index]
	machine.gte.depths = {}
	hle.frame = state["frame"]
	hle.fades = state["fades"].duplicate(true)
	hle.rand_seed = state["rand"]
	var bridge = hle.bridge
	var saved: Array = state["bridge"]
	bridge.frame = saved[0]
	bridge.windows = saved[1].duplicate(true)
	bridge.transition_until = saved[2]
	bridge.xa_active = saved[3]
	bridge.camera_override = saved[4].duplicate()
	bridge.camera_last = saved[5].duplicate()
	bridge.stream_active = state["stream_active"]
	stream_start = state["stream_start"]
	bridge.log.clear()
	bridge.segments.clear()
	frame_count = state["frame_count"]
	archive = state["archive"]
	loaded_module = state["loaded_module"]
