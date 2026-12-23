shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
// Space that gives way: whatever is behind the shape is seen bent, as through thick glass.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 tint : source_color = vec4(0.4, 1.0, 0.8, 1.0);
uniform float power = 0.09; // how far the picture is dragged
uniform float strength = 1.0; // 0 when it has straightened again

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float wave = 0.8 + 0.2 * sin(rim * 9.0 - TIME * 9.0);
	vec2 drag = NORMAL.xy * power * wave * strength;
	vec3 behind = texture(screen, clamp(SCREEN_UV - drag, vec2(0.002), vec2(0.998))).rgb;
	ALBEDO = behind * (1.0 - 0.35 * rim * strength) + tint.rgb * pow(rim, 4.0) * 0.8 * strength;
	ALPHA = smoothstep(0.0, 0.15, strength);
}
