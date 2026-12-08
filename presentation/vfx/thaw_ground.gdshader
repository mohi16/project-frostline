shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Snow outside the frost line, thawed earth and grass inside, a ragged slush band and frost glints at
// the edge. Thawed circles are set every frame by thaw_ground.gd. 13B: the ground mesh (Terrain)
// carries a snow relief in its heights; it melts flat across the slush band, and steep hill faces
// beyond the walls show rock.

#include "res://presentation/art/thaw.gdshaderinc"

uniform vec3 snow_color : source_color = vec3(0.9, 0.94, 0.98);
uniform vec3 slush_color : source_color = vec3(0.66, 0.72, 0.74);
uniform vec3 earth_color : source_color = vec3(0.36, 0.29, 0.21);
uniform vec3 grass_color : source_color = vec3(0.33, 0.43, 0.24);
uniform vec3 frost_color : source_color = vec3(0.8, 0.92, 1.0);
uniform vec3 rock_color : source_color = vec3(0.29, 0.33, 0.39);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float left = snow_left(origin.xz);
	VERTEX.y *= left;
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, left));
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float d = thaw_edge(world_pos.xz);
	vec3 ground = mix(earth_color, grass_color, smoothstep(0.35, 0.75, thaw_noise(world_pos.xz * 0.3)));
	vec3 outside = mix(snow_color, slush_color, smoothstep(-THAW_SLUSH, 0.0, d));
	// Steep faces (hills and cliffs beyond the walls) shed their snow.
	outside = mix(outside, rock_color, smoothstep(0.82, 0.62, world_normal.y));
	float thaw = smoothstep(0.0, 0.6, d);
	vec3 color = mix(outside, ground, thaw);
	// Frost glints in the snow just beyond the slush band: small round sparkles, not cells.
	float glint_band = smoothstep(-THAW_SLUSH * 3.0, -THAW_SLUSH, d) * (1.0 - smoothstep(-THAW_SLUSH, -THAW_SLUSH * 0.5, d));
	vec2 cell = world_pos.xz * 6.0;
	float sparkle = step(0.93, thaw_hash(floor(cell))) * (1.0 - smoothstep(0.12, 0.28, length(fract(cell) - 0.5)));
	color = mix(color, frost_color, sparkle * glint_band * 0.8);
	ALBEDO = color;
	ROUGHNESS = mix(1.0, 0.9, thaw);
}
