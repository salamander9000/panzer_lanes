shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_opaque;
// Cliffs (game/view/cliff_mesh.gd): rock triplanar on the sides, a grass / rock mix on the (uneven) top, a darker foot. World-space
// projection, so the mesh needs no UVs for the textures. Tiles, tint and the grass share come from data/view/world.json `map.cliff`; the
// rock and grass textures are the terrain's layers (`map.terrain.layers`). Includes the fair-view fade (a cliff top is the tallest prop of all).
// Mesh data: UV.x = metres below the top of the wall's tier (0 on tops and shelves), UV.y = a per-island seed 0..1 (hue, texture offset).
// Look-study switches (all 0 = the plain look): rock2 = a second, layered limestone blended in by macro noise; island = per-island hue /
// texture offset / flatter top light; spill = grass running down the face from the rim as a ragged lip; face_patch = grass patches on the
// faces; foot_dirt = a dirt-coloured foot.
#include "res://game/view/shaders/fair_view.gdshaderinc"

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock2_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock2_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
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
uniform vec4 rock2_misc = vec4(0.0, 13.0, 40.0, 0.5);   // most rock2 (0 = off), its tile m, macro noise scale m of the blend, blend threshold
uniform vec4 island = vec4(0.0, 0.0, 0.0, 0.0);         // hue variation, texture offset per island (m), top light flattening, -
uniform vec4 spill = vec4(0.0, 1.8, 1.2, 0.0);          // grass from the rim down the face: strength, reach m, ragged m, -
uniform vec4 face_patch = vec4(0.0, 9.0, 0.6, 5.0);     // grass patches on the faces: strength, noise scale m, threshold, reach m below the rim
uniform vec4 foot_dirt = vec4(0.30, 0.24, 0.17, 0.0);   // colour, share at the very foot (0 = off)

varying vec3 w_pos;
varying vec3 w_nrm;
varying vec2 isl;   // uv.x metres below the tier top, uv.y island seed

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	isl = UV;
}

// whiteout blend of the three projected normals, in world space
vec3 tri_normal(sampler2D tex, vec3 p, float s, vec3 n, vec3 bw, float ns) {
	vec3 tx = (texture(tex, p.zy / s).xyz * 2.0 - 1.0);
	vec3 ty = (texture(tex, p.xz / s).xyz * 2.0 - 1.0);
	vec3 tz = (texture(tex, p.xy / s).xyz * 2.0 - 1.0);
	tx.xy *= ns;
	ty.xy *= ns;
	tz.xy *= ns;
	tx.z = sqrt(max(0.0, 1.0 - dot(tx.xy, tx.xy)));
	ty.z = sqrt(max(0.0, 1.0 - dot(ty.xy, ty.xy)));
	tz.z = sqrt(max(0.0, 1.0 - dot(tz.xy, tz.xy)));
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z);
}

vec3 tri_albedo(sampler2D tex, vec3 p, float s, vec3 bw) {
	return texture(tex, p.zy / s).rgb * bw.x + texture(tex, p.xz / s).rgb * bw.y + texture(tex, p.xy / s).rgb * bw.z;
}

// noise on a wall: two samples along the face diagonals and the height (no stretched streaks on any wall direction)
float face_noise(vec3 p, float s) {
	float a = texture(macro_tex, vec2(p.x + p.z, p.y * 2.2) / s).r;
	float b = texture(macro_tex, vec2(p.x - p.z, p.y * 2.2) / s + vec2(0.37, 0.61)).r;
	return (0.5 * (a + b) - 0.5) * macro_gain * 1.4 + 0.5;
}

