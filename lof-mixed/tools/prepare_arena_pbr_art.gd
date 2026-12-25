extends SceneTree
## Downsamples the three original generated material images to mobile-ready
## 512 px albedo maps and derives matching tangent-space normal maps.

const OUTPUT_SIZE := 512
const MATERIALS := {
	"arena_plate": "arena_plate_source.png",
	"falling_plate": "falling_plate_source.png",
	"island_surface": "island_surface_source.png",
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var source_root := ProjectSettings.globalize_path("res://map_artwork/generated_textures/")
	var output_root := ProjectSettings.globalize_path("res://assets/textures/realistic/")
	var failures := 0
	for material_name in MATERIALS:
		var source_path: String = source_root.path_join(str(MATERIALS[material_name]))
		var image := Image.load_from_file(source_path)
		if image == null or image.is_empty():
			push_error("Could not load generated source image: " + source_path)
			failures += 1
			continue
		image.convert(Image.FORMAT_RGBA8)
		image.resize(OUTPUT_SIZE, OUTPUT_SIZE, Image.INTERPOLATE_LANCZOS)
		var albedo_path: String = output_root.path_join("%s_albedo.png" % material_name)
		var albedo_error := image.save_png(albedo_path)
		if albedo_error != OK:
			push_error("Could not save albedo image: " + albedo_path)
			failures += 1
			continue
		var normal := _make_normal_map(image)
		var normal_path: String = output_root.path_join("%s_normal.png" % material_name)
		var normal_error := normal.save_png(normal_path)
		if normal_error != OK:
			push_error("Could not save normal image: " + normal_path)
			failures += 1
			continue
		print("[PBR ART] %s albedo + normal %dx%d" % [material_name, OUTPUT_SIZE, OUTPUT_SIZE])
	quit(1 if failures > 0 else 0)


func _make_normal_map(height_image: Image) -> Image:
	var width := height_image.get_width()
	var height := height_image.get_height()
	var result := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y in height:
		for x in width:
			var left_top := _height_at(height_image, x - 1, y - 1)
			var mid_top := _height_at(height_image, x, y - 1)
			var right_top := _height_at(height_image, x + 1, y - 1)
			var left_mid := _height_at(height_image, x - 1, y)
			var right_mid := _height_at(height_image, x + 1, y)
			var left_bottom := _height_at(height_image, x - 1, y + 1)
			var mid_bottom := _height_at(height_image, x, y + 1)
			var right_bottom := _height_at(height_image, x + 1, y + 1)
			var dx := (right_top + 2.0 * right_mid + right_bottom) - (left_top + 2.0 * left_mid + left_bottom)
			var dy := (left_bottom + 2.0 * mid_bottom + right_bottom) - (left_top + 2.0 * mid_top + right_top)
			var normal := Vector3(-dx * 1.35, -dy * 1.35, 1.0).normalized()
			result.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5, 1.0))
	return result


func _height_at(image: Image, x: int, y: int) -> float:
	var px := posmod(x, image.get_width())
	var py := posmod(y, image.get_height())
	var color := image.get_pixel(px, py)
	return color.r * 0.299 + color.g * 0.587 + color.b * 0.114
