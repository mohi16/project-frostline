// 13B: the frost line as the ground and the KayKit shaders both see it. Thawed circles (centre x/z,
// current radius) come from the heat network every frame (presentation/vfx/thaw_ground.gd, Terrain).

const int MAX_ZONES = 24;
// Width (metres) of the slush band just outside the edge; the snow relief melts across it.
const float THAW_SLUSH = 1.4;
// How far (metres) the edge wanders, so it reads as melting rather than a perfect circle.
const float THAW_EDGE_NOISE = 0.9;

uniform vec4 zones[24];
uniform int zone_count = 0;

// Sin-free hash (stable on every GPU; the sin() hash showed a stair-step pattern on some, 13A).
float thaw_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float thaw_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(thaw_hash(i), thaw_hash(i + vec2(1.0, 0.0)), f.x),
		mix(thaw_hash(i + vec2(0.0, 1.0)), thaw_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Signed distance (metres) to the nearest thawed circle's rim: positive inside thawed ground.
float thaw_inside(vec2 xz) {
	float inside = -1000.0;
	for (int i = 0; i < MAX_ZONES; i++) {
		if (i >= zone_count) {
			break;
		}
		inside = max(inside, zones[i].z - distance(xz, zones[i].xy));
	}
	return inside;
}

// The ragged frost line: thaw_inside plus a slow wobble.
float thaw_edge(vec2 xz) {
	float wobble = thaw_noise(xz * 0.7) * 0.75 + thaw_noise(xz * 2.6) * 0.25;
	return thaw_inside(xz) + (wobble - 0.5) * 2.0 * THAW_EDGE_NOISE;
}

// Share of the snow relief left at a point: 1 frozen, 0 thawed (13B).
float snow_left(vec2 xz) {
	return 1.0 - smoothstep(-THAW_SLUSH, 0.0, thaw_edge(xz));
}
