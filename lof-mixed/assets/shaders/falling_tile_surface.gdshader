shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, blend_mix;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(0.6, 0.7, 0.75, 1.0);
uniform vec3 crack_color : source_color = vec3(1.0, 0.78, 0.16);
uniform vec3 magnet_color : source_color = vec3(0.26, 0.80, 0.86);
uniform float normal_scale = 0.48;
uniform float metallic = 0.58;
uniform float roughness = 0.56;
uniform float specular = 0.62;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float magnet_amount : hint_range(0.0, 1.0) = 0.65;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

float crack_field(vec2 uv) {
	vec2 p = uv * 2.0 - 1.0;
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float warped = angle * 5.0 + 0.34 * sin(angle * 11.0) + radius * 5.5;
	float main_lines = 1.0 - smoothstep(0.025, 0.105, abs(sin(warped)));
	float branch_warp = angle * 2.7 - radius * 12.0 + 0.2 * sin(angle * 7.0);
	float branches = 1.0 - smoothstep(0.018, 0.085, abs(sin(branch_warp)));
	float radial_mask = smoothstep(0.12, 0.32, radius) * (1.0 - smoothstep(0.82, 1.08, radius));
	return clamp(max(main_lines, branches * 0.72) * radial_mask, 0.0, 1.0);
}

float magnet_anchors(vec2 uv) {
	float d0 = length(uv - vec2(0.08, 0.08));
	float d1 = length(uv - vec2(0.92, 0.08));
	float d2 = length(uv - vec2(0.08, 0.92));
	float d3 = length(uv - vec2(0.92, 0.92));
	float d = min(min(d0, d1), min(d2, d3));
	return 1.0 - smoothstep(0.018, 0.042, d);
}

void fragment() {
	vec4 texel = texture(albedo_tex, UV);
	float cracks = crack_field(UV) * crack_amount;
	float anchors = magnet_anchors(UV) * magnet_amount * (0.72 + flash * 0.28);
	vec3 albedo = texel.rgb * tint_color.rgb;
	albedo = mix(albedo, crack_color * 0.18, cracks * 0.92);
	albedo = mix(albedo, magnet_color, anchors * 0.72);
	albedo = mix(albedo, crack_color, flash * 0.32);

	ALBEDO = albedo;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = crack_color * cracks * 0.22 + crack_color * flash * 0.18
		+ magnet_color * anchors * 0.30;
	ALPHA = texel.a * tint_color.a * opacity;
}
