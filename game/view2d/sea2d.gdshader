shader_type canvas_item;
// Water of docs/2d/ART.md: a tile of a metre in two frames. Every tile goes over to the other one at a time of its own, or the whole sea would blink.

const float SIDE = 16.0;
uniform float beat = 0.7; // seconds of a frame

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 cell = floor(at / SIDE);
	float own = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453) * 2.0;
	float frame = mod(floor(TIME / beat + own), 2.0);
	COLOR = texelFetch(TEXTURE, ivec2(floor(at - cell * SIDE) + vec2(frame * SIDE, 0.0)), 0);
}
