extends Node
## Runs the original game code of an opted-in stage (assets/runner/manifest.json "attach") beside the port: the port's player, flags and messages feed the emulated game, and its actors, scenes, camera, sound and stage requests drive the port.

const BACKGROUND_BANDS := 0x80078F14  # the colour band table GAME 0x800BEF64 binds; with none it sets CLEAR_FRAME (the draw environment clears the frame, colour 0,0,0)
const CLEAR_FRAME := 0x80078F1E
const FLUTTER_DECKS := ["ST04", "ST05", "ST06", "ST07"]  # the port shows the outside through their windows; the original clears to black there too
const Props := preload("res://scripts/world/actors/native_props.gd")
const Machine := preload("res://scripts/runner/mips_machine.gd")
const Effects := preload("res://scripts/runner/runner_effects.gd")
const Backdrop := preload("res://scripts/runner/runner_backdrop.gd")
const Session := preload("res://scripts/runner/runner_session.gd")
const View := preload("res://scripts/runner/runner_actor_view.gd")
const Barriers := preload("res://scripts/runner/runner_barriers.gd")
const HitPoints := preload("res://scripts/runner/runner_hit_points.gd")
const RoomVariants := preload("res://scripts/world/flutter/room_variants.gd")
const NativeFloor := preload("res://scripts/world/core/native_floor.gd")
const NativeMaterial := preload("res://scripts/world/rendering/native_material.gd")
const PlayerScene := preload("res://scripts/runner/runner_player_scene.gd")
const DIRECTORY := "res://assets/runner/"
const PLAYER := 0x8008C0A0
const POINT_LENGTH := 0.25
const POINT_RADIUS := 1.0
## The resolver reports a hit to the attacker through the word its registration points at (the launcher's +0xDC): the struck body's own record word, 0x20008 for an enemy body.
const HIT_FEEDBACK := 0x20008
const PLAYER_SHOT := 0x40000
## Weapons whose launcher lives only while the special button is held (module state 0x8010A108 tests player +0x13C bit 0x40 and pad held +0x10E against the fire mask +0x130).
const HOLD_WEAPONS := [8, 12, 17]
const RAW_PER_METER := 256.0
const BLADE := 11
const PAD_MASK := 0x100
const HOLD_MASK := 0x100
const SCENE_ACTIVE := 0x8007CEC0
## Pad words the original reads: buttons pressed this frame (bit 3 is Start, which GAME 0x800C10B4 turns into a scene skip) and how many ticks the port holds it, so a tap is seen on both parities of the scratch frame byte the skip tests.
const PAD_PRESSED := 0x8009BEEC
const START_MASK := 0x8
const CONFIRM_MASK := 0x4000
const START_TICKS := 3
## The game mode word (GAME block +0) the runner's frames settle at, and the field mode the skip test GAME 0x800C10B4 requires.
const FIELD_IDLE := 0x200
const FIELD_RUNNING := 0x203
const REQUEST := 0x80078D08
const GAUGES := 0x800E0C2C
const GAUGE_DEFENDED := 4
const STATUE_RECORD := 0x8010202C  # ST3C 0x800F73BC: the gold statue object (class 0x50, type 0) stores its +0xBC record here
const FIRST_PLACE := 0x8009C89C  # circuit ranking of the game block, first time of circuit (stage - 0x59) at 0x24 bytes each
const DOOR_LATCH := 0x700  # set by a door contact (GAME 0x800B8508) and cleared by the stage's door scene (ST0F 0x800FC03C), which the port leaves by changing the stage
## How far below the hands a carried block starts (metres; negative: its base rests above the hands, over the head).
const CARRY_DROP := -0.12
const LIFE := 0x70
const ZENNY := 0x8009C810  # the wallet word of the game block (+0x28), read by the Status screen at SLES 0x8004FB60
## SLES main loop state word: the tutorial's end (ST4A area 0 handler 0x800E74B8..0x800E7504, after message 0x2D set flag 0x68E) starts the screen wipe, then stores 2 here and points the main loop at the title (0x800128D4(0x80012B48)).
const LOOP_STATE := 0x80078F80
## Step of the ending's save prompt (ST54 0x800EF74C, table 0x800F6ED8): 4 looks for a memory card, 1 closes the prompt and lets the scene go on.
const CLEAR_SAVE_STEP := 0x800F6F10
const LOOP_TITLE := 2
const FLAG_BYTES := 256
## Saved halfwords of the game block the dialogue adds to (event_script opcode 0x37 modes 1 and 2: the Pokte donation total spent by ST25's rebuild handler) and the context keys that mirror them; +0x1C is the cleared difficulty the ending's results (ST54 0x800EF314) store.
const COUNTERS := {"native_save_word1C": 0x8009C804, "native_save_word78": 0x8009C860, "native_save_word7A": 0x8009C862, "native_word118": 0x8009C900}  # +0x118: the work word a stage leaves to the next one (ST0E keeps the train's health there between the two halves of its battle)
## Roll's diary entries (0xFF free): the original appends them at an area start inside the runner (SLES 0x80051710), the port at its own area changes.
const DIARY := 0x8009C874
const DIARY_SLOTS := 32
## The circuit rankings: three places on each of three circuits, 12 bytes each (four glyph halfwords of the name, then the time).
const RANKINGS := 0x8009C894
const RACE_STAGES := ["ST59", "ST5A", "ST5B"]
## Message windows, 128 bytes each: the time at +0x64 and the number at +0x68 are set by the stage right after it opened the message.
const WINDOWS := 0x8009F5B0
const NATIVE_HZ := 25.0
const CAMERA_DISTANCE := 1024
const DOORS := [0x161, 0x261, 0x361]
const RADIO_WINDOW := 4
## Stages whose scenes keep their context across a stage request to the same stage (ST54: scene 0x6F steps its context byte +4 per area, GAME 0x800C0B78 only clears it when the scene starts): the original code reloads the area itself (request states 2 and 3, SLES 0x8001B2D8 reads served by the session) instead of the port starting a new session.
const SELF_RELOAD := ["ST54"]
## The area a self-reloading stage has entered: its request states 2 and 3 never write the game block's area byte (it stays 0 in ST54), the destination area stays in the request block (+5) and the scene reads it.
var reload_area := -1
## Pages of the credits stream already in video memory (ST57: the stream carries the page pictures between its sound chunks).
var pages_shown := 0
const STORY_BYTE := 0x8009C7FD
## The original camera record: its state word (+4) is 2 while a conversation holds the camera on the target at +0xE0 (SLES 0x80016958) and leaves 2 when the conversation ends (0x80016A00).
const TALK_CAMERA := 0x8007D010
const TALK_HELD := 2
const WEATHER := "res://assets/weather/manifest.json"
var talk_camera: Node3D
const MENU_SCENES := [0x08, 0x30, 0x74]  # shop (flag 0x6FF), item development (flag 0x6FD) and Roll's diary (flag 0x690): the port's own menus play them in every stage
const BANK_POINTER := 0x1F800074
## The map's placement table (4 + 8 bytes per placement; byte +3 low bits are the placement state GAME 0x800C010C writes and 0x800C00D4 reads).
const PLACEMENTS := 0x1F80008C
const SHAKE := 0x800750E8
const EFFECT_MESH_SKEW := 0x24
## The armor's level (byte per armor at SUBSCN 0x801E24F4): the player's hit box carries it (GAME 0x800C48C0) and SLES 0x800434A4 compares it with the level of the body that touches him.
const ARMOR_LEVEL := 0x1AB
const ARMOR_LEVELS := [0, 2, 1, 3, 2, 5, 0, 7]
const HIT_FIRST := 0x1D4
const HIT_SECOND := 0x1E4
const HIT_SOURCE := 0x1DC
## Model keys of the sub-stage bank start here.
const SUB_KEY := 0x10000

var gameplay: Node
var level: Node3D
var stage := ""
var area := 0
var session: Session
var manifest := {}
var animations: Dictionary = {}
var views: Dictionary = {}
var elapsed := 0.0
var flags_shadow := PackedByteArray()
var counter_shadow := {}
var diary_shadow: Array = []
var placement_states := {}
var stream_states := {}
var scene_mode := false
var scene_camera: Camera3D
var camera_state: Array = []
var boss_view: Node3D
var barriers := Barriers.new()
var hit_points := HitPoints.new()
var hose_held := false
var player_scene: Node
var port_classes: Array = []
## Lifter blocks (attach rule lift_classes). Phases: 1 pickup requested, 2 carried, 3 thrown this tick, 4 dropped this tick.
var lift_classes: Array = []
## Life and zenny of the original's player struct as last exchanged with the port: the original collects dropped items by itself, the increases it makes go to the port's player.
var pickup_life := 0
var pickup_zenny := 0
var lift_view: Node3D
var lift_phase := 0
var lift_frames := 0
## A menu start (no arrival transform) of a stage whose attach rule asks for it: the player stands where the original stage set-up put him.
var original_start := false
var last_story := 0
var last_committed := 0
var bank_animations: Dictionary = {}
## Source surfaces of the exported models (part, face stream and default visibility of each mesh surface), keyed like the model keys: index, plus SUB_KEY for the sub-stage bank.
var surfaces: Dictionary = {}
## The interact press, latched until the next original tick: the original runs at 25 Hz, so a physics frame's press would mostly fall between two ticks. A press that advances or closes a message never gets here.
var interact_pending := false
var own_request := false
var pending_shots: Array = []
var pending_area := -1
var scene_grace := 0
var player_control := -1
var finished := false
var busy := false
var loader: Thread
var opening := false
var last_wall := 0
var effects: CanvasLayer
var backdrop: CanvasLayer
var strips: Array = []
var sky: CanvasLayer
var built_sky: Array = [[], [], []]
var pending_story := 0
var job: Thread
var ticking := false
var closing: Array = []
var rankings_shadow: Array = []
var race_clock: Control
var race_clock_window := -1
var hold_released := false
var hold_escaped := false
var hold_counting := false
var hold_gripped := false
var defended: Array = []
var statue: Array = []
var first_place := 0
## Roll's follower object in the Calinca Tundra (ST0DT constructor 0x800EBD78: type 0x23, class 96). The port draws its own follower; lifting her runs the original's selection on this one and its slap reaction.
const ROLL_TYPE := 0x23
const ROLL_CLASS := 96
var lift_pressed := false
var slapped := false
var slapping_roll: Node3D
var difficulty := 0
var player_held := false
var requested_area := -1
var grab_view: Node3D
var built: Array = []
var built_world: Array = []
var shake := 0
var holding := 0
var start_ticks := 0
var start_mask := START_MASK
## Blade Arm combo: the shot controller (special_blade.gd) sets the press and the tank here and reads the original handler's answer (control, animation frame, tank, done).
var combo: Dictionary = {}
const Playback := preload("res://scripts/cinematics/scene_playback.gd")
const KEYFRAME_TICKS := 5
const KEYFRAMES := 150
var keyframes: Array = []
var rewind_tick := -1
var rewind_shown := -1
var voice_id := -1
var voice_start := 0
var last_physics := 0

static func _level_of(gameplay: Node, stage_name: String, area_index: int) -> Node3D:
	return gameplay.room_stream.room_root(stage_name, area_index) if gameplay.streaming_rooms else gameplay.level

