shader_type spatial;
render_mode cull_disabled, unshaded;
uniform sampler2D foliage : source_color, filter_linear_mipmap;
void vertex() {
	// The shadow pass uses the same orientation as the player's view.
	vec3 right = normalize(MAIN_CAM_INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(mix(vec3(0,1,0), MAIN_CAM_INV_VIEW_MATRIX[1].xyz, 0.38));
	VERTEX += right * UV2.x + up * UV2.y;
}
void fragment() {
	vec4 leaf = texture(foliage, UV);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.46;
	ALBEDO = leaf.rgb * COLOR.rgb * 0.95;
}
