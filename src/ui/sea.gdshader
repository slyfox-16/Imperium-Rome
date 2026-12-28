shader_type spatial;
render_mode cull_disabled;
uniform sampler2D ripples : repeat_enable, filter_linear_mipmap;
void fragment() {
	vec2 uv = UV * vec2(0.045, 0.14);
	float a = texture(ripples, uv + TIME*vec2(0.003, 0.01)).r;
	float b = texture(ripples, uv * 0.47 - TIME*vec2(0.004, 0.012)).r;
	float glint = smoothstep(0.44, 0.75, a*b);
	float fresnel = pow(1.0 - abs(dot(VIEW, NORMAL)), 3.0);
	ALBEDO = mix(vec3(0.016,0.113,0.172), vec3(0.12,0.27,0.44), fresnel);
	ALBEDO *= 0.52 + 1.18*a*b;
	ALBEDO += glint * 0.49;
	ROUGHNESS = 0.34;
}
