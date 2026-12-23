shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled;
// Magical darkness from outside. Seen by its maker it is only smoked glass.
uniform vec4 tint : source_color = vec4(0.4, 1.0, 0.8, 1.0);
uniform float clear = 0.0; // 1 for eyes the darkness does not stop
uniform float grown = 1.0;
varying vec3 place;

void vertex() {
	place = VERTEX;
	VERTEX += NORMAL * 0.10 * sin(VERTEX.y * 3.1 + TIME * 1.3) * sin(VERTEX.x * 2.3 - TIME * 0.9);
}

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float smoke = sin(place.y * 2.6 + TIME * 0.7 + 1.6 * sin(place.x * 1.7 + TIME * 0.4)) * sin(place.z * 2.1 - TIME * 0.5);
	vec3 dark = vec3(0.012, 0.014, 0.024) + tint.rgb * 0.05 * max(smoke, 0.0) + tint.rgb * 0.16 * pow(rim, 5.0);
	ALBEDO = mix(dark, tint.rgb * 0.35, clear * 0.5);
	ALPHA = grown * mix(1.0, 0.10 + 0.5 * pow(rim, 3.0) + 0.06 * max(smoke, 0.0), clear);
}
