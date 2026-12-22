shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, depth_draw_never;

uniform sampler2D earth_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float earth_uv_scale = 0.34;
uniform float grass_uv_scale = 0.068;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 earth_col = texture(earth_tex, v_world_pos.xz * earth_uv_scale).rgb * vec3(0.84, 0.80, 0.72);
	vec3 grass_raw = texture(grass_tex, v_world_pos.xz * grass_uv_scale).rgb;

	float patch = 0.5 + 0.5 * sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.052);
	vec3 valley_tint = mix(vec3(0.74, 0.80, 0.66), vec3(0.66, 0.72, 0.56), patch * 0.25);
	vec3 trench_edge_tint = mix(valley_tint, vec3(0.66, 0.62, 0.50), 0.28);
	vec3 grass_col = grass_raw * trench_edge_tint;

	float noise = sin(v_world_pos.x * 0.82 + v_world_pos.z * 0.68) * 0.16
		+ cos(v_world_pos.x * 1.95 - v_world_pos.z * 1.62) * 0.11
		+ sin(v_world_pos.x * 4.30 + v_world_pos.z * 3.70) * 0.06;

	float grass_weight = smoothstep(0.14, 0.88, COLOR.r + noise);
	ALBEDO = mix(earth_col, grass_col, grass_weight);
	// Soft organic alpha feathering along outer skirt so no hard polygon line is ever visible
	ALPHA = smoothstep(1.0, 0.42, COLOR.r + noise * 0.75);
	ROUGHNESS = 1.0;
}