static func attach(parent: Node3D, stage_name: String, area_index: int, context: Dictionary) -> void:
	var data := Props._read_manifest(DIRECTORY + "manifest.json")
	var entry: Dictionary = data.get("stages", {}).get(stage_name, {})
	var rule: Dictionary = entry.get("attach", {})
	if not bool(rule.get("enabled", false)):
		return
	if int(context["native_save_byte14"]) < int(rule.get("min_story", 0)):
		return
	var gameplay: Node = parent
	while gameplay != null and gameplay.get_node_or_null("Player") == null:
		gameplay = gameplay.get_parent()
	if gameplay == null or parent != _level_of(gameplay, stage_name, area_index):
		return
	var existing := gameplay.get_node_or_null("RunnerHost")
	if existing != null and existing.stage != stage_name:
		existing.name = "RunnerHostLeaving"
		existing.queue_free()
		existing = null
	if existing != null:
		existing.level_loaded(parent, area_index)
		return
	var host := new()
	host.name = "RunnerHost"
	host.gameplay = gameplay
	host.stage = stage_name
	host.manifest = entry
	host.original_start = bool(rule.get("original_start", false)) and gameplay.entry_route.is_empty()
	host.pin_arrival = bool(rule.get("original_start", false))
	gameplay.add_child(host)
	host.start(parent, area_index, int(context["native_save_byte14"]))

## Whether the stage's original code starts this scene itself in this session.
static func plays_scene(stage_name: String, scene: int, context: Dictionary) -> bool:
	var rule: Dictionary = Props._read_manifest(DIRECTORY + "manifest.json").get("stages", {}).get(stage_name, {}).get("attach", {})
	return bool(rule.get("enabled", false)) and int(context.get("native_save_byte14", 0)) >= int(rule.get("min_story", 0)) and not float(scene) in rule.get("port_scenes", [])

## Waits for the stage's original code: the session opens on a thread, and control before it is done would start in a stage without its actors (or, with original_start, at the port's spawn).
static func placed(gameplay: Node) -> void:
	var host := gameplay.get_node_or_null("RunnerHost")
	if host == null or not (host.opening or host.loader != null):
		return
	AssetStore._block(AssetStore._stage_title(host.stage))
	while is_instance_valid(host) and (host.opening or host.loader != null):
		await AssetStore.get_tree().process_frame
	AssetStore._unblock()

func start(parent: Node3D, area_index: int, story: int) -> void:
	level = parent
	area = area_index
	pending_story = story
	session = Session.new()
	if OS.has_feature("nothreads"):
		opening = true
		_open_sync.call_deferred()
		return
	loader = Thread.new()
	if loader.start(_open_worker) != OK:
		loader = null
		opening = true
		_open_sync.call_deferred()

## No worker threads (web build): the stage opens on the main thread once the caller has returned.
func _open_sync() -> void:
	# Compiling the original code blocks the only thread for seconds on the web: put the loading screen up and let it draw first.
	AssetStore._block(AssetStore._stage_title(stage))
	for frame in 40:
		if AssetStore.screen != null and AssetStore.layer.visible: break
		await get_tree().process_frame
	await get_tree().process_frame
	var opened := _open_worker()
	AssetStore._unblock()
	opening = false
	_loaded(opened)

func _open_worker() -> bool:
	var opened := session.open(stage)
	if opened: _leave_out_port_effects()
	return opened

func _loaded(opened := true) -> void:
	if loader != null:
		opened = loader.wait_to_finish()
		loader = null
	if not is_instance_valid(level):
		level = _level_of(gameplay, stage, area)
	if not opened:
		push_error("Runner: cannot open stage " + stage)
		finished = true
		return
	session.hle.bridge.manual = true
	effects = Effects.new()
	effects.name = "RunnerEffects"
	add_child(effects)
	effects.configure(DIRECTORY + str(manifest["vram"]))
	if manifest.has("stream"): effects.move_child(effects.canvases[2], effects.canvases[1].get_index())  # the credits darken the backdrop under a logo before the page is added on it
	add_child(effects.world)
	backdrop = Backdrop.new()
	backdrop.name = "RunnerBackdrop"
	add_child(backdrop)
	backdrop.configure()
	sky = Effects.new()
	sky.name = "RunnerSky"
	add_child(sky)
	sky.configure("", -9)
	session.hle.bridge.grab_handler = Callable(self, "_grab")
	session.hle.bridge.hold_handler = Callable(self, "_hold")
	gameplay.player.hold_ended.connect(_hold_ended)
	port_classes = manifest["attach"]["port_classes"]
	lift_classes = manifest["attach"].get("lift_classes", [])
	barriers.load_stage(stage)
	for scene in manifest["attach"]["port_scenes"] + MENU_SCENES:
		session.hle.bridge.blocked_scenes[int(scene)] = true
	var flags: Dictionary = gameplay.native_context.get("event_flags", {})
	for latch in [DOOR_LATCH, str(DOOR_LATCH)]: flags.erase(latch)
	area = int(gameplay.get_meta("runner_start_area", area))
	_read_animations(str(manifest["models_directory"]), animations)
	if manifest.has("bank1"):
		_read_animations(str(manifest["bank1"]["models_directory"]), bank_animations, SUB_KEY)
	var number := ("0x" + stage.substr(2)).hex_to_int()
	session.select_archive(number, area, pending_story, flags)
	_drain_bridge()  # the chosen model archive has to be in place before the first views and gauges
	difficulty = int(gameplay.native_context.get("native_save_byte16", 0))
	session.begin(number, area, pending_story, flags, difficulty)
	flags_shadow = session.entry_flags
	_stop_on_fault()
	last_story = pending_story
	last_committed = pending_story
	if original_start:
		_adopt_start()
	_sync_player_in()

func _adopt_start() -> void:
	_sync_player_out()
	var point: Vector3 = gameplay.player.global_position
	gameplay.player.reset_at(point)
	gameplay.player.camera_pivot.rotation.y = gameplay.player.player_model.rotation.y
	gameplay.spawn_position = point

