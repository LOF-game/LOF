extends Node3D
## Owns the sky and key light, transitioning from day into night halfway through
## a match. Progress is derived from the synchronized round clock on every peer.

signal phase_changed(is_day: bool)

const Scenery := preload("res://scripts/scenery.gd")
const Tokens := preload("res://scripts/ui_tokens.gd")

var env: Environment = null
var sun: DirectionalLight3D = null
var world_environment: WorldEnvironment = null
var is_day := true
var _sky_material: ShaderMaterial
var _night_weight := 0.0
var _match_progress := 0.0

var _graphics_preset := SettingsManager.PRESET_MEDIUM
var _shadows := true


func setup(shadows: bool, graphics_preset: int) -> Dictionary:
	_shadows = shadows
	_graphics_preset = graphics_preset
	var built := Scenery.build_environment(self, _shadows, _graphics_preset)
	world_environment = built["world_env"]
	env = built["env"]
	sun = built["sun"]
	_cache_sky_material()
	_apply_visual_state(0.0)
	if not SettingsManager.settings_changed.is_connected(_on_setting_changed):
		SettingsManager.settings_changed.connect(_on_setting_changed)
	return built


func set_graphics_preset(value: int) -> void:
	_graphics_preset = value
	_apply_phase()


func set_shadows(value: bool) -> void:
	_shadows = value
	if sun != null:
		sun.shadow_enabled = value


func update_match_progress(elapsed: float, duration: float) -> void:
	_match_progress = clampf(elapsed / maxf(duration, 1.0), 0.0, 1.0)
	_apply_visual_state(night_weight_for_progress(_match_progress))


static func night_weight_for_progress(progress: float) -> float:
	return smoothstep(0.50, 0.84, clampf(progress, 0.0, 1.0))


func _apply_phase() -> void:
	if env == null or sun == null:
		return
	Scenery.configure_environment(env, _graphics_preset)
	_cache_sky_material()
	_apply_visual_state(night_weight_for_progress(_match_progress))


func _cache_sky_material() -> void:
	if env == null or env.sky == null:
		_sky_material = null
		return
	_sky_material = env.sky.sky_material as ShaderMaterial


func _apply_visual_state(weight: float) -> void:
	if env == null or sun == null:
		return
	_night_weight = clampf(weight, 0.0, 1.0)
	var previous_is_day := is_day
	is_day = _night_weight < 0.5
	var day_sun_energy := Scenery.key_light_energy(_graphics_preset)
	var day_ambient_energy := Scenery.DAY_AMBIENT_HIGH if _graphics_preset == SettingsManager.PRESET_HIGH else (Scenery.DAY_AMBIENT_MEDIUM if _graphics_preset != SettingsManager.PRESET_POTATO else Scenery.DAY_AMBIENT_LOW)
	sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0).lerp(Vector3(12.0, -142.0, 0.0), _night_weight)
	sun.light_energy = lerpf(day_sun_energy, 0.30, _night_weight)
	sun.light_color = Tokens.KEY_LIGHT.lerp(Tokens.MOON_LIGHT, _night_weight)
	sun.shadow_enabled = _shadows and _night_weight < 0.68
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Tokens.DAY_AMBIENT.lerp(Tokens.NIGHT_AMBIENT, _night_weight)
	env.ambient_light_energy = lerpf(day_ambient_energy, 0.62, _night_weight)
	env.fog_light_color = Tokens.DAY_AMBIENT.lerp(Tokens.NIGHT_AMBIENT.darkened(0.18), _night_weight)
	if _sky_material != null:
		_sky_material.set_shader_parameter("top_color", Color("#246dc4").lerp(Color("#101d3a"), _night_weight))
		_sky_material.set_shader_parameter("horizon_color", Color("#b6daf2").lerp(Color("#435f91"), _night_weight))
		_sky_material.set_shader_parameter("ground_color", Color("#789bb5").lerp(Color("#29446f"), _night_weight))
		_sky_material.set_shader_parameter("body_dir", Scenery.sky_body_direction().lerp(Vector3(-0.48, 0.22, 0.85).normalized(), _night_weight).normalized())
		_sky_material.set_shader_parameter("body_color", Color("#fff5d8").lerp(Color("#d9e5ff"), _night_weight))
		_sky_material.set_shader_parameter("halo_color", Color("#ffd47e").lerp(Color("#627fbf"), _night_weight))
		_sky_material.set_shader_parameter("cloud_color", Color("#ffffff").lerp(Color("#687cac"), _night_weight))
		_sky_material.set_shader_parameter("body_size", lerpf(0.05, 0.025, _night_weight))
		_sky_material.set_shader_parameter("halo_power", lerpf(60.0, 42.0, _night_weight))
		_sky_material.set_shader_parameter("halo_strength", lerpf(0.6, 0.30, _night_weight))
		_sky_material.set_shader_parameter("star_amount", _night_weight * 0.78)
		_sky_material.set_shader_parameter("cloud_amount", lerpf(0.58, 0.24, _night_weight))
		_sky_material.set_shader_parameter("use_images", 0.0 if _night_weight >= 0.5 else 1.0)
		_sky_material.set_shader_parameter("night_weight", _night_weight)
		_sky_material.set_shader_parameter("energy", 1.0)
	_apply_water_reflection()
	if previous_is_day != is_day:
		phase_changed.emit(is_day)


func _apply_water_reflection() -> void:
	if not is_inside_tree():
		return
	for surface in get_tree().get_nodes_in_group("water_surfaces"):
		if not is_instance_valid(surface):
			continue
		var material := (surface as MeshInstance3D).material_override as ShaderMaterial
		if material != null:
			material.set_shader_parameter("night_amount", _night_weight)
			material.set_shader_parameter("moon_direction", Scenery.MOON_DIRECTION.normalized())


func _on_setting_changed(key: String, value: Variant) -> void:
	match key:
		"graphics_preset":
			set_graphics_preset(int(value))
		"shadows":
			set_shadows(bool(value))
