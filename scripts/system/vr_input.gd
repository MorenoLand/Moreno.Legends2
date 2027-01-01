extends Node
# Turns the VR controllers into the game's own input actions and the keys its menus listen to.
const PRESS := 0.5
const RELEASE := 0.35
const DEADZONE := 0.2
const SNAP_ANGLE := 30.0
const HOLD_MSEC := 500
const REPEAT_DELAY := 400
const REPEAT_RATE := 90
const LOST_MSEC := 500
const PLAY := {"trigger_right": ["fire"], "trigger_left": ["special"], "grip_right": ["aim"], "grip_left": ["lock_on"], "ax_right": ["jump"], "by_right": ["interact"], "ax_left": ["kick", "fly_down"], "stick_left": ["slow_walk"], "stick_right": ["swap_special"], "flick": ["map_menu"], "flick_down": ["toggle_view"], "menu_left": ["status_menu"], "menu_right": ["status_menu"]}
const MENU := {"trigger_right": ["cutscene_fast", "fire", KEY_PAGEDOWN], "trigger_left": ["cutscene_rewind", KEY_PAGEUP], "grip_right": [JOY_BUTTON_RIGHT_SHOULDER], "grip_left": [JOY_BUTTON_LEFT_SHOULDER], "ax_right": [KEY_ENTER], "by_right": [KEY_ESCAPE], "ax_left": ["cutscene_pause", KEY_HOME], "by_left": ["swap_special"], "menu_left": ["status_menu"], "menu_right": ["status_menu"], "up": [KEY_UP], "down": [KEY_DOWN], "left": [KEY_LEFT], "right": [KEY_RIGHT]}
const REPEATING := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN]
var snap_turn := false
var session: Node
var interface: XRInterface
var focused := true
var playing := false
var buttons: Dictionary = {}
var blocked: Dictionary = {}
var held: Dictionary = {}
var analog: Dictionary = {}
var seen: Dictionary = {}
var snapped_turn := false
var long_started := 0
var long_used := false
var player: Node
var last_health := 0
var aim_dot: MeshInstance3D
func _init() -> void: process_mode = Node.PROCESS_MODE_ALWAYS; process_priority = -2000
func setup(new_session: Node) -> void:
	release_all(); session = new_session; focused = true; playing = false; seen.clear()
	snap_turn = bool(session.get_meta("snap_turn", false))
	if not session.changed.is_connected(_session_changed): session.changed.connect(_session_changed)
	_watch(XRServer.primary_interface)
func _exit_tree() -> void: release_all(); _watch(null); _track_player(null)
func _session_changed(active: bool) -> void:
	if not active: release_all(); _watch(null); _track_player(null)
func _watch(next: XRInterface) -> void:
	if interface == next: return
	for entry: Array in [["session_visible", _focus_lost], ["session_stopping", _focus_lost], ["session_focussed", _focus_gained], ["visibility_state_changed", _visibility_changed]]:
		if interface != null and interface.has_signal(entry[0]) and interface.is_connected(entry[0], entry[1]): interface.disconnect(entry[0], entry[1])
		if next != null and next.has_signal(entry[0]): next.connect(entry[0], entry[1])
	interface = next
func _focus_lost() -> void: focused = false; release_all()
func _focus_gained() -> void: focused = true
func _visibility_changed() -> void:
	if str(interface.get("visibility_state")) == "visible": _focus_gained()
	else: _focus_lost()
func release_all() -> void:
	var tokens := held.keys(); var actions := analog.keys()
	held.clear(); analog.clear(); blocked.clear(); buttons.clear(); long_started = 0; long_used = false
	for token: Variant in tokens: _send(token, false)
	for action: String in actions: Input.action_release(action)
	if is_instance_valid(aim_dot): aim_dot.hide()
func _gameplay() -> Node:
	var scene := get_tree().current_scene
	if scene == null: return null
	var game: Variant = scene.get("gameplay") if "gameplay" in scene else scene
	return game as Node if is_instance_valid(game) and "player" in game and is_instance_valid(game.get("player")) else null
func _is_playing(game: Node) -> bool:
	if game == null or get_tree().paused or game.get("playable") != true or game.get("loading") == true: return false
	if is_instance_valid(get_tree().current_scene.get("opening")): return false
	var scenes: Variant = game.get("native_scenes"); var host := game.get_node_or_null("RunnerHost"); var blocker: Variant = game.get("player").get("input_blocker")
	return not (is_instance_valid(scenes) and scenes.get("active") == true) and not (host != null and host.get("scene_mode") == true) and not (blocker is Callable and blocker.is_valid() and blocker.call() == true)
