shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float grass_uv_scale = 0.068;
uniform float rock_uv_scale = 0.042;

varying vec3 v_world_pos;
varying float v_world_slope;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
}

void fragment() {
	vec3 grass_col = texture(grass_tex, v_world_pos.xz * grass_uv_scale).rgb;
	vec3 rock_col = texture(rock_tex, v_world_pos.xz * rock_uv_scale).rgb;

	// Organic transition between lush valley grass and granite mountain rock (no straight seams)
	float organic = sin(v_world_pos.x * 0.042 + v_world_pos.z * 0.031) * 2.4
		+ cos(v_world_pos.x * 0.085 - v_world_pos.z * 0.073) * 1.1;
	float height_rock = smoothstep(5.2, 16.0, v_world_pos.y + organic);
	float slope_rock = smoothstep(0.14, 0.34, v_world_slope);
	float rock_weight = clamp(max(height_rock, slope_rock), 0.0, 1.0);

	vec3 blended = mix(grass_col, rock_col, rock_weight);
	ALBEDO = blended * COLOR.rgb;
	ROUGHNESS = 1.0;
}
