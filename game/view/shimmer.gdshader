shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back;
// Ambush shimmer: laid over the tank meshes as material_overlay (TankView.set_shimmer). Numbers: data/view/models.json `shimmer`.

uniform vec4 shimmer_color : source_color = vec4(0.55, 0.8, 1.0, 1.0);
uniform float rim_power = 2.5;
uniform float rim_strength = 0.5;
uniform float band_scale_per_m = 5.0;
uniform float band_speed_mps = 0.6;
uniform float band_strength = 0.2;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	float phase = (world_pos.y + 0.35 * (world_pos.x + world_pos.z)) * band_scale_per_m - TIME * band_speed_mps * band_scale_per_m;
	float band = smoothstep(0.55, 1.0, 0.5 + 0.5 * sin(phase * 6.2831853));
	ALBEDO = shimmer_color.rgb;
	ALPHA = clamp(rim * rim_strength + band * band_strength, 0.0, 1.0);
}
