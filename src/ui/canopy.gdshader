shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grove : source_color, filter_linear_mipmap;
uniform sampler2D bark : source_color, filter_linear_mipmap;
varying vec3 local;
varying float clearance;
void vertex() {
	local = VERTEX;
	vec3 pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	clearance = length(MAIN_CAM_INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	if (UV2.x > 10.5) {
		VERTEX.x += sin(pos.x*0.31 + pos.z*0.48 + TIME*1.4)*0.05;
	}
}
float hash(vec2 p) {
	vec3 v = fract(p.xyx*vec3(0.1031,0.1030,0.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float fleck(vec2 p) {
	vec2 f = smoothstep(vec2(0.0),vec2(1.0),fract(p));
	vec2 i = floor(p);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	vec3 tint = pow(COLOR.rgb,vec3(2.2));
	ALPHA_SCISSOR_THRESHOLD = 0.41;
	ALPHA = 1.;
	if (UV2.x > 10.5) {
		vec2 pos = local.xz + local.y*vec2(0.61,0.75);
		vec2 alt = local.xy + local.z*vec2(-0.97,0.31);
		float clump = fleck(pos*4.8)*0.42 + fleck(alt*5.4)*0.58;
		float leaf = fleck(alt*17.)*0.5 + fleck(pos*15.0)*0.5;
		float texture_luma = texture(grove,vec2(0.145,0.666)+fract(pos*0.34)*vec2(0.22,0.15)).g;
		float grain = 0.6*leaf+0.4*clump;
		if (UV2.x > 11.5) {
			ALPHA = texture(grove,UV).a * smoothstep(0.28,0.66,grain);
		} else {
			ALPHA = smoothstep(0.20,0.50,grain);
		}
		ALBEDO = tint*(0.17+1.24*grain*grain+1.45*texture_luma);
		EMISSION = tint*(0.036+0.13*grain);
		NORMAL = normalize(NORMAL+vec3(leaf-0.5,clump-0.5,0.1));
	} else {
		ALBEDO = tint*texture(bark,0.51+fract(UV)*0.48).rgb;
	}
	if (UV2.x < 10.5 && dot(NORMAL,VIEW) < 0.) { NORMAL = -NORMAL; }
	if (clearance < 18.0) { discard; }
	ROUGHNESS = 0.96;
	SPECULAR = 0.17;
}
