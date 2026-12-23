shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_uv_scale = 0.068;
uniform float rock_uv_scale = 0.042;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_world_slope;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
}

void fragment() {
	vec2 grass_uv = v_world_pos.xz * grass_uv_scale;
	vec2 rock_uv = v_world_pos.xz * rock_uv_scale;

	// Rotated higher-frequency UV for crisp micro-detail without extra textures or tiling grid
	vec2 rot_xz = vec2(
		v_world_pos.x * 0.7986 - v_world_pos.z * 0.6018,
		v_world_pos.x * 0.6018 + v_world_pos.z * 0.7986
	);

	vec3 grass_macro = texture(grass_tex, grass_uv, -0.55).rgb;
	vec3 grass_detail = texture(grass_tex, rot_xz * (grass_uv_scale * 2.75), -0.45).rgb;
	float grass_det_luma = dot(grass_detail, vec3(0.299, 0.587, 0.114));
	vec3 grass_col = grass_macro * mix(0.84, 1.18, clamp(grass_det_luma * 1.45, 0.0, 1.0));

	vec3 rock_macro = texture(rock_tex, rock_uv, -0.55).rgb;
	vec3 rock_detail = texture(rock_tex, rot_xz * (rock_uv_scale * 2.60), -0.45).rgb;
	float rock_det_luma = dot(rock_detail, vec3(0.299, 0.587, 0.114));
	vec3 rock_col = rock_macro * mix(0.82, 1.20, clamp(rock_det_luma * 1.45, 0.0, 1.0));

	// Smooth organic elevation & mineral tint variations across ridges
	float organic_large = sin(v_world_pos.x * 0.028 + v_world_pos.z * 0.022) * 3.4
		+ cos(v_world_pos.x * 0.056 - v_world_pos.z * 0.049) * 1.8;
	float organic_fine = sin(v_world_pos.x * 0.11 + v_world_pos.z * 0.095) * 0.9;

	float height_rock = smoothstep(5.0, 16.5, v_world_pos.y + organic_large * 0.65);
	float slope_rock = smoothstep(0.15, 0.36, v_world_slope);
	float rock_weight = clamp(max(height_rock, slope_rock), 0.0, 1.0);

	// Subtle smooth mineral color shifts along the mountains (warm slate -> cool alpine granite)
	float mineral_wave = 0.5 + 0.5 * sin(v_world_pos.x * 0.017 - v_world_pos.z * 0.021 + 0.8);
	vec3 warm_rock_tint = vec3(0.96, 0.90, 0.84);
	vec3 cool_rock_tint = vec3(0.84, 0.88, 0.95);
	vec3 alpine_rock_tint = mix(warm_rock_tint, cool_rock_tint, mineral_wave);
	vec3 tinted_rock = rock_col * mix(vec3(1.0), alpine_rock_tint, smoothstep(8.0, 26.0, v_world_pos.y));

	vec3 terrain_col = mix(grass_col, tinted_rock, rock_weight) * COLOR.rgb;

	// High-altitude snow caps & snowy hollows (clings to ridges & gentler slopes, clears on sheer cliffs)
	float north_bias = clamp(-v_world_normal.z, 0.0, 1.0) * 3.2;
	float snow_height = smoothstep(23.5, 36.5, v_world_pos.y + organic_large + organic_fine + north_bias);
	float snow_slope_mask = 1.0 - smoothstep(0.26, 0.58, v_world_slope);
	float snow_weight = clamp(snow_height * snow_slope_mask, 0.0, 1.0);

	// Crisp cool alpine snow with slight texture micro-variation
	vec3 snow_col = mix(vec3(0.86, 0.90, 0.95), vec3(0.95, 0.97, 0.99), clamp(0.5 + organic_fine * 0.4, 0.0, 1.0));
	vec3 base_albedo = mix(terrain_col, snow_col, snow_weight);

	// Lightweight analytical hill-relief self-shadowing (cool shadow tint on away-facing slopes)
	vec3 sun_dir = normalize(vec3(0.44, 0.64, 0.63));
	float sun_facing = clamp(dot(v_world_normal, sun_dir), 0.0, 1.0);
	float slope_ao = mix(0.76, 1.05, smoothstep(0.15, 0.88, sun_facing));
	vec3 shadow_tint = mix(vec3(0.86, 0.90, 0.98), vec3(1.02, 1.0, 0.97), sun_facing);

	ALBEDO = base_albedo * slope_ao * shadow_tint;
	ROUGHNESS = 1.0;
}
