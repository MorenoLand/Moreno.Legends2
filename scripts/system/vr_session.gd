extends Node
## Headset session: starts and stops OpenXR or WebXR, draws the world to the headset and follows the game's own camera.
signal changed(active: bool)
signal placed
const Screen := preload("res://scripts/system/vr_screen.gd")
const UNITS_PER_METRE := 0.5
const NEAR_METRES := 0.1
const MAX_REFRESH := 120.0
const HOLD_DISTANCE := 1.0
const HOLD_ANGLE := 0.44
const MIRROR_WIDTH := 1920
const MIRROR_FOV := 75.0
const HEAD_MARK := 1 << 20
const READY_FLAG := "--vr-ready"
var active := false
var origin: XROrigin3D
var head: XRCamera3D
var left: XRController3D
var right: XRController3D
var viewport: SubViewport
var mirror: SubViewport
var mirror_camera: Camera3D
var world_scale := 1.0: set = _set_world_scale
var follow_mode := "chase"
var screen_only := false
var interface: XRInterface
var screen: Screen
var input: Node
var void_environment: Environment
var fade_mesh: MeshInstance3D
var fades: Dictionary = {}
var web_supported := false
var runtime_state := -1
var relaunching := false
var quitting := false
var lost := false
var focused := false
var held_pause := false
var center_pending := false
var followed: Camera3D
var held := Transform3D.IDENTITY
var held_valid := false
var saved_vsync: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED
var saved_ticks := 60
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; process_priority = 1001; set_process(false)
	interface = XRServer.find_interface("WebXR" if OS.has_feature("web") else "OpenXR")
	if interface == null: return
	if OS.has_feature("web"):
		interface.connect("session_supported", _web_support); interface.connect("session_started", _open); interface.connect("session_ended", _close); interface.connect("session_failed", _web_failed)
		interface.connect("reference_space_reset", recenter); interface.connect("display_refresh_rate_changed", _match_refresh); interface.connect("visibility_state_changed", _web_visibility)
		interface.call("is_session_supported", "immersive-vr"); return
	interface.connect("session_begun", _match_refresh); interface.connect("session_focussed", _set_focus.bind(true)); interface.connect("session_visible", _set_focus.bind(false)); interface.connect("session_stopping", _set_focus.bind(false))
	interface.connect("pose_recentered", recenter); interface.connect("session_loss_pending", _session_lost); interface.connect("instance_exiting", _session_lost)
	if OS.get_name() == "Android" and interface.is_initialized(): start.call_deferred()
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: quitting = true
func available() -> bool:
	if interface == null or DisplayServer.get_name() == "headless": return false
	if OS.has_feature("web"): return web_supported
	return interface.is_initialized() and not lost or _runtime_installed()
func start() -> bool:
	if active: return true
	if relaunching or not available(): return false
	if OS.has_feature("web"): return _start_web()
	if interface.is_initialized() and not lost: _open(); return true
	if not can_restart(): return false
	if lost or not OS.get_cmdline_user_args().has(READY_FLAG): _relaunch()
	else: changed.emit(false)
	return false
func needs_restart() -> bool: return not OS.has_feature("web") and interface != null and (lost or not interface.is_initialized())
## A run from the editor ends with its process, so it never replaces itself.
func can_restart() -> bool: return not EngineDebugger.is_active()
func stop() -> void:
	if not active: return
	_close()
	if OS.has_feature("web"): interface.uninitialize()
func recenter() -> void:
	center_pending = true; held_valid = false
func view_camera() -> Camera3D:
	return head if active else get_tree().root.get_camera_3d()
func set_follow(mode: String) -> void:
	follow_mode = mode; held_valid = false
func set_fade(source: Object, color: Color) -> void:
	if color.a > 0.0: fades[source.get_instance_id()] = color
	else: fades.erase(source.get_instance_id())
## OpenXR only loads at engine start and wakes the headset's runtime, so the desktop game loads it only after VR was asked for. The new process starts before this one closes, because an editor ends its run with the first.
func _relaunch() -> void:
	var user_args := OS.get_cmdline_user_args(); var args := PackedStringArray(["--xr-mode", "on"])
	if OS.has_feature("editor"): args.append_array(PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]))
	args.append("--"); args.append_array(user_args)
	for flag: String in ["--vr", READY_FLAG]:
		if not user_args.has(flag): args.append(flag)
	if OS.create_process(OS.get_executable_path(), args) < 0: changed.emit(false); return
	relaunching = true; get_tree().root.propagate_notification.call_deferred(NOTIFICATION_WM_CLOSE_REQUEST)
func _runtime_installed() -> bool:
	if runtime_state < 0: runtime_state = int(_find_runtime())
	return runtime_state == 1
