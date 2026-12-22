shader_type spatial;
render_mode shadows_disabled;
uniform vec4 deep : source_color = vec4(0.07, 0.20, 0.28, 1.0);
uniform vec4 crest : source_color = vec4(0.30, 0.50, 0.56, 1.0);

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float swell(vec2 p) {
	return sin(p.x * 0.55 + TIME * 0.7) * 0.5 + sin(p.y * 0.8 - TIME * 0.55 + p.x * 0.3) * 0.35 + sin((p.x + p.y) * 1.7 + TIME * 1.1) * 0.15;
}

void fragment() {
	float far = clamp(length(place - CAMERA_POSITION_WORLD) / 90.0, 0.0, 1.0);
	float h = swell(place.xz);
	float line = smoothstep(0.62, 0.8, h) * (1.0 - far);
	ALBEDO = mix(deep.rgb, crest.rgb, (0.18 + 0.22 * h) * (1.0 - far) + far * 0.3 + line * 0.45);
	ROUGHNESS = 0.55;
	SPECULAR = 0.2;
}
