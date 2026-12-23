extends RefCounted
## The GPU packets the original code links into its ordering table: emptied before the render phase (every slot ends the list, so the slots are read from the farthest down; the chain ClearOTagR builds between the slots is not needed), read in draw order afterwards.

const ENTRIES := 0x1000
const END := 0xFFFFFF
const TABLE_POINTER := 0x1F800048
const PRIMITIVE_POINTER := 0x1F80004C
const BAND_BYTES := 0x24
## Pointer to the frame's draw environment; its sixteen slot list for flat pictures starts at +0x70 (cleared every frame by SLES 0x8001102C).
const ENVIRONMENT := 0x80078DDC
const PICTURE_LIST := 0x70
const PICTURE_SLOTS := 16
## The slot of that list whose packets lie behind the 3D view (+0x88: the scrolling clouds of ST3A 0x800F4530, the sky strips and rings of ST49, ST10, ST11 and ST20).
const BACKDROP_SLOT := 6
## The GPU draws no polygon whose vertices lie more than 1023 apart horizontally or 511 apart vertically.
const MAX_WIDTH := 1023
const MAX_HEIGHT := 511


static func clear(machine) -> void:
	var start: int = machine.u32(TABLE_POINTER) & 0x9FFFFF
	var ram: PackedByteArray = machine.ram
	for index in ENTRIES:
		ram.encode_u32(start + index * 4, END)


## Packets farthest first: polygons {vertices, colors, uvs, tpage, clut, textured, translucent, abr} and rectangles. The GPU keeps one blend mode (abr) that a draw-mode packet (0xE1) or the tpage of any textured polygon sets and untextured translucent polygons use.
static func read(machine) -> Array:
	var start: int = machine.u32(TABLE_POINTER) & 0x9FFFFF
	var slots: PackedInt32Array = machine.ram.slice(start, start + ENTRIES * 4).to_int32_array()
	var result := []
	var guard := 0
	var abr := 0
	for index in range(ENTRIES - 1, -1, -1):
		var next: int = slots[index] & 0xFFFFFF
		while next != END and guard < 6000 and next < 0x200000:
			guard += 1
			var address := next | 0x80000000
			var tag: int = machine.u32(address)
			if tag >> 24 > 0:
				var packet := _decode(machine, address)
				if packet.is_empty():
					if machine.u8(address + 7) == 0xE1:
						abr = (machine.u16(address + 4) >> 5) & 3
				else:
					if packet["textured"]:
						abr = (int(packet["tpage"]) >> 5) & 3
					packet["abr"] = abr
					packet["slot"] = index
					if _fits(packet["vertices"]):
						result.append(packet)
			next = tag & 0xFFFFFF
	return result


## The packets of the primitive buffer from one address to another in the order they were written, for a renderer pass run on a single record; `state` carries the blend mode between spans.
static func span(machine, from: int, to: int, state: Dictionary) -> Array:
	var result := []
	var address := from
	while address < to:
		var tag: int = machine.u32(address)
		var words := tag >> 24
		if words == 0 or words > 12:
			break
		var packet := _decode(machine, address)
		if packet.is_empty():
			if machine.u8(address + 7) == 0xE1:
				state["abr"] = (machine.u16(address + 4) >> 5) & 3
		else:
			if packet["textured"]:
				state["abr"] = (int(packet["tpage"]) >> 5) & 3
			packet["abr"] = state.get("abr", 0)
			packet["address"] = address
			if _fits(packet["vertices"]):
				result.append(packet)
		address += (words + 1) * 4
	return result


## The ordering table slot of every packet between two addresses of the primitive buffer. The table still holds older chains behind them, so a chain is followed only while it stays in the range.
static func slots(machine, from: int, to: int) -> Dictionary:
	var start: int = machine.u32(TABLE_POINTER) & 0x9FFFFF
	var first := from & 0xFFFFFF
	var last := to & 0xFFFFFF
	var heads: PackedInt32Array = machine.ram.slice(start, start + ENTRIES * 4).to_int32_array()
	var result := {}
	for index in ENTRIES:
		var next: int = heads[index] & 0xFFFFFF
		while next >= first and next < last and not result.has(next | 0x80000000):
			result[next | 0x80000000] = index
			next = machine.u32(next | 0x80000000) & 0xFFFFFF
	return result


## The backdrop strips (GAME 0x800BEFB8): the routine links its quads into a list of its own, so they are read where it wrote them, between the primitive pointer before and after the call.
static func bands(machine) -> Array:
	var start: int = machine.u32(PRIMITIVE_POINTER)
	machine.call_function(0x800BEFB8)
	var result := []
	for address in range(start, machine.u32(PRIMITIVE_POINTER), BAND_BYTES):
		var packet := _decode(machine, address)
		if not packet.is_empty():
			result.append(packet)
	return result


