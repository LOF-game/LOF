shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D floor_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D surface_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec2 meters_per_repeat = vec2(4.5, 3.0);
uniform float surface_roughness = 0.78;
uniform float normal_scale = 0.28;
varying vec2 detail_uv;

void vertex() {
	UV = VERTEX.xz / meters_per_repeat;
	detail_uv = VERTEX.xz * 0.42;
}

void fragment() {
	ALBEDO = texture(floor_albedo, UV).rgb;
	NORMAL_MAP = texture(surface_normal, detail_uv).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = surface_roughness;
	SPECULAR = 0.28;
}
