shader_type canvas_item;
// Затемнение краёв при ранении и зерно при облучении.

uniform float hurt = 0.0;
uniform float rad = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float edge = smoothstep(0.45, 1.35, length(p * vec2(0.92, 1.0)));
	vec3 col = vec3(0.30, 0.02, 0.01);
	float a = edge * hurt;
	float n = fract(sin(dot(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 24.0) * 7.31, vec2(12.9898, 78.233))) * 43758.5453);
	float g = step(0.965 - 0.05 * rad, n) * rad * (0.10 + 0.35 * edge);
	if (g > 0.0) {
		col = mix(col, vec3(0.75, 0.85, 0.45), g / (a + g));
		a = a + g * (1.0 - a);
	}
	COLOR = vec4(col, a);
}
