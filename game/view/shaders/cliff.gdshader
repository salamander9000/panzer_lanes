shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_opaque;
// Cliffs (game/view/cliff_mesh.gd): rock triplanar on the sides, a grass / rock mix on the (uneven) top, a darker foot. World-space
// projection, so the mesh needs no UVs. Tiles, tint and the grass share come from data/view/world.json `map.cliff`; the rock and grass
// textures are the terrain's layers (`map.terrain.layers`). Includes the fair-view fade (a cliff top is the tallest prop of all).
#include "res://game/view/shaders/fair_view.gdshaderinc"

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 rock_misc = vec4(6.0, 1.0, 4.0, 0.25);   // rock tile m, normal strength, triplanar sharpness, foot darkening
uniform vec4 top_misc = vec4(0.6, 14.0, 0.6, 3.0);    // grass share on the top, noise scale m, normal.y where the top starts, foot height m
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 rock_detail = vec2(0.37, 0.6);   // a second, finer scale of the rock multiplied in (ratio of the tile, strength): hides the repeat
uniform float top_rock_max = 0.45;   // the most rock that shows through the grass on the top (0 = all grass)
uniform float grass_scale_m = 5.0;
uniform vec3 grass_tint : source_color = vec3(1.0);
uniform float macro_gain = 3.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (fair_view_hidden(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX)) {
		discard;
	}
	vec3 n = normalize(w_nrm);
	vec3 bw = pow(abs(n), vec3(rock_misc.z));
	bw /= bw.x + bw.y + bw.z;
	float s = rock_misc.x;
	vec3 rock = texture(rock_albedo, w_pos.zy / s).rgb * bw.x + texture(rock_albedo, w_pos.xz / s).rgb * bw.y
			+ texture(rock_albedo, w_pos.xy / s).rgb * bw.z;
	float s2 = s * rock_detail.x;   // the same rock at another scale and offset, as a brightness ratio: the cracks no longer repeat in step
	vec3 rock2 = texture(rock_albedo, w_pos.zy / s2 + vec2(0.31, 0.17)).rgb * bw.x + texture(rock_albedo, w_pos.xz / s2 + vec2(0.57, 0.83)).rgb * bw.y
			+ texture(rock_albedo, w_pos.xy / s2 + vec2(0.13, 0.46)).rgb * bw.z;
	rock *= mix(1.0, clamp(dot(rock2, vec3(0.3333)) / 0.43, 0.6, 1.5), rock_detail.y);   // 0.43 = the mean of the rock albedo

	// whiteout blend of the three projected normals, in world space, then into view space
	float ns = rock_misc.y;
	vec3 tx = (texture(rock_normal, w_pos.zy / s).xyz * 2.0 - 1.0);
	vec3 ty = (texture(rock_normal, w_pos.xz / s).xyz * 2.0 - 1.0);
	vec3 tz = (texture(rock_normal, w_pos.xy / s).xyz * 2.0 - 1.0);
	tx.xy *= ns;
	ty.xy *= ns;
	tz.xy *= ns;
	tx.z = sqrt(max(0.0, 1.0 - dot(tx.xy, tx.xy)));
	ty.z = sqrt(max(0.0, 1.0 - dot(ty.xy, ty.xy)));
	tz.z = sqrt(max(0.0, 1.0 - dot(tz.xy, tz.xy)));
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	vec3 wn = normalize(tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z);

	// top: grass patches where a noise says so
	float top = smoothstep(top_misc.z, min(top_misc.z + 0.25, 1.0), n.y);
	float gn = (texture(macro_tex, w_pos.xz / top_misc.y).r - 0.5) * macro_gain + 0.5;
	float grass_k = top * (1.0 - top_rock_max * (1.0 - smoothstep(1.0 - top_misc.x - 0.3, 1.0 - top_misc.x + 0.3, gn)));
	vec3 grass = texture(grass_albedo, w_pos.xz / grass_scale_m).rgb * grass_tint;
	vec3 col = mix(rock * tint * COLOR.rgb, grass, grass_k);
	col *= mix(1.0 - rock_misc.w, 1.0, smoothstep(0.0, top_misc.w, w_pos.y));   // dark foot, a cheap contact shadow

	ALBEDO = col;
	ROUGHNESS = roughness;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