# A stage handover reparents the host while its session is still loading; only a host that is going away joins its threads.
func _exit_tree() -> void:
	Props.original_area_change = false
	if is_instance_valid(gameplay) and is_instance_valid(gameplay.player): gameplay.player.underwater = false
	if is_instance_valid(race_clock): race_clock.queue_free()
	Playback.end(self)
	if is_queued_for_deletion():
		if loader != null:
			loader.wait_to_finish()
		_join()
	if is_instance_valid(gameplay) and is_instance_valid(gameplay.get("sky")):
		gameplay.sky.set_canvas_backdrop(false)
		gameplay.sky.set_clear_black(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if loader != null and loader.is_started(): loader.wait_to_finish()
		_join()

func _join() -> void:
	if job != null and job.is_started():
		job.wait_to_finish()

## Animation tables of an exported model bank's models.
func _read_animations(directory: String, into: Dictionary, key_base := 0) -> void:
	var section := DIRECTORY.path_join("../levels/%s/models/%s/manifest.json" % [stage, directory]).simplify_path()
	for model: Dictionary in Props._read_manifest(section).get("models", []):
		if model.get("status", "") == "exported":
			into[int(model["index"])] = model["export"].get("animations", [])
			surfaces[key_base + int(model["index"])] = model["export"].get("source_surfaces", [])

## The original queued a read of a pack (SLES 0x8001B2D8) and the session loaded its model archive over the sub-stage bank (entry bank 1, 0x8013C800) or over the stage's own bank (entry bank 0, ST1C02), so the port's model files and animation tables follow the replaced bank.
func _bank_loaded(entry: Dictionary) -> void:
	keyframes.clear()
	if entry.has("vram"):
		effects.vram = _patched(effects.vram, FileAccess.get_file_as_bytes(DIRECTORY + str(entry["vram"])))
		effects.textures.clear()
	if not entry.has("models_directory"):
		return
	var sub := int(entry["bank"]) == 1
	if sub:
		manifest["bank1"] = entry
	else:
		manifest["models_directory"] = entry["models_directory"]
	(bank_animations if sub else animations).clear()
	for key in surfaces.keys():
		if (int(key) >= SUB_KEY) == sub:
			surfaces.erase(key)
	_read_animations(str(entry["models_directory"]), bank_animations if sub else animations, SUB_KEY if sub else 0)
	for actor in views.keys():
		if is_instance_valid(views[actor]) and (views[actor].model_index >= SUB_KEY) == sub:
			views[actor].queue_free()
			views.erase(actor)

## Uploads the page pictures the stream clock has passed; after a rewind they are applied again from the stage's own video memory.
func _sync_pages() -> void:
	if not manifest.has("stream"):
		return
	var pages: Array = manifest["stream"]["pages"]
	var clock: int = session.machine.u32(Session.STREAM_CLOCK) if session.stream_start >= 0 else -1
	var count := pages.filter(func(page: Dictionary) -> bool: return int(page["clock"]) <= clock).size()
	if count == pages_shown:
		return
	if count < pages_shown:
		effects.vram = FileAccess.get_file_as_bytes(DIRECTORY + str(manifest["vram"]))
		pages_shown = 0
	for page: Dictionary in pages.slice(pages_shown, count):
		effects.vram = _patched(effects.vram, FileAccess.get_file_as_bytes(DIRECTORY + str(page["vram"])))
	effects.textures.clear()
	pages_shown = count

## Video memory after a pack's texture uploads: the patch holds a span count, (start, length) pairs in ascending order and the bytes of the spans.
static func _patched(vram: PackedByteArray, patch: PackedByteArray) -> PackedByteArray:
	var count := patch.decode_u32(0)
	var source := 4 + count * 8
	var cursor := 0
	var result := PackedByteArray()
	for index in count:
		var start := patch.decode_u32(4 + index * 8)
		var length := patch.decode_u32(8 + index * 8)
		result.append_array(vram.slice(cursor, start))
		result.append_array(patch.slice(source, source + length))
		source += length
		cursor = start + length
	result.append_array(vram.slice(cursor))
	return result

func level_loaded(parent: Node3D, area_index: int) -> void:
	level = parent
	placement_states.clear()
	for view in views.values():
		if is_instance_valid(view):
			view.queue_free()
	views.clear()
	barriers.clear()
	hit_points.clear()
	boss_view = null
	if loader != null or opening:
		area = area_index
		return
	if area_index != area:
		arrival_from = area
		area = area_index
		pending_area = area_index
		requested_area = area_index

## The area the room streaming handed over from (-1 when the session loaded straight into its area).
var arrival_from := -1
var arrival_pinned := false
## Stages whose attach rule restores the original's start (the training levels) also give the runner the door's destination on a streamed handover.
var pin_arrival := false
var arrival_hold := 0
var arrival_point: Array = []
## Ticks the first position is kept: the area's region lists read it on the frames after the area set-up, before the port's own position is mirrored again.
const ARRIVAL_TICKS := 4

## The original enters an area at its door's destination, and the area's region lists (spawn sets such as the Area 03 blocks) read that first position. Streamed rooms hand over wherever the player has walked to by the time the session catches up, which can be past the region; the first frame sees the destination of the door the player came through (the route between the two areas whose destination lies nearest to him) instead.
func _arrival_raw(machine: Machine) -> Array:
	arrival_pinned = false
	var here := Vector2(machine.s16(PLAYER + 0x12), machine.s16(PLAYER + 0x1A))
	var best: Array = [machine.s16(PLAYER + 0x12), machine.s16(PLAYER + 0x16), machine.s16(PLAYER + 0x1A)]
	var nearest := INF
	for route: Dictionary in gameplay.routes if pin_arrival else []:
		if int(route["source_area"]) != arrival_from or int(route["destination_area"]) != area or str(route.get("destination_stage", stage)) != stage or not route.has("destination_transform_raw"):
			continue
		var raw: Array = route["destination_transform_raw"]
		var distance := here.distance_to(Vector2(int(raw[0]), int(raw[2])))
		if distance < nearest:
			nearest = distance
			best = [int(raw[0]), best[1] if int(raw[1]) == -1 else int(raw[1]), int(raw[2])]
	arrival_pinned = nearest < INF
	arrival_from = -1
	return best

func _request_area(area_index: int) -> void:
	var machine: Machine = session.machine
	_sync_player_in()
	own_request = true
	var arrival := _arrival_raw(machine)
	arrival_hold = ARRIVAL_TICKS if arrival_pinned else 0
	arrival_point = arrival
	session.walk_to_area(area_index, arrival, machine.u16(PLAYER + 0x2A))

func _physics_process(delta: float) -> void:
	if opening:
		return
	if loader != null:
		if not loader.is_alive():
			_loaded()
		return
	if not is_instance_valid(gameplay):
		return
	if not is_instance_valid(level):
		level = _level_of(gameplay, stage, area)
	if finished or busy or session == null or not is_instance_valid(level):
		return
	if not gameplay.preparation_finished or not gameplay.playable or gameplay.loading and not scene_mode or gameplay.native_scenes.active:
		return
	if not scene_mode and (bool(gameplay.dialogue_box.get("active")) and int(gameplay.event_script.active_window_state.get("window", 0)) != RADIO_WINDOW or not gameplay.player.is_physics_processing()):
		return
	if Playback.speed <= 0:
		last_wall = 0  # paused, or rewinding (the playback controller steps back)
		return
	if OS.has_feature("nothreads"):
		# A slow single-threaded frame gets fewer physics steps than real time; the original's clock is the vblank counter, so follow the wall clock (the voice plays in real time).
		var now := Time.get_ticks_usec()
		if Engine.get_physics_frames() - last_physics > 2: last_wall = 0  # not stepped for a while (paused)
		delta = clampf(float(now - last_wall) / 1000000.0, 0.0, 0.5) if last_wall > 0 else delta
		last_wall = now
	last_physics = Engine.get_physics_frames()
	elapsed += delta * NATIVE_HZ * float(Playback.speed)
	if ticking:
		elapsed = minf(elapsed, 2.0 if not OS.has_feature("nothreads") else 12.0)
		return
	var single := OS.has_feature("nothreads"); var steps := 0
	while elapsed >= 1.0 and not busy and not finished:
		var batch := mini(int(elapsed), mini(Playback.speed, 2 if single else Playback.speed)) if Playback.speed > 1 else 1  # fast forward: several original frames per port tick (two on the single thread)
		elapsed -= float(batch)
		ticking = true
		await _tick(batch)
		ticking = false
		steps += 1
		if Playback.speed > 1 and steps >= Playback.MAX_STEPS:
			elapsed = minf(elapsed, 1.0)
			break
		if single:
			elapsed = minf(elapsed, 12.0)
			break

## Start in a scene is the original's skip (GAME 0x800C10B4); taking the event here keeps the pause menu from opening over it.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not bool(gameplay.dialogue_box.get("active")):
		interact_pending = true
	if stage == "ST0D" and event.is_action_pressed("special") and not bool(gameplay.dialogue_box.get("active")):
		var player = gameplay.player
		lift_pressed = player.combat_allowed and player.active_special() == 0 and player.is_on_floor() and player.hurt_phase.is_empty() and player.interaction_role.is_empty() and player.special_action.is_empty() and not is_instance_valid(player.carried_actor)
	var question: Dictionary = gameplay.dialogue_box.current_native_choice if bool(gameplay.dialogue_box.get("active")) else {}
	if scene_mode and event.is_action_pressed("ui_cancel") and (question.is_empty() or bool(question.get("cancel_disabled", false))):  # an open question takes the key as its own cancel
		start_ticks = START_TICKS
		start_mask = START_MASK
		get_viewport().set_input_as_handled()
	elif scene_mode and stage == "ST54" and (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")):
		start_ticks = START_TICKS
		start_mask = CONFIRM_MASK  # the results page also goes on with Cross (ST54 0x800EF724)

func _flush_ports() -> void:
	var machine: Machine = session.machine
	for view in views.values():
		if is_instance_valid(view):
			view.flush_hits()
	barriers.flush(machine)
	hit_points.flush(machine)
	for window: int in closing:
		if window >= 0:
			session.hle.bridge.windows.erase(window)
		else:
			session.hle.bridge.windows.clear()
	closing.clear()
	if hold_released:
		hold_released = false
		machine.put8(PLAYER + 9, 0)
		machine.put32(PLAYER + 0x2AC, 0)
	if requested_area >= 0:
		var wanted := requested_area
		requested_area = -1
		_request_area(wanted)

## The original frame and the render phase run on a worker thread while the port keeps drawing; the port side only touches the emulated memory before and after it.
func _frame(view: Array, batch := 1) -> void:
	if OS.has_feature("nothreads"):
		_frames(batch)
		if not view.is_empty():
			if elapsed < 1.0:
				await get_tree().physics_frame
			if is_inside_tree() and not finished:
				_render(view)
		return
	job = Thread.new()
	if job.start(_work.bind(view, batch)) != OK:
		job = null
		_work(view, batch)
		return
	while job.is_alive() and is_inside_tree():
		await get_tree().physics_frame
	_join()

func _work(view: Array, batch := 1) -> void:
	_frames(batch)
	_render(view)

## The original frame, then up to batch - 1 more while it asked nothing of the port (no message, sound, fade, request or end of the scene): the port's per-tick work would have found nothing to do between them.
func _frames(batch: int) -> void:
	session.frame()
	for extra in batch - 1:
		var machine: Machine = session.machine
		if not session.hle.bridge.log.is_empty() or not session.hle.bridge.windows.is_empty() or machine.u8(SCENE_ACTIVE) == 0 or machine.u8(REQUEST) != 0 or machine.u8(Session.AREA_BYTE) != area or machine.u32(LOOP_STATE) == LOOP_TITLE or machine.u16(PAD_PRESSED) != 0: break
		session.frame()

## The render phase of an original frame; without worker threads it runs a physics frame after the frame itself, so the two halves do not land in one spike.
func _render(view: Array) -> void:
	var drawn: Dictionary = session.render_world() if not view.is_empty() else {}
	built = effects.build(drawn["screen"], session.gte_projection(), view[0], view[1]) if not view.is_empty() else []
	var pages: Array = session.pages() if not view.is_empty() else []
	if not pages.is_empty():
		var flat: Array = effects.build_pictures(pages, view[1])
		for mode in built.size(): built[mode].append_array(flat[mode])
	built_world = effects.build_world(drawn) if not view.is_empty() else []
	built_sky = effects.build(Effects.widen(drawn["backdrop"], view[1].x / view[1].y), session.gte_projection(), view[0], view[1]) if not view.is_empty() else [[], [], []]
	strips = session.background() if not view.is_empty() else []

func _tick(batch := 1) -> void:
	var machine: Machine = session.machine
	if scene_mode and (keyframes.is_empty() or session.frame_count - int(keyframes.back()["frame_count"]) >= KEYFRAME_TICKS) and _quiet(): _keyframe()
	_flush_ports()
	if not scene_mode:
		_sync_player_in()
		if arrival_hold > 0:
			arrival_hold -= 1
			machine.put16(PLAYER + 0x12, arrival_point[0])
			machine.put16(PLAYER + 0x16, arrival_point[1])
			machine.put16(PLAYER + 0x1A, arrival_point[2])
	machine.put8(PLAYER + 0x9F, machine.u8(PLAYER + 0x9F) | 0x80 if scene_mode or gameplay.player.is_on_floor() else machine.u8(PLAYER + 0x9F) & 0x7F)
	# State 1 with the standing handler entered (GAME 0x800C9048); the control request 0x800CDD8C is refused until then
	if not scene_mode and gameplay.player.is_on_floor() and machine.u32(PLAYER + 8) in [0, 1]: machine.put32(PLAYER + 8, 0x10001)
	_sync_flags_in()
	var allow_request := scene_mode or scene_grace > 0 or own_request
	scene_grace = maxi(scene_grace - 1, 0)
	var voice: AudioStreamPlayer = gameplay.voice
	session.hle.bridge.xa_active = gameplay.voice_loading or is_instance_valid(voice) and voice.playing
	_port_camera()
	_fire_pending()
	_examine()
	var mode := machine.u16(Session.GAME_BLOCK)
	_sync_pages()
	if start_ticks > 0:
		start_ticks -= 1
		machine.put16(PAD_PRESSED, start_mask)
		if mode == FIELD_IDLE and start_mask == START_MASK:
			machine.put16(Session.GAME_BLOCK, FIELD_RUNNING)
	var camera := _view_camera()
	machine.put8(PLAYER + 0xBE, 0)
	await _frame([camera.fov, get_viewport().get_visible_rect().size] if camera != null else [], batch if start_ticks == 0 else 1)
	if not is_inside_tree() or finished:
		return
	gameplay.player.underwater = machine.u8(PLAYER + 0xBE) != 0  # the stage routine writes the water byte every tick (ST36 0x800E74D0)
	machine.put16(PAD_PRESSED, 0)
	if stage == "ST54" and machine.u8(CLEAR_SAVE_STEP) == 4 and not busy:
		await _clear_save(machine)
		if not is_inside_tree() or finished:
			return
	if machine.u16(Session.GAME_BLOCK) == FIELD_RUNNING and mode == FIELD_IDLE:
		machine.put16(Session.GAME_BLOCK, mode)
	if grab_view != null:
		if not gameplay.player.begin_hold(grab_view, {}):
			machine.put8(PLAYER + 9, 0)
		grab_view = null
	_sync_hold(machine)
	own_request = false
	if machine.u8(REQUEST) != 0 and not allow_request:
		machine.put8(REQUEST, 0)
	_sync_flags_out()
	var story: int = machine.u8(STORY_BYTE)
	if story != last_story:
		last_story = story
		gameplay.native_context["native_save_byte15"] = story
	var committed: int = machine.u8(Session.STORY_PENDING)
	if committed != last_committed:
		last_committed = committed
		gameplay.native_context["native_save_byte14"] = committed
	_hold_block(machine)
	_sync_talk_camera(machine)
	_forward_hits()
	_bridge_segments()
	_sync_actors()
	_sync_hit_points()
	session.hle.bridge.bodies.clear()
	_sync_placements()
	barriers.sync(machine, level, area, gameplay.native_context)
	_sync_defended(machine)
	_sync_awards(machine)
	player_held = not scene_mode and machine.u8(PLAYER + 8) == 3  # state 3 from the control request (GAME 0x800CDDF8) until 0x800CDE4C hands the player back
	_drain_bridge()
	_shake()
	if camera != null:
		effects.show_batches(built)
		effects.show_world(built_world, level.global_transform)
		backdrop.show_bands(strips, session.gte_projection(), camera.fov, get_viewport().get_visible_rect().size)
		sky.show_batches(built_sky)
		var drawn_sky: bool = not strips.is_empty() or built_sky.any(func(list: Array) -> bool: return not list.is_empty())
		gameplay.sky.set_canvas_backdrop(drawn_sky)
		gameplay.sky.set_clear_black(not drawn_sky and machine.u32(BACKGROUND_BANDS) == 0 and machine.u8(CLEAR_FRAME) != 0 and stage not in FLUTTER_DECKS)
	var active: bool = machine.u8(SCENE_ACTIVE) != 0
	if active and not scene_mode:
		_begin_scene()
	elif scene_mode and not active:
		_sync_player_out()  # the scene's last step can place the player and end the scene in one frame (ST11 0x800F1264..0x800F1298)
		_end_scene()
	elif scene_mode:
		_sync_player_out()
		_sync_player_pose()
		if player_scene != null:
			player_scene.sync(machine)
		else:
			gameplay.player.player_model.visible = machine.u8(PLAYER) & 2 != 0  # the struct's render flag, as in runner_player_scene.gd
		_apply_camera()
	if _reloads_itself(machine) and machine.u8(REQUEST) == 3:
		reload_area = machine.u8(REQUEST + 5)
	var runner_area: int = reload_area if reload_area >= 0 else machine.u8(Session.AREA_BYTE)
	if pending_area >= 0:
		if runner_area == pending_area:
			pending_area = -1
	elif runner_area != area and not busy:
		_change_area(runner_area)
	elif machine.u8(REQUEST) == 2 and not busy and not _reloads_itself(machine):
		_stage_request()
	elif machine.u32(LOOP_STATE) == LOOP_TITLE and not busy:
		_return_to_title()
	_stop_on_fault()

## The original camera code shakes by subtracting the magnitude from the focus height (SLES 0x80016B1C sets magnitude and decay); the port's camera takes the same value while the original code does not drive the camera.
func _shake() -> void:
	var machine: Machine = session.machine
	var raw := machine.s16(SHAKE)
	if raw > shake and not scene_mode:
		gameplay.player.camera_shake(0, raw, machine.s16(SHAKE + 4))
	shake = raw

func _view_camera() -> Camera3D:
	return get_viewport().get_camera_3d() if scene_mode else gameplay.player.camera

func _stop_on_fault() -> void:
	var faults: Array = session.faults()
	if faults.is_empty() or finished:
		return
	push_error("Runner: unresolved code 0x%08X in %s area %d; the runner stops here" % [int(faults[0]) & 0xFFFFFFFF, stage, area])
	finished = true
	for view in views.values():
		if is_instance_valid(view):
			view.queue_free()
	views.clear()
	if scene_mode:
		_end_scene()

## A shot of the port's special-weapon sequence (special_shot.gd) that the original module supplies: the muzzle and heading come from the port, the original spawns its projectile exactly as at the fire pose (GAME 0x800CE5D4 allocates the launcher actor of the weapon's class).
func fire_weapon(weapon_id: int, muzzle: Vector3, heading: Vector3) -> void:
	pending_shots.append([weapon_id, muzzle, heading])


func _fire_pending() -> void:
	_hold_weapon()
	_combo()
	for shot: Array in pending_shots:
		var id: int = shot[0]
		if id in HOLD_WEAPONS and holding == id:
			continue
		if _spawn_launcher(id, shot[1] as Vector3, shot[2] as Vector3) and id in HOLD_WEAPONS:
			holding = id
			_hold_weapon()
	pending_shots.clear()


## Runs the special-slot spawn consumer (GAME 0x800CE5D4) for a weapon: levels, muzzle and heading go into the player struct first.
func _spawn_launcher(id: int, muzzle: Vector3, heading_world: Vector3) -> bool:
	var machine: Machine = session.machine
	if not session.equip_weapon(id):
		return false
	for stat in 5:
		machine.put8(PLAYER + 0x1F4 + 8 * id + stat, gameplay.player.special_level(id, stat))
	var local := level.to_local(muzzle)
	var raw := Vector3(-local.x, -local.y, local.z) * RAW_PER_METER
	for offset in [0x164, 0x16C]:
		machine.put16(PLAYER + offset, roundi(raw.x))
		machine.put16(PLAYER + offset + 2, roundi(raw.y))
		machine.put16(PLAYER + offset + 4, roundi(raw.z))
	var heading := level.global_basis.inverse() * heading_world
	machine.put16(PLAYER + 0x2A, roundi(-atan2(-heading.x, -heading.z) * 4096.0 / TAU) & 4095)
	machine.put8(PLAYER + 0x18C, id)
	machine.put16(PLAYER + 0x13C, machine.u16(PLAYER + 0x13C) | 0x10)
	machine.call_function(0x800CE5D4, PLAYER)
	machine.put16(PLAYER + 0x13C, machine.u16(PLAYER + 0x13C) & ~0x10)
	return true


## The port's own Hydro Hose shows the original the same held bit (ST1E 0x800E7AA8 counts idle time only while it is clear).
func _hold_hose(machine: Machine) -> void:
	var hose: Node = gameplay.player.hose
	var spraying: bool = is_instance_valid(hose) and hose.spraying
	if spraying: machine.put16(PLAYER + 0x13C, machine.u16(PLAYER + 0x13C) | 0x40)
	elif hose_held: machine.put16(PLAYER + 0x13C, machine.u16(PLAYER + 0x13C) & ~0x40)
	hose_held = spraying


func _hold_weapon() -> void:
	var machine: Machine = session.machine
	if holding == 0:
		_hold_hose(machine)
		return
	if not Input.is_action_pressed("special") or scene_mode:
		holding = 0
		machine.put16(PLAYER + 0x10E, 0)
		machine.put16(0x8009BEC0 + 0x28, 0)
		machine.put16(PLAYER + 0x13C, machine.u16(PLAYER + 0x13C) & ~0x40)
		return
	machine.put16(PLAYER + 0x130, HOLD_MASK)
	machine.put16(PLAYER + 0x10E, HOLD_MASK)
	machine.put16(0x8009BEC0 + 0x28, HOLD_MASK)
	machine.put16(PLAYER + 0x13C, machine.u16(PLAYER + 0x13C) | 0x40)
	if holding == 8:
		_vacuum()

## The Blade Arm's sequence handler (GAME 0x800CEC94) is a combo state machine on player +0x13E: it reads the animation frame (+0x9C), the finished flag (+0x9F, -1) and the pad press (+0x110 against the fire mask +0x130), spends tank (+0x19A by +0x198), starts the next swing by setting the player control (+0xA0 through 0x8003F2A8) and keeps +0xC8 non-zero while the blade swings. It runs here once per original tick on the state the shot controller reports; the launcher is spawned when it raises +0x13C bit 0x10, and its blade points (+0x4A8, +0x4B0) come from the port's arm bones.
func _combo() -> void:
	if not combo.get("active", false):
		return
	var machine: Machine = session.machine
	if not combo.get("started", false):
		if not session.equip_weapon(BLADE):
			combo["active"] = false
			return
		combo["started"] = true
		for stat in 5:
			machine.put8(PLAYER + 0x1F4 + 8 * BLADE + stat, gameplay.player.special_level(BLADE, stat))
		machine.put8(PLAYER + 0x18C, BLADE)
		machine.put8(PLAYER + 0x13E, 0)
		machine.put8(PLAYER + 0xA0, int(combo["control"]))
		for offset in [0x38, 0x3A, 0x3C, 0x50]:
			machine.put16(PLAYER + offset, 0)
		machine.put16(PLAYER + 0x130, PAD_MASK)
	var ticks: int = int(gameplay.player.shots[BLADE].data["combo"]["controls"][str(int(combo["control"]))])
	var finished: bool = int(combo["frame"]) >= ticks
	machine.put8(PLAYER + 0x9C, mini(int(combo["frame"]), 127))
	machine.put8(PLAYER + 0x9F, 0xFF if finished else 0)
	machine.put16(PLAYER + 0x110, PAD_MASK if combo["pressed"] else 0)
	combo["pressed"] = false
	machine.put16(PLAYER + 0x198, int(combo["cost"]))
	machine.put16(PLAYER + 0x19A, int(combo["tank"]))
	_blade_points()
	var phase: int = machine.u8(PLAYER + 0x13E)
	session.hle.bridge.drive_blade = true
	machine.call_function(0x800CEC94, PLAYER)
	session.hle.bridge.drive_blade = false
	combo["frame"] = int(combo["frame"]) + 1
	if machine.u8(PLAYER + 0xA0) != int(combo["control"]):
		combo["control"] = machine.u8(PLAYER + 0xA0)
		combo["frame"] = 0
	combo["tank"] = machine.s16(PLAYER + 0x19A)
	_combo_flight()
	combo["velocity"] = Vector3(machine.s16(PLAYER + 0x38), machine.s16(PLAYER + 0x3A), machine.s16(PLAYER + 0x3C))
	if machine.u16(PLAYER + 0x13C) & 0x10 != 0:
		_spawn_launcher(BLADE, combo["muzzle"], combo["heading"])
	if phase == 9 and finished:
		combo["done"] = true
		combo["active"] = false
		combo["velocity"] = Vector3.ZERO
		machine.put8(PLAYER + 0xC8, 0)
		machine.put16(PLAYER + 0x13C, machine.u16(PLAYER + 0x13C) & ~0x3F38)


## The jump slash (control 98) leaves the ground with +0x50 set and the vertical speed +0x3A (negative is up) that the handler changes by 0x30 a tick; the original lands the player when the integrated height returns to zero and clears +0x50. The port's player does not leave the ground, so the same integral decides the landing.
func _combo_flight() -> void:
	var machine: Machine = session.machine
	if machine.u8(PLAYER + 0x50) == 0:
		combo["height"] = 0
		return
	combo["height"] = int(combo.get("height", 0)) + machine.s16(PLAYER + 0x3A)
	if int(combo["height"]) >= 0 and machine.s16(PLAYER + 0x3A) > 0:
		machine.put8(PLAYER + 0x50, 0)
		machine.put16(PLAYER + 0x3A, 0)
		combo["height"] = 0


func _blade_points() -> void:
	var machine: Machine = session.machine
	var skeleton := gameplay.player.upper_modifier.get_parent() as Skeleton3D
	for index in 2:
		var bone := skeleton.get_bone_global_pose(skeleton.find_bone("Bone_03" if index == 0 else "Bone_04")).origin
		var local := level.to_local(skeleton.global_transform * bone)
		var raw := Vector3(-local.x, -local.y, local.z) * RAW_PER_METER
		machine.put16(PLAYER + 0x4A8 + 8 * index, roundi(raw.x))
		machine.put16(PLAYER + 0x4AA + 8 * index, roundi(raw.y))
		machine.put16(PLAYER + 0x4AC + 8 * index, roundi(raw.z))


## The Vacuum Arm sets player +0xCA bit 2 while held; each pickup actor then runs GAME 0x800D15B8: within the range of the weapon's range stat (GAME 0x800CF440, raw units) it moves toward the player by (pull stat + 1) * 128 raw units a tick, or jumps onto the player at pull level 3. The port's pickups are port-owned, so the same rule moves them here.
func _vacuum() -> void:
	var player: CharacterBody3D = gameplay.player
	var pickups: Node = gameplay.get("pickups")
	if not is_instance_valid(pickups):
		return
	var raw_reach: int = session.machine.call_function(0x800CF440, PLAYER, 8) & 0xFFFF
	var reach := float(raw_reach - 0x10000 if raw_reach >= 0x8000 else raw_reach) / RAW_PER_METER
	var pull: int = player.special_level(8, 4)
	for pickup: Node3D in pickups.get_children():
		var offset := player.global_position - pickup.global_position
		if pickup.get("taken") or offset.length() > reach:
			continue
		pickup.global_position += offset if pull >= 3 else offset.normalized() * minf(float(pull + 1) * 128.0 / RAW_PER_METER, offset.length())

func _bridge_segments() -> void:
	var segments: Array = session.hle.bridge.segments.duplicate()
	session.hle.bridge.segments.clear()
	if segments.is_empty():
		return
	var space := level.get_world_3d().direct_space_state
	var machine: Machine = session.machine
	for segment: Dictionary in segments:
		var word: int = int(segment["word"]) & 0xFFFFFFFF
		if word & PLAYER_SHOT == 0 and word & 0xA0000 != 0x80000:
			continue
		var start := level.to_global(Vector3(-segment["start"].x, -segment["start"].y, segment["start"].z) / 256.0)
		var finish := level.to_global(Vector3(-segment["end"].x, -segment["end"].y, segment["end"].z) / 256.0)
		var excluded := hit_points.rids()
		for view in views.values():
			if is_instance_valid(view):
				excluded.append(view.get_rid())
		var targets: Array = []
		if start.distance_to(finish) < POINT_LENGTH:
			var sphere := PhysicsShapeQueryParameters3D.new()
			sphere.shape = SphereShape3D.new()
			sphere.shape.radius = POINT_RADIUS
			sphere.transform = Transform3D(Basis.IDENTITY, start)
			sphere.collision_mask = 8
			sphere.exclude = excluded
			for found: Dictionary in space.intersect_shape(sphere, 8):
				targets.append(found["collider"])
		else:
			var query := PhysicsRayQueryParameters3D.create(start, finish, 8)
			query.exclude = excluded
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				targets.append(hit["collider"])
		targets = targets.filter(func(body: Object) -> bool: return body.has_method("receive_hit"))
		if targets.is_empty():
			continue
		for body: Object in targets:
			body.receive_hit(word & 0xFFF, word & 0xFFFFF000, (finish - start).normalized())
		machine.put32(int(segment["owner"]) & 0xFFFFFFFF, HIT_FEEDBACK)

func _sync_hit_points() -> void:
	var bridge = session.hle.bridge; var handled := {}
	for view in views.values():
		if is_instance_valid(view) and view.hittable:
			handled[view.hit_target()] = true
			handled[view.address] = true
	hit_points.sync(level, bridge.points if bridge.points_frame == bridge.frame else [], handled)

func _port_camera() -> void:
	var camera := _view_camera()
	if scene_mode or camera == null:
		session.hle.bridge.camera_override = []
		return
	var eye := level.to_local(camera.global_position)
	var forward := (level.global_basis.inverse() * -camera.global_basis.z).normalized()
	var direction := Vector3(-forward.x, -forward.y, forward.z)
	var focus := Vector3(-eye.x, -eye.y, eye.z) * 256.0 + direction * float(CAMERA_DISTANCE)
	var pitch := roundi(asin(clampf(direction.y, -1.0, 1.0)) * 4096.0 / TAU) & 4095
	var yaw := roundi(atan2(direction.x, direction.z) * 4096.0 / TAU) & 4095
	session.hle.bridge.camera_override = [Vector3i(roundi(focus.x), roundi(focus.y), roundi(focus.z)), CAMERA_DISTANCE, yaw, pitch, 0]

## Examine objects (terminals, switches, NPCs: GAME 0x800D0154) run when the player's selection word (+0x1D0) holds their address with bit 24 set. The interact press runs the original's own selection (GAME 0x800CC2F0, mode 0) for one tick: it scans the actor, object and effect pools for bodies flagged +0x60 bit 0 and keeps the nearest one inside its shape record (+0x5C: reach 0xC0 plus the record's radius, height window, a 45 degree cone around the player's heading) and writes the word.
func _examine() -> void:
	var machine: Machine = session.machine
	machine.put32(PLAYER + 0x1D0, 0)
	if lift_phase != 0:
		_lift_fields(machine)
		return
	var pressed := interact_pending
	var lifting := lift_pressed
	interact_pending = false
	lift_pressed = false
	if scene_mode or bool(gameplay.dialogue_box.get("active")):
		return
	if lifting:
		_lift_roll(machine)
	elif pressed:
		machine.call_function(0x800CC2F0, PLAYER, 0)

func _roll(machine: Machine) -> int:
	for slot in Session.POOL_SLOTS if stage == "ST0D" else 0:
		var actor: int = Session.POOL_BASE + slot * Session.POOL_STRIDE
		if machine.u8(actor) & 2 != 0 and machine.u8(actor + 2) == ROLL_TYPE and machine.u8(actor + 4) == ROLL_CLASS:
			return actor
	return 0

func _port_roll() -> Node3D:
	for node: Node3D in level.find_children("*", "Node3D", true, false):
		if str(node.get_meta("native_role", "")) == "roll_companion":
			return node
	return null

## The lift press on Roll: the original's selection in lift mode (GAME 0x800CC1E0 -> 0x800CC2F0 mode 1, bit 25 of the selection word) with her object standing where the port's follower stands. Her frame takes it at ST0DT 0x800EC0B0.
func _lift_roll(machine: Machine) -> void:
	var actor := _roll(machine)
	var node := _port_roll() if actor != 0 else null
	if node == null:
		return
	var local := level.to_local(node.global_position)
	machine.put32(actor + 0x10, roundi(-local.x * 256.0 * 65536.0))
	machine.put32(actor + 0x14, roundi(-local.y * 256.0 * 65536.0))
	machine.put32(actor + 0x18, roundi(local.z * 256.0 * 65536.0))
	machine.put8(actor, machine.u8(actor) | 1)
	machine.put8(PLAYER + 0x50, 0)
	machine.call_function(0x800CC2F0, PLAYER, 1)

## Her state 2 (+8), entered only from that grab test, is the slap: the original object is drawn for it and the port's follower hidden. Returns the object while it lasts.
func _sync_slap(machine: Machine) -> int:
	var actor := _roll(machine)
	if actor == 0 or machine.u8(actor + 8) != 2:
		if is_instance_valid(slapping_roll):
			slapping_roll.process_mode = Node.PROCESS_MODE_INHERIT
			slapping_roll.visible = true
		slapping_roll = null
		return 0
	slapped = true
	if slapping_roll == null:
		slapping_roll = _port_roll()
		if slapping_roll != null:  # her follow script would show her again every frame
			slapping_roll.process_mode = Node.PROCESS_MODE_DISABLED
			slapping_roll.visible = false
	return actor

## The original block code reads the player's lift fields: GAME 0x800CFABC takes the pickup from a selection word with bit 25 (and starts the player's lift mode 0x10), 0x800CFB24 holds the block at the hands by the lift frame (+0x9C, 0 to 12), 0x800CF998 reports a throw when the selection word is zero again and a drop when the mode is 0x0E or 0x0F.
func lift_begin(view: Node3D) -> bool:
	if lift_phase != 0:
		return false
	lift_view = view
	lift_phase = 1
	lift_frames = 0
	return true

func lift_release(view: Node3D) -> void:
	if view == lift_view and lift_phase in [1, 2]:
		lift_phase = 3

## The original places a carried block from the hand joints of its own player model (GAME 0x800CFB24, struct +0x4B0), which the port's animated player replaces: the block's position words follow the port player's hands, so the view and the throw both start there.
func _hold_block(machine: Machine) -> void:
	if lift_phase != 2 or not is_instance_valid(lift_view):
		return
	var hands: Vector3 = level.to_local(gameplay.player.carry_point()) - Vector3(0, CARRY_DROP, 0)
	var address := int(lift_view.get("address"))
	machine.put32(address + 0x10, (roundi(-hands.x * 256.0) << 16) & 0xFFFFFFFF)
	machine.put32(address + 0x14, (roundi(-hands.y * 256.0) << 16) & 0xFFFFFFFF)
	machine.put32(address + 0x18, (roundi(hands.z * 256.0) << 16) & 0xFFFFFFFF)

func _lift_fields(machine: Machine) -> void:
	if not is_instance_valid(lift_view) or lift_phase != 4 and lift_phase != 3 and machine.u8(int(lift_view.get("address")) + 8) not in [1, 2]:
		lift_phase = 0
		lift_view = null
		return
	var selection: int = (int(lift_view.get("address")) & 0xFFFFFF) | 0x2000000
	machine.put8(PLAYER + 0x50, 0)
	match lift_phase:
		1:
			machine.put32(PLAYER + 0x1D0, selection)
			lift_phase = 2
		2:
			lift_frames = mini(lift_frames + 1, 12)
			machine.put8(PLAYER + 9, 0x10)
			machine.put8(PLAYER + 0x9C, lift_frames)
			machine.put32(PLAYER + 0x1D0, selection)
		3:
			machine.put8(PLAYER + 9, 0x10)
			machine.put8(PLAYER + 0x9C, lift_frames)
			lift_phase = 0
			lift_view = null
		4:
			machine.put8(PLAYER + 9, 0x0E)
			lift_phase = 0
			lift_view = null

func _sync_player_in() -> void:
	var machine: Machine = session.machine
	pickup_life = gameplay.player.health
	pickup_zenny = gameplay.player.zenny
	machine.put16(PLAYER + LIFE, pickup_life)
	machine.put16(PLAYER + LIFE + 2, gameplay.player.max_health)
	machine.put32(ZENNY, pickup_zenny)
	machine.put8(PLAYER + ARMOR_LEVEL, ARMOR_LEVELS[clampi(gameplay.player.worn("armor"), 0, 7)])
	var local := level.to_local(gameplay.player.global_position)
	machine.put32(PLAYER + 0x10, roundi(-local.x * 256.0 * 65536.0))
	machine.put32(PLAYER + 0x14, roundi(-local.y * 256.0 * 65536.0))
	machine.put32(PLAYER + 0x18, roundi(local.z * 256.0 * 65536.0))
	machine.put16(PLAYER + 0x2A, roundi(-gameplay.player.player_model.rotation.y * 4096.0 / TAU) & 4095)

func _sync_player_pose() -> void:
	var control: int = session.machine.u8(PLAYER + 0xA0)
	if control == player_control:
		return
	player_control = control
	var clip := "clip_%03d" % control
	if gameplay.player.native_clips.has(clip):
		gameplay.player.call("_play_ledge_clip", clip)

func _sync_player_out() -> void:
	var machine: Machine = session.machine
	var point := Vector3(-machine.s16(PLAYER + 0x12), -machine.s16(PLAYER + 0x16), machine.s16(PLAYER + 0x1A)) / 256.0
	gameplay.player.global_position = level.to_global(point)
	gameplay.player.player_model.rotation.y = -float(machine.s16(PLAYER + 0x2A) & 4095) * TAU / 4096.0

func _grab(actor: int, reach: int, mode: int) -> int:
	var machine: Machine = session.machine
	var view = views.get(actor)
	if view == null or not is_instance_valid(view) or gameplay.player.holder != null:
		return 0
	for offset in [0x12, 0x16, 0x1A]:
		if absi(machine.s16(actor + offset) - machine.s16(PLAYER + offset)) > reach:
			return 0
	grab_view = view
	hold_counting = false
	hold_escaped = false
	machine.put8(PLAYER + 9, 0x11)
	machine.put16(PLAYER + 0xA, 0 if mode != 0 else 3)
	return 1

## Runs on the frame's thread, so the player node is only touched in _sync_hold.
func _hold(counter: int) -> int:
	if hold_escaped:
		hold_escaped = false
		if counter != 0: session.machine.put16(counter, 0)
		return 1
	hold_counting = hold_counting or counter != 0 and session.machine.s16(counter) > 0
	return 0

## The enemy moves the player on from the seizing clip (substate, +0xA) and starts the struggle by handing its counter to GAME 0x800D008C.
func _sync_hold(machine: Machine) -> void:
	var player: Node3D = gameplay.player
	if player.holder == null: return
	if not hold_gripped and machine.u8(PLAYER + 0xA) != 0:
		hold_gripped = true
		player.hold_grip()
	if hold_counting and not player.hold_armed: player.hold_arm()

func _hold_ended(_holder: Node3D, escaped: bool) -> void:
	hold_released = true
	hold_escaped = escaped
	hold_counting = false
	hold_gripped = false

func _forward_hits() -> void:
	var machine: Machine = session.machine
	var life := machine.s16(PLAYER + LIFE)
	var zenny := machine.s32(ZENNY)
	if life > pickup_life and gameplay.player.health >= 0:
		gameplay.player.health = mini(gameplay.player.max_health, gameplay.player.health + life - pickup_life)
		gameplay.player.health_changed.emit(gameplay.player.health, gameplay.player.max_health)
	if zenny > pickup_zenny:
		gameplay.player.zenny = clampi(gameplay.player.zenny + zenny - pickup_zenny, 0, 9999999)
	pickup_life = life
	pickup_zenny = zenny
	if gameplay.player.holder == null:
		machine.put8(PLAYER + 9, 0)
	var first := machine.u32(PLAYER + HIT_FIRST)
	var second := machine.u32(PLAYER + HIT_SECOND)
	machine.put32(PLAYER + HIT_FIRST, 0)
	machine.put32(PLAYER + HIT_SECOND, 0)
	var damage := (first & 0xFFF) + (second & 0xFFF)
	if damage == 0 or gameplay.player.no_clip:
		return
	var source := level.to_global(Vector3(-machine.s16(PLAYER + HIT_SOURCE), -machine.s16(PLAYER + HIT_SOURCE + 2), machine.s16(PLAYER + HIT_SOURCE + 4)) / 256.0)
	gameplay.player.take_hit(damage, (first | second) & 0xFFFFF000, gameplay.player.global_position - source)

func _sync_flags_in() -> void:
	var wanted := int(gameplay.native_context.get("native_save_byte16", 0))
	if wanted != difficulty:
		difficulty = wanted
		session.set_difficulty(wanted)
	for key: String in COUNTERS:
		var value := int(gameplay.native_context.get(key, 0))
		if value != int(counter_shadow.get(key, 0)):
			session.machine.put16(COUNTERS[key], value)
			counter_shadow[key] = value
	if stage in RACE_STAGES:
		var rankings: Array = gameplay.native_context.get("native_rankings", [])
		if rankings.size() == 9 and rankings != rankings_shadow:
			_write_rankings(rankings)
			rankings_shadow = rankings.duplicate(true)
	var diary: Array = gameplay.native_context.get("native_diary", [])
	if diary != diary_shadow:
		diary_shadow = diary.duplicate()
		for slot in DIARY_SLOTS: session.machine.put8(DIARY + slot, int(diary[slot]) if slot < diary.size() else 0xFF)
	var flags: Dictionary = gameplay.native_context.get("event_flags", {})
	var seen := {}
	for key in flags:
		var id := int(key)
		if id < 0 or id >= FLAG_BYTES * 8:
			continue
		seen[id] = true
		var held: bool = flags_shadow[id >> 3] & (1 << (id & 7)) != 0
		if bool(flags[key]) != held:
			_set_runner_flag(id, bool(flags[key]))
	for id in FLAG_BYTES * 8:
		if flags_shadow[id >> 3] & (1 << (id & 7)) != 0 and not seen.has(id):
			_set_runner_flag(id, false)

func _set_runner_flag(id: int, value: bool) -> void:
	if value:
		session.set_flag(id)
		flags_shadow[id >> 3] |= 1 << (id & 7)
	else:
		session.clear_flag(id)
		flags_shadow[id >> 3] &= ~(1 << (id & 7))

func _read_rankings() -> Array:
	var machine: Machine = session.machine
	return range(9).map(func(place: int) -> Array:
		var entry := RANKINGS + place * 12
		return [machine.u16(entry), machine.u16(entry + 2), machine.u16(entry + 4), machine.u16(entry + 6), machine.s32(entry + 8)])


func _write_rankings(rankings: Array) -> void:
	for place in rankings.size():
		for letter in 4: session.machine.put16(RANKINGS + place * 12 + letter * 2, int(rankings[place][letter]))
		session.machine.put32(RANKINGS + place * 12 + 8, int(rankings[place][4]))


func _sync_flags_out() -> void:
	var level_now: int = session.machine.u8(Session.DIFFICULTY_BYTE)
	if level_now != difficulty:
		difficulty = level_now
		gameplay.native_context["native_save_byte16"] = level_now  # a passed license exam raises it (ST0B 0x800E79D0, ST1B 0x800E7684)
	for key: String in COUNTERS:
		var value: int = session.machine.u16(COUNTERS[key])
		if value != int(counter_shadow.get(key, 0)):
			counter_shadow[key] = value
			gameplay.native_context[key] = value
	if stage in RACE_STAGES:
		var rankings := _read_rankings()
		if rankings != rankings_shadow:
			rankings_shadow = rankings
			gameplay.native_context["native_rankings"] = rankings.duplicate(true)
	var now: PackedByteArray = session.read_flags()
	if now == flags_shadow:
		return
	var flags: Dictionary = gameplay.native_context.get("event_flags", {})
	for index in FLAG_BYTES:
		var changed := now[index] ^ flags_shadow[index]
		if changed == 0:
			continue
		for bit in 8:
			if changed & (1 << bit) != 0:
				var id := index * 8 + bit
				flags.erase(str(id))
				flags[id] = now[index] & (1 << bit) != 0
	gameplay.native_context["event_flags"] = flags
	flags_shadow = now
	var diary := []
	for slot in DIARY_SLOTS:
		var entry: int = session.machine.u8(DIARY + slot)
		if entry == 0xFF: break
		diary.append(entry)
	if diary != diary_shadow:
		diary_shadow = diary
		gameplay.native_context["native_diary"] = diary.duplicate()

## Placements with several runtime states (the Pokte houses: the rebuild handler and the Krabbe fight write the state byte): the port shows the state's model and collision, and mirrors it into the context key the door and floor predicates read.
func _sync_placements() -> void:
	var machine: Machine = session.machine
	var table := machine.u32(PLACEMENTS)
	if table == 0 or not is_instance_valid(level):
		return
	for entry: Dictionary in gameplay.areas[_area_slot()].get("placement_variants", []):
		if not entry.has("state_key"):
			# A one-way change without a saved state (ST1E area 1: the explosion breaks the door, 0x800EABE4).
			if str(entry.get("runtime", "")) == "fire mission explosion" and machine.u8(table + 4 + int(entry["placement"]) * 8 + 3) & 3 == int(entry["variant"]):
				RoomVariants.apply_runtime(level, str(entry["base_node"]))
			continue
		var key := str(entry["state_key"])
		var state := machine.u8(table + 4 + int(entry["placement"]) * 8 + 3) & 3
		if int(placement_states.get(key, -1)) == state:
			continue
		placement_states[key] = state
		gameplay.native_context[key] = state
		if RoomVariants.set_state(level, str(entry["base_node"]), state):
			NativeFloor.replace_placement(level, Props._read_manifest("res://assets/levels/%s/manifest.json" % stage)["native_floor_collision"], area, int(entry["placement"]), gameplay.native_context)
	# SLES 0x80038EF4 sets bit 4 of a placement: its shut door makes way for the leaves the original code swings.
	for rule: Dictionary in gameplay.areas[_area_slot()].get("placement_streams", []):
		var place := int(rule["placement"]); var key := "%d:%d" % [area, place]
		var open := machine.u8(table + 4 + place * 8 + 3) & 4 != 0
		if stream_states.get(key, false) != open:
			for mesh: Node in level.find_children("placement_%03d_*" % place, "MeshInstance3D", true, false):
				NativeMaterial.set_stream_open(mesh.get_parent(), str(mesh.name), open)
		stream_states[key] = open

func _area_slot() -> int:
	for slot in gameplay.areas.size():
		if int(gameplay.areas[slot]["index"]) == area:
			return slot
	return 0

func _sync_actors() -> void:
	if requested_area >= 0:
		return  # the streamed room is already the new one while the objects are still the old area's: drawn now they would stand displaced through its walls
	var machine: Machine = session.machine
	var live := {}
	# The port only owns its classes outside scenes: a scene's actors (Bluecher, Barrel, Roll) are the original's own spawns and the port has no copy of them yet.
	var in_scene := scene_mode or machine.u8(SCENE_ACTIVE) != 0
	var bodies := session.solid_bodies()
	var slapping := _sync_slap(machine)
	for actor: int in session.actor_slots() + session.effect_slots():
		var passive := actor >= Session.EFFECT_BASE
		if not in_scene and actor != slapping and port_classes.has(float(machine.u8(actor + 4))):
			if not passive:
				machine.put8(actor, machine.u8(actor) & 0xFE)
			continue
		var index := _model_index(actor)
		if index < 0 or not in_scene and DOORS.has(machine.u32(bank_address(index >= SUB_KEY) + 4 + (index & SUB_KEY - 1) * 16) & 0xFFFF):  # the port swings its own doors; a scene swings the original ones
			continue
		live[actor] = true
		var view = views.get(actor)
		if view == null or not is_instance_valid(view) or view.model_index != index:
			if view != null and is_instance_valid(view):
				view.queue_free()
			view = _create_view(actor, index, passive)
			if view == null:
				continue
			views[actor] = view
		var body: Array = bodies.get(actor, [-1, -1])
		view.body_kind = int(body[0])
		view.body_param = int(body[1])
		view.sync()
	var gauged := gauge_actors(machine)
	for actor in views.keys():
		if actor in gauged and is_instance_valid(views[actor]):
			# The original skips drawing a living object for some frames (ST17 carrier, two frames after its gauge); its gauge stays bound.
			views[actor].visible = live.has(actor)
			if machine.u8(actor) & 1 == 1: continue
		if not live.has(actor):
			if is_instance_valid(views[actor]):
				views[actor].queue_free()
			views.erase(actor)

## The model table starts after a leading player-clip block (first word with bit 31 set, its size in the low bits) when the stage's archive has one (ST1C); the sub-stage bank (manifest "bank1") is preloaded at its address and has none.
func bank_address(sub := false) -> int:
	if sub:
		return int(manifest["bank1"]["address"])
	var address := int(session.manifest["stages"][stage]["models"]["address"])
	var head: int = session.machine.u32(address)
	while head & 0xC0000000 != 0:
		address += head & 0x3FFFFFFF
		head = session.machine.u32(address)
	return address

## The model an object's mesh pointer belongs to: its index in the stage's table, plus SUB_KEY when the pointer lies in the sub-stage bank (original code addresses that bank directly, whichever bank the model pointer scratch word names), -1 when it is no model.
func _model_index(actor: int) -> int:
	if not session.manifest["stages"][stage].has("models"):
		return -1  # the credits stage has no model archive
	var machine: Machine = session.machine
	var mesh: int = machine.u32(actor + View.MESH)
	var header: int = machine.u32(actor + View.HEADER) if actor >= Session.EFFECT_BASE else 0  # the model header an effect object draws (GAME 0x80025540 reads LODs from +0xA0..+0xA8 of it)
	for sub in ([false, true] if header != 0 else []):
		if sub and not manifest.has("bank1"):
			break
		var bank := bank_address(sub)
		if header < bank or sub and header >= bank + int(manifest["bank1"]["size"]):
			continue
		for index in machine.u32(bank):
			if machine.u32(bank + 4 + index * 16 + 4) + bank == header:
				return index + (SUB_KEY if sub else 0)
	for sub in [false, true]:
		if sub and not manifest.has("bank1"):
			break
		var bank := bank_address(sub)
		if mesh < bank or sub and mesh >= bank + int(manifest["bank1"]["size"]):
			continue
		var count: int = machine.u32(bank)
		for index in count:
			var entry: int = machine.u32(bank + 4 + index * 16 + 4) + bank
			if entry == mesh or actor >= Session.EFFECT_BASE and entry == mesh + EFFECT_MESH_SKEW:
				return index + (SUB_KEY if sub else 0)
	return -1

func _create_view(actor: int, key: int, passive: bool) -> Node3D:
	var machine: Machine = session.machine
	var sub := key >= SUB_KEY
	var index := key & SUB_KEY - 1
	var path := "%s../levels/%s/models/%s/model_%03d.glb" % [DIRECTORY, stage, str(manifest["bank1"]["models_directory"]) if sub else str(manifest["models_directory"]), index]
	var view := View.new()
	var mesh: int = machine.u32(bank_address(sub) + 4 + index * 16 + 4) + bank_address(sub)  # the header of the model the object points at (an effect object's pointer is EFFECT_MESH_SKEW short of it)
	var scale := Vector3(machine.s16(mesh + 0x30), machine.s16(mesh + 0x32), machine.s16(mesh + 0x34))
	view.name = "RunnerActor_%08X" % actor
	level.add_child(view)
	if not view.configure(machine, actor, path.simplify_path(), (bank_animations if sub else animations).get(index, []), scale, gameplay.depth_cue_parameters, surfaces.get(key, [])):
		view.queue_free()
		return null
	view.model_index = key
	view.passive = passive
	view.bodies = session.hle.bridge.bodies
	if lift_classes.has(float(machine.u8(actor + 4))):
		view.make_lift(self)
	return view

func gauge_actors(machine: Machine) -> Array:
	return range(3).filter(func(slot: int) -> bool: return machine.u8(GAUGES + slot * 0x1C) != 0).map(func(slot: int) -> int: return machine.u32(GAUGES + slot * 0x1C + 0x18))

## The gauge of the object the player has to protect (GAME 0x800BBF98 registers it as kind 4 in one of the three gauge slots): the actor's class, health and full health.
func _sync_defended(machine: Machine) -> void:
	defended = []
	for slot in 3:
		var gauge := GAUGES + slot * 0x1C
		if machine.u8(gauge) == 0 or machine.u8(gauge + 1) != GAUGE_DEFENDED: continue
		var actor := machine.u32(gauge + 0x18)
		defended = [machine.u8(actor + 4), machine.s16(actor + 0x70), machine.s16(actor + 0x72)]
		return

## What the achievements read from the original's memory: the gold statue's health and full health (ST3C) and the circuit's first place time (ST59, ST5A, ST5B).
func _sync_awards(machine: Machine) -> void:
	var record := machine.u32(STATUE_RECORD) if stage == "ST3C" else 0; var actor := record - 0xBC
	statue = [machine.s16(actor + 0x70), machine.s16(actor + 0x72)] if record != 0 and machine.u8(actor + 4) == 0x50 and machine.u8(actor + 5) == 0 else []
	first_place = machine.u32(FIRST_PLACE + (machine.u8(Session.STAGE_BYTE) - 0x59) * 0x24) if stage in ["ST59", "ST5A", "ST5B"] else 0

func _drain_bridge() -> void:
	var bridge = session.hle.bridge
	var events: Array = bridge.log.duplicate()
	bridge.log.clear()
	for event: Array in events:
		match event[0]:
			"message": _message(int(event[1]), int(event[2]), int(event[3]))
			"message_close": _close_window(int(event[1]))
			"transition": gameplay.transition_overlay.request(int(event[1]))
			"sound": _sound(event)
			"music": gameplay.audio.play_sound(int(event[1]))
			"music_fade": gameplay.audio.fade_sequences(int(event[1]), int(event[2]), int(event[3]))
			"camera": camera_state = event
			"xa": _play_xa(int(event[1]))
			"xa_fade": _fade_xa(int(event[1]))
			"boss": _bind_boss(int(event[1]) & 0xFFFFFFFF, int(event[3]), int(event[4]) & 0xFFFFFF)
			"bank": _bank_loaded(event[1])
			"stream": _play_xa(int(event[1]))

func _sound(event: Array) -> void:
	if event[5]:
		gameplay.audio.play_at(int(event[1]), level.to_global(Vector3(-event[2], -event[3], event[4]) / 256.0))
	else:
		gameplay.audio.play_sound(int(event[1]))

func _play_xa(id: int) -> void:
	voice_id = id
	voice_start = session.frame_count
	if is_instance_valid(gameplay.voice):
		gameplay.voice.volume_db = 0.0
	gameplay.play_voice(stage, id)

func _fade_xa(speed: int) -> void:
	var voice: AudioStreamPlayer = gameplay.voice
	if is_instance_valid(voice) and voice.playing and speed > 0:
		var tween := create_tween()
		tween.tween_property(voice, "volume_db", -60.0, 127.0 / float(speed) / NATIVE_HZ)
		tween.tween_callback(voice.stop)

func _close_window(window: int) -> void:
	if is_instance_valid(race_clock) and window in [race_clock_window, -1]: race_clock.queue_free()
	closing.append(window)

## The snow and the tiled mist are drawn by the port's weather (its manifest names their handlers) and the barrier shimmer by runner_barriers.gd.
func _leave_out_port_effects() -> void:
	var handlers := {barriers.DRAW.get(stage, 0): true}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WEATHER))
	var weather: Dictionary = parsed if parsed is Dictionary else {}
	var bound: Dictionary = weather.get("stages", {}).get(stage, {})
	for records: Array in bound.get("areas", {}).values():
		for record: Dictionary in records:
			handlers[str(record["profile"]["update"]).hex_to_int()] = true
	for records: Array in bound.get("fields", {}).values():
		for record: Dictionary in records:
			handlers[str(weather["profiles"][record["profile_id"]]["source"]["renderer"]).hex_to_int()] = true
	for address: int in handlers:
		session.leave_out(address)

