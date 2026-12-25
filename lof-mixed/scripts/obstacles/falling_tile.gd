extends StaticBody3D
## Crumbling floor tile. A detector Area3D above the tile notices players;
## the HOST decides when a tile is triggered and tells everyone (reliable RPC),
## so all peers see the same tiles fall. Tiles reset automatically because the
## arena scene is reloaded for every round.

const Scenery := preload("res://scripts/scenery.gd")
const Tokens := preload("res://scripts/ui_tokens.gd")
const FALLING_TILE_SHADER := preload("res://assets/shaders/falling_tile_surface.gdshader")

enum TileState { IDLE, WARNING, FALLING, GONE }

@export var tile_size := Vector3(2.6, 0.4, 2.6)
@export var color := Color(0.2, 0.85, 0.95)
@export var warning_time := 0.7
@export var can_fall := true

var visual_pitch := 0.0
var stand_trigger_delay := 0.0
var event_eligible := true

var state: int = TileState.IDLE
var _timer := 0.0
var _base_pos := Vector3.ZERO
var _fall_visual_y := 0.0
var _mat: Material            # ShaderMaterial on MEDIUM/HIGH, StandardMaterial3D on LOW
var _shader_mat: ShaderMaterial
var _occupant_holds: Dictionary = {}

@onready var shape: CollisionShape3D = $CollisionShape3D
@onready var mesh: MeshInstance3D = $Tile_Surface
@onready var detector: Area3D = $Player_Detector
@onready var detector_shape: CollisionShape3D = $Player_Detector/Detection_Shape


func _ready() -> void:
	add_to_group("obstacles")
	if can_fall and event_eligible:
		add_to_group("arena_crumble_tiles")
	collision_layer = 1
	collision_mask = 0
	var box := BoxShape3D.new()
	box.size = tile_size
	shape.shape = box
	var visual_size := tile_size
	if visual_pitch > 0.0:
		visual_size.x = visual_pitch - 0.018
		visual_size.z = visual_pitch - 0.018
	mesh.mesh = Scenery.box(visual_size)
	# Each tile keeps its own copy: it mutates the material every frame while warning/falling.
	var surface_name := "falling_plate" if can_fall else "arena_plate"
	_mat = Scenery.dup_material(Scenery.surface_mat(surface_name, color, 0.62, 1.0, 0.48))
	if _mat is ShaderMaterial:
		_shader_mat = _mat as ShaderMaterial
	mesh.material_override = _mat
	var dbox := BoxShape3D.new()
	dbox.size = Vector3(tile_size.x * 0.95, 0.7, tile_size.z * 0.95)
	detector_shape.shape = dbox
	detector_shape.position = Vector3(0, tile_size.y * 0.5 + 0.35, 0)
	detector.collision_layer = 0
	detector.collision_mask = 2 if can_fall else 0
	detector.monitorable = false
	detector.monitoring = can_fall
	if can_fall:
		detector.body_entered.connect(_on_body_entered)
		detector.body_exited.connect(_on_body_exited)
	set_process(can_fall)
	_base_pos = position


func configure(p_size: Vector3, p_color: Color, p_can_fall := true,
		p_stand_trigger_delay := 0.0, p_event_eligible := true) -> void:
	tile_size = p_size
	color = p_color
	can_fall = p_can_fall
	stand_trigger_delay = maxf(p_stand_trigger_delay, 0.0)
	event_eligible = p_event_eligible


func _on_body_entered(body: Node) -> void:
	if state != TileState.IDLE:
		return
	if not body.is_in_group("players"):
		return
	if not multiplayer.is_server():
		return
	if stand_trigger_delay <= 0.0:
		_request_authoritative_trigger()
	else:
		_occupant_holds[body.get_instance_id()] = {"body": weakref(body), "held": 0.0}


func _on_body_exited(body: Node) -> void:
	if body != null:
		_occupant_holds.erase(body.get_instance_id())


func _request_authoritative_trigger() -> void:
	if state != TileState.IDLE:
		return
	trigger()
	if NetworkManager.online:
		_rpc_trigger.rpc()


@rpc("authority", "call_remote", "reliable")
func _rpc_trigger() -> void:
	trigger()


func can_be_event_triggered() -> bool:
	return can_fall and state == TileState.IDLE and is_inside_tree()


func trigger() -> void:
	if not can_fall or state != TileState.IDLE:
		return
	_enable_crack_shader()
	state = TileState.WARNING
	_timer = warning_time
	AudioManager.play_environment("crack", 0.1, -8.0)


