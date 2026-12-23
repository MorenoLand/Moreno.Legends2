extends RefCounted
## ST52 0x800ED688 (scene 0x3F, area 2): the tube of 32 x 32 quads around the camera whose levels turn against each other. Writes the same packets, scratch words and GTE registers as the original loop, whose 2048 projections and facing tests one at a time do not fit into a tick.

const STAGE := "ST52"
const ADDRESS := 0x800ED688
const SINES := 0x80073E4C & 0x9FFFFF
const SCRATCH := 0x1F800000 & 0x9FFFFF
const WORK := SCRATCH + 0xC0
const SQUARE_ROOT := 0x8005EDC4
const SEGMENTS := 32
const COLOR := 0x201020
const PACKET := 0x34


static func _scaled(value: int) -> int:
	return (value * 5) >> 5


static func _s16(value: int) -> int:
	return ((value & 0xFFFF) ^ 0x8000) - 0x8000


static func draw(machine) -> void:
	var ram: PackedByteArray = machine.ram
	var gte = machine.gte
	var c: PackedInt32Array = gte.c
	var d: PackedInt32Array = gte.d
	var unr: PackedInt32Array = gte.unr
	var kept: int = machine.R[31]
	var side_x := _scaled(ram.decode_s16(SINES + 0x200)) - _scaled(ram.decode_s16(SINES))
	var side_z := _scaled(-ram.decode_s16(SINES + 0x202)) - _scaled(-ram.decode_s16(SINES + 2))
	ram.encode_s32(WORK + 0x20, side_x)
	ram.encode_s32(WORK + 0x28, side_z)
	var shift := ram[SCRATCH + 0xB5] & 31
	var height: int = machine.call_function(SQUARE_ROOT, side_x * side_x + side_z * side_z) << shift
	machine.R[31] = kept
	for word: Array in [[0xB8, 0x3E7C49], [0xA0, 0x3FFF00FF], [0xA4, 0x3FC000C0], [0x7C, COLOR], [0x78, COLOR]]:
		ram.encode_s32(WORK + word[0], word[1])
	for index in 8:
		c[index] = ram.decode_s32(SCRATCH + 0x14 + index * 4)
	var m12 := _s16(c[0] >> 16)
	var m22 := _s16(c[2])
	var m32 := _s16(c[3] >> 16)
	var turn := ram.decode_u16(SCRATCH + 6)
	var rings: Array = []
	for start: int in [-turn, turn]:
		var ring := PackedInt64Array()
		for segment in SEGMENTS + 1:
			var entry := SINES + ((start + segment * 128) & 0xFFF) * 4
			var x := _s16(_scaled(ram.decode_s16(entry)) << shift)
			var z := _s16(_scaled(-ram.decode_s16(entry + 2)) << shift)
			ring.append_array([(c[5] << 12) + _s16(c[0]) * x + _s16(c[1]) * z, (c[6] << 12) + _s16(c[1] >> 16) * x + _s16(c[2] >> 16) * z, (c[7] << 12) + _s16(c[3]) * x + _s16(c[4]) * z, x, z])
		rings.append(ring)
	var h := c[26] & 0xFFFF
	var center_x := c[24]
	var center_y := c[25]
	var depths: Variant = gte.depths
	var table := ram.decode_s32(SCRATCH + 0x48) & 0x9FFFFF
	var cursor := ram.decode_s32(SCRATCH + 0x4C)
	var far := ram.decode_u16(SCRATCH + 0x10)
	var top := -(height << 4) - (128 << shift)
	var px := PackedInt32Array([0, 0, 0, 0])
	var py := PackedInt32Array([0, 0, 0, 0])
	var pz := PackedInt32Array([0, 0, 0, 0])
	var corner := 0
	for level in SEGMENTS:
		var ring: PackedInt64Array = rings[level & 1]
		var y0 := _s16(top)
		var y1 := _s16(top + height)
		for segment in SEGMENTS + 1:
			var at := segment * 5
			px[0] = px[2]
			px[1] = px[3]
			py[0] = py[2]
			py[1] = py[3]
			pz[0] = pz[2]
			pz[1] = pz[3]
			for end in 2:
				var y := y1 if end else y0
				var ir1 := (ring[at] + m12 * y) >> 12
				var ir2 := (ring[at + 1] + m22 * y) >> 12
				var depth := (ring[at + 2] + m32 * y) >> 12
				ir1 = 0x7FFF if ir1 > 0x7FFF else -0x8000 if ir1 < -0x8000 else ir1
				ir2 = 0x7FFF if ir2 > 0x7FFF else -0x8000 if ir2 < -0x8000 else ir2
				depth = 0 if depth < 0 else 0xFFFF if depth > 0xFFFF else depth
				var q := 0x1FFFF
				if h < depth * 2:
					var z := 0
					var probe := depth
					if probe < 0x100:
						z = 8
						probe <<= 8
					if probe < 0x1000:
						z += 4
						probe <<= 4
					if probe < 0x4000:
						z += 2
						probe <<= 2
					if probe < 0x8000:
						z += 1
					var den := depth << z
					var u := unr[(den - 0x7FC0) >> 7] + 0x101
					den = (0x2000080 - den * u) >> 8
					den = (0x0000080 + den * u) >> 8
					q = (((h << z) * den) + 0x8000) >> 16
					if q > 0x1FFFF:
						q = 0x1FFFF
				var sx := (center_x + ir1 * q) >> 16
				var sy := (center_y + ir2 * q) >> 16
				corner = 2 + end
				px[corner] = -0x400 if sx < -0x400 else 0x3FF if sx > 0x3FF else sx
				py[corner] = -0x400 if sy < -0x400 else 0x3FF if sy > 0x3FF else sy
				pz[corner] = depth
			if depths != null:
				depths[_packed(px[2], py[2])] = pz[2]
				depths[_packed(px[3], py[3])] = pz[3]
			if segment == 0:
				continue
			var x0 := px[0]
			var x1 := px[1]
			var x2 := px[2]
			var x3 := px[3]
			var v0 := py[0]
			var v1 := py[1]
			var v2 := py[2]
			var v3 := py[3]
			if x0 * (v1 - v2) + x1 * (v2 - v0) + x2 * (v0 - v1) < 0 and x1 * (v2 - v3) + x2 * (v3 - v1) + x3 * (v1 - v2) > 0:
				continue
			ram.encode_s32(WORK + 0x5C, _packed(x3, v3))
			if (v0 < 0 or v0 >= 240) and (v1 < 0 or v1 >= 240) and (v2 < 0 or v2 >= 240) and (v3 < 0 or v3 >= 240):
				var middle := (v0 + v1 + v2 + v3) >> 2
				ram.encode_s16(SCRATCH + 0x1D6, middle)
				if middle < 0 or middle >= 240:
					continue
			for index in 4:
				ram.encode_s32(WORK + 0x130 + index * 4, pz[index])
			var slot := maxi(maxi(pz[0], pz[1]), maxi(pz[2], pz[3])) >> 2
			ram.encode_s32(WORK + 0xB4, slot)
			if slot <= 0 or far < slot:
				continue
			var packet := cursor & 0x9FFFFF
			ram.encode_s32(packet + 4, COLOR | 0x3E000000)
			ram.encode_s32(packet + 8, _packed(x0, v0))
			ram.encode_s32(packet + 0xC, 0x7C4900FF)
			ram.encode_s32(packet + 0x10, COLOR)
			ram.encode_s32(packet + 0x14, _packed(x1, v1))
			ram.encode_s32(packet + 0x18, 0x3E3FFF)
			ram.encode_s32(packet + 0x1C, COLOR)
			ram.encode_s32(packet + 0x20, _packed(x2, v2))
			ram.encode_s32(packet + 0x24, 0xC0)
			ram.encode_s32(packet + 0x28, COLOR)
			ram.encode_s32(packet + 0x2C, _packed(x3, v3))
			ram.encode_s32(packet + 0x30, 0x3FC0)
			ram.encode_s32(packet, ram.decode_s32(table + slot * 4) | 0xC000000)
			ram.encode_s32(table + slot * 4, cursor & 0xFFFFFF)
			cursor += PACKET
		top += height
	ram.encode_s32(SCRATCH + 0x4C, cursor)
	_finish(ram, gte, rings[1], _s16(top - height), _s16(top), px, py, pz)


