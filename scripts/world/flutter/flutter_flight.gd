extends RefCounted
## Movement rules of the world map ship (ST01T, one call of `step` per 25 Hz tick): stick 0x800E80B4, push-back from the Sulphur-Bottom 0x800E8254, map scrolling 0x800E8370, destination under the ship 0x800E85AC, turn, tilt and climb 0x800E7378.
const CLIMB_TICKS := 20
const HULL := Vector2i(-106, 40)
## Pitch and roll for sixteen headings (0x800E9264).
const TILT := [[3456, 0], [3616, 3936], [3776, 3776], [3936, 3616], [0, 3456], [160, 3616], [320, 3776], [480, 3936], [640, 0], [480, 160], [320, 320], [160, 480], [0, 640], [3936, 480], [3776, 320], [3616, 160]]
enum {CLIMBING, FLYING, DESCENDING, DOWN}
var point := Vector2i.ZERO
var previous := Vector2i.ZERO
var view := Vector2i.ZERO
var yaw := 0
var target_yaw := 0
var state := CLIMBING
var climb := 0
## The Sulphur-Bottom is on the map for every destination list except the first.
var hull := false
var ticks := 0
func setup(start: Vector2i, heading: int, airborne: bool, with_hull: bool) -> void:
	point = start; previous = start; view = start; yaw = heading; target_yaw = heading; hull = with_hull; state = FLYING if airborne else CLIMBING; climb = CLIMB_TICKS if airborne else 0
	step(Vector2i.ZERO)
	if airborne: state = FLYING; climb = CLIMB_TICKS
	else: state = CLIMBING; climb = 0
## Map units per tick for a stick deflection from -1 to 1 (y up): the signed stick byte shifted right by 5, or by 4 with the fire button.
static func stick(input: Vector2, fast: bool) -> Vector2i:
	var shift := 4 if fast else 5; var limited := input.limit_length(1.0) * 127.0
	return Vector2i(int(limited.x) >> shift, -(int(-limited.y) >> shift))
func step(move: Vector2i) -> void:
	ticks += 1; previous = point; point = (point + move).clamp(Vector2i(-208, -200), Vector2i(208, 184))
	if point != previous: target_yaw = int(atan2(previous.x - point.x, previous.y - point.y) * 2048.0 / PI) & 0xFFF
	if hull: _scroll(); _push()
	_scroll(); _turn()
func descend() -> void: state = DESCENDING
func _push() -> void:
	var inside := Vector2i(43, 19) - (point - HULL).abs()
	if inside.x < 0 or inside.y < 0: return
	if inside.x < inside.y: point.x += -inside.x if previous.x < HULL.x else inside.x; previous.x = point.x
	else: point.y += -inside.y if previous.y < HULL.y else inside.y; previous.y = point.y
func _scroll() -> void:
	if point.x - view.x < -112: view.x += point.x - previous.x
	if point.y - view.y < -56: view.y += point.y - previous.y
	if point.x - view.x > 112: view.x += point.x - previous.x
	if point.y - view.y > 40: view.y += point.y - previous.y
	view = view.clamp(Vector2i(-96, -144), Vector2i(96, 144))
func _turn() -> void:
	var left := ((yaw - target_yaw + 0x800) & 0xFFF) - 0x800; var rate := absi(left) / 2 if absi(left) > 0x180 else 0xC0
	if left != 0: yaw = target_yaw if absi(left) < rate else yaw - signi(left) * rate
	if state == CLIMBING: climb += 1; state = FLYING if climb >= CLIMB_TICKS else CLIMBING
	elif state == DESCENDING: climb -= 1; state = DOWN if climb <= 0 else DESCENDING
## Index of the destination under the ship, or -1. The ship is nearer to the camera than the map, so its distance from the middle of the screen counts 15/14 across and 70/64 up.
func selected(places: Array) -> int:
	var away := point - view; var at := point + Vector2i(away.x / 14, away.y * 6 / 64)
	for index in places.size():
		var gap := (at - Vector2i(int(places[index]["map_position"][0]), int(places[index]["map_position"][1]))).abs(); var limit := Vector2i(52, 28) if index == 2 else Vector2i(17, 13)
		if gap.x < limit.x and gap.y < limit.y: return index
	return -1
## Position on the 320x240 screen of a spot on the ship's level.
func screen(spot: Vector2) -> Vector2: return Vector2(160.0 + (spot.x - view.x) * 15.0 / 14.0, 120.0 - (spot.y - view.y) * 70.0 / 64.0)
func attitude() -> Basis:
	var tilt: Array = TILT[((yaw + 0x80) >> 8) & 15]
	return orientation(tilt[0], yaw, tilt[1])
## Model basis for the original's three angles.
static func orientation(pitch: int, heading: int, roll: int) -> Basis:
	var unit := TAU / 4096.0
	return Basis(Vector3.UP, -heading * unit) * Basis(Vector3.RIGHT, -pitch * unit) * Basis(Vector3.BACK, roll * unit)
