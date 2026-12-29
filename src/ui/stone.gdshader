shader_type spatial;
render_mode cull_disabled;
uniform sampler2D buildings : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D land : source_color, filter_linear_mipmap_anisotropic;
uniform float dryness = 0.35;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 sample_tile(sampler2D atlas, vec2 coords, float index) {
	vec2 cell = vec2(mod(index, 2.0), floor(index / 2.0));
	vec2 edge = vec2(0.012) + min(vec2(0.094), fwidth(coords)*0.48);
	vec2 inside = edge + (vec2(1.0)-edge*2.0)*fract(coords);
	return textureGrad(atlas, (cell + inside) * 0.5, dFdx(coords)*0.488, dFdy(coords)*0.488).rgb;
}

uniform float region_kind = 0.0;
void fragment() {
	float material = round(UV2.x);
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	if (material < 4.0) {
		tint *= sample_tile(buildings, UV, material);
		// Dust, splash marks and irregular sun bleaching at the foot of walls.
		if (material == 1.0 || material == 2.0) {
			vec2 local = vec2(world.x + world.z, world.y);
			float stain = sample_tile(land, local * 0.21, 0.0).r;
			tint *= mix(vec3(0.58,0.44,0.34),vec3(1.0),smoothstep(0.04,1.38,world.y + stain*0.45));
			tint *= 0.80 + stain*0.59;
		}
	} else if (material < 8.0) {
		tint *= sample_tile(land, UV, material - 4.0);
	} else if (material == 8.0) {
		vec2 ground = world.xz * 0.183;
		vec3 grass = sample_tile(land, ground * 0.82, 3.0);
		vec3 straw = sample_tile(land, ground, 0.0);
		float variation = sample_tile(land, ground * 0.13, 0.0).r;
		float meadow = sample_tile(land,vec2(ground.x+ground.y,ground.y-ground.x)*0.046,3.0).g;
		float blend = clamp(dryness + variation*1.4 - meadow*2.6 - 0.16, 0.0, 1.0);
		tint *= mix(grass, straw, blend) * (0.46 + 0.98*variation + 0.97*meadow);
		float grove = sin(world.x*0.061)+sin(world.z*0.076)+cos((world.z-world.x)*0.04);
		tint *= mix(vec3(1.08,1.05,0.95),vec3(0.53,0.75,0.64),smoothstep(-0.5,2.0,grove));
		float drainage = smoothstep(0.72,0.96,sin(world.x*0.035+world.z*0.021+meadow*4.0));
		tint *= mix(vec3(1.0),vec3(0.62,0.81,0.59),drainage*(region_kind==1.0?0.79:0.25));
		if (region_kind==2.0) {
			tint = mix(tint,sample_tile(land,ground*0.36,1.0)*vec3(0.77,0.68,0.46),0.33);
		}
		float beach = smoothstep(22.0,40.0,-world.z+variation*5.0);
		vec3 sand = sample_tile(land,ground*0.68,1.0)*vec3(1.05,1.06,0.98);
		tint = mix(tint,sand*(1.0-0.44*smoothstep(0.0,0.92,-world.y)),beach);
		float wet_sand = smoothstep(0.22,0.79,-world.y+0.16*variation);
		tint *= mix(vec3(1.0),vec3(0.54,0.61,0.64),wet_sand);
		if (world.y > 3.0) {
			// Break up distant ridges with exposed rock and scrub.
			vec3 rock = sample_tile(buildings, world.xz*0.054, 2.0);
			tint = mix(tint*vec3(0.42,0.52,0.37),rock*0.81,smoothstep(0.18,0.47,variation));
		}
	} else if (material == 10.0) {
		float track = abs(UV.x - 0.5);
		float dust = sample_tile(land,world.xz * 0.4,0.0).r;
		if (track > 0.389 + dust*0.18) { discard; }
		tint = sample_tile(land,world.xz*0.32,1.0);
		float rut = 1.0-smoothstep(0.01,0.064,abs(track-0.24));
		tint *= (1.0-0.24*rut);
		tint *= (1.0 - smoothstep(0.31,0.5,track)*0.47) * (0.68 + dust*0.75);
	}
	ALBEDO = tint;
	float surface = dot(tint,vec3(0.26,0.57,0.17));
	ROUGHNESS = clamp(0.97 - surface*0.28,0.55,0.99);
	// Screen-space relief uses the same texel detail as the albedo.
	vec2 slope = vec2(dFdx(surface),dFdy(surface));
	if (material < 8.0 || material == 10.0) {
		vec3 forward = NORMAL * sign(dot(NORMAL,VIEW));
		vec3 bump = vec3(-slope.x,slope.y,0.0);
		NORMAL = normalize(forward + bump * (material == 0.0 ? 1.34 : 0.68));
	}
	if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
}
