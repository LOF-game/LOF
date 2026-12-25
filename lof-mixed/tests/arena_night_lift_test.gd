extends Node
## Runtime contract for the slow panorama transition, readable night light and water sheen.

const TimeOfDay := preload("res://scripts/time_of_day_controller.gd")
const ArenaScript := preload("res://scripts/arena.gd")
const Scenery := preload("res://scripts/scenery.gd")

var failures := 0


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	print("[NIGHT-LIFT] %s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1


func _run() -> void:
	var time := TimeOfDay.new()
	add_child(time)
	var built: Dictionary = time.setup(false, SettingsManager.PRESET_MEDIUM)
	var sun := built.get("sun") as DirectionalLight3D
	var sky_material := time.env.sky.sky_material as ShaderMaterial if time.env != null and time.env.sky != null else null
	_check(TimeOfDay.night_weight_for_progress(0.49) == 0.0,
		"the complete first half remains daylight")
	_check(is_equal_approx(TimeOfDay.night_weight_for_progress(0.84), 1.0),
		"the longer dusk transition reaches full night at 84 percent")
	_check(sky_material != null and float(sky_material.get_shader_parameter("use_panorama")) > 0.5
		and sky_material.get_shader_parameter("day_panorama") is Texture2D
		and sky_material.get_shader_parameter("night_panorama") is Texture2D,
		"generated day and moonlit night panoramas are assigned to the sky shader")
	time.update_match_progress(0.0, 100.0)
	var day_energy := sun.light_energy if sun != null else 0.0
	time.update_match_progress(67.0, 100.0)
	var mid_ambient := time.env.ambient_light_energy if time.env != null else 0.0
	_check(day_energy < 0.9, "daylight key energy is reduced to soften character highlights")
	_check(mid_ambient > 0.58 and sky_material != null
		and float(sky_material.get_shader_parameter("night_weight")) > 0.45
		and float(sky_material.get_shader_parameter("night_weight")) < 0.55,
		"the sky, ambient light and water receive the slow midpoint blend")

	var water_root := Node3D.new()
	add_child(water_root)
	Scenery.build_water_floor(water_root, -11.0, 32.0, false)
	Scenery.add_water_surface(water_root, "PoolWaterTest", Vector3(0, -0.5, 0), Vector2(8.0, 8.0), 0.05, 0.9)
	time.update_match_progress(84.0, 100.0)
	var water: MeshInstance3D = water_root.find_child("WaterFloor", true, false) as MeshInstance3D
	var water_material := water.material_override as ShaderMaterial if water != null else null
	var pool_water: MeshInstance3D = water_root.find_child("PoolWaterTest", true, false) as MeshInstance3D
	var pool_material := pool_water.material_override as ShaderMaterial if pool_water != null else null
	_check(sun != null and is_equal_approx(sun.light_energy, 0.30)
		and time.env.ambient_light_energy >= 0.60,
		"night keeps moon-colored directional and ambient fill for clear silhouettes")
	_check(water_material != null and is_equal_approx(float(water_material.get_shader_parameter("night_amount")), 1.0),
		"the water shader receives full night amount for its moon sheen")
	_check(pool_material != null and is_equal_approx(float(pool_material.get_shader_parameter("night_amount")), 1.0),
		"map-local pool water receives the same moon reflection state")

	time.queue_free()
	water_root.queue_free()
	var arena := ArenaScript.new() as Node3D
	_check(not arena.has_method("_update_arena_lift") and not arena.has_method("_build_lift_vfx"),
		"the arena is no longer raised or given rocket exhaust at night")
	arena.free()
	await get_tree().process_frame
	print("[NIGHT-LIFT] finished with %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
