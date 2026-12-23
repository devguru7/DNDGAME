shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled;
// Fog, sleet and stench from outside: a ball nobody sees through. For the master and for
// whoever stands inside it is only a haze.
uniform vec4 tint : source_color = vec4(0.8, 0.86, 0.92, 1.0);
uniform vec4 deep : source_color = vec4(0.55, 0.62, 0.70, 1.0);
uniform float clear = 0.0;
uniform float grown = 1.0;
uniform float pace = 1.0;
varying vec3 place;

void vertex() {
	place = VERTEX;
	VERTEX += NORMAL * 0.35 * sin(VERTEX.y * 1.3 + TIME * 0.5 * pace) * sin(VERTEX.x * 1.1 - TIME * 0.4 * pace);
}

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float a = sin(place.y * 1.7 + TIME * 0.35 * pace + 1.8 * sin(place.x * 0.9 + TIME * 0.22 * pace));
	float b = sin(place.z * 1.5 - TIME * 0.3 * pace + 1.5 * sin(place.y * 1.2 - TIME * 0.18 * pace));
	float puff = 0.5 + 0.25 * a + 0.25 * b;
	ALBEDO = mix(deep.rgb, tint.rgb, smoothstep(0.1, 0.9, puff));
	ALPHA = grown * mix(0.98 - 0.35 * pow(rim, 4.0), 0.10 + 0.16 * puff + 0.25 * pow(rim, 3.0), clear);
}
