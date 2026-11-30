shader_type canvas_item;
// Fog of war: blurs the raw sight mask once per mask update (1 + 6 + 6 taps on two rings, half and full radius, the outer ring
// turned by 30 degrees) so the screen pass needs a single tap for the soft edge. Pure drawing.

uniform sampler2D src : filter_linear, repeat_disable;
uniform float radius_px = 4.0;
uniform vec2 texel = vec2(0.001, 0.001);

void fragment() {
	float sum = texture(src, UV).r * 1.5;
	for (int i = 0; i < 6; i++) {
		float a = float(i) * 1.0471976;
		vec2 d = vec2(cos(a), sin(a)) * radius_px * 0.5;
		vec2 e = vec2(cos(a + 0.5235988), sin(a + 0.5235988)) * radius_px;
		sum += texture(src, UV + d * texel).r + texture(src, UV + e * texel).r;
	}
	COLOR = vec4(vec3(sum / 13.5), 1.0);
}