## Gives a conversation of the original code the port's talk camera, which the camera command (FB 15) and the player's visibility command (FB 2C) of its messages drive.
func _sync_talk_camera(machine: Machine) -> void:
	var state := machine.u32(TALK_CAMERA + 4)
	if is_instance_valid(talk_camera):
		if state != TALK_HELD and not talk_camera.returning: _return_talk_camera(state == 0 or state == 0x202)
		return
	var target := machine.u32(TALK_CAMERA + 0xE0)
	if state != TALK_HELD or target == 0 or scene_mode or is_instance_valid(gameplay.data_talk_camera): return
	var point := Node3D.new()
	level.add_child(point)
	point.position = Vector3(-machine.s16(target + 2), -machine.s16(target + 6), machine.s16(target + 10)) / 256.0
	talk_camera = preload("res://scripts/world/actors/native_talk_camera.gd").new()
	gameplay.add_child(talk_camera)
	talk_camera.configure(gameplay.player, point)
	talk_camera.tree_exiting.connect(point.queue_free)
	gameplay.data_talk_camera = talk_camera

func _return_talk_camera(cancelled: bool) -> void:
	var used := talk_camera
	used.begin_return(cancelled)
	await used.wait_until_ready()
	if not is_instance_valid(used): return
	used.finish()
	if is_instance_valid(gameplay) and gameplay.data_talk_camera == used: gameplay.data_talk_camera = null
	if talk_camera == used: talk_camera = null

