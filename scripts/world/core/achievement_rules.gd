extends Node
const RULES: Array[Dictionary] = [
	{"id": "83061", "flags": [0x583], "stage": "ST0F"},
	{"id": "83067", "flags": [0x589], "stage": "ST25"},
	{"id": "83073", "flags": [0x5B5], "stage": "ST14"},
	{"id": "83083", "messages": [["ST20", 55]]},
	# Fire mission cleared (success flag 0x129, ST1ET 0x800E7A54) = all fires out before the sprinklers.
	{"id": "83148", "flags": [0x129]},
	# Item ownership is the event flag with the item code (ItemFlags): helmets, armors, shoes, buster parts and special weapons are every named code of their range in assets/shops/items.json.
	{"id": "83123", "flags": [0x3B9, 0x3BA]},
	{"id": "83124", "flags": [0x3BD, 0x3BE, 0x3BF, 0x3C0, 0x3C1, 0x3C2, 0x3C3]},
	{"id": "83125", "flags": [0x3C9, 0x3CA, 0x3CB, 0x3CC, 0x3CD]},
	{"id": "83126", "flags": [0x395, 0x396, 0x397, 0x398, 0x399, 0x39A, 0x39B, 0x39C, 0x39D, 0x39E, 0x39F, 0x3A0, 0x3A1, 0x3A2, 0x3A3, 0x3A4, 0x3A5, 0x3A6, 0x3A7, 0x3A8, 0x3A9, 0x3AA, 0x3AB, 0x3AC, 0x3AD, 0x3AE, 0x3AF, 0x3B0, 0x3B1, 0x3B2, 0x3B3]},
	{"id": "83127", "flags": [0x383, 0x384, 0x385, 0x386, 0x387, 0x388, 0x389, 0x38A, 0x38B, 0x38C, 0x38D, 0x38E, 0x38F, 0x390, 0x391]},
	{"id": "83128", "zenny": 2000000},
	{"id": "83129", "messages": [["ST0B", 97], ["ST1B", 136]]},
	{"id": "83130", "messages": [["ST0B", 103], ["ST1B", 142]]},
	{"id": "83133", "flags": [0x8A, 0x2B0, 0x2B1, 0x2B2, 0x2B3, 0x2B4]},
	{"id": "83151", "messages": [["ST32", 47]]},
	{"id": "83152", "flags": [0x10, 0x11, 0x12, 0x13]},
	# Treasures: chest flags from the class 21 descriptor tables (flag, message, reward) and the dialogue set-flag opcode 0x26 of each location; the refractor flags are 0xB4, 0xB7 and 0xBA.
	{"id": "83134", "flags": [0x2D0, 0x2D1, 0x2D2, 0x2D3, 0x2D4, 0x2D8, 0x2D9, 0xB4]},
	{"id": "83135", "flags": [0x280, 0x281, 0x282, 0x283, 0x284, 0x285, 0x286, 0x287, 0x288, 0x289]},
	{"id": "83136", "flags": [0x2C0, 0x2C1, 0x2C2, 0x2C3, 0x2C4, 0x2C5, 0x2C6]},
	{"id": "83137", "flags": [0xF0, 0xF1, 0xF2, 0xF3, 0xF4, 0x120, 0x121, 0x122, 0x123, 0x132, 0x133]},
	{"id": "83138", "flags": [0x2E0, 0x2E1, 0x2E2, 0x2E3, 0x2E4, 0x2E5, 0x2E6, 0x2E7, 0x2E8, 0x2E9, 0x2EA, 0x2EB, 0xBA]},
	{"id": "83139", "flags": [0x2A0, 0x2A1, 0x2A2, 0x2A3, 0x2A4, 0x2A5, 0x2A6, 0x2A7, 0x2A8, 0x2A9, 0x2D6, 0x2D7]},
	{"id": "83140", "flags": [0x2C8, 0x2C9, 0x2CA, 0x2CB, 0x2CC, 0xB7]},
	{"id": "83141", "flags": [0x290, 0x291, 0x292, 0x293, 0x294, 0x295, 0x296]},
	{"id": "83142", "flags": [0x14, 0x36, 0x81, 0x83, 0x84, 0x85, 0x10E, 0x10F, 0x110, 0x111, 0x112, 0x113, 0x114, 0x5A9, 0x5AA, 0x5AB]},
	{"id": "83143", "flags": [0x2F0, 0x2F1, 0x2F2, 0x2F3, 0x2F4, 0x2F5, 0x2F6, 0x2F7, 0x2F8, 0x2F9, 0x2FA, 0x2FB]},
	{"id": "83144", "flags": [0x14, 0x1D, 0x1E, 0x36, 0x81, 0x83, 0x84, 0x85, 0x8A, 0xB4, 0xB7, 0xBA, 0xF0, 0xF1, 0xF2, 0xF3, 0xF4, 0x10E, 0x10F, 0x110, 0x111, 0x112, 0x113, 0x114, 0x120, 0x121, 0x122, 0x123, 0x132, 0x133, 0x280, 0x281, 0x282, 0x283, 0x284, 0x285, 0x286, 0x287, 0x288, 0x289, 0x290, 0x291, 0x292, 0x293, 0x294, 0x295, 0x296, 0x2A0, 0x2A1, 0x2A2, 0x2A3, 0x2A4, 0x2A5, 0x2A6, 0x2A7, 0x2A8, 0x2A9, 0x2B0, 0x2B1, 0x2B2, 0x2B3, 0x2B4, 0x2C0, 0x2C1, 0x2C2, 0x2C3, 0x2C4, 0x2C5, 0x2C6, 0x2C8, 0x2C9, 0x2CA, 0x2CB, 0x2CC, 0x2D0, 0x2D1, 0x2D2, 0x2D3, 0x2D4, 0x2D6, 0x2D7, 0x2D8, 0x2D9, 0x2E0, 0x2E1, 0x2E2, 0x2E3, 0x2E4, 0x2E5, 0x2E6, 0x2E7, 0x2E8, 0x2E9, 0x2EA, 0x2EB, 0x2F0, 0x2F1, 0x2F2, 0x2F3, 0x2F4, 0x2F5, 0x2F6, 0x2F7, 0x2F8, 0x2F9, 0x2FA, 0x2FB, 0x5A9, 0x5AA, 0x5AB]},
	# 0x95 second Klaymoor fight won (ST35T), 0x5A2 Bonne train beaten (ST53T), 0xDE Roll peeked on (ST04T, ST06T), 0x130 game cartridge delivered (shop_rules DELIVERY).
	{"id": "83089", "flags": [0x95]},
	{"id": "83105", "flags": [0x5A2]},
	{"id": "84431", "flags": [0xDE]},
	{"id": "83153", "flags": [0x130]},
	# Armour colour, game block +0x44: 0 light, 1 normal, 2 dark.
	{"id": "83131", "context": ["native_save_byte44", 0]},
	{"id": "83132", "context": ["native_save_byte44", 2]},
	{"id": "83122", "health": 160, "tanks": 20},
	# Rush Mammoo beaten (ST1D boss death flag).
	{"id": "83064", "flags": [0x682], "stage": "ST1D"},
	# Bola beaten in both of his rooms (ST13 0x5B1, ST12 0x5B3); the flags last until the story byte changes.
	{"id": "83070", "flags": [0x5B1, 0x5B3]},
	{"id": "83092", "flags": [0x6F]},
	# Parabola gun repaired (ST18 0x800F9D28), which ends the Glyde battle.
	{"id": "83084", "flags": [0x2E]},
	{"id": "83154", "messages": [["ST0A", 19]]},
	# The Zero poster in the ST0A area 1 shop: the wall examine box 17 (GAME 0x800B81CC) in front of it opens message 17.
	{"id": "83155", "messages": [["ST0A", 17]]},
	{"id": "83156", "messages": [["ST05", 54], ["ST05", 55], ["ST05", 56], ["ST05", 57], ["ST05", 58], ["ST05", 59]]},
]
# Boss challenges: a fight runs from the boss gauge binding to the boss death flag, or without a "flag" to the gauge actor's hit points going below zero ("defeat" is then awarded too). "armor" is the lowest forbidden body armour (default any), "shoes" a forbidden pair, "after" a flag the fight needs at its end, "group" a [class, count] whose actors must all fall. A key "STxx:class" picks the fight by the gauge actor's class where a stage has several. "minimal" = buster only, no armour, no healing; "damageless" = no damage; "statue" = the gold statue (ST3C object class 0x50) never below full health and not lost. All need license class S (game block +0x16: 0 C, 1 B, 2 A, 3 S, 4 SS).
const LICENSE_S := 3
# Very Hard is the title menu's fourth difficulty, which starts the game block +0x16 at 4 (DEMO file 0xAC4..0xAE0).
const VERY_HARD := 4
# Set by the statue's own destroy path (ST3C 0x800F7590).
const STATUE_LOST := 0x68
# Circuit stages: the original first place time of the ranking (game block +0xB4, 0x24 bytes a circuit: 25.95, 31.24 and 32.12 s as tenths * 96 + hundredths); a faster finish replaces it (ST59 0x800E884C).
const CIRCUITS := {"ST59": [24869, "83145"], "ST5A": [29956, "83146"], "ST5B": [30818, "83147"]}
const FIGHTS := {
	"ST0F": {"flag": 0x583, "minimal": "83062", "damageless": "83063"},
	"ST1D": {"flag": 0x682, "minimal": "83065", "damageless": "83066"},
	"ST25": {"flag": 0x589, "minimal": "83068", "damageless": "83069"},
	"ST14": {"flag": 0x5B5, "minimal": "83074", "damageless": "83075"},
	"ST4C": {"flag": 0x681, "minimal": "83116", "damageless": "83117"},
	"ST12": {"flag": 0x5B3, "after": 0x5B1, "minimal": "83071", "damageless": "83072"},
	"ST13": {"flag": 0x5B1, "after": 0x5B3, "minimal": "83071", "damageless": "83072"},
	"ST17": {"defeat": "83076", "minimal": "83081", "damageless": "83082"},
	"ST3C": {"flag": 0x6F, "minimal": "83093", "damageless": "83094", "statue": "83095"},
	"ST33": {"defeat": "83096", "minimal": "83097", "damageless": "83098"},
	"ST2F": {"defeat": "83108", "minimal": "83109", "damageless": "83110", "shoes": 4},
	"ST4B": {"defeat": "83111", "minimal": "83112", "damageless": "83113"},
	"ST5C": {"minimal": "83119", "damageless": "83120", "armor": 6},
	"ST28:81": {"flag": 0x4E, "defeat": "83099", "minimal": "83100", "damageless": "83101"},
	"ST28:72": {"flag": 0x53, "defeat": "83102", "minimal": "83103", "damageless": "83104"},
	"ST37": {"group": [118, 3], "defeat": "83086", "minimal": "83087", "damageless": "83088"},
	# Klaymoor has no gauge: the fight starts with the class 58 actor, whose death (0x800ED808) sets 0x94 for variant 0 and 0x95 for variant 1.
	"ST35": {"actor": 58, "either": [0x94, 0x95], "minimal": "83090", "damageless": "83091"},
	"ST43": {"flag": 0x5B5},
	"ST58": {},
	"ST44": {"group": [118, 3]},
	"ST45": {},
}
# Defended objects by stage and class: the flag that ends the battle, the award for full health and the one for an unhurt player.
const DEFENDED := {
	"ST16:45": [0x27, "83077"],
	"ST15:45": [0x28, "83078"],
	"ST17:45": [0x29, "83079"],
	"ST18:45": [0x2A, "83080"],
	"ST18:94": [0x2E, "83085"],
	"ST0E:78": [0x5A2, "83106", "83107"],
}
# The Gemeinschaft battle: two ST0E halves around ST53 scene 0x61, won when ST53 scene 0x62 sets 0x5A2.
const TRAIN_STAGES := ["ST0E", "ST53"]
# The four Mother Zone bosses in room order; one run spans the stage changes, so it is static (every stage builds a new gameplay scene).
const GAUNTLET := ["ST43", "ST58", "ST44", "ST45"]
const GAUNTLET_IDS := {"minimal": "83114", "damageless": "83115"}
static var gauntlet: Dictionary = {}
var host: Node3D
var awarded: Dictionary = {}
var elapsed := 0.0
var fight: Dictionary = {}
var gauge_bound := false
static var guard: Dictionary = {}
var gauge_actor: Variant
func configure(gameplay: Node3D) -> void:
	host = gameplay
	if not (_stage() in TRAIN_STAGES and _flag(0x5A1)): guard = {}
	host.dialogue_box.message_started.connect(_message_started)
	host.stage_transition_requested.connect(_stage_requested)
