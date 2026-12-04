shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Snow outside the frost line, thawed earth and grass inside, a ragged slush band and frost glints at
// the edge. Thawed circles (centre x/z, current radius) are set every frame by thaw_ground.gd.

const int MAX_ZONES = 24;

uniform vec4 zones[24];
uniform int zone_count = 0;
uniform vec3 snow_color : source_color = vec3(0.9, 0.94, 0.98);
uniform vec3 slush_color : source_color = vec3(0.66, 0.72, 0.74);
uniform vec3 earth_color : source_color = vec3(0.36, 0.29, 0.21);
uniform vec3 grass_color : source_color = vec3(0.33, 0.43, 0.24);
uniform vec3 frost_color : source_color = vec3(0.8, 0.92, 1.0);
// Width (metres) of the slush band just outside the edge.
uniform float slush_width = 1.4;
// How far (metres) the edge wanders, so it reads as melting rather than a perfect circle.
uniform float edge_noise = 0.9;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Signed distance to the frost line: positive inside thawed ground.
	float inside = -1000.0;
	for (int i = 0; i < MAX_ZONES; i++) {
		if (i >= zone_count) {
			break;
		}
		inside = max(inside, zones[i].z - distance(world_pos.xz, zones[i].xy));
	}
	float wobble = value_noise(world_pos.xz * 0.7) * 0.75 + value_noise(world_pos.xz * 2.6) * 0.25;
	float d = inside + (wobble - 0.5) * 2.0 * edge_noise;
	vec3 ground = mix(earth_color, grass_color, smoothstep(0.35, 0.75, value_noise(world_pos.xz * 0.3)));
	vec3 outside = mix(snow_color, slush_color, smoothstep(-slush_width, 0.0, d));
	float thaw = smoothstep(0.0, 0.6, d);
	vec3 color = mix(outside, ground, thaw);
	// Frost glints in the snow just beyond the slush band.
	float glint_band = smoothstep(-slush_width * 3.0, -slush_width, d) * (1.0 - smoothstep(-slush_width, -slush_width * 0.5, d));
	float glint = step(0.93, hash(floor(world_pos.xz * 6.0))) * glint_band;
	color = mix(color, frost_color, glint * 0.8);
	ALBEDO = color;
	ROUGHNESS = mix(1.0, 0.9, thaw);
}