func _message(window: int, bank: int, index: int) -> void:
	var record := WINDOWS + window * 128
	if stage in RACE_STAGES and _show_race_clock(window, index, record): return
	gameplay.native_context["native_message_time"] = session.machine.s32(record + 0x64)
	gameplay.native_context["native_message_number"] = session.machine.s32(record + 0x68)
	while bool(gameplay.dialogue_box.get("active")):
		await get_tree().physics_frame
	if gameplay.event_script.can_play_bound_message(stage, "0x%08X" % (bank & 0xFFFFFFFF), index):
		await gameplay.event_script.play_bound_message(stage, "0x%08X" % (bank & 0xFFFFFFFF), index, "runner", null, window)
		if gameplay.event_script.service_menu >= 0: await _data_menu("0x%08X" % (bank & 0xFFFFFFFF), gameplay.event_script.service_menu)
	else:
		push_error("Runner: message %d of bank 0x%08X has no page" % [index, bank & 0xFFFFFFFF])
	var name: Array = gameplay.dialogue_box.entered_name
	if not name.is_empty():
		for letter in 3: session.machine.put16(RANKINGS + int(name[0]) * 12 + letter * 2, int(name[letter + 1]))
		session.machine.put16(RANKINGS + int(name[0]) * 12 + 6, 0xFF)
		gameplay.dialogue_box.entered_name = []
	closing.append(window)