func _process(delta: float) -> void:
	track_fight()
	elapsed += delta
	if elapsed < 0.5: return
	elapsed = 0.0
	if not host.playable or host.loading: return
	evaluate()
func track_fight() -> void:
	if not host.visible: return
	_track_guard()
	var stage := _stage(); var player: Node = host.player; var bound: bool = host.game_hud.boss_bound; var boss: Variant = host.game_hud.boss_actor
	if bound and is_instance_valid(boss) and (not gauge_bound or boss != gauge_actor):
		var key := stage if FIGHTS.has(stage) else "%s:%d" % [stage, boss.class_id() if boss.has_method("class_id") else -1]
		if FIGHTS.has(key) and fight.get("key", "") != key and not _won(FIGHTS[key], {}):
			fight = {"key": key, "stage": stage, "health": player.health, "minimal": true, "damageless": true, "fallen": {}}
			if stage == GAUNTLET[0]: gauntlet = {"next": 0, "health": player.health, "minimal": true, "damageless": true}
		gauge_actor = boss
	gauge_bound = bound
	if fight.is_empty() and FIGHTS.has(stage) and FIGHTS[stage].has("actor") and not _targets(int(FIGHTS[stage]["actor"])).is_empty():
		fight = {"key": stage, "stage": stage, "health": player.health, "minimal": true, "damageless": true, "fallen": {}}
		for flag: int in FIGHTS[stage]["either"]: fight["fallen"][flag] = _flag(flag)
	if not gauntlet.is_empty():
		if player.health < 0: gauntlet = {}
		else: _check_run(gauntlet, {})
	if fight.is_empty(): return
	if fight["stage"] != stage or player.health < 0: fight = {}; return
	var rule: Dictionary = FIGHTS[fight["key"]]
	_check_run(fight, rule)
	if not _won(rule, fight["fallen"]): return
	if rule.has("defeat"): _award(str(rule["defeat"]))
	if not rule.has("after") or _flag(int(rule["after"])): _award_run(fight, rule)
	if not gauntlet.is_empty() and stage in GAUNTLET:
		gauntlet["next"] = int(gauntlet["next"]) + 1 if stage == GAUNTLET[int(gauntlet["next"])] else GAUNTLET.size() + 1
		if int(gauntlet["next"]) == GAUNTLET.size(): _award_run(gauntlet, GAUNTLET_IDS)
		if int(gauntlet["next"]) >= GAUNTLET.size(): gauntlet = {}
	fight = {}
