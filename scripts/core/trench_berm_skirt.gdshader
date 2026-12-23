shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, depth_draw_never;

uniform sampler2D earth_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float earth_uv_scale = 0.34;
uniform float grass_uv_scale = 0.068;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 rot_xz = vec2(
		v_world_pos.x * 0.7986 - v_world_pos.z * 0.6018,
		v_world_pos.x * 0.6018 + v_world_pos.z * 0.7986
	);
	vec3 earth_col = texture(earth_tex, v_world_pos.xz * earth_uv_scale, -0.50).rgb * vec3(0.84, 0.80, 0.72);
	vec3 grass_macro = texture(grass_tex, v_world_pos.xz * grass_uv_scale, -0.55).rgb;
	vec3 grass_detail = texture(grass_tex, rot_xz * (grass_uv_scale * 2.75), -0.45).rgb;
	float grass_det_luma = dot(grass_detail, vec3(0.299, 0.587, 0.114));
	vec3 grass_raw = grass_macro * mix(0.84, 1.18, clamp(grass_det_luma * 1.45, 0.0, 1.0));

	float patch = 0.5 + 0.5 * sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.052);
	vec3 valley_tint = mix(vec3(0.74, 0.80, 0.66), vec3(0.66, 0.72, 0.56), patch * 0.25);
	vec3 trench_edge_tint = mix(valley_tint, vec3(0.66, 0.62, 0.50), 0.30);
	vec3 grass_col = grass_raw * trench_edge_tint;

	float noise = sin(v_world_pos.x * 0.85 + v_world_pos.z * 0.68) * 0.16
		+ cos(v_world_pos.x * 2.05 - v_world_pos.z * 1.65) * 0.11
		+ sin(v_world_pos.x * 4.40 + v_world_pos.z * 3.80) * 0.06;

	float grass_weight = smoothstep(0.08, 0.82, COLOR.r + noise);
	ALBEDO = mix(earth_col, grass_col, grass_weight);
	ALPHA = smoothstep(0.98, 0.52, COLOR.r + noise * 0.55);
	ROUGHNESS = 1.0;
}