static func _packed(x: int, y: int) -> int:
	return _s32((x & 0xFFFF) | ((y & 0xFFFF) << 16))


static func _s32(value: int) -> int:
	return ((value & 0xFFFFFFFF) ^ 0x80000000) - 0x80000000


## Leaves the vectors, results and GTE registers of the last quad behind the way the original loop does.
static func _finish(ram: PackedByteArray, gte, ring: PackedInt64Array, y0: int, y1: int, px: PackedInt32Array, py: PackedInt32Array, pz: PackedInt32Array) -> void:
	for corner: Array in [[0, 0, y0], [8, 0, y1], [0x10, SEGMENTS, y0], [0x18, SEGMENTS, y1]]:
		ram.encode_s16(WORK + corner[0], ring[corner[1] * 5 + 3])
		ram.encode_s16(WORK + corner[0] + 2, corner[2])
		ram.encode_s16(WORK + corner[0] + 4, ring[corner[1] * 5 + 4])
	var d: PackedInt32Array = gte.d
	d[2] = ram.decode_s32(WORK + 8)
	d[3] = ram.decode_s32(WORK + 0xC)
	d[4] = _packed(ring[8], y0)
	d[5] = ram.decode_s32(WORK + 0x14) & ~0xFFFF | ring[9] & 0xFFFF
	d[13] = _packed(px[0], py[0])
	d[14] = _packed(px[1], py[1])
	d[18] = pz[0]
	d[19] = pz[1]
	d[0] = ram.decode_s32(WORK + 0x10)
	d[1] = ram.decode_s32(WORK + 0x14)
	gte.cmd(0x180001)
	gte.cmd(0x1400006)
	ram.encode_s32(SCRATCH + 0x1E8, d[24])
	for word in 3:
		ram.encode_s32(WORK + 0x50 + word * 4, d[12 + word])
	d[0] = ram.decode_s32(WORK + 0x18)
	d[1] = ram.decode_s32(WORK + 0x1C)
	gte.cmd(0x180001)
	gte.cmd(0x1400006)
	ram.encode_s32(SCRATCH + 0x1EC, d[24])