func _track_guard() -> void:
	var runner: Node = host.get_node_or_null("RunnerHost"); var state: Array = runner.defended if runner != null else []; var stage := _stage()
	if not state.is_empty():
		var key := "%s:%d" % [stage, int(state[0])]
		if DEFENDED.has(key) and guard.get("key", "") != key and not _flag(int(DEFENDED[key][0])): guard = {"key": key, "stage": stage, "full": true, "health": host.player.health, "damageless": true, "minimal": true}
		if guard.get("key", "") == key and int(state[1]) < int(state[2]): guard["full"] = false
	if guard.is_empty(): return
	if (guard["stage"] != stage and not (guard["stage"] == "ST0E" and stage in TRAIN_STAGES)) or host.player.health < 0: guard = {}; return
	_check_run(guard, {})
	if not _flag(int(DEFENDED[guard["key"]][0])): return
	var won: Array = DEFENDED[guard["key"]]
	if int(host.native_context.get("native_save_byte16", 0)) >= LICENSE_S:
		if guard["full"]: _award(str(won[1]))
		if won.size() > 2 and guard["damageless"]: _award(str(won[2]))
	guard = {}
func _check_run(run: Dictionary, rule: Dictionary) -> void:
	var player: Node = host.player
	if player.health < int(run["health"]) or player.infinite_life: run["damageless"] = false
	if player.health > int(run["health"]) or player.infinite_life or player.worn("armor") >= int(rule.get("armor", 1)) or (rule.has("shoes") and player.worn("shoes") == int(rule["shoes"])) or not player.special_action.is_empty(): run["minimal"] = false
	run["health"] = player.health
	if not rule.has("statue"): return
	var runner: Node = host.get_node_or_null("RunnerHost"); var statue: Array = runner.statue if runner != null else []
	if not statue.is_empty(): run["statue"] = run.get("statue", true) and int(statue[0]) >= int(statue[1])
	if _flag(STATUE_LOST): run["statue"] = false
