shader_type spatial;
// Stone and planks drawn from the place in the world: no textures and no seams between
// neighbouring boxes. 0 — wall blocks, 1 — floor slabs, 2 — planks across x, 3 — round tower.
uniform vec4 base : source_color = vec4(0.4, 0.42, 0.45, 1.0);
uniform int style = 0;
uniform vec2 center = vec2(0.0);

varying vec3 place;
varying vec3 face;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 size = vec2(1.15, 0.48);
	vec2 at;
	if (style == 3) {
		at = vec2(atan(place.z - center.y, place.x - center.x) * 5.8, place.y);
		size = vec2(1.24, 0.62);
	} else if (abs(face.y) > 0.6) {
		at = place.xz;
		size = style == 2 ? vec2(0.42, 3.1) : vec2(2.0, 1.5);
		if (style == 0) size = vec2(1.15, 0.8);
	} else {
		at = vec2(dot(place.xz, vec2(-face.z, face.x)), place.y);
		if (style == 2) size = vec2(2.4, 0.3);
	}
	vec2 grid = at / size;
	if (style == 2 && abs(face.y) > 0.6) {
		grid.y += 0.37 * hash(vec2(floor(grid.x), 7.0));
	} else {
		grid.x += 0.5 * mod(floor(grid.y), 2.0);
	}
	vec2 cell = floor(grid);
	vec2 inside = fract(grid);
	vec2 edge = min(inside, 1.0 - inside) * size; // metres to the joint
	vec2 blur = fwidth(at);
	float close = clamp(1.0 - max(blur.x, blur.y) * 5.0, 0.0, 1.0); // far joints melt instead of flickering
	float joint = 1.0 - smoothstep(0.012, 0.03 + max(blur.x, blur.y), min(edge.x, edge.y));
	float tone = 0.86 + 0.26 * hash(cell + 3.0);
	vec3 color = base.rgb * mix(0.99, tone, max(close, 0.35));
	color *= 1.0 - joint * 0.42 * close;
	if (style != 2) {
		float damp = (1.0 - smoothstep(-0.3, 1.1, place.y)) * (abs(face.y) > 0.6 ? 0.0 : 1.0);
		color = mix(color, color * vec3(0.66, 0.80, 0.66), damp * 0.7); // sea damp at the foot of a wall
	}
	ALBEDO = color;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