func _enable_crack_shader() -> void:
	if _shader_mat != null or SettingsManager == null:
		return
	var preset := int(SettingsManager.get_setting("graphics_preset"))
	if preset in [SettingsManager.PRESET_LOW, SettingsManager.PRESET_POTATO]:
		return
	var source := _mat as StandardMaterial3D
	if source == null or source.albedo_texture == null or source.normal_texture == null:
		return
	var cracked := ShaderMaterial.new()
	cracked.shader = FALLING_TILE_SHADER
	cracked.set_shader_parameter("albedo_tex", source.albedo_texture)
	cracked.set_shader_parameter("normal_tex", source.normal_texture)
	cracked.set_shader_parameter("tint_color", source.albedo_color)
	cracked.set_shader_parameter("normal_scale", source.normal_scale)
	cracked.set_shader_parameter("metallic", source.metallic)
	cracked.set_shader_parameter("roughness", source.roughness)
	cracked.set_shader_parameter("specular", source.metallic_specular)
	cracked.set_shader_parameter("crack_color", Tokens.ACCENT_YELLOW)
	cracked.set_shader_parameter("magnet_color", Tokens.SECONDARY_CYAN)
	cracked.set_shader_parameter("magnet_amount", 0.68)
	cracked.set_shader_parameter("crack_amount", 0.0)
	cracked.set_shader_parameter("flash", 0.0)
	cracked.set_shader_parameter("opacity", 1.0)
	_mat = cracked
	_shader_mat = cracked
	mesh.material_override = cracked


func _process(delta: float) -> void:
	if state == TileState.IDLE and stand_trigger_delay > 0.0 and multiplayer.is_server():
		for occupant_id in _occupant_holds.keys():
			var hold_data: Dictionary = _occupant_holds[occupant_id]
			var ref: WeakRef = hold_data.get("body") as WeakRef
			var body: Node = ref.get_ref() as Node if ref != null else null
			if body == null or not is_instance_valid(body):
				_occupant_holds.erase(occupant_id)
				continue
			var held := float(hold_data.get("held", 0.0)) + delta
			hold_data["held"] = held
			_occupant_holds[occupant_id] = hold_data
			if held >= stand_trigger_delay:
				_occupant_holds.clear()
				_request_authoritative_trigger()
				return
	match state:
		TileState.WARNING:
			_timer -= delta
			var progress := clampf(1.0 - _timer / maxf(warning_time, 0.01), 0.0, 1.0)
			mesh.position.y = sin(progress * 32.0) * 0.026 - 0.09 * progress * progress
			if _shader_mat != null:
				_shader_mat.set_shader_parameter("crack_amount", smoothstep(0.04, 0.86, progress))
			_flash(0.5 + 0.5 * sin(_timer * 40.0))
			if _timer <= 0.0:
				_start_fall()
		TileState.FALLING:
			_timer += delta
			# V9: straight down, no tumbling - a rotating tile used to swing into its neighbours.
			position = _base_pos + Vector3(0.0, -_timer * _timer * 7.0, 0.0)
			mesh.position.y = _fall_visual_y
			if _shader_mat != null:
				_shader_mat.set_shader_parameter("crack_amount", 1.0)
			_fade_out()
			if _timer > 1.6:
				state = TileState.GONE
				visible = false
		_:
			pass


## Warning flash: a white pulse on the tile. Works on both material backends
## (shader "flash" uniform on MEDIUM/HIGH, albedo lerp on LOW).
func _flash(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("flash", a)
	elif _mat is StandardMaterial3D:
		var std := _mat as StandardMaterial3D
		std.albedo_color = color.lerp(Tokens.ACCENT_YELLOW, a * 0.34)
		std.emission_enabled = a > 0.02
		std.emission = Tokens.ACCENT_YELLOW
		std.emission_energy_multiplier = a * 0.95


## Falling: shader tiles burn white-hot and cool as they sink; on LOW the alpha
## fades out exactly as before.
func _fade_out() -> void:
	var a := clampf(1.5 - _timer, 0.0, 1.0)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("flash", a)
		_shader_mat.set_shader_parameter("opacity", a)
		_shader_mat.set_shader_parameter("crack_amount", 1.0)
	elif _mat is StandardMaterial3D:
		(_mat as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, a)


func _start_fall() -> void:
	state = TileState.FALLING
	_timer = 0.0
	shape.set_deferred("disabled", true)
	detector.set_deferred("monitoring", false)
	_fall_visual_y = mesh.position.y
	if _mat is StandardMaterial3D:
		var std := _mat as StandardMaterial3D
		std.albedo_color = color
		std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	else:
		# Shader path: the tile flashes white-hot the moment it breaks.
		_flash(1.0)