func _award_run(run: Dictionary, ids: Dictionary) -> void:
	if int(host.native_context.get("native_save_byte16", 0)) < LICENSE_S: return
	for challenge: String in ["minimal", "damageless", "statue"]:
		if run.get(challenge, false) and ids.has(challenge): _award(str(ids[challenge]))
func _targets(actor_class: int) -> Array: return get_tree().get_nodes_in_group("lock_targets").filter(func(actor: Node) -> bool: return actor.has_method("class_id") and actor.class_id() == actor_class and host.is_ancestor_of(actor))
func _won(rule: Dictionary, fallen: Dictionary) -> bool:
	if rule.has("flag"): return _flag(int(rule["flag"]))
	if rule.has("either"): return rule["either"].any(func(flag: int) -> bool: return _flag(flag) and not fallen.get(flag, true))
	# A fallen boss keeps -1 hit points (SLES 0x80044020) until the game frees it; the members of a group are lock targets while they live.
	if rule.has("group"):
		for actor: Node in _targets(int(rule["group"][0])): fallen[actor.get_instance_id()] = false
		for id: int in fallen:
			var actor := instance_from_id(id)
			if actor != null: fallen[id] = int(actor.health) < 0
		return fallen.size() >= int(rule["group"][1]) and not fallen.values().has(false)
	var boss: Variant = host.game_hud.boss_actor
	return is_instance_valid(boss) and int(boss.health) < 0
