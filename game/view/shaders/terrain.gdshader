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
// Cost: the layer reads sit in `if (weight > eps)` branches (textureGrad, so the derivatives stay valid), a pixel usually blends 1-3.

uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform sampler2D splat_b : filter_linear, repeat_disable;
uniform vec4 splat_rect = vec4(-100.0, -100.0, 200.0, 200.0);   // origin x, z and size x, z (metres) of the splat
uniform vec2 water_shore = vec2(0.07, 0.2);                       // water depth where the shore starts / is fully water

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
uniform vec4 patches = vec4(60.0, 0.56, 0.08, 0.65);   // scale_m, threshold, softness, strength of the dirt patches on grass
uniform vec4 grade = vec4(0.95, 1.0, 1.0, 0.0);        // global saturation, brightness, contrast
uniform vec3 outer_tint : source_color = vec3(0.5);     // multiplies the ground outside the map bounds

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

void add_layer(float w, sampler2D alb, sampler2D nrm, vec4 la, vec4 lb, float rough_i, float detail, vec2 p, vec2 dpx, vec2 dpy,
		inout vec3 col, inout vec2 nxy, inout float rough, inout float wsum) {
	if (w > 0.004) {
		vec2 q = p / lb.z;
		vec2 gx = dpx / lb.z;
		vec2 gy = dpy / lb.z;
		vec3 c = textureGrad(alb, q, gx, gy).rgb;
		vec3 m = textureLod(alb, vec2(0.0), 9.0).rgb;   // the layer's mean colour (the 2x2 mip)
		c = max(m + (c - m) * detail, vec3(0.0));
		col += w * grade_layer(c, la, lb);
		vec2 n = textureGrad(nrm, q, gx, gy).rg;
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
	vec2 uv = (p + off - splat_rect.xy) / splat_rect.zw;
	bool inside = uv0.x >= 0.0 && uv0.y >= 0.0 && uv0.x <= 1.0 && uv0.y <= 1.0;
	vec4 wa = texture(splat_a, uv);
	vec4 wb = texture(splat_b, uv);
	float depth_w = wb.a;
	wb.a = 0.0;
	vec4 k = vec4(4.0 * edge_breakup * nb);
	wa = clamp(wa + wa * (vec4(1.0) - wa) * k, 0.0, 1.0);   // noise only moves the soft part of a border, never the pure areas
	wb = clamp(wb + wb * (vec4(1.0) - wb) * k, 0.0, 1.0);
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

	vec3 col = vec3(0.0);
	vec2 nxy = vec2(0.0);
	float rough = 0.0;
	float wsum = 0.0;
	add_layer(grass - patch_w, alb_0, nrm_0, layer_a[0], layer_b[0], layer_rough[0], layer_detail[0], p, dpx, dpy, col, nxy, rough, wsum);
	add_layer(wa.x * norm, alb_1, nrm_1, layer_a[1], layer_b[1], layer_rough[1], layer_detail[1], p, dpx, dpy, col, nxy, rough, wsum);
	add_layer(wa.y * norm + patch_w, alb_2, nrm_2, layer_a[2], layer_b[2], layer_rough[2], layer_detail[2], p, dpx, dpy, col, nxy, rough, wsum);
	add_layer(wa.z * norm, alb_3, nrm_3, layer_a[3], layer_b[3], layer_rough[3], layer_detail[3], p, dpx, dpy, col, nxy, rough, wsum);
	add_layer(wa.w * norm, alb_4, nrm_4, layer_a[4], layer_b[4], layer_rough[4], layer_detail[4], p, dpx, dpy, col, nxy, rough, wsum);
	add_layer(wb.x * norm, alb_5, nrm_5, layer_a[5], layer_b[5], layer_rough[5], layer_detail[5], p, dpx, dpy, col, nxy, rough, wsum);
	add_layer(wb.y * norm, alb_6, nrm_6, layer_a[6], layer_b[6], layer_rough[6], layer_detail[6], p, dpx, dpy, col, nxy, rough, wsum);
	add_layer(wb.z * norm, alb_7, nrm_7, layer_a[7], layer_b[7], layer_rough[7], layer_detail[7], p, dpx, dpy, col, nxy, rough, wsum);
	float inv = 1.0 / max(wsum, 0.001);
	col *= inv;
	nxy *= inv;
	rough *= inv;

	col *= 1.0 + macro_strength * mn_big + macro_detail_strength * mn_det;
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