func _find_runtime() -> bool:
	if OS.get_name() not in ["Windows", "Linux"]: return false
	if OS.has_environment("XR_RUNTIME_JSON"): return true
	if OS.get_name() == "Windows": return OS.execute("reg", ["query", "HKLM\\SOFTWARE\\Khronos\\OpenXR\\1", "/v", "ActiveRuntime"]) == 0
	var config := OS.get_environment("XDG_CONFIG_HOME") if OS.has_environment("XDG_CONFIG_HOME") else OS.get_environment("HOME").path_join(".config")
	for folder: String in [config, "/etc/xdg", "/etc", "/usr/share", "/usr/local/share"]:
		if FileAccess.file_exists(folder.path_join("openxr/1/active_runtime.json")): return true
	return false
func _start_web() -> bool:
	interface.set("session_mode", "immersive-vr"); interface.set("requested_reference_space_types", "local-floor, local"); interface.set("required_features", "local"); interface.set("optional_features", "local-floor, layers")
	return interface.initialize()
func _web_support(mode: String, supported: bool) -> void:
	if mode == "immersive-vr": web_supported = supported
func _web_failed(message: String) -> void:
	push_warning("VR session failed: " + message); changed.emit(false)
func _web_visibility() -> void:
	_set_focus(str(interface.get("visibility_state")) == "visible")
func _open() -> void:
	if active: return
	var root := get_tree().root; XRServer.primary_interface = interface
	viewport = SubViewport.new(); viewport.size = Vector2i(interface.get_render_target_size()).max(Vector2i(2, 2)); viewport.world_3d = root.find_world_3d(); viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS; viewport.gui_disable_input = true
	viewport.msaa_3d = Viewport.MSAA_4X; viewport.positional_shadow_atlas_size = root.positional_shadow_atlas_size; add_child(viewport)
	origin = XROrigin3D.new(); origin.world_scale = UNITS_PER_METRE * world_scale; viewport.add_child(origin); origin.current = true
	head = XRCamera3D.new(); origin.add_child(head); head.make_current()
	if not OS.has_feature("web"):
		mirror = SubViewport.new(); mirror.world_3d = viewport.world_3d; mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS; mirror.gui_disable_input = true; mirror.positional_shadow_atlas_size = root.positional_shadow_atlas_size; add_child(mirror)
		mirror_camera = Camera3D.new(); mirror_camera.fov = MIRROR_FOV; mirror.add_child(mirror_camera); mirror_camera.make_current()
	left = _controller(&"left_hand"); right = _controller(&"right_hand")
	screen = Screen.new(); origin.add_child(screen); screen.setup(root)
	void_environment = Environment.new(); void_environment.background_mode = Environment.BG_COLOR; void_environment.background_color = Color.BLACK
	_build_fade(); viewport.use_xr = true
	saved_ticks = Engine.physics_ticks_per_second; saved_vsync = DisplayServer.window_get_vsync_mode()
	if not OS.has_feature("web"): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.disable_3d = true; root.transparent_bg = true; root.size_changed.connect(_mirror, CONNECT_DEFERRED); _mirror()
	active = true; focused = false; followed = null; recenter(); _match_refresh(); _follow(); _update_picture()
	input = (load("res://scripts/system/vr_input.gd") as GDScript).new(); add_child(input); input.call("setup", self)
	set_process(true); changed.emit(true)
func _close() -> void:
	if not active: return
	active = false; set_process(false); _release_pause(); var root := get_tree().root
	root.size_changed.disconnect(_mirror); root.disable_3d = false; root.transparent_bg = false; viewport.use_xr = false
	if not OS.has_feature("web"):
		RenderingServer.viewport_attach_to_screen(mirror.get_viewport_rid(), Rect2(), DisplayServer.INVALID_WINDOW_ID); mirror.queue_free(); mirror = null; mirror_camera = null; RenderingServer.viewport_attach_to_screen(root.get_viewport_rid(), Rect2(Rect2i(Vector2i.ZERO, root.size))); DisplayServer.window_set_vsync_mode(saved_vsync)
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE); Engine.physics_ticks_per_second = saved_ticks
	input.queue_free(); viewport.queue_free(); input = null; viewport = null; origin = null; head = null; left = null; right = null; screen = null; fade_mesh = null; followed = null
	if not quitting: changed.emit(false)
func _session_lost() -> void:
	lost = true; quitting = quitting or OS.get_name() == "Android"; _close()
	if OS.get_name() == "Android": get_tree().quit()
func _controller(tracker: StringName) -> XRController3D:
	var node := XRController3D.new(); node.tracker = tracker; origin.add_child(node); return node
