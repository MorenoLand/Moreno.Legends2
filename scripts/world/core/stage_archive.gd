extends RefCounted
## A stage loads another archive and overlay at some story points (GAME 0x800BA7B0); the area entry and floor collision of the pair the save state selects replace the default ones of a freshly read stage manifest.
static func resolve(manifest: Variant, context: Dictionary) -> Variant:
	if not manifest is Dictionary: return manifest
	var entries: Array = manifest.get("areas", [])
	for index in entries.size():
		var area := int(entries[index]["index"])
		for archive: Dictionary in entries[index].get("archives", []):
			if not preload("res://scripts/world/actors/native_props.gd")._conditions_met(archive["predicate"]["all"], context, area): continue
			entries[index] = archive["area"]; manifest["native_floor_collision"][str(area)] = archive["native_floor_collision"]
			break
	return manifest
