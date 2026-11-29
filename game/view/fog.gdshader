shader_type spatial;
// Fog of war (ADR 0016 amendment): a full-screen pass that darkens everything whose ground position is outside what the player's
// team sees. The world position of each pixel comes from the depth buffer (so houses, wrecks and tanks are dimmed too, by the
// map position they stand on); `mask` is the world-aligned picture of the sim's sight shapes (white = seen). The mask is read
// through a small disc of taps for the soft edge. Pure drawing: the shapes are the sim's (VisionShape).
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 world_min = vec2(-100.0, -100.0);
uniform vec2 world_size = vec2(200.0, 200.0);
uniform vec3 fog_color : source_color = vec3(0.02, 0.03, 0.07);
uniform float strength : hint_range(0.0, 1.0) = 0.6;
uniform float soft_m = 2.0;
// blinded viewer: (x, z, radius) of the circle that masks the picture; radius < 0 = off
uniform vec3 blind = vec3(0.0, 0.0, -1.0);

float seen_at(vec2 xz) {
	vec2 uv = (xz - world_min) / world_size;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return textureLod(mask, uv, 0.0).r;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	if (depth <= 0.0) {
		discard;   // sky / beyond the far plane: nothing to dim
	}
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec2 xz = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xz;
	float r = soft_m * 0.5;
	float s = seen_at(xz);
	if (soft_m > 0.0) {
		// 1 + 6 + 6 taps on two rings (half and full radius), the outer ring turned by 30 degrees
		float sum = s * 1.5;
		float wsum = 1.5;
		for (int i = 0; i < 6; i++) {
			float a = float(i) * 1.0471976;
			vec2 d = vec2(cos(a), sin(a));
			vec2 e = vec2(cos(a + 0.5235988), sin(a + 0.5235988));
			sum += seen_at(xz + d * r * 0.5) + seen_at(xz + e * r);
			wsum += 2.0;
		}
		s = smoothstep(0.1, 0.9, sum / wsum);
	}
	if (blind.z >= 0.0) {
		s *= 1.0 - smoothstep(blind.z - r, blind.z + r, distance(xz, blind.xy));
	}
	ALBEDO = fog_color;
	ALPHA = strength * (1.0 - s);
}
