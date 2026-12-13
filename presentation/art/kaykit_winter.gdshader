shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Phase 13A: one material for every KayKit environment model (ART_DIRECTION.md). Samples the pack's
// gradient atlas, grades it toward the winter palette (less saturation, greens pulled to teal, cool
// tint), and lays snow on upward faces. Snow melts off inside thawed circles (same data as the ground
// shader), so props agree with the frost line.

#include "res://presentation/art/thaw.gdshaderinc"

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
// 13B: decoration standing on the snow relief (MultiMesh, INSTANCE_CUSTOM.r = relief height at its
// origin) sinks with the relief as it thaws.
uniform bool on_relief = false;
// Warm emissive parts of the atlas (lantern glass, embers): brightness above this glows.
uniform float glow_threshold : hint_range(0.0, 1.0) = 1.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.62, 0.25);
uniform float glow_energy = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	if (on_relief) {
		vec3 origin = MODEL_MATRIX[3].xyz;
		VERTEX.y -= INSTANCE_CUSTOM.r * (1.0 - snow_left(origin.xz)) / length(MODEL_MATRIX[1].xyz);
	}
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
	float inside = thaw_inside(world_pos.xz);
	// Only what lies on the thawed ground melts: roofs and pine tops keep their snow.
	float melt = smoothstep(-0.6, 0.6, inside) * (1.0 - smoothstep(0.8, 1.6, world_pos.y));
	float breakup = (thaw_noise(world_pos.xz * 1.7 + world_pos.y) - 0.5) * 0.3;
	float snow = smoothstep(snow_from, snow_from + snow_softness, world_normal.y + breakup);
	snow = max(snow, snow_full) * snow_amount * (1.0 - melt);
	ALBEDO = mix(graded, snow_color, snow);
	ROUGHNESS = 1.0;
	EMISSION = glow_color * glow_energy * step(glow_threshold, luma);
}