func _process(_delta: float) -> void:
	if session == null or not session.active: return
	if interface != XRServer.primary_interface: _watch(XRServer.primary_interface)
	var game := _gameplay(); _track_player(game.get("player") as Node if game != null else null)
	if not focused: return
	var left := _hand(session.left); var right := _hand(session.right)
	var move := _stick(left); var turn := _stick(right); var now := _read(left, right, move, turn)
	var mode := _is_playing(game)
	if mode != playing:
		playing = mode; long_started = 0; long_used = false
		for id: String in now: blocked[id] = true
	for id: String in blocked.keys():
		if not now.has(id): blocked.erase(id)
	buttons = now
	var wanted: Dictionary = {}; var table: Dictionary = PLAY if playing else MENU
	for id: String in table:
		if now.has(id) and not blocked.has(id):
			for token: Variant in table[id]: wanted[token] = true
	if playing: _long_press(now.has("by_left") and not blocked.has("by_left"), wanted)
	_apply(wanted)
	if not session.active: return
	_steer(move if not get_tree().paused else Vector2.ZERO, turn if not get_tree().paused and not now.has("flick") and not now.has("flick_down") else Vector2.ZERO)
	_show_aim()
# A short press opens the inventory, a long one the pause menu, for controllers whose menu button never reaches the game.
func _long_press(down: bool, wanted: Dictionary) -> void:
	var clock := Time.get_ticks_msec()
	if down:
		if long_started == 0: long_started = clock; long_used = false
		if not long_used and clock - long_started >= HOLD_MSEC: long_used = true; wanted["status_menu"] = true
	elif long_started != 0:
		if not long_used: wanted["inventory_menu"] = true
		long_started = 0; long_used = false
func _hand(controller: XRController3D) -> XRController3D:
	if not is_instance_valid(controller): return null
	var tracker := XRServer.get_tracker(controller.tracker) as XRPositionalTracker; var clock := Time.get_ticks_msec(); var key := controller.get_instance_id()
	if tracker == null: seen.erase(key); return null
	for pose_name: StringName in [&"aim", &"grip", &"default"]:
		var pose := tracker.get_pose(pose_name)
		if pose != null and pose.has_tracking_data: seen[key] = clock; break
	return controller if seen.has(key) and clock - int(seen[key]) < LOST_MSEC else null
func _profile(controller: XRController3D) -> String: return str((XRServer.get_tracker(controller.tracker) as XRPositionalTracker).profile)
func _wand(controller: XRController3D) -> bool: return _profile(controller).contains("vive_controller") or controller.get_input(&"thumbstick") == null and controller.get_input(&"primary") == null
func _stick(controller: XRController3D) -> Vector2:
	if controller == null: return Vector2.ZERO
	var value := controller.get_vector2(&"primary")
	if value == Vector2.ZERO: value = controller.get_vector2(&"thumbstick")
	if value == Vector2.ZERO and _wand(controller): value = controller.get_vector2(&"touchpad")
	var length := value.length()
	return Vector2.ZERO if length < DEADZONE else value / length * minf((length - DEADZONE) / (1.0 - DEADZONE), 1.0)
func _read(left: XRController3D, right: XRController3D, move: Vector2, turn: Vector2) -> Dictionary:
	var now: Dictionary = {}
	for entry: Array in [["_left", left], ["_right", right]]:
		var controller: XRController3D = entry[1]; var side: String = entry[0]
		if controller == null: continue
		var wand := _wand(controller)
		_hold(now, "trigger" + side, maxf(controller.get_float(&"trigger"), controller.get_float(&"select_button"))); _hold(now, "grip" + side, controller.get_float(&"grip"))
		if controller.is_button_pressed(&"menu_button"): now["stick_right" if wand and side == "_right" else "menu" + side] = true
		if controller.is_button_pressed(&"ax_button"): now["ax" + side] = true
		if controller.is_button_pressed(&"by_button"): now["by" + side] = true
		if not wand and (controller.is_button_pressed(&"primary_click") or controller.is_button_pressed(&"thumbstick_click")): now["stick" + side] = true
		# Without face buttons the clicked half of the trackpad stands in: lower for A or X, upper for B or Y.
		if wand or _profile(controller).contains("motion_controller") or controller.get_input(&"ax_button") == null:
			var clicked := controller.is_button_pressed(&"touchpad_click") or controller.is_button_pressed(&"primary_click" if wand else &"secondary_click")
			var pad := controller.get_vector2(&"touchpad") + controller.get_vector2(&"primary" if wand else &"secondary")
			if clicked:
				var half := ("by" if pad.y >= 0.0 else "ax") + side
				for id: String in ["ax" + side, "by" + side]:
					if buttons.has(id): half = id
				now[half] = true
	if right != null and not _wand(right) and turn.y > (RELEASE if buttons.has("flick") else 0.8) and absf(turn.x) < turn.y * 0.6: now["flick"] = true
	if right != null and not _wand(right) and turn.y < -(RELEASE if buttons.has("flick_down") else 0.8) and absf(turn.x) < -turn.y * 0.6: now["flick_down"] = true
	# Menus take one direction at a time from whichever stick is pushed further.
	var steer := move if move.length() >= turn.length() else turn; var across := absf(steer.x) > absf(steer.y)
	_hold(now, "right" if steer.x > 0.0 else "left", absf(steer.x) if across else 0.0); _hold(now, "up" if steer.y > 0.0 else "down", 0.0 if across else absf(steer.y))
	return now
