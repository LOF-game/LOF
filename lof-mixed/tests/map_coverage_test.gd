extends Node3D
## Engine-level construction and topology regression across every map.
const Builder = preload("res://scripts/map_builder.gd")
const Constants = preload("res://scripts/game_constants.gd")
var obstacles_root: Node3D
var decor_root: Node3D
var round_manager: Node = null
var failures := 0

func _ready() -> void:
	call_deferred("run_test")

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		print("[MAP-COVERAGE] FAIL ", msg)


func _has_texture(root: Node, texture_name: String) -> bool:
	for node_type in ["MeshInstance3D", "MultiMeshInstance3D"]:
		for node in root.find_children("*", node_type, true, false):
			var material := node.get("material_override") as StandardMaterial3D
			if material != null and material.albedo_texture != null \
					and material.albedo_texture.resource_path.ends_with(texture_name):
				return true
	return false


func run_test() -> void:
	for id in Constants.active_map_ids():
		var arena := Node3D.new()
		arena.set_script(load("res://tests/map_test_fixture.gd"))
		add_child(arena)
		arena.set("map_id", id)
		var info: Dictionary = Builder.build(id, arena)
		check(int(info.get("kind", -1)) == int(Constants.MAPS[id]["kind"]), "kind map %d" % id)
		check(info.get("spawns", []).size() >= Constants.MAX_PLAYERS, "spawns map %d" % id)
		var decor := arena.get("decor_root") as Node3D
		check(decor != null and decor.find_child("WaterFloor", true, false) != null,
			"map %d uses the shared water world" % id)
		check(arena.find_child("CloudSea", true, false) == null,
			"map %d has no cloud-floor platform" % id)
		check(arena.find_child("Clouds", true, false) == null,
			"map %d has no cloud collision scenery" % id)
		match id:
			3:
				check(_has_texture(arena, "island_surface_albedo.png"),
					"Islands map uses its natural island surface material")
			5:
				check(_has_texture(arena, "wood_albedo.png") and _has_texture(arena, "ceramic_albedo.png"),
					"Villa rooms use wood and ceramic surface materials")
			20:
				check(_has_texture(arena, "ice_albedo.png"),
					"Ice Rink uses an ice surface material")
			21:
				check(_has_texture(arena, "metal_albedo.png"),
					"Conveyor Mill uses an industrial metal surface")
			23:
				check(arena.find_child("RacePoolWaterSurface", true, false) != null,
					"Race Rush keeps its water volume and gains a separate animated water surface")
			25:
				check(arena.find_child("SwimRunWaterSurface", true, false) != null,
					"Swim Run keeps its water volume and gains a separate animated water surface")
		if int(info.get("kind", -1)) == 1:
			var rooms: Array = info.get("rooms", [])
			var graph: Dictionary = info.get("graph", {})
			check(rooms.size() > 1, "rooms map %d" % id)
			check(info.get("spawn_groups", []).size() == 2, "spawn groups map %d" % id)
			for i in rooms.size():
				if i > 0:
					check(not Builder.plan_path(graph, rooms, 0, i).is_empty(), "path map %d room %d" % [id, i])
					check(_reachable(graph, i), "connected map %d room %d" % [id, i])
		print("[MAP-COVERAGE] constructed map ", id)
		arena.free()
	for retired in Constants.RETIRED_MAP_IDS:
		var fallback := Node3D.new()
		fallback.set_script(load("res://tests/map_test_fixture.gd"))
		add_child(fallback)
		var migrated: Dictionary = Builder.build(retired, fallback)
		check(int(migrated.get("kind", -1)) == 0 and migrated.get("spawns", []).size() >= Constants.MAX_PLAYERS,
			"retired map %d migrates safely" % retired)
		fallback.free()
	print("[MAP-COVERAGE] finished with %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _reachable(graph: Dictionary, target: int) -> bool:
	var queue: Array = [0]
	var seen := {0: true}
	while not queue.is_empty():
		var current: int = queue.pop_front()
		if current == target:
			return true
		for edge in graph.get(current, []):
			var next := int(edge["to"])
			if not seen.has(next):
				seen[next] = true
				queue.append(next)
	return false