# The final boss's stage requests the credits (ST5C 0x800F7670 -> ST57).
func _stage_requested(route: Dictionary) -> void:
	if _stage() != "ST5C" or str(route.get("destination_stage", "")) != "ST57": return
	_award("83118")
	if int(host.native_context.get("native_save_byte16", 0)) == VERY_HARD: _award("83121")
func _stage() -> String: return str(host.manifest_path.get_base_dir().get_file())
func _flag(flag: int) -> bool:
	var flags: Dictionary = host.native_context.get("event_flags", {})
	return bool(flags.get(flag, flags.get(str(flag), false)))
func evaluate() -> void:
	var stage := _stage()
	for rule: Dictionary in RULES:
		if awarded.has(rule["id"]) or rule.has("messages") or (rule.has("stage") and rule["stage"] != stage): continue
		var met := true
		for flag: int in rule.get("flags", []): met = met and _flag(flag)
		if rule.has("zenny"): met = met and host.player.zenny >= int(rule["zenny"])
		if rule.has("context"): met = met and int(host.native_context.get(rule["context"][0], -1)) == int(rule["context"][1])
		if rule.has("health"): met = met and host.player.max_health >= int(rule["health"]) and int(host.native_context.get("native_canteen", [0, 0])[1]) >= int(rule["tanks"]) and int(host.native_context.get("native_bottle", [0, 0])[1]) >= int(rule["tanks"])
		if met: _award(str(rule["id"]))
	var runner: Node = host.get_node_or_null("RunnerHost")
	if runner != null and runner.slapped: _award("83150")
	if CIRCUITS.has(stage) and runner != null and runner.first_place > 0 and runner.first_place < int(CIRCUITS[stage][0]): _award(str(CIRCUITS[stage][1]))
func _message_started(stage: String, index: int) -> void:
	for rule: Dictionary in RULES:
		for message: Array in rule.get("messages", []):
			if message[0] == stage and message[1] == index: _award(str(rule["id"]))
func _award(id: String) -> void:
	if awarded.has(id): return
	awarded[id] = true
	host.achievement_earned.emit(id)
