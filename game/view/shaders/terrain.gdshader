shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_opaque;
// The terrain of a map (game/view/terrain_view.gd): ONE flat mesh over the map and its outer margin, textured from a splat map that
// is rasterised from the map data at load (game/view/terrain_splat.gd): which of 8 tiled ground layers lies where, plus the water depth.
// Everything tunable is a uniform filled from data/view/world.json `map.terrain` / `map.water_shader`; nothing is hand painted.
//
// Layers (index = shader order = TerrainSplat.LAYERS): 0 grass (the rest), 1 field, 2 dirt, 3 mud, 4 road, 5 forest floor, 6 village
// ground, 7 rock. splat_a = field, dirt, mud, road; splat_b = forest, village, rock, water depth (alpha).
//
// How it avoids the "polygon" look: the splat is sampled at a noise-offset position (borders wobble by edge_distort_m), the soft
// part of every border is broken up by noise (edge_breakup), every layer tiles in world space (scale_m per tile, aniso mip filter)
// and a tiling macro noise darkens / lightens big areas so the repeat does not show. Grass patches turn into dirt by a second noise.
// Water is drawn here too (no second mesh, no z-fight, soft shore for free): from the depth channel, a shallow / deep colour, two
// scrolled ripple normals, foam along the shore; shallow water (a ford) is partly see-through so the road bed shows.
//
// Look-study options (all off by default = the shader as it was; data: map.terrain.road / hblend / meadow / detail / macro.mid_*):
//  - road structure from splat_c (TerrainSplat picture C: distance and direction from the road's centre line): two wheel ruts (colour +
//    bump), a worn centre strip with grass tufts, a second, fainter rut pair on wide lane roads, dust variation along the road;
//  - height blend: layer weights are scaled by exp(k * h) with h = the layer texel's relative luminance + noise, so a border follows the
//    texture (stones poke out of grass, grass tufts into the road) instead of a smooth fade;
//  - meadow: the grass drifts between a dry and a lush tint at two scales; a third macro brightness scale;
//  - detail normal: a fine tiling bump normal added on top, faded out with the camera distance.
//
// Cost: the layer reads sit in `if (weight > eps)` branches (textureGrad, so the derivatives stay valid), a pixel usually blends 1-3.

uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform sampler2D splat_b : filter_linear, repeat_disable;
uniform vec4 splat_rect = vec4(-100.0, -100.0, 200.0, 200.0);   // origin x, z and size x, z (metres) of the splat
uniform vec2 water_shore = vec2(0.07, 0.2);                       // water depth where the shore starts / is fully water
uniform sampler2D splat_c_kind : filter_nearest, repeat_disable;   // picture C unfiltered: the kind byte (A) and whether there is a road (R) must not be interpolated, or the border between two kinds shows the kind in between as a thin line
uniform sampler2D splat_c : filter_linear, repeat_disable;       // road centre line: R = 1 - distance / max (0 = none), GB = away direction, A = lane

uniform sampler2D alb_0 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_1 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_3 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_4 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_5 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_6 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_7 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_0 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_1 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_2 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_3 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_4 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_5 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_6 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_7 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// per layer: layer_a = tint rgb + saturation; layer_b = brightness, contrast, scale_m (metres per tile), normal strength
uniform vec4 layer_a[8];
uniform vec4 layer_b[8];
uniform float layer_rough[8];
uniform float layer_detail[8];   // 1 = the texture as is; > 1 pushes the texels away from the layer's mean colour (more detail), < 1 flattens them

uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;   // grey, ~0.5 +- 0.12, tiles
uniform float macro_scale_m = 170.0;
uniform float macro_gain = 3.5;           // brings the noise to about +-0.5
uniform float macro_strength = 0.3;       // brightness variation of big areas
uniform float macro_detail_scale_m = 29.0;
uniform float macro_detail_strength = 0.15;
uniform float edge_scale_m = 13.0;
uniform float edge_distort_m = 3.0;
uniform float edge_breakup = 0.7;
uniform vec4 mask_warp = vec4(0.0, 1.6, 23.0, 5.0);    // field / mud / forest / village masks: noise amplitude (0 = off), sharpening of the ramp, two noise scales (m)
uniform vec4 patches = vec4(60.0, 0.56, 0.08, 0.65);   // scale_m, threshold, softness, strength of the dirt patches on grass
uniform vec4 grade = vec4(0.95, 1.0, 1.0, 0.0);        // global saturation, brightness, contrast
uniform vec3 outer_tint : source_color = vec3(0.5);     // multiplies the ground outside the map bounds

uniform vec4 road_a = vec4(0.0, 10.0, 1.15, 0.32);      // enabled, picture C max distance (m), rut position (m from the centre line), rut width (m)
uniform vec4 road_b = vec4(0.15, 9.0, 0.35, 0.07);      // rut wander (m), wander scale (m), rut break-up by noise, rut depth for the bump (m)
uniform vec4 road_c = vec4(0.55, 0.5, 3.0, 0.5);        // centre strip width (m), its strength, second rut pair position (m, lane roads only), its strength
uniform vec4 road_d = vec4(0.45, 0.0, 6.0, 0.0);        // rut darkening, dust variation of the road, its scale (m), wide-road edge wear
uniform vec4 road_e = vec4(1000.0, 2000.0, 1.0, 0.0);   // ruts fade from camera distance near to far (m) down to this share, rut width variation (fraction)
uniform vec4 street_cfg = vec4(0.0, 0.3, 0.35, 0.2);      // village streets (picture C kind ~0.39): enabled, share of the border distortion / of the noise break-up / of the height blend that stays (1 = like a road), kerb darkening
uniform vec4 main_cfg = vec4(0.0, 0.35, 0.25, 0.3);        // the main road (picture C kind ~0.71): enabled, share of the border distortion / noise break-up / height blend that stays (clean edges)
uniform vec4 main_misc = vec4(0.3, 0.55, 0.25, 0.0);       // rut strength share (subtle tracks), tint mix (pale compacted gravel), darker verge line at the edge
uniform vec3 main_tint = vec3(0.8, 0.74, 0.6);             // pale ochre-grey of the main road (linear multiplier of the layer's luminance)
uniform vec3 street_tint = vec3(0.5, 0.52, 0.55);          // dark grey stone of village streets
uniform vec4 street_misc = vec4(0.6, 0.25, 0.5, 0.5);      // tint mix, cobble contrast, cobble scale (m), share of the layer's own mottle that stays
uniform vec4 street_stone = vec4(0.0, 0.55, 0.1, 0.5);    // street cobble stones: cell (m, 0 = off), joint width (share of a cell), joint darkening, brightness variation per stone
uniform vec4 square_cfg = vec4(0.0, 0.9, 0.045, 0.4);     // the market square (kind byte between street and main road): enabled, stone cell (m), joint width (share of a cell), joint darkening
uniform vec4 square_misc = vec4(0.9, 0.15, 90.0, 190.0);  // tint mix, brightness variation per stone, pattern fade from camera distance near to far (m)
uniform vec3 square_tint = vec3(0.36, 0.33, 0.29);        // light warm stone of the square paving
uniform float square_cut = 0.45;                          // picture-C kind byte / 255 between street and square
uniform vec4 kind_cuts = vec4(0.2, 0.55, 0.85, 0.0);      // picture-C kind byte / 255 between road | street, street | main road, main road | lane (midpoints of `splat.track.kinds`)
uniform vec4 lane_cfg = vec4(0.8, 0.6, 0.6, 0.25);         // wave lanes (kind 255): share of the border distortion / noise break-up / height blend that stays, darker verge line at the edge
uniform float lane_on = 0.0;                               // 1 = lanes get that treatment (off: they are plain road)
uniform vec4 road_edge = vec4(1.0, 7.0, 0.0, 1.0);        // road borders (not streets): border distortion multiplier, scale (m) and amplitude (m) of a finer wobble, noise break-up multiplier: a road edge is not ruler-straight
uniform vec4 road_f = vec4(0.0, 11.0, 0.15, 0.0);       // rut gauge variation (m), its scale (m), the least rut strength where the noise breaks them up
uniform vec3 rut_tint = vec3(0.62, 0.55, 0.47);         // rut colour multiplier (linear)
uniform vec3 centre_tint = vec3(0.86, 1.0, 0.7);        // the worn centre strip's grass tuft tint (linear)
uniform vec4 hblend = vec4(0.0, 6.0, 0.0, 2.0);         // strength k (0 = smooth blend), relative-luminance gain, noise amplitude, noise scale (m)
uniform float layer_anti[8];                            // 1 = this layer gets the anti-tiling second sample
uniform vec4 antitile = vec4(0.0, 31.0, 0.78, 0.0);     // strength (0 = off), noise scale (m) of where the second sample shows, its tile size ratio
uniform float layer_hgain[8];                           // per layer multiplier of the height-blend luminance gain
uniform vec4 meadow = vec4(0.0, 40.0, 0.0, 9.0);        // strength 1, scale 1 (m), strength 2, scale 2 (m): dry / lush drift of the grass
uniform vec3 meadow_dry = vec3(1.1, 1.0, 0.8);          // grass tint where it is dry (linear multiplier)
uniform vec3 meadow_lush = vec3(0.92, 1.05, 0.96);      // grass tint where it is lush
uniform vec2 macro_mid = vec2(13.0, 0.0);               // a third macro brightness scale (m) and its strength
uniform sampler2D detail_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 detail_cfg = vec4(2.4, 0.0, 70.0, 180.0);  // scale (m per tile), strength (0 = off), fade starts (m from the camera), fully faded

