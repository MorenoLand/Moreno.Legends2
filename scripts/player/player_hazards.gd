extends RefCounted
## Status of the player record (+0xB8): cold, burning, electric shock and Buster jam. The floors are contact boxes of kind 0x1100 (GAME 0x800B820C, type = mask & 3), the hits set the same bits (0x800CB5D0), and 0x800CDF28 runs them every tick.
const COLD := 0
const FIRE := 1
const SHOCK := 2
const JAM := 3
const DURATION := 0x200
const HIT_BITS := {0x2000: COLD, 0x1000: FIRE, 0x4000: SHOCK, 0x8000: JAM}
const IMMUNITY_FLAGS := {FIRE: 0x403, SHOCK: 0x404}
const FLOOR_OFF_FLAG := 0x240
const ASBESTOS := 3
const HOVER := 5
const SINK_DEPTH := 0x40
var player: Node
var timers := [0, 0, 0, 0]
var contact := -1
var standing := 0
var entered := 0
var slow := 0
var sinking := false
var depth := 0
var ticks := 0
var elapsed := 0.0
var struggles := 0
func active(kind: int) -> bool: return int(timers[kind]) > 0 or standing & 1 << kind != 0
func jammed() -> bool: return active(JAM)
func clear() -> void: timers = [0, 0, 0, 0]; contact = -1; standing = 0; entered = 0; slow = 0; sinking = false; depth = 0; struggles = 0
func immune(kind: int) -> bool: return IMMUNITY_FLAGS.has(kind) and player._skate_flag(int(IMMUNITY_FLAGS[kind]))
func hit(flags: int) -> void:
	for bit: int in HIT_BITS:
		if flags & bit != 0 and not immune(int(HIT_BITS[bit])): timers[HIT_BITS[bit]] = DURATION
## Horizontal and vertical share of a tick's movement (GAME 0x800C523C): (16 - slow) / 16, halved in water except for the Hydrojets' skating.
func move_rate() -> Vector2:
	var share := float(16 - slow) / 16.0
	return Vector2(share * (0.5 if player.underwater and player.skate_sub < 0 else 1.0), 0.5 if player.underwater else 1.0)
## Jump speed (GAME 0x800C696C, 0x800C6C5C): half when sunk in lava, three quarters under any other slowdown, five quarters in water.
func jump_speed(raw: int) -> int:
	var speed := raw
	if slow > 0: speed = speed >> 1 if sinking else speed * 3 >> 2
	return speed * 5 >> 2 if player.underwater else speed
func advance(delta: float) -> void:
	for action: String in ["move_forward", "move_back", "turn_left", "turn_right"]: struggles |= int(Input.is_action_just_pressed(action))
	elapsed += delta * 25.0
	while elapsed >= 1.0: elapsed -= 1.0; _tick()
func _touch() -> void:
	standing = 0; sinking = false
	if contact < 0 or player.health < 0 or player._skate_flag(FLOOR_OFF_FLAG + contact) or contact == SHOCK and player.worn("shoes") == HOVER: return
	standing = 1 << contact
	if not immune(contact): timers[contact] = DURATION
	sinking = contact == FIRE and player.worn("shoes") != ASBESTOS
func _drain(kind: int, amount: int, mask: int) -> void:
	if player.invulnerable or player.hurt_immunity > 0 or player.health <= 0: return
	if standing & 1 << kind != 0 and player.worn("shoes") != ASBESTOS: player._lose_health(amount)
	elif ticks & mask == 0: player._lose_health(1)
func _start(kind: int, opposite: int) -> void:
	if entered & 1 << kind == 0: entered |= 1 << kind; timers[opposite] = 0; standing &= ~(1 << opposite)
func _tick() -> void:
	ticks += 1; _touch(); slow = 0
	depth = mini(depth + 2, SINK_DEPTH) if sinking else 0
	for kind: int in IMMUNITY_FLAGS:
		if immune(kind): timers[kind] = 0
	if active(COLD):
		if standing & 1 << COLD != 0: slow = 8
		_drain(COLD, 1, 15); _start(COLD, FIRE); timers[COLD] = maxi(int(timers[COLD]) - 1 - 4 * struggles, 0)
	if active(FIRE): _drain(FIRE, 2, 7); _start(FIRE, COLD); timers[FIRE] = maxi(int(timers[FIRE]) - 1 - 4 * struggles, 0)
	if active(SHOCK): slow = 12; timers[SHOCK] = maxi(int(timers[SHOCK]) - 1, 0)
	if active(JAM): timers[JAM] = maxi(int(timers[JAM]) - 1, 0)
	if sinking: slow = maxi(slow, (depth >> 3) + 7)
	for kind in 2:
		if not active(kind): entered &= ~(1 << kind)
	struggles = 0; player.set_sink(float(depth) / 256.0)
