shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Phase 13A: one material for every KayKit environment model (ART_DIRECTION.md). Samples the pack's
// gradient atlas, grades it toward the winter palette (less saturation, greens pulled to teal, cool
// tint), and lays snow on upward faces. Snow melts off inside thawed circles (same data as the ground
// shader), so props agree with the frost line.

const int MAX_ZONES = 24;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
// 0 = grey, 1 = the pack's own colours.
uniform float saturation : hint_range(0.0, 1.5) = 0.6;
uniform vec3 tint : source_color = vec3(0.86, 0.93, 1.0);
// How far green-dominant colours turn toward teal (pines, bushes, grass).
uniform float foliage_to_teal : hint_range(0.0, 1.0) = 0.65;
uniform vec3 foliage_teal : source_color = vec3(0.16, 0.34, 0.34);
// Pines: every texel brighter than the bark becomes needle teal, whatever the pack's foliage hue.
uniform float pine_recolor : hint_range(0.0, 1.0) = 0.0;
uniform float bark_luma : hint_range(0.0, 1.0) = 0.33;
// Snow on faces whose world normal points up more than this (0 = vertical, 1 = flat).
uniform float snow_from : hint_range(-1.0, 1.0) = 0.35;
uniform float snow_softness : hint_range(0.01, 1.0) = 0.25;
uniform float snow_amount : hint_range(0.0, 1.0) = 1.0;
// 1 = covered everywhere (snowdrifts).
uniform float snow_full : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.9, 0.94, 0.99);
// Thawed circles: centre x/z, radius (metres).
uniform vec4 zones[24];
uniform int zone_count = 0;
// Warm emissive parts of the atlas (lantern glass, embers): brightness above this glows.
uniform float glow_threshold : hint_range(0.0, 1.0) = 1.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.62, 0.25);
uniform float glow_energy = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = texture(atlas, UV).rgb;
	float luma = dot(base, vec3(0.299, 0.587, 0.114));
	float green = clamp((base.g - max(base.r, base.b)) * 4.0, 0.0, 1.0);
	vec3 graded = mix(vec3(luma), base, saturation);
	graded = mix(graded, foliage_teal * (0.55 + luma), green * foliage_to_teal);
	float needles = step(bark_luma, luma) * pine_recolor;
	graded = mix(graded, foliage_teal * (0.5 + luma * 0.8), needles);
	graded *= tint;
	float inside = -1000.0;
	for (int i = 0; i < MAX_ZONES; i++) {
		if (i >= zone_count) {
			break;
		}
		inside = max(inside, zones[i].z - distance(world_pos.xz, zones[i].xy));
	}
	// Only what lies on the thawed ground melts: roofs and pine tops keep their snow.
	float melt = smoothstep(-0.6, 0.6, inside) * (1.0 - smoothstep(0.8, 1.6, world_pos.y));
	float breakup = (value_noise(world_pos.xz * 1.7 + world_pos.y) - 0.5) * 0.3;
	float snow = smoothstep(snow_from, snow_from + snow_softness, world_normal.y + breakup);
	snow = max(snow, snow_full) * snow_amount * (1.0 - melt);
	ALBEDO = mix(graded, snow_color, snow);
	ROUGHNESS = 1.0;
	EMISSION = glow_color * glow_energy * step(glow_threshold, luma);
}