## The greeting of an original Data (class 1 of the NPC pool) hands over to the save-point menu, which the port runs; Data waits for its window, the player stands still.
func _data_menu(bank: String, menu: int) -> void:
	var data: Node3D
	for actor: int in session.actor_slots():
		if session.machine.u8(actor + 4) == 1 and is_instance_valid(views.get(actor)): data = views[actor]
	var moving: bool = gameplay.player.is_physics_processing(); gameplay.player.set_physics_process(false)
	await gameplay._run_data_menu(data, stage, bank, "runner", menu + 3)
	if is_instance_valid(gameplay): gameplay.player.set_physics_process(moving)

## Message 20 of a circuit is not a text to read but the running clock: its window stays up beside the race until the stage closes it.
func _show_race_clock(window: int, index: int, record: int) -> bool:
	gameplay.event_script.prepare_stage(stage)
	var commands: Array = gameplay.event_script.entries[stage].get(index, {}).get("native_commands", [])
	if commands.is_empty() or str(commands[-1]["opcode"]) != "0x2B" or str(commands[-2]["opcode"]) != "0x23": return false
	if is_instance_valid(race_clock): race_clock.queue_free()
	race_clock = preload("res://scripts/ui/hud/race_clock.gd").new()
	gameplay.get_node("HUD").add_child(race_clock)
	race_clock.configure(gameplay.dialogue_box, commands.filter(func(command: Dictionary) -> bool: return str(command["opcode"]) == "0x06")[0]["arguments"], func() -> String: return gameplay.event_script.race_time(session.machine.s32(record + 0x64), true))
	race_clock_window = window
	return true

