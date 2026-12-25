extends Node3D
## Decorative rocket exhaust for the mid-match arena lift.
## All meshes and particles are visual only; the arena and its collision remain untouched.

var _flames: Array[MeshInstance3D] = []
var _inner_flames: Array[MeshInstance3D] = []
var _flame_emitters: Array[CPUParticles3D] = []
var _smoke_emitters: Array[CPUParticles3D] = []
var _effects_enabled := true
var _preset := SettingsManager.PRESET_MEDIUM
var _lift_weight := 0.0
var _emitting := false
var _clock := 0.0
var _nozzle_top_y := -2.7


func setup(camera_radius: float) -> void:
	_nozzle_top_y = lerpf(-1.75, -3.0, clampf((camera_radius - 18.0) / 8.0, 0.0, 1.0))
	var offset := clampf(camera_radius * 0.19, 2.6, 4.4)
	var rear := offset * 0.78
	var points: Array[Vector2] = [
		Vector2(0.0, -offset),
		Vector2(-offset * 0.87, rear),
		Vector2(offset * 0.87, rear),
	]
	for i in points.size():
		var point := points[i]
		_add_nozzle(i, Vector3(point.x, 0.0, point.y))
	set_lift_progress(0.0)
	set_quality(_effects_enabled, _preset)


func set_lift_progress(weight: float) -> void:
	_lift_weight = clampf(weight, 0.0, 1.0)
	visible = _lift_weight > 0.005
	_update_emitters()


func set_quality(effects_enabled: bool, preset: int) -> void:
	_effects_enabled = effects_enabled
	_preset = preset
	var low_tier := preset == SettingsManager.PRESET_LOW or preset == SettingsManager.PRESET_POTATO
	for emitter in _flame_emitters:
		emitter.amount = 5 if preset == SettingsManager.PRESET_POTATO else (8 if low_tier else 12)
	for emitter in _smoke_emitters:
		emitter.amount = 2 if preset == SettingsManager.PRESET_POTATO else (4 if low_tier else 6)
	_update_emitters()


func _process(delta: float) -> void:
	_clock += delta
	if not visible:
		return
	for i in _flames.size():
		var pulse := 0.90 + 0.10 * sin(_clock * 17.0 + float(i) * 1.4)
		_flames[i].scale.y = pulse * (0.82 + 0.18 * _lift_weight)
		_inner_flames[i].scale.y = 0.82 + 0.16 * sin(_clock * 23.0 + float(i))


func _add_nozzle(index: int, point: Vector3) -> void:
	var housing_mesh := CylinderMesh.new()
	housing_mesh.top_radius = 0.34
	housing_mesh.bottom_radius = 0.28
	housing_mesh.height = 0.58
	housing_mesh.radial_segments = 12
	var housing := MeshInstance3D.new()
	housing.name = "RocketNozzle%d" % index
	housing.mesh = housing_mesh
	housing.material_override = _material(Color("#616d9a"), Color("#8896c8"), 0.0)
	housing.position = point + Vector3(0.0, _nozzle_top_y - 0.29, 0.0)
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(housing)

	var outer_mesh := CylinderMesh.new()
	outer_mesh.top_radius = 0.07
	outer_mesh.bottom_radius = 0.68
	outer_mesh.height = 2.55
	outer_mesh.radial_segments = 12
	var outer_flame := MeshInstance3D.new()
	outer_flame.name = "OuterExhaust%d" % index
	outer_flame.mesh = outer_mesh
	outer_flame.material_override = _material(Color(1.0, 0.40, 0.14, 0.68), Color(1.0, 0.28, 0.08), 0.9)
	outer_flame.position = point + Vector3(0.0, _nozzle_top_y - 1.275, 0.0)
	outer_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer_flame)
	_flames.append(outer_flame)

	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = 0.035
	inner_mesh.bottom_radius = 0.34
	inner_mesh.height = 2.08
	inner_mesh.radial_segments = 10
	var inner_flame := MeshInstance3D.new()
	inner_flame.name = "CoreExhaust%d" % index
	inner_flame.mesh = inner_mesh
	inner_flame.material_override = _material(Color(1.0, 0.76, 0.34, 0.76), Color(1.0, 0.54, 0.16), 1.2)
	inner_flame.position = point + Vector3(0.0, _nozzle_top_y - 1.04, 0.0)
	inner_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inner_flame)
	_inner_flames.append(inner_flame)

	_flame_emitters.append(_make_emitter("FlameParticles%d" % index, point + Vector3(0.0, _nozzle_top_y - 0.16, 0.0), false))
	_smoke_emitters.append(_make_emitter("SmokePuffs%d" % index, point + Vector3(0.0, _nozzle_top_y - 2.05, 0.0), true))


func _make_emitter(emitter_name: String, origin: Vector3, smoke: bool) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.name = emitter_name
	emitter.emitting = false
	emitter.one_shot = false
	emitter.explosiveness = 0.0
	emitter.preprocess = 0.35 if smoke else 0.18
	emitter.lifetime = 1.15 if smoke else 0.42
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = Vector3(0.24, 0.08, 0.24) if smoke else Vector3(0.16, 0.06, 0.16)
	emitter.position = origin
	emitter.direction = Vector3.DOWN
	emitter.spread = 24.0 if smoke else 12.0
	emitter.initial_velocity_min = 2.3 if smoke else 7.0
	emitter.initial_velocity_max = 4.6 if smoke else 11.0
	emitter.gravity = Vector3(0.0, -0.65, 0.0) if smoke else Vector3(0.0, -1.8, 0.0)
	emitter.damping_min = 0.0
	emitter.damping_max = 0.25 if smoke else 0.1
	emitter.scale_amount_min = 0.65 if smoke else 0.22
	emitter.scale_amount_max = 1.35 if smoke else 0.72

	var sphere := SphereMesh.new()
	sphere.radius = 0.28 if smoke else 0.19
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var particle_material := StandardMaterial3D.new()
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_material.vertex_color_use_as_albedo = true
	particle_material.roughness = 0.74
	particle_material.emission_enabled = not smoke
	particle_material.emission = Color("#ff6425") if not smoke else Color.BLACK
	particle_material.emission_energy_multiplier = 0.75 if not smoke else 0.0
	sphere.material = particle_material
	emitter.mesh = sphere

	var ramp := Gradient.new()
	if smoke:
		ramp.set_color(0, Color(0.82, 0.82, 0.80, 0.42))
		ramp.add_point(0.55, Color(0.68, 0.69, 0.68, 0.28))
		ramp.set_color(1, Color(0.56, 0.58, 0.60, 0.0))
	else:
		ramp.set_color(0, Color(1.0, 0.92, 0.40, 0.98))
		ramp.add_point(0.42, Color(1.0, 0.50, 0.12, 0.92))
		ramp.set_color(1, Color(1.0, 0.22, 0.05, 0.0))
	emitter.color_ramp = ramp
	add_child(emitter)
	return emitter


func _material(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.62
	material.metallic = 0.0
	if color.a < 0.99:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = energy > 0.0
	material.emission = emission
	material.emission_energy_multiplier = energy
	return material


func _update_emitters() -> void:
	var should_emit := _lift_weight > 0.02 and _effects_enabled
	if should_emit and not _emitting:
		for emitter in _flame_emitters:
			emitter.restart()
		for emitter in _smoke_emitters:
			emitter.restart()
	for emitter in _flame_emitters:
		emitter.emitting = should_emit
	for emitter in _smoke_emitters:
		emitter.emitting = should_emit
	_emitting = should_emit
