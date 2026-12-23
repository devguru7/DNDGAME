shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Streaks that run along the sheet: wind, a wall of it, a shaft of light.
uniform vec4 tint : source_color = vec4(0.8, 0.93, 0.96, 1.0);
uniform float speed = 1.0;
uniform float lines = 18.0;
uniform float base = 0.10;
uniform float strength = 1.0;

void fragment() {
	float column = floor(UV.x * lines);
	float r = fract(sin(column * 12.9898 + 4.1) * 43758.5453);
	float run = fract(UV.y * 1.6 - TIME * speed * (0.55 + 0.9 * r) + r * 7.0);
	float streak = smoothstep(0.0, 0.25, run) * smoothstep(0.85, 0.35, run);
	float thin = smoothstep(0.5, 0.12, abs(fract(UV.x * lines) - 0.5));
	float ends = smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.82, UV.y);
	ALBEDO = tint.rgb;
	ALPHA = clamp(strength * ends * (base + 0.55 * streak * thin * (0.4 + 0.6 * r)), 0.0, 1.0);
}