uniform sampler2D water_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D water_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 water_shallow : source_color = vec4(0.2, 0.34, 0.33, 1.0);
uniform vec4 water_deep : source_color = vec4(0.09, 0.19, 0.22, 1.0);
uniform vec4 water_foam : source_color = vec4(0.55, 0.6, 0.55, 1.0);
uniform vec4 water_misc = vec4(11.0, 0.7, 0.22, 0.6);   // ripple scale_m, normal strength, roughness, specular
uniform vec4 water_misc2 = vec4(0.6, 0.96, 0.35, 0.18); // opacity shallow, opacity deep, foam amount, noise tint
uniform vec2 water_speed = vec2(0.22, 0.14);            // m/s

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

vec3 grade_layer(vec3 c, vec4 la, vec4 lb) {
	c *= la.rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, la.a);
	return max(mix(vec3(0.18), c, lb.y) * lb.x, vec3(0.0));
}

void add_layer(float w, float idx, sampler2D alb, sampler2D nrm, vec4 la, vec4 lb, float rough_i, float detail, float hgain, float anti, vec2 p, vec2 dpx,
		vec2 dpy, float hbm, inout vec3 col, inout vec2 nxy, inout float rough, inout float wsum) {
	if (w > 0.004) {
		vec2 q = p / lb.z;
		vec2 gx = dpx / lb.z;
		vec2 gy = dpy / lb.z;
		vec3 c = textureGrad(alb, q, gx, gy).rgb;
		vec2 n = textureGrad(nrm, q, gx, gy).rg;
		if (antitile.x > 0.0 && anti > 0.5) {   // a second sample, turned 90 degrees and a bit smaller, shows where a noise says so: the repeat breaks up
			float am = smoothstep(0.42, 0.58, texture(macro_tex, p / antitile.y + vec2(0.37 * idx, 0.11 * idx + 0.2)).r) * antitile.x;
			if (am > 0.01) {
				vec2 q2 = vec2(-q.y, q.x) * antitile.z + vec2(0.31, 0.57);
				vec2 g2x = vec2(-gx.y, gx.x) * antitile.z;
				vec2 g2y = vec2(-gy.y, gy.x) * antitile.z;
				c = mix(c, textureGrad(alb, q2, g2x, g2y).rgb, am);
				vec2 n2 = textureGrad(nrm, q2, g2x, g2y).rg - vec2(0.5);
				n = mix(n, vec2(0.5) + vec2(n2.y, -n2.x), am);   // the normal turned back
			}
		}
		vec3 m = textureLod(alb, vec2(0.0), 9.0).rgb;   // the layer's mean colour (the 2x2 mip)
		c = max(m + (c - m) * detail, vec3(0.0));
		if (hblend.x > 0.0) {   // height blend: the texel's luminance (and noise) decides who wins where two layers meet
			float rel = dot(c, vec3(0.2126, 0.7152, 0.0722)) / max(dot(m, vec3(0.2126, 0.7152, 0.0722)), 0.01) - 1.0;
			float nz = texture(macro_tex, p / hblend.w + vec2(idx * 0.173, idx * 0.311)).r - 0.5;
			w *= exp(hblend.x * hbm * (rel * hblend.y * hgain + nz * macro_gain * hblend.z));
		}
		col += w * grade_layer(c, la, lb);
		nxy += w * (vec2(0.5) + (n - vec2(0.5)) * lb.w);
		rough += w * rough_i;
		wsum += w;
	}
}