func _hold(now: Dictionary, id: String, value: float) -> void:
	if value >= (RELEASE if buttons.has(id) else PRESS): now[id] = true
func _apply(wanted: Dictionary) -> void:
	var clock := Time.get_ticks_msec()
	for token: Variant in held.keys():
		if not wanted.has(token): held.erase(token); _send(token, false)
	for token: Variant in wanted:
		if not session.active or not focused: return
		if not held.has(token): held[token] = clock + REPEAT_DELAY; _send(token, true)
		elif token is int and token in REPEATING and clock >= int(held[token]): held[token] = clock + REPEAT_RATE; _send(token, true, true)
func _send(token: Variant, down: bool, echo: bool = false) -> void:
	if token is String:
		if not InputMap.has_action(token): return
		var action := InputEventAction.new(); action.action = token; action.pressed = down; action.strength = 1.0 if down else 0.0; Input.parse_input_event(action)
	elif int(token) in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var button := InputEventJoypadButton.new(); button.button_index = int(token) as JoyButton; button.pressed = down; button.pressure = 1.0 if down else 0.0; Input.parse_input_event(button)
	else:
		var key := InputEventKey.new(); key.keycode = int(token) as Key; key.physical_keycode = int(token) as Key; key.pressed = down; key.echo = echo; Input.parse_input_event(key)
func _axis(negative: String, positive: String, value: float) -> void:
	for entry: Array in [[negative, -value], [positive, value]]:
		if float(entry[1]) > 0.0: analog[entry[0]] = true; Input.action_press(entry[0], float(entry[1]))
		elif analog.has(entry[0]): analog.erase(entry[0]); Input.action_release(entry[0])
func _steer(move: Vector2, turn: Vector2) -> void:
	_axis("strafe_left", "strafe_right", move.x); _axis("move_back", "move_forward", move.y)
	var snapping: bool = snap_turn and playing and is_instance_valid(player) and int(player.get("skate_sub")) < 0
	_axis("turn_left", "turn_right", 0.0 if snapping or absf(turn.x) < absf(turn.y) * 0.5 else turn.x)
	if snapping and absf(turn.x) >= 0.7 and not snapped_turn: snapped_turn = true; (player.get("camera_pivot") as Node3D).rotation.y -= signf(turn.x) * deg_to_rad(SNAP_ANGLE)
	elif absf(turn.x) < RELEASE: snapped_turn = false
func pulse(controller: XRController3D, strength: float, seconds: float) -> void:
	if session != null and session.active and focused and is_instance_valid(controller) and is_instance_valid(player) and player.get("vibration_enabled") == true: controller.trigger_haptic_pulse("haptic", 0.0, strength, seconds, 0.0)
func _track_player(next: Node) -> void:
	if is_instance_valid(player) and player == next: return
	if is_instance_valid(player):
		if player.is_connected("fired", _player_fired): player.disconnect("fired", _player_fired)
		if player.is_connected("health_changed", _player_health): player.disconnect("health_changed", _player_health)
	player = next if is_instance_valid(next) and next.has_signal("fired") and next.has_signal("health_changed") else null
	if player != null: last_health = int(player.get("health")); player.connect("fired", _player_fired); player.connect("health_changed", _player_health)
func _player_fired(_projectile: Node3D) -> void: pulse(session.right, 0.4, 0.05)
func _player_health(value: int, _maximum: int) -> void:
	if value < last_health: pulse(session.left, 0.8, 0.15); pulse(session.right, 0.8, 0.15)
	last_health = value
# The screen crosshair follows the camera, so a dot marks the point the controller aims at.
func _show_aim() -> void:
	var shown: bool = playing and is_instance_valid(player) and (player.get("aiming") == true or player.get("first_person") == true) and not is_instance_valid(player.get("locked_target")) and is_instance_valid(session.head)
	if not shown:
		if is_instance_valid(aim_dot): aim_dot.hide()
		return
	if not is_instance_valid(aim_dot):
		var ball := SphereMesh.new(); ball.radius = 0.5; ball.height = 1.0; ball.radial_segments = 12; ball.rings = 6
		var material := StandardMaterial3D.new(); material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; material.albedo_color = Color8(0, 0xE0, 0xE0); material.no_depth_test = true; material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; ball.material = material
		aim_dot = MeshInstance3D.new(); aim_dot.mesh = ball; aim_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; aim_dot.top_level = true; add_child(aim_dot)
	var point: Vector3 = player.call("_aim_point"); aim_dot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * maxf(point.distance_to(session.head.global_position) * 0.012, 0.01)), point); aim_dot.show()
