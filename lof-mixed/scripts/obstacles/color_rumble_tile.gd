extends StaticBody3D
## Color challenge floor tile. The host schedules incorrect colors to shake,
## glow, and fall in a staggered wave; target-color tiles keep their collision.

const Scenery := preload("res://scripts/scenery.gd")
const GameConstants := preload("res://scripts/game_constants.gd")

enum TileState { STABLE, TARGET, WAITING, WARNING, FALLING, GONE }

var tile_size := Vector3(3.0, 0.4, 3.0)
var color_index := 0
var tile_color := Color("#f0445d")
var tile_id := 0
var is_control_tile := false
var tile_material: StandardMaterial3D
var state: int = TileState.STABLE

var _mesh: MeshInstance3D
var _shape: CollisionShape3D
var _timer := 0.0
var _warning_duration := 0.9
var _base_position := Vector3.ZERO
var _fall_mesh_y := 0.0
var _pulse_time := 0.0


func configure(size: Vector3, color: Color, p_color_index: int, p_tile_id: int, p_control_tile := false) -> void:
	tile_size = size
	tile_color = color
	color_index = p_color_index
	tile_id = p_tile_id
	is_control_tile = p_control_tile


func _ready() -> void:
	name = "RedControlTile" if is_control_tile else "ColorTile_%02d" % tile_id
	collision_layer = GameConstants.LAYER_WORLD
	collision_mask = 0
	add_to_group("obstacles")
	_shape = CollisionShape3D.new()
	_shape.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = tile_size
	_shape.shape = box
	add_child(_shape)
	_mesh = MeshInstance3D.new()
	_mesh.name = "Tile_Surface"
	_mesh.mesh = Scenery.box(tile_size)
	tile_material = Scenery.dup_material(
		Scenery.surface_mat("falling_plate", tile_color, 0.58, 1.0, 0.48)
	) as StandardMaterial3D
	_mesh.material_override = tile_material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_base_position = position


func begin_target_challenge(target_color_index: int, fall_delay: float, warning_duration := 0.9) -> void:
	if state != TileState.STABLE:
		return
	if color_index == target_color_index:
		state = TileState.TARGET
		tile_material.emission_enabled = true
		tile_material.emission = tile_color
		tile_material.emission_energy_multiplier = 0.42
		return
	state = TileState.WAITING
	_timer = maxf(fall_delay, 0.0)
	_warning_duration = clampf(warning_duration, 0.25, 2.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_target_challenge(target_color_index: int, fall_delay: float, warning_duration: float) -> void:
	begin_target_challenge(target_color_index, fall_delay, warning_duration)


func _process(delta: float) -> void:
	_pulse_time += delta
	match state:
		TileState.TARGET:
			tile_material.emission_energy_multiplier = 0.30 + 0.18 * (0.5 + 0.5 * sin(_pulse_time * 4.0))
		TileState.WAITING:
			_timer -= delta
			if _timer <= 0.0:
				state = TileState.WARNING
				_timer = _warning_duration
				AudioManager.play_environment("crack", 0.08, -8.0)
		TileState.WARNING:
			_timer -= delta
			var progress := clampf(1.0 - _timer / maxf(_warning_duration, 0.01), 0.0, 1.0)
			_mesh.position = Vector3(
				sin(progress * 52.0 + float(tile_id)) * 0.025,
				sin(progress * 36.0) * 0.025 - 0.06 * progress * progress,
				cos(progress * 48.0 + float(tile_id)) * 0.025
			)
			var flash := 0.35 + 0.65 * (0.5 + 0.5 * sin(_timer * 34.0))
			tile_material.albedo_color = tile_color.lerp(Color.WHITE, flash * 0.38)
			tile_material.emission_enabled = true
			tile_material.emission = Color("#ff7b32")
			tile_material.emission_energy_multiplier = 0.25 + flash * 1.05
			if _timer <= 0.0:
				_start_fall()
		TileState.FALLING:
			_timer += delta
			position = _base_position + Vector3(0.0, -_timer * _timer * 7.0, 0.0)
			_mesh.position.y = _fall_mesh_y
			tile_material.albedo_color = Color(tile_color.r, tile_color.g, tile_color.b, clampf(1.5 - _timer, 0.0, 1.0))
			if _timer > 1.6:
				state = TileState.GONE
				visible = false
		_:
			pass


func _start_fall() -> void:
	state = TileState.FALLING
	_timer = 0.0
	_shape.set_deferred("disabled", true)
	_fall_mesh_y = _mesh.position.y
	tile_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	AudioManager.play_environment("fall", 0.08, -9.0)
