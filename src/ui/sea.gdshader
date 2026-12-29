shader_type spatial;
render_mode cull_disabled, unshaded;
varying vec3 world;
uniform float movement = 1.0;
uniform vec2 skiff = vec2(9999.0);

float hash(vec2 p) {
	vec3 v = fract(p.xyx*vec3(0.1031,0.1030,0.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
	           mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float swell = sin(dot(world.xz,vec2(0.17,0.74))-TIME*movement*1.5)*0.13;
	swell += sin(dot(world.xz,vec2(-0.47,0.36))-TIME*movement*1.13)*0.086;
	VERTEX.y += swell;
	world.y += swell;
}
void fragment() {
	vec2 p = world.xz;
	float t = TIME * movement;
	float dist = length(CAMERA_POSITION_WORLD-world);
	vec2 drift = vec2(0.14,-0.65)*t;
	float a = noise((p+drift)*vec2(0.63,1.81));
	float b = noise((p.yx-drift)*vec2(4.4,1.48));
	float c = noise((p+drift*0.66)*vec2(0.18,0.45));
	float fine = 1.0-smoothstep(40.0,215.0,dist);
	float ripple = (a-0.5)*0.24+(b-0.5)*0.16*fine+(c-0.5)*0.23;
	vec3 n = normalize(vec3((a-b)*0.21,1.0,ripple+0.1*cos(dot(p,vec2(0.17,0.74))-1.5*t)));
	vec3 eye = normalize(CAMERA_POSITION_WORLD-world);
	vec3 ray = reflect(-eye,n);
	float fresnel = pow(1.0-clamp(dot(n,eye),0.0,1.0),3.8);
	float shore = -p.y-45.0-2.6*sin(p.x*0.069)-1.4*sin(p.x*0.132);
	float shelf = smoothstep(1.0,39.0,shore+7.0*c);
	vec3 base = mix(vec3(0.066,0.426,0.35),vec3(0.008,0.075,0.144),shelf);
	vec3 sky = mix(vec3(0.7,0.83,0.88),vec3(0.123,0.31,0.64),clamp(ray.y*2.0,0.,1.));
	float sun = max(0.0,dot(ray,normalize(vec3(-0.42,0.5,-0.82))));
	vec3 water = mix(base*(0.82+ripple+c*0.34),sky,0.06+0.57*fresnel);
	water += vec3(1.0,0.9,0.71)*(pow(sun,95.0)*0.42+pow(sun,840.0)*6.8);
	float curl = sin(shore*1.7+t*2.0+2.9*c+0.4*a);
	float foam = (1.0-smoothstep(0.5,9.0,shore))*smoothstep(0.82,1.8,curl+0.58*a+b*0.55);
	water = mix(water,vec3(0.79,0.9,0.88),foam*0.88);
	vec2 wake = p-skiff;
	float distance_astern = abs(wake.y);
	float rim = abs(abs(wake.x)-0.36*distance_astern-0.47);
	float trail = (1.0-smoothstep(0.04,0.56,rim))*(1.0-smoothstep(0.5,11.0,distance_astern));
	water = mix(water,vec3(0.87,0.95,0.89),trail*(0.22+0.62*b));
	water *= 0.7+0.3*smoothstep(0.4,2.4,length(wake*vec2(1.0,0.55)));
	ALBEDO = water;
}
