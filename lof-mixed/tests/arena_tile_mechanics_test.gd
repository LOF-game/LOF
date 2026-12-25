extends Node
## Focused runtime coverage for delayed Tile Rush collapse and the Red Tile
## color challenge. Run headlessly through arena_tile_mechanics_test.tscn.

const Builder := preload("res://scripts/map_builder.gd")
const Constants := preload("res://scripts/game_constants.gd")

var failures := 0


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	print("[TILE-MECHANICS] %s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1


func _fixture(map_id: int) -> Node3D:
	var arena := Node3D.new()
	arena.set_script(load("res://tests/map_test_fixture.gd"))
	arena.set("map_id", map_id)
	add_child(arena)
	return arena


func _run() -> void:
	var old_preset := int(SettingsManager.get_setting("graphics_preset"))
	SettingsManager.apply_preset(SettingsManager.PRESET_MEDIUM)
	await _test_color_challenge()
	await _test_tile_rush_contact()
	SettingsManager.apply_preset(old_preset)
	print("[TILE-MECHANICS] finished with %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _test_color_challenge() -> void:
	var arena := _fixture(Builder.MAP_HOT_TILE)
	var info: Dictionary = Builder.build(Builder.MAP_HOT_TILE, arena)
	var tiles: Array = info.get("color_tiles", [])
	_check(tiles.size() == 49, "red-color challenge builds all 49 physical tiles")
	var red_count := 0
	var red_tile: Node
	var wrong_a: Node
	var wrong_b: Node
	for tile in tiles:
		if int(tile.get("color_index")) == int(info.get("color_target_index", -1)):
			red_count += 1
			if red_tile == null:
				red_tile = tile
		elif wrong_a == null:
			wrong_a = tile
		elif wrong_b == null:
			wrong_b = tile
	_check(red_count >= 15 and red_tile != null, "red target has enough separate safe standing tiles")
	if red_tile != null and wrong_a != null and wrong_b != null:
		red_tile.call("begin_target_challenge", 0, 0.0, 0.24)
		wrong_a.call("begin_target_challenge", 0, 0.0, 0.24)
		wrong_b.call("begin_target_challenge", 0, 0.90, 0.24)
		await get_tree().create_timer(0.48).timeout
		var red_shape := red_tile.get_node("CollisionShape3D") as CollisionShape3D
		var first_shape := wrong_a.get_node("CollisionShape3D") as CollisionShape3D
		var second_shape := wrong_b.get_node("CollisionShape3D") as CollisionShape3D
		print("[TILE-MECHANICS] wave state first=%d/%s second=%d/%s" % [
			int(wrong_a.get("state")), str(first_shape.disabled),
			int(wrong_b.get("state")), str(second_shape.disabled)
		])
		_check(int(red_tile.get("state")) == 1 and not red_shape.disabled,
			"correct red tiles glow and keep their collider")
		_check(first_shape.disabled, "first incorrect tile removes its collider")
		_check(not second_shape.disabled, "later incorrect tile waits for its stagger delay")
		await get_tree().create_timer(0.96).timeout
		_check(second_shape.disabled, "later wrong-color tile removes its collider after its warning")
	arena.queue_free()
	await get_tree().process_frame


func _test_tile_rush_contact() -> void:
	var arena := _fixture(Builder.MAP_TILES)
	Builder.build(Builder.MAP_TILES, arena)
	var obstacles := arena.get("obstacles_root") as Node3D
	var target_tile: Node
	for child in obstacles.get_children():
		if child.has_method("configure") and float(child.get("stand_trigger_delay")) > 0.0:
			target_tile = child
			break
	_check(target_tile != null, "Tile Rush creates individually timed falling tiles")
	if target_tile == null:
		arena.queue_free()
		return
	_check(not target_tile.is_in_group("arena_crumble_tiles"),
		"occupied tiles do not get selected by unrelated random tremor events")
	var stand_position: Vector3 = target_tile.global_position + Vector3(0.0, 0.22, 0.0)
	var dummy := CharacterBody3D.new()
	dummy.name = "TileTestPlayer"
	dummy.collision_layer = Constants.LAYER_PLAYERS
	dummy.collision_mask = 0
	dummy.add_to_group("players")
	var body_shape := CollisionShape3D.new()
	var body_box := BoxShape3D.new()
	body_box.size = Vector3(0.55, 1.8, 0.55)
	body_shape.shape = body_box
	body_shape.position.y = 0.9
	dummy.add_child(body_shape)
	add_child(dummy)
	dummy.global_position = stand_position
	await get_tree().physics_frame
	await get_tree().create_timer(0.28).timeout
	dummy.global_position = stand_position + Vector3(9.0, 0.0, 0.0)
	await get_tree().physics_frame
	await get_tree().create_timer(0.22).timeout
	_check(int(target_tile.get("state")) == 0,
		"leaving before the hold delay keeps the tile solid")
	dummy.global_position = stand_position
	await get_tree().physics_frame
	await get_tree().create_timer(1.48).timeout
	var shape := target_tile.get_node("CollisionShape3D") as CollisionShape3D
	_check(int(target_tile.get("state")) >= 2 and shape.disabled,
		"standing tile shakes, glows, drops, then disables its collision")
	var crack_material := target_tile.get("_shader_mat") as ShaderMaterial
	_check(crack_material != null and float(crack_material.get_shader_parameter("crack_amount")) >= 0.99,
		"the warning develops visible crack lines before the falling tile fades")
	_check(crack_material != null and float(crack_material.get_shader_parameter("magnet_amount")) > 0.5,
		"the falling tile exposes cyan magnetic corner anchors during its warning")
	dummy.queue_free()
	arena.queue_free()
	await get_tree().process_frame
