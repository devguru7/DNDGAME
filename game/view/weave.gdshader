shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// The hypnotic pattern: petals and rings that turn against each other.

uniform float strength = 1.0;
uniform float turn = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float petals = sin(a * 6.0 + r * 11.0 - TIME * 2.6 * turn);
	float rings = sin(a * 4.0 - r * 17.0 + TIME * 1.9 * turn);
	vec3 ink = mix(vec3(0.93, 0.36, 0.72), vec3(0.26, 0.70, 1.0), petals * 0.5 + 0.5);
	ink = mix(ink, vec3(1.0, 0.84, 0.32), smoothstep(0.35, 0.95, rings));
	float square = max(abs(p.x), abs(p.y));
	float edge = smoothstep(1.0, 0.97, square);
	float rim = smoothstep(0.93, 0.97, square) * edge;
	float line = smoothstep(0.25, 0.85, abs(petals)) * 0.55 + smoothstep(0.6, 0.95, abs(rings)) * 0.35;
	ALBEDO = ink;
	ALPHA = clamp(strength * edge * max(line, rim * 0.9), 0.0, 1.0);
}