void fragment() {
	if (fair_view_hidden(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX)) {
		discard;
	}
	vec3 n = normalize(w_nrm);
	vec3 bw = pow(abs(n), vec3(rock_misc.z));
	bw /= bw.x + bw.y + bw.z;
	float s = rock_misc.x;
	vec3 pp = w_pos + vec3(isl.y * 17.3, isl.y * 9.1, isl.y * 5.7) * island.y;   // per-island texture offset (the cracks stop lining up)
	vec3 rock = tri_albedo(rock_albedo, pp, s, bw);
	float s2 = s * rock_detail.x;   // the same rock at another scale and offset, as a brightness ratio: the cracks no longer repeat in step
	vec3 rock2 = texture(rock_albedo, pp.zy / s2 + vec2(0.31, 0.17)).rgb * bw.x + texture(rock_albedo, pp.xz / s2 + vec2(0.57, 0.83)).rgb * bw.y
			+ texture(rock_albedo, pp.xy / s2 + vec2(0.13, 0.46)).rgb * bw.z;
	rock *= mix(1.0, clamp(dot(rock2, vec3(0.3333)) / 0.43, 0.6, 1.5), rock_detail.y);   // 0.43 = the mean of the rock albedo

	float ns = rock_misc.y;
	vec3 wn = tri_normal(rock_normal, pp, s, n, bw, ns);

	// the second rock (layered limestone, strata horizontal) where a macro noise says so
	if (rock2_misc.x > 0.0) {
		float mw = rock2_misc.x * smoothstep(rock2_misc.w - 0.15, rock2_misc.w + 0.15, face_noise(pp + vec3(31.0, 0.0, 17.0), rock2_misc.z));
		vec3 r2 = tri_albedo(rock2_albedo, pp, rock2_misc.y, bw);
		rock = mix(rock, r2, mw);
		wn = normalize(mix(wn, tri_normal(rock2_normal, pp, rock2_misc.y, n, bw, ns), mw));
	}

	// top: grass patches where a noise says so
	float top = smoothstep(top_misc.z, min(top_misc.z + 0.25, 1.0), n.y);
	float gn = (texture(macro_tex, w_pos.xz / top_misc.y).r - 0.5) * macro_gain + 0.5;
	float grass_k = top * (1.0 - top_rock_max * (1.0 - smoothstep(1.0 - top_misc.x - 0.3, 1.0 - top_misc.x + 0.3, gn)));
	vec3 grass = texture(grass_albedo, pp.xz / grass_scale_m).rgb * grass_tint;
	if (spill.x > 0.0 || face_patch.x > 0.0) {
		// grass on the walls: a ragged lip down from the rim, patches below it
		float fn = face_noise(w_pos, face_patch.y);
		float wall_k = 0.0;
		if (spill.x > 0.0) {
			float d = isl.x + (face_noise(w_pos + vec3(7.0, 0.0, 3.0), spill.y * 3.0) - 0.5) * 2.0 * spill.z;
			wall_k = spill.x * (1.0 - smoothstep(0.15 * spill.y, spill.y, d));
		}
		if (face_patch.x > 0.0) {
			wall_k = max(wall_k, face_patch.x * smoothstep(face_patch.z - 0.12, face_patch.z + 0.12, fn)
					* (1.0 - smoothstep(0.0, face_patch.w, isl.x)));
		}
		vec3 grass_wall = texture(grass_albedo, vec2(w_pos.x + w_pos.z * 0.7, w_pos.y * 1.15) / grass_scale_m).rgb * grass_tint;
		grass = mix(grass_wall, grass, smoothstep(0.35, 0.8, n.y));
		grass_k = max(grass_k, wall_k * (1.0 - smoothstep(0.86, 0.97, n.y)));   // down to the very top: no bare fringe on the rounded rim
	}
	vec3 hue = mix(vec3(1.0), mix(vec3(1.07, 1.0, 0.88), vec3(0.92, 0.98, 1.07), isl.y), island.x);   // warmer .. cooler rock per island
	vec3 col = mix(rock * tint * COLOR.rgb * hue, grass, grass_k);
	col *= mix(1.0 - rock_misc.w, 1.0, smoothstep(0.0, top_misc.w, w_pos.y));   // dark foot, a cheap contact shadow
	if (foot_dirt.a > 0.0) {
		float fd = foot_dirt.a * (1.0 - smoothstep(0.0, top_misc.w * 0.9, w_pos.y))
				* mix(0.45, 1.0, smoothstep(0.1, 0.9, face_noise(w_pos + vec3(3.0, 0.0, 11.0), 9.0)));   // a soft band, no mottle
		col = mix(col, foot_dirt.rgb, fd * (1.0 - top));
	}

	if (island.z > 0.0) {   // the top lit as a smooth surface: no radial fan of the triangulation
		wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), island.z * top));
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