void fragment() {
	vec2 p = world_xz;
	vec2 dpx = dFdx(p);
	vec2 dpy = dFdy(p);

	// macro noise (tiling, a few cycles per tile) at three scales: big areas, a finer one, and the border distortion
	float mn_big = (texture(macro_tex, p / macro_scale_m).r - 0.5) * macro_gain;
	float mn_det = (texture(macro_tex, p / macro_detail_scale_m + vec2(0.37, 0.71)).r - 0.5) * macro_gain;
	vec2 off = vec2(texture(macro_tex, p / edge_scale_m).r - 0.5, texture(macro_tex, p / edge_scale_m + vec2(0.5, 0.23)).r - 0.5)
			* (macro_gain * 2.0 * edge_distort_m);
	float nb = (texture(macro_tex, p / (edge_scale_m * 0.41) + vec2(0.13, 0.57)).r - 0.5) * macro_gain;

	vec2 uv0 = (p - splat_rect.xy) / splat_rect.zw;
	float street = 0.0;   // a village street (kind byte ~100 of picture C): a crisp-ish edge, no ruts, a kerb, dark stone
	float mainr = 0.0;    // the main road (kind ~180): pale gravel, clean edge, subtle tracks
	float lanek = 0.0;    // a wave lane (kind 255): a road with a defined edge, still the brown road tier
	float roadk = 0.0;    // near a lane / road decal that is neither: a more irregular border (verge noise, grass creeping in)
	if (road_a.x > 0.5) {
		vec4 tc0 = texture(splat_c_kind, uv0);
		float has_road = step(0.02, tc0.r);
		street = has_road * step(kind_cuts.x, tc0.a) * (1.0 - step(kind_cuts.y, tc0.a)) * step(0.5, street_cfg.x);
		mainr = has_road * step(kind_cuts.y, tc0.a) * (1.0 - step(kind_cuts.z, tc0.a)) * step(0.5, main_cfg.x);
		lanek = has_road * step(kind_cuts.z, tc0.a) * step(0.5, lane_on);
		roadk = has_road * (1.0 - street) * (1.0 - mainr) * (1.0 - lanek);
	}
	float ef = mix(mix(mix(mix(1.0, street_cfg.y, street), main_cfg.y, mainr), road_edge.x, roadk), lane_cfg.x, lanek);   // border distortion share
	float nf = mix(mix(mix(mix(1.0, street_cfg.z, street), main_cfg.z, mainr), road_edge.w, roadk), lane_cfg.y, lanek);   // noise break-up share
	vec2 wob = vec2(texture(macro_tex, p / road_edge.y + vec2(0.13, 0.41)).r - 0.5, texture(macro_tex, p / road_edge.y + vec2(0.62, 0.27)).r - 0.5) * (macro_gain * 2.0 * road_edge.z);
	vec2 uv = (p + off * ef + wob * roadk - splat_rect.xy) / splat_rect.zw;
	bool inside = uv0.x >= 0.0 && uv0.y >= 0.0 && uv0.x <= 1.0 && uv0.y <= 1.0;
	vec4 wa = texture(splat_a, uv);
	vec4 wb = texture(splat_b, uv);
	float depth_w = wb.a;
	wb.a = 0.0;
	vec4 k = vec4(4.0 * edge_breakup * nb * nf);
	wa = clamp(wa + wa * (vec4(1.0) - wa) * k, 0.0, 1.0);   // noise only moves the soft part of a border, never the pure areas
	wb = clamp(wb + wb * (vec4(1.0) - wb) * k, 0.0, 1.0);
	if (mask_warp.x > 0.0) {   // the area masks (not the roads) get a noisy, sharper ramp: ragged patches instead of straight painted edges
		float nm = clamp((texture(macro_tex, p / mask_warp.z + vec2(0.4, 0.8)).r - 0.5) * macro_gain, -1.0, 1.0) * 0.6
				+ clamp((texture(macro_tex, p / mask_warp.w + vec2(0.9, 0.3)).r - 0.5) * macro_gain, -1.0, 1.0) * 0.4;
		vec4 m4 = vec4(wa.x, wa.z, wb.x, wb.y);
		vec4 w4 = clamp(vec4(0.5) + (m4 - vec4(0.5)) * mask_warp.y + vec4(nm * mask_warp.x), 0.0, 1.0);
		m4 = mix(vec4(0.0), w4, step(vec4(0.003), m4));
		wa.x = m4.x;
		wa.z = m4.y;
		wb.x = m4.z;
		wb.y = m4.w;
	}
	if (!inside) {
		wa = vec4(0.0);
		wb = vec4(0.0);
		depth_w = 0.0;
	}
	float sum = wa.x + wa.y + wa.z + wa.w + wb.x + wb.y + wb.z;
	float norm = 1.0 / max(sum, 1.0);
	float grass = max(1.0 - sum, 0.0) * 1.0;
	float patch_t = smoothstep(patches.y, patches.y + patches.z, texture(macro_tex, p / patches.x + vec2(0.81, 0.29)).r);
	float patch_w = grass * patch_t * patches.w;

	float hbm = mix(mix(mix(1.0, street_cfg.z, street), main_cfg.w, mainr), lane_cfg.z, lanek);   // height blend: tufts poke into a road, much less into a street
	vec3 col = vec3(0.0);
	vec2 nxy = vec2(0.0);
	float rough = 0.0;
	float wsum = 0.0;
	add_layer(grass - patch_w, float(0), alb_0, nrm_0, layer_a[0], layer_b[0], layer_rough[0], layer_detail[0], layer_hgain[0], layer_anti[0], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	add_layer(wa.x * norm, float(1), alb_1, nrm_1, layer_a[1], layer_b[1], layer_rough[1], layer_detail[1], layer_hgain[1], layer_anti[1], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	add_layer(wa.y * norm + patch_w, float(2), alb_2, nrm_2, layer_a[2], layer_b[2], layer_rough[2], layer_detail[2], layer_hgain[2], layer_anti[2], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	add_layer(wa.z * norm, float(3), alb_3, nrm_3, layer_a[3], layer_b[3], layer_rough[3], layer_detail[3], layer_hgain[3], layer_anti[3], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	add_layer(wa.w * norm, float(4), alb_4, nrm_4, layer_a[4], layer_b[4], layer_rough[4], layer_detail[4], layer_hgain[4], layer_anti[4], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	add_layer(wb.x * norm, float(5), alb_5, nrm_5, layer_a[5], layer_b[5], layer_rough[5], layer_detail[5], layer_hgain[5], layer_anti[5], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	add_layer(wb.y * norm, float(6), alb_6, nrm_6, layer_a[6], layer_b[6], layer_rough[6], layer_detail[6], layer_hgain[6], layer_anti[6], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	add_layer(wb.z * norm, float(7), alb_7, nrm_7, layer_a[7], layer_b[7], layer_rough[7], layer_detail[7], layer_hgain[7], layer_anti[7], p, dpx, dpy, hbm, col, nxy, rough, wsum);
	float inv = 1.0 / max(wsum, 0.001);
	col *= inv;
	nxy *= inv;
	rough *= inv;

	col *= 1.0 + macro_strength * mn_big + macro_detail_strength * mn_det;
	if (macro_mid.y > 0.0) {
		col *= 1.0 + macro_mid.y * (texture(macro_tex, p / macro_mid.x + vec2(0.61, 0.17)).r - 0.5) * macro_gain;
	}
	if (meadow.x + meadow.z > 0.0 && grass > 0.0) {   // dry / lush drift of the meadow
		float m1 = clamp((texture(macro_tex, p / meadow.y + vec2(0.27, 0.93)).r - 0.5) * macro_gain, -1.0, 1.0);
		float m2 = clamp((texture(macro_tex, p / meadow.w + vec2(0.74, 0.41)).r - 0.5) * macro_gain, -1.0, 1.0);
		float md = clamp(m1 * meadow.x + m2 * meadow.z, -1.0, 1.0);
		col *= mix(vec3(1.0), md > 0.0 ? meadow_dry : meadow_lush, abs(md) * grass);
	}
	if (road_a.x > 0.5 && inside && wa.w > 0.03) {   // road structure from the centre line picture
		vec4 tc = texture(splat_c, uv0);   // undistorted: the border noise would turn the rut lines into contour blobs
		if (tc.r > 0.02) {
			float lat = (1.0 - tc.r) * (255.0 / 254.0) * road_a.y;
			vec2 away = tc.gb * (255.0 / 127.0) - vec2(128.0 / 127.0);
			float lane = tc.a;
			float nbk = clamp((texture(macro_tex, p / (road_b.y * 0.43) + vec2(0.52, 0.08)).r - 0.5) * macro_gain, -1.0, 1.0);
			float wander = clamp((texture(macro_tex, p / road_b.y + vec2(0.19, 0.66)).r - 0.5) * macro_gain, -1.0, 1.0) * road_b.x;
			float gauge = clamp((texture(macro_tex, p / road_f.y + vec2(0.71, 0.13)).r - 0.5) * macro_gain, -1.0, 1.0) * road_f.x;
			float wvar = 1.0 + road_e.w * clamp((texture(macro_tex, p / (road_f.y * 0.6) + vec2(0.05, 0.9)).r - 0.5) * macro_gain, -1.0, 1.0);
			float cam_fade = mix(1.0, road_e.z, smoothstep(road_e.x, road_e.y, -VERTEX.z));
			float l = lat + wander;
			float in_road = smoothstep(0.45, 0.9, wa.w) * (1.0 - street) * mix(1.0, main_misc.x, mainr);
			float brk = clamp(1.0 + nbk * road_b.z * 3.0, road_f.z, 1.15);
			float rw = road_a.w * wvar;
			float pos1 = road_a.z + gauge;
			float u1 = (l - pos1) / rw;
			float u2 = (l - road_c.z - gauge * 1.7) / (rw * 1.3);
			float g1 = exp(-u1 * u1) * brk;
			float g2 = exp(-u2 * u2) * road_c.w * lane * brk;
			float rut = clamp(g1 + g2, 0.0, 1.0) * in_road * cam_fade;
			col = mix(col, col * rut_tint, rut * road_d.x);
			// worn centre strip: grass tufts between the ruts (patchy)
			float tuft = clamp(0.5 + nbk * 1.2, 0.0, 1.0) * (1.0 - smoothstep(road_c.x * 0.5, road_c.x * 1.6, lat)) * in_road;
			col = mix(col, col * centre_tint, tuft * road_c.y * (1.0 - mainr));
			// dust: lighter or darker road along its length
			float dv = clamp((texture(macro_tex, p / road_d.z + vec2(0.88, 0.34)).r - 0.5) * macro_gain, -1.0, 1.0);
			col *= 1.0 + road_d.y * dv * in_road;
			// bump of the ruts: height H = -depth * g, gradient along "away" (the +y of the tangent frame points to world -z)
			float dh = road_b.w * (g1 * 2.0 * (l - pos1) / (rw * rw) + g2 * 2.0 * (l - road_c.z - gauge * 1.7) / (rw * rw * 1.69)) * in_road * cam_fade;
			nxy += 0.5 * vec2(-away.x, away.y) * dh;
		}
	}
	if (mainr > 0.5) {   // the main road: pale compacted gravel (the layer's texture keeps showing through), a thin darker verge line at its edge
		float cov = wa.w;
		float lm = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, main_tint * (0.55 + 0.9 * lm), main_misc.y * smoothstep(0.3, 0.7, cov));
		col *= 1.0 - main_misc.z * smoothstep(0.1, 0.35, cov) * (1.0 - smoothstep(0.45, 0.75, cov));
	}
	if (lanek > 0.5) {   // a wave lane: a thin darker verge line where the road's coverage falls off, so the road has an edge
		col *= 1.0 - lane_cfg.w * smoothstep(0.1, 0.35, wa.w) * (1.0 - smoothstep(0.45, 0.75, wa.w));
	}
	if (street > 0.5 && square_cfg.x > 0.5 && texture(splat_c_kind, uv0).a >= square_cut) {   // the market square: even rows of stone with fine joints, lighter than the street cobble, no mottle blotches
		float cov = wa.w + wb.y + wb.z;
		float ls = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, square_tint * (0.88 + 0.12 * ls), square_misc.x * smoothstep(0.08, 0.3, cov));
		vec2 q = p / square_cfg.y;
		float row = floor(q.y);
		float gx = fract(q.x + 0.5 * mod(row, 2.0));
		float gy = fract(q.y);
		float joint = square_cfg.z;
		float jm = (1.0 - smoothstep(joint, joint * 2.2, min(gx, 1.0 - gx) * 1.15)) + (1.0 - smoothstep(joint, joint * 2.2, min(gy, 1.0 - gy)));
		float sid = fract(sin(dot(vec2(floor(q.x + 0.5 * mod(row, 2.0)), row), vec2(12.9898, 78.233))) * 43758.5453);
		float pf = 1.0 - smoothstep(square_misc.z, square_misc.w, -VERTEX.z);   // the pattern fades out with the camera distance (no shimmer far away)
		col *= 1.0 + square_misc.y * (sid - 0.5) * 2.0 * pf * smoothstep(0.1, 0.4, cov);
		col *= 1.0 - square_cfg.w * clamp(jm, 0.0, 1.0) * pf * smoothstep(0.1, 0.4, cov);
		col *= 1.0 - street_cfg.w * smoothstep(0.2, 0.5, cov) * (1.0 - smoothstep(0.6, 0.9, cov));   // the same kerb line at the edge
	} else if (street > 0.5) {   // village street: dark grey stone with a cobble mottle and a crisp kerb line where the coverage falls off
		float cov = wa.w + wb.y + wb.z;
		float ls = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, street_tint * (0.55 + mix(0.3, ls, street_misc.w)), street_misc.x * smoothstep(0.08, 0.3, cov));   // street_misc.w: how much of the layer's own mottle stays
		float cn = texture(macro_tex, p / street_misc.z).r - 0.5;
		col *= 1.0 + street_misc.y * cn * macro_gain * smoothstep(0.1, 0.4, cov);
		col *= 1.0 - street_cfg.w * smoothstep(0.2, 0.5, cov) * (1.0 - smoothstep(0.6, 0.9, cov));
		if (street_stone.x > 0.05) {   // cobbles: staggered stones with dark joints and a brightness variation per stone (not mottle blotches)
			vec2 q = p / street_stone.x;
			float row = floor(q.y);
			vec2 sq = vec2(q.x + 0.5 * mod(row, 2.0), q.y);
			vec2 fq = fract(sq);
			float jm = (1.0 - smoothstep(street_stone.y, street_stone.y * 2.2, min(fq.x, 1.0 - fq.x) * 1.4)) + (1.0 - smoothstep(street_stone.y, street_stone.y * 2.2, min(fq.y, 1.0 - fq.y)));
			float sid = fract(sin(dot(floor(sq), vec2(12.9898, 78.233))) * 43758.5453);
			float pf = 1.0 - smoothstep(square_misc.z * 0.5, square_misc.w * 0.6, -VERTEX.z);
			col *= 1.0 + street_stone.w * (sid - 0.5) * 2.0 * pf * smoothstep(0.1, 0.4, cov);
			col *= 1.0 - street_stone.z * clamp(jm, 0.0, 1.0) * pf * smoothstep(0.1, 0.4, cov);
		}
	}
	if (detail_cfg.y > 0.0) {   // fine bump normal on top, fading out with the distance
		float fd = 1.0 - smoothstep(detail_cfg.z, detail_cfg.w, -VERTEX.z);
		if (fd > 0.01) {
			vec2 dn = textureGrad(detail_tex, p / detail_cfg.x, dpx / detail_cfg.x, dpy / detail_cfg.x).rg - vec2(0.5);
			nxy += dn * detail_cfg.y * fd;
		}
	}
	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));   // global grade
	col = mix(vec3(l), col, grade.x);
	col = max(mix(vec3(0.18), col, grade.z) * grade.y, vec3(0.0));
	if (!inside) {
		col *= outer_tint;
	}

	// water
	float shore = smoothstep(water_shore.x, water_shore.y, depth_w + nb * 0.03);
	if (shore > 0.001) {
		float deep = smoothstep(water_shore.y, 1.0, depth_w);
		float sc = water_misc.x;
		vec2 q1 = (p + TIME * water_speed) / sc;
		vec2 q2 = (p * 0.63 - TIME * vec2(water_speed.y, -water_speed.x) * 0.7) / (sc * 1.9) + vec2(0.31, 0.77);
		vec2 g1x = dpx / sc;
		vec2 g1y = dpy / sc;
		vec2 r1 = textureGrad(water_normal, q1, g1x, g1y).rg - vec2(0.5);
		vec2 r2 = textureGrad(water_normal, q2, g1x * 0.53, g1y * 0.53).rg - vec2(0.5);
		float wn = textureGrad(water_noise, q1 * 0.7 + vec2(0.5), g1x * 0.7, g1y * 0.7).r - 0.5;
		vec3 wcol = mix(water_shallow.rgb, water_deep.rgb, deep) * (1.0 + water_misc2.w * wn * 4.0);
		float foam_edge = 1.0 - smoothstep(water_shore.y, water_shore.y + 0.12 + 0.05 * nb, depth_w);
		float foam = foam_edge * water_misc2.z * clamp(0.6 + (r1.x + r2.y) * 3.0, 0.0, 1.0);
		wcol = mix(wcol, water_foam.rgb, clamp(foam, 0.0, 1.0));
		float opacity = mix(water_misc2.x, water_misc2.y, deep) * shore;
		col = mix(col, wcol, opacity);
		nxy = mix(nxy, vec2(0.5) + (r1 + r2) * water_misc.y, opacity);
		rough = mix(rough, water_misc.z, opacity);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	SPECULAR = mix(0.4, water_misc.w, step(0.001, shore));
	NORMAL_MAP = vec3(nxy, 0.0);
	NORMAL_MAP_DEPTH = 1.0;
}
