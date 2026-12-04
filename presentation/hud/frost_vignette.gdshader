shader_type canvas_item;
// Icy edges that close in as the player gets colder. intensity 0..1 is set by the HUD.

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 frost_color : source_color = vec4(0.78, 0.9, 1.0, 1.0);

void fragment() {
	float edge = smoothstep(0.42, 0.8, length(UV - vec2(0.5)) * 1.2);
	COLOR = vec4(frost_color.rgb, edge * intensity);
}
