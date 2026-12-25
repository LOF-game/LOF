shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_toon;

uniform vec3 deep_color : source_color = vec3(0.08, 0.36, 0.67);
uniform vec3 mid_color : source_color = vec3(0.16, 0.69, 0.86);
uniform vec3 crest_color : source_color = vec3(0.68, 0.94, 0.91);
uniform float wave_scale = 0.036;
uniform float wave_speed = 0.72;
uniform float wave_height = 0.22;

varying vec3 world_position;

void vertex() {
	vec3 world_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swell_a = sin(world_vertex.x * 0.12 + TIME * wave_speed);
	float swell_b = cos(world_vertex.z * 0.15 - TIME * wave_speed * 0.73);
	VERTEX.y += (swell_a * swell_b) * wave_height;
	world_position = world_vertex;
}

void fragment() {
	vec2 water_uv = world_position.xz * wave_scale;
	float broad_wave = sin(water_uv.x * 5.0 + TIME * wave_speed)
		* cos(water_uv.y * 4.0 - TIME * wave_speed * 0.68);
	float ribbon_wave = sin(water_uv.x * 14.0 - water_uv.y * 8.0 + TIME * wave_speed * 1.25);
	float crest = smoothstep(0.48, 0.88, broad_wave + ribbon_wave * 0.20);
	ALBEDO = mix(deep_color, mid_color, clamp(0.48 + broad_wave * 0.24, 0.0, 1.0));
	ALBEDO = mix(ALBEDO, crest_color, crest * 0.62);
	ROUGHNESS = 0.54;
	SPECULAR = 0.22;
	EMISSION = crest_color * crest * 0.13;
}