func _bind_boss(actor: int, shift: int, color: int) -> void:
	var view = views.get(actor)
	if view != null and is_instance_valid(view):
		boss_view = view
		gameplay.game_hud.bind_boss(view, shift, Color8(color & 255, (color >> 8) & 255, (color >> 16) & 255))

func _begin_scene() -> void:
	scene_mode = true
	keyframes.clear()
	Playback.begin(self)
	gameplay.loading = true
	gameplay.area_picker.disabled = true
	gameplay.player.velocity = Vector3.ZERO
	gameplay.player.set_physics_process(false)
	gameplay.set_scene_presentation(true)
	preload("res://scripts/world/flutter/flutter_dock.gd").scene_began(gameplay, self, session.machine.u8(SCENE_ACTIVE + 1))
	_begin_scene_camera()
	if PlayerScene.available(stage):
		player_scene = PlayerScene.new()
		add_child(player_scene)
		if player_scene.open(gameplay, stage):
			player_scene.begin()
		else:
			player_scene.queue_free()
			player_scene = null

func _end_scene() -> void:
	scene_mode = false
	keyframes.clear()
	Playback.end(self)
	scene_grace = 3
	player_control = -1
	if player_scene != null:
		player_scene.end()
		player_scene.queue_free()
		player_scene = null
	if scene_camera != null:
		scene_camera.queue_free()
		scene_camera = null
	gameplay.player.camera.make_current()
	gameplay.set_scene_presentation(false)
	gameplay.player.set_physics_process(true)
	gameplay.area_picker.disabled = false
	gameplay.loading = false

