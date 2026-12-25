extends Node

const Scenery := preload("res://scripts/scenery.gd")
const Tokens := preload("res://scripts/ui_tokens.gd")

var failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(Tokens.PRIMARY_PURPLE == Tokens.PURPLE, "primary purple shares the existing UI token")
	_check(Tokens.ACCENT_YELLOW == Tokens.YELLOW, "action yellow shares the existing UI token")
	_check(Tokens.TEXT_PRIMARY == Tokens.WHITE_WARM, "primary text stays on the white UI token")
	_check(Tokens.DANGER.r > Tokens.DANGER.g * 1.7, "danger role is red")
	_check(Tokens.SUCCESS.g > Tokens.SUCCESS.r, "success role reads green")

	var arena := Scenery.surface_mat("arena_plate", Color(0.42, 0.50, 0.55), 0.62, 6.0, 0.48)
	_check(arena.albedo_texture != null, "arena plate keeps its assigned albedo")
	_check(arena.normal_enabled and arena.normal_texture != null, "arena plate keeps its normal map")
	_check(arena.uv1_scale.is_equal_approx(Vector3.ONE * 6.0), "arena plate UV repeat remains parameterized")
	_check(absf(arena.metallic - 0.64) < 0.001, "arena plate uses the steel metallic role")
	_check(absf(arena.roughness - 0.62) < 0.001, "arena plate retains its caller roughness")

	var painted_hazard := Scenery.surface_mat("hazard", Color.WHITE)
	var wood := Scenery.surface_mat("wood", Color.WHITE)
	_check(painted_hazard.metallic <= 0.12, "painted hazard stripes avoid a full metal response")
	_check(absf(wood.metallic) < 0.001, "wood remains non-metallic")
	_check(wood.roughness > 0.6, "wood keeps its matte surface response")

	if failures.is_empty():
		print("PASS: visual theme roles and arena PBR material settings")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