static func clear_pictures(machine) -> void:
	for slot in PICTURE_SLOTS:
		machine.put32((machine.u32(ENVIRONMENT) | 0x80000000) + PICTURE_LIST + slot * 4, END)


## The textured rectangles of free size (0x64 to 0x67) in the picture list, in draw order (last slot first); each takes its texture page from the draw-mode packet (0xE1) before it.
static func pictures(machine) -> Array:
	var list: int = (machine.u32(ENVIRONMENT) | 0x80000000) + PICTURE_LIST
	var result := []
	var mode := 0
	var guard := 0
	for slot in range(PICTURE_SLOTS - 1, -1, -1):
		var next: int = machine.u32(list + slot * 4) & 0xFFFFFF
		while next != END and next > 0 and next < 0x200000 and guard < 64:
			guard += 1
			var address := next | 0x80000000
			var command: int = machine.u8(address + 7)
			if command == 0xE1:
				mode = machine.u16(address + 4) & 0x1FF
			elif command & 0xFC == 0x64:
				result.append(_rectangle(machine, address, mode))
			next = machine.u32(address) & 0xFFFFFF
	return result


static func _rectangle(machine, address: int, mode: int) -> Dictionary:
	var command: int = machine.u8(address + 7)
	var origin := Vector2(machine.s16(address + 8), machine.s16(address + 10))
	var side: int = [0, 1, 8, 16][(command >> 3) & 3]
	var extent := Vector2(side, side) if side > 0 else Vector2(machine.u16(address + 16), machine.u16(address + 18))
	var corner := Vector2(machine.u8(address + 12), machine.u8(address + 13))
	var color := Color8(machine.u8(address + 4), machine.u8(address + 5), machine.u8(address + 6))
	var vertices: Array[Vector2] = [origin, origin + Vector2(extent.x, 0), origin + Vector2(0, extent.y), origin + extent]
	var uvs: Array[Vector2] = [corner, corner + Vector2(extent.x, 0), corner + Vector2(0, extent.y), corner + extent]
	var colors: Array[Color] = [color, color, color, color]
	return {"cmd": command, "textured": true, "translucent": command & 2 != 0, "tpage": mode, "clut": machine.u16(address + 14), "abr": (mode >> 5) & 3, "vertices": vertices, "colors": colors, "uvs": uvs}


## The frame's packets behind the 3D view, by address in draw order.
static func backdrop(machine) -> Dictionary:
	var next: int = machine.u32((machine.u32(ENVIRONMENT) | 0x80000000) + PICTURE_LIST + BACKDROP_SLOT * 4) & 0xFFFFFF
	var result := {}
	var mode := 0
	while next != END and next > 0 and next < 0x200000 and result.size() < 2000 and not result.has(next | 0x80000000):
		var address := next | 0x80000000
		var command: int = machine.u8(address + 7)
		if command == 0xE1:
			mode = machine.u16(address + 4) & 0x1FF
			result[address] = {}
		elif command & 0xE4 == 0x64:
			result[address] = _rectangle(machine, address, mode)
		else:
			result[address] = _decode(machine, address)
			if not result[address].is_empty():
				if result[address]["textured"]: mode = int(result[address]["tpage"])
				result[address]["abr"] = (mode >> 5) & 3
		next = machine.u32(address) & 0xFFFFFF
	return result


static func _fits(vertices: Array[Vector2]) -> bool:
	var low := vertices[0]
	var high := vertices[0]
	for vertex in vertices:
		low = low.min(vertex)
		high = high.max(vertex)
	return high.x - low.x <= MAX_WIDTH and high.y - low.y <= MAX_HEIGHT


static func _decode(machine, address: int) -> Dictionary:
	var command: int = machine.u8(address + 7)
	var textured := command & 4 != 0
	if command >> 5 == 1:
		var quad := command & 8 != 0
		var gouraud := command & 0x10 != 0
		var vertices: Array[Vector2] = []
		var colors: Array[Color] = []
		var uvs: Array[Vector2] = []
		var packet := {"cmd": command, "textured": textured, "translucent": command & 2 != 0, "tpage": 0, "clut": 0}
		var position := address + 4
		var color: int = machine.u32(position) & 0xFFFFFF
		for index in 4 if quad else 3:
			if gouraud and index > 0:
				color = machine.u32(position) & 0xFFFFFF
				position += 4
			elif index == 0:
				position += 4
			colors.append(Color8(color & 255, (color >> 8) & 255, (color >> 16) & 255))
			vertices.append(Vector2(machine.s16(position), machine.s16(position + 2)))
			position += 4
			if textured:
				uvs.append(Vector2(machine.u8(position), machine.u8(position + 1)))
				if index == 0:
					packet["clut"] = machine.u16(position + 2)
				elif index == 1:
					packet["tpage"] = machine.u16(position + 2)
				position += 4
		packet.merge({"vertices": vertices, "colors": colors, "uvs": uvs})
		return packet
	return {}