func _build_fade() -> void:
	var sphere := SphereMesh.new(); sphere.radius = 1.0; sphere.height = 2.0; sphere.radial_segments = 16; sphere.rings = 8
	var material := StandardMaterial3D.new(); material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; material.cull_mode = BaseMaterial3D.CULL_FRONT; material.no_depth_test = true; material.disable_fog = true; material.render_priority = 127
	fade_mesh = MeshInstance3D.new(); fade_mesh.mesh = sphere; fade_mesh.material_override = material; fade_mesh.layers = Screen.LAYER; fade_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; fade_mesh.visible = false; head.add_child(fade_mesh)
## The desktop window shows a picture of its own from the head, because the engine copies the headset's image there too bright; the root viewport only feeds the floating screen.
func _mirror() -> void:
	if viewport == null: return
	var root := get_tree().root; RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	if mirror == null: return
	mirror.size = Vector2i(Vector2(root.size) * minf(1.0, float(MIRROR_WIDTH) / maxi(root.size.x, 1))).max(Vector2i(2, 2))
	RenderingServer.viewport_attach_to_screen(root.get_viewport_rid(), Rect2(), DisplayServer.INVALID_WINDOW_ID); RenderingServer.viewport_attach_to_screen(mirror.get_viewport_rid(), Rect2(Rect2i(Vector2i.ZERO, root.size)))
func _match_refresh() -> void:
	if not active: return
	var rate := float(interface.call("get_display_refresh_rate")); var best := rate
	if not OS.has_feature("web"):
		for value: float in interface.call("get_available_display_refresh_rates"):
			if value <= MAX_REFRESH and value > best: best = value
		if best > rate: interface.call("set_display_refresh_rate", best)
	if best > 0.0: Engine.physics_ticks_per_second = roundi(best)
func _set_focus(value: bool) -> void:
	if not active or value == focused: return
	focused = value
	if value: _release_pause()
	elif not get_tree().paused: held_pause = true; get_tree().paused = true
func _release_pause() -> void:
	if held_pause: held_pause = false; get_tree().paused = false
func _set_world_scale(value: float) -> void:
	world_scale = maxf(value, 0.05)
	if origin != null: origin.world_scale = UNITS_PER_METRE * world_scale; recenter()
func _process(_delta: float) -> void:
	_center(); _follow(); placed.emit(); _update_picture(); _update_fade()
func _center() -> void:
	if not center_pending: return
	var tracker := XRServer.get_tracker(&"head") as XRPositionalTracker
	if tracker == null: return
	var pose: XRPose = tracker.get_pose(&"default")
	if pose == null or not pose.has_tracking_data: return
	center_pending = false; XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, false)
func _follow() -> void:
	var camera := get_tree().root.get_camera_3d()
	if camera == null: return
	var target := _level(camera.global_transform)
	if follow_mode == "scene" and held_valid and camera == followed and not _moved_far(target): return
	followed = camera; held = target; held_valid = true; origin.global_transform = target
func _level(view: Transform3D) -> Transform3D:
	var forward := -view.basis.z
	if Vector2(forward.x, forward.z).length() < 0.05: forward = view.basis.y if forward.y < 0.0 else -view.basis.y
	return Transform3D(Basis(Vector3.UP, atan2(-forward.x, -forward.z)), view.origin)
func _moved_far(target: Transform3D) -> bool:
	return held.origin.distance_to(target.origin) > HOLD_DISTANCE or held.basis.z.angle_to(target.basis.z) > HOLD_ANGLE
func _update_picture() -> void:
	var units := origin.world_scale; var camera: Camera3D = followed if is_instance_valid(followed) else null; var world := camera != null and not screen_only
	screen.scale = Vector3.ONE * units; screen.refresh(screen_only); head.near = NEAR_METRES * units; head.far = maxf(camera.far if world else 0.0, 1000.0)
	head.cull_mask = (camera.cull_mask | Screen.LAYER if world else Screen.LAYER) | HEAD_MARK
	head.environment = camera.environment if world else void_environment; head.attributes = camera.attributes if world else null
	if mirror_camera != null: mirror_camera.global_transform = head.global_transform.orthonormalized(); mirror_camera.near = head.near; mirror_camera.far = head.far; mirror_camera.cull_mask = head.cull_mask; mirror_camera.environment = head.environment; mirror_camera.attributes = head.attributes
func _update_fade() -> void:
	var color := Color(0.0, 0.0, 0.0, 0.0)
	for id: int in fades.keys():
		if not is_instance_id_valid(id): fades.erase(id)
		elif (fades[id] as Color).a > color.a: color = fades[id]
	fade_mesh.visible = color.a > 0.0 and not screen_only; fade_mesh.scale = Vector3.ONE * origin.world_scale; (fade_mesh.material_override as StandardMaterial3D).albedo_color = color