func _apply_camera() -> void:
	if camera_state.is_empty() or scene_camera == null:
		return
	var focus: Vector3i = camera_state[1]
	var target := Vector3(focus)
	var yaw := float(camera_state[3]) * TAU / 4096.0
	var pitch := float(camera_state[4]) * TAU / 4096.0
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * float(camera_state[2])
	var rotation := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, -yaw)
	var rows: Array[Vector3] = [Vector3(rotation.x.x, rotation.y.x, rotation.z.x), Vector3(rotation.x.y, rotation.y.y, rotation.z.y), Vector3(rotation.x.z, rotation.y.z, rotation.z.z)]
	scene_camera.basis = Basis(Vector3(-rows[0].x, rows[1].x, rows[2].x), Vector3(-rows[0].y, rows[1].y, rows[2].y), Vector3(rows[0].z, -rows[1].z, -rows[2].z)).inverse()
	var eye := target - offset
	scene_camera.position = Vector3(-eye.x, -eye.y, eye.z) / 256.0
	if int(camera_state[5]) != 0:
		scene_camera.rotate_object_local(Vector3.BACK, -float(camera_state[5]) * TAU / 4096.0)

func _change_area(runner_area: int) -> void:
	busy = true
	keyframes.clear()
	var machine: Machine = session.machine
	var scene_after := scene_mode
	var raw := [machine.s16(PLAYER + 0x12), machine.s16(PLAYER + 0x16), machine.s16(PLAYER + 0x1A), machine.s16(PLAYER + 0x2A) & 4095]
	var was_loading: bool = gameplay.loading
	area = runner_area
	gameplay.audio.hold_music = true
	Props.original_area_change = true
	await gameplay.native_scene_area(runner_area, raw, raw[3])
	Props.original_area_change = false
	gameplay.audio.hold_music = false
	busy = false
	gameplay.loading = was_loading or scene_after
	if scene_after:
		_begin_scene_camera()
	else:
		gameplay.area_picker.disabled = false
		gameplay.player.set_physics_process(true)

func _begin_scene_camera() -> void:
	scene_camera = Camera3D.new()
	scene_camera.name = "RunnerSceneCamera"
	scene_camera.near = gameplay.player.camera.near
	scene_camera.far = gameplay.player.camera.far
	scene_camera.fov = rad_to_deg(2.0 * atan(120.0 / 384.0))
	level.add_child(scene_camera)
	scene_camera.make_current()

func _clear_save(machine: Machine) -> void:
	busy = true
	var menu_host: Node = gameplay.get_parent()
	while menu_host != null and not menu_host.has_method("open_clear_save_menu"):
		menu_host = menu_host.get_parent()
	_sync_flags_out()
	if menu_host != null:
		await menu_host.open_clear_save_menu()
	if is_inside_tree():
		machine.put32(CLEAR_SAVE_STEP, 1)
	busy = false

## The original's own exit to the title: its wipe is already running (bridge transition event), the port then leaves the session for the title screen.
func _return_to_title() -> void:
	busy = true
	finished = true
	while not gameplay.transition_overlay.is_idle():
		await get_tree().physics_frame
	gameplay.title_requested.emit()

func _reloads_itself(machine: Machine) -> bool:
	return stage in SELF_RELOAD and machine.u8(REQUEST + 4) == ("0x" + stage.substr(2)).hex_to_int()

func _stage_request() -> void:
	busy = true
	keyframes.clear()
	var machine: Machine = session.machine
	var raw := [machine.s16(REQUEST + 0x10), machine.s16(REQUEST + 0x12), machine.s16(REQUEST + 0x14), machine.s16(REQUEST + 0x16) & 4095]
	var route := {"destination_stage": "ST%02X" % machine.u8(REQUEST + 4), "destination_area": machine.u8(REQUEST + 5), "destination_transform_raw": raw, "destination_transform": {"position": [float(raw[0]) / 256.0, float(raw[1]) / 256.0, float(raw[2]) / 256.0], "yaw_raw": raw[3], "floor_height": int(raw[1]) == -1}, "native_transition_mode": 2, "native_entry_fade": machine.u8(REQUEST + 0x18), "native_exit_fade": machine.u8(REQUEST + 0x19)}
	machine.put8(REQUEST, 0)
	session.frame()
	_sync_flags_out()  # flags the exit state clears in this frame (ST3E scenes 0x65 to 0x67 clear 0x3D0 to 0x3D2)
	var story: int = machine.u8(STORY_BYTE)
	if story != last_story:
		last_story = story
		gameplay.native_context["native_save_byte15"] = story
	finished = true
	gameplay.loading = true
	await gameplay.transition_overlay.request(int(route["native_exit_fade"]))
	if scene_camera != null:
		scene_camera.queue_free()
	gameplay.stage_transition_requested.emit(route)

# Playback (scene_playback.gd): a keyframe of the whole machine and of the port's mirror of it every KEYFRAME_TICKS ticks while nothing asynchronous is in flight (no message, fade, voice load or area change), the last 30 s. Rewinding restores the newest keyframe at or before the rewound tick and rebuilds the views, the player and the camera from it; the original code then runs on from there. An area change, a sub-stage bank load or a stage request ends the history.
func playback_root() -> Node: return gameplay
func playback_hz() -> float: return NATIVE_HZ
func playback_ticks() -> int: return session.frame_count if session != null else 0
func playback_voices() -> Array: return [gameplay.voice]
func playback_rewindable() -> bool: return scene_mode and not ticking and _quiet()
func playback_back(count: int) -> int:
	if keyframes.is_empty(): return 0
	if rewind_tick < 0 or session.frame_count != rewind_shown: rewind_tick = session.frame_count
	var oldest := int(keyframes[0]["frame_count"])
	rewind_tick = maxi(rewind_tick - count, oldest)
	var index := keyframes.size() - 1
	while index > 0 and int(keyframes[index]["frame_count"]) > rewind_tick: index -= 1
	var frame: Dictionary = keyframes[index]
	if int(frame["frame_count"]) != session.frame_count:
		keyframes.resize(index + 1)
		_restore_keyframe(frame)
	rewind_shown = session.frame_count
	return count if rewind_tick > oldest else 0
## The voice of the restored tick starts where it would be by now.
func playback_resync() -> void:
	rewind_tick = -1
	if voice_id < 0:
		if is_instance_valid(gameplay.voice): gameplay.voice.stop()
		return
	var id := voice_id
	await gameplay.play_voice(stage, id)
	var voice: AudioStreamPlayer = gameplay.voice
	if id != voice_id or not is_instance_valid(voice) or voice.stream == null: return
	var position := float(session.frame_count - voice_start) / (NATIVE_HZ * Engine.time_scale)
	if position >= voice.stream.get_length(): voice.stop()
	else: voice.seek(position)
func _quiet() -> bool:
	var bridge = session.hle.bridge
	return not (busy or finished or opening) and bridge.windows.is_empty() and bridge.log.is_empty() and closing.is_empty() and not bool(gameplay.dialogue_box.get("active")) and gameplay.transition_overlay.is_idle() and not gameplay.voice_loading and requested_area < 0 and pending_area < 0 and arrival_hold == 0 and grab_view == null and start_ticks == 0 and pending_shots.is_empty()
func _keyframe() -> void:
	var context: Dictionary = gameplay.native_context; var values := {}
	for key: String in ["native_save_byte14", "native_save_byte15", "native_diary", "native_rankings"] + COUNTERS.keys(): values[key] = context.get(key, null)
	var overlay = gameplay.transition_overlay
	keyframes.append({"session": session.keyframe(), "frame_count": session.frame_count, "camera_state": camera_state.duplicate(), "flags_shadow": flags_shadow.duplicate(), "counter_shadow": counter_shadow.duplicate(), "placements": placement_states.duplicate(), "last_story": last_story, "last_committed": last_committed, "shake": shake, "pickup": [pickup_life, pickup_zenny], "context": values, "flags": (context.get("event_flags", {}) as Dictionary).duplicate(), "player": [gameplay.player.health, gameplay.player.zenny], "voice": [voice_id, voice_start], "area": area, "drawn": [built, built_world, strips, built_sky], "covered": overlay.is_covered(), "additive": overlay.effect != null and overlay.effect.get_shader_parameter("additive") == true})
	if keyframes.size() > KEYFRAMES: keyframes.pop_front()
func _restore_keyframe(frame: Dictionary) -> void:
	session.restore(frame["session"])
	camera_state = frame["camera_state"].duplicate(); flags_shadow = frame["flags_shadow"].duplicate(); counter_shadow = frame["counter_shadow"].duplicate(); placement_states = frame["placements"].duplicate()
	last_story = frame["last_story"]; last_committed = frame["last_committed"]; shake = frame["shake"]; pickup_life = frame["pickup"][0]; pickup_zenny = frame["pickup"][1]; voice_id = frame["voice"][0]; voice_start = frame["voice"][1]; area = frame["area"]
	var context: Dictionary = gameplay.native_context
	for key: String in frame["context"]:
		if frame["context"][key] == null: context.erase(key)
		else: context[key] = frame["context"][key]
	context["event_flags"] = frame["flags"].duplicate()
	gameplay.player.health = frame["player"][0]; gameplay.player.zenny = frame["player"][1]
	built = frame["drawn"][0]; built_world = frame["drawn"][1]; strips = frame["drawn"][2]; built_sky = frame["drawn"][3]
	start_ticks = 0; interact_pending = false; elapsed = 0.0; last_wall = 0
	for view in views.values():
		if is_instance_valid(view): view.control = -1
	_sync_actors()
	barriers.sync(session.machine, level, area, context)
	_sync_player_out()
	player_control = -1
	_sync_player_pose()
	if player_scene != null:
		player_scene.control = -1
		player_scene.frames = [-1, -1]
		player_scene.sync(session.machine)
	else:
		gameplay.player.player_model.visible = session.machine.u8(PLAYER) & 2 != 0
	_apply_camera()
	var camera := _view_camera()
	if camera != null:
		effects.show_batches(built)
		effects.show_world(built_world, level.global_transform)
		backdrop.show_bands(strips, session.gte_projection(), camera.fov, get_viewport().get_visible_rect().size)
		sky.show_batches(built_sky)
	if bool(frame["covered"]): gameplay.transition_overlay.hold(bool(frame["additive"]))
	elif gameplay.transition_overlay.visible: gameplay.transition_overlay.clear()
