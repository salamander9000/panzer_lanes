shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_opaque;   // = StandardMaterial3D defaults (a bare spatial shader is Lambert)
// Shared surface shader of every tank / unit / structure model (materials tank_palette.tres and tank_track.tres).
//
// Contract (the realism layer builds on exactly these names; the game code sets albedo_tint and uv_offset):
//   albedo_texture  palette.png (the flat colour atlas) or track.png (the track links); linear + mipmaps, repeat on
//                   (what StandardMaterial3D used).
//   albedo_tint     multiplies the colour; the wreck tint (tank_view.gd), white = unchanged.
//   uv_offset       added to UV; the track scroll (V), per tank copy.
//   roughness / metallic / specular   as StandardMaterial3D; the two .tres files carry the per-material values
//                   (palette 0.85, track 0.9).
//   Vertex colour (COLOR.rgb) is the model's paint, multiplied into the albedo exactly as StandardMaterial3D did with
//   vertex_color_use_as_albedo and vertex_color_is_srgb = false (no sRGB conversion: the importer's linear values are
//   used as they are).
//   Vertex alpha (COLOR.a) is the weather mask: builders bake dust / mud into it, 1 = clean, so
//   weather_mask = 1 - COLOR.a (0 on models without a mask).
// Gotchas: render_mode copies the StandardMaterial3D defaults (Burley diffuse: a bare spatial shader would be Lambert and
// visibly darker); opaque, back-face culled, like the StandardMaterial3D before; COLOR.a does not make the
// material transparent. Per-tank copies are made with Material.duplicate(), they share this shader.
//
// Realism layer (2026-11-30, all numbers are the uniforms below; values live in the two .tres files):
//   1. Steel grain: detail_texture (tank_detail.png, built by assets/source/textures/build_tank_detail.py) sampled
//      triplanar in OBJECT space of each mesh node (turret detail turns with the turret, nothing slides), fine grain
//      (B) modulates value and roughness, its normal (RG) perturbs the shading normal. The normal fades out with camera
//      distance (no specular shimmer at the game camera, ~65-240 m); the albedo grain is filtered by mipmaps.
//   2. Paint mottle: the macro noise (A, own work) at a metre scale gives a soft value / roughness variation that
//      still reads at the game camera (several px per blotch at 100 px per hull).
//   3. Cast vs rolled: a curvature estimate (normal change per metre, screen derivatives) separates smoothly curved
//      faces (cast turrets, mantlets: more grain, more mottle) from flat rolled plates; very high curvature = bevelled
//      edges, which get a little glossier (worn paint). Faded with distance like the normal.
//   4. Weather: dust (light, matte) on up-facing faces above mud_height_m, mud (dark, slightly glossy, wet) below it
//      (world height above ground_y). Amount = the baked mask (weather_mask) + an automatic share (dust_auto /
//      mud_auto) so models without a mask get a hint of it; broken up by the macro noise. Dust and mud mix toward one
//      colour each, so faces keep their value order (edge-wear twins stay lighter than the dusted plate next to them);
//      dust_opacity / mud_opacity cap how far a fully covered face goes (critic targets: roofs <= ~30 %, turret roof
//      <= 20 % via dust_top_*, mud 60-70 % on tyres / tracks, 40-50 % on the lower hull). Second critic round
//      (2026-12-01): weather concentrated low (dust thins from the mud line up, dust_top_*), warm tan dust, a value cap
//      (weather_max_lift: dark paint stays darker than the ground), vertical streaks instead of round blotches
//      (streak_stretch), white decals kept clean (decal_lum_*).
//   5. Tread (tread_mode 1, the track material only): the detail follows UV + uv_offset, so grime and worn sheen
//      move with the belt; bright link faces (the worn steel of the track texture) get glossier and a bit metallic.
//   realism = 0 gives back the flat look before (for before / after shots).

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

group_uniforms realism;
/// Master switch of the whole realism layer: 0 = flat palette look (as before 2026-11-30), 1 = full.
uniform float realism : hint_range(0.0, 1.0) = 1.0;
/// RG detail normal, B fine grain, A macro noise; linear data, tiles.
uniform sampler2D detail_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
/// Metres per tile of the fine grain (and its normal).
uniform float grain_scale_m = 0.7;
/// Metres per tile of the macro noise (mottle, dust / mud breakup).
uniform float macro_scale_m = 2.6;
/// The macro noise on side faces is stretched vertically by this factor (rain / dust streaks instead of round
/// blotches; 1 = round). Top faces stay unstretched.
uniform float streak_stretch = 3.0;
/// How much of the fine grain is mixed into the weather breakup (more = finer, less blotchy patch edges).
uniform float breakup_grain_mix = 0.45;
/// Triplanar blend sharpness (higher = harder seams between the three projections).
uniform float triplanar_sharpness = 4.0;
/// Fine grain: +- fraction of the albedo value.
uniform float grain_albedo = 0.06;
/// Fine grain: +- roughness.
uniform float grain_roughness = 0.06;
/// Strength of the detail normal (0 = none).
uniform float grain_normal = 0.35;
/// Macro mottle: +- fraction of the albedo value.
uniform float mottle_albedo = 0.05;
/// Macro mottle: +- roughness.
uniform float mottle_roughness = 0.06;
/// Camera distance (m) where the detail normal and curvature effects start / finish fading out.
uniform float detail_fade_near_m = 25.0;
uniform float detail_fade_far_m = 70.0;

group_uniforms realism_cast;
/// Curvature (rad per metre) band of cast surfaces: from min (flat plate) to max (fully cast).
uniform float cast_curvature_min = 0.5;
uniform float cast_curvature_max = 2.0;
/// Curvature (rad per metre) above which a face counts as a bevelled edge.
uniform float edge_curvature_min = 8.0;
uniform float edge_curvature_max = 20.0;
/// Extra grain and mottle on cast surfaces (multiplier added to 1).
uniform float cast_grain_boost = 0.8;
/// Extra detail-normal strength on cast surfaces (multiplier added to 1): flat plates keep a faint grain_normal,
/// cast turrets / mantlets get the pitted look (critic pz4g round 2: strong normals read as stucco on flat sheet).
uniform float cast_normal_boost = 1.3;
/// No cast boost above this curvature band (rad per metre): barrels and other thin cylinders are not cast.
uniform float cast_curvature_cut_lo = 4.0;
uniform float cast_curvature_cut_hi = 6.0;
/// Roughness taken off worn edges (bevels).
uniform float edge_gloss = 0.12;

group_uniforms realism_weather;
/// World height of the ground (the maps are flat at 0).
uniform float ground_y = 0.0;
/// Height (m) where mud gives way to dust (soft over mud_blend_m below it).
uniform float mud_height_m = 0.8;
uniform float mud_blend_m = 0.45;
/// Automatic dust on up-facing faces / mud low down, added to the baked mask (0 = mask only).
uniform float dust_auto = 0.18;
uniform float mud_auto = 0.22;
/// Dust: colour (light dusty earth), opacity at full coverage, roughness.
uniform vec4 dust_color : source_color = vec4(0.66, 0.6, 0.48, 1.0);
uniform float dust_opacity = 0.55;
uniform float dust_roughness = 0.95;
/// Dust thins out with height between these world heights (m), down to 1 - dust_top_cut: keeps the turret roof less
/// dusty than the hull deck so turret and hull keep their separation (critic, 2026-12-01).
uniform float dust_top_start_m = 1.9;
uniform float dust_top_end_m = 2.6;
uniform float dust_top_cut = 0.4;
/// Dust and mottle may lift a face's value to at most this factor of its paint value (keeps the olive hull top
/// darker than the ground; dust on light paint, which is lighter than the dust, is not limited).
uniform float weather_max_lift = 1.2;
/// Palette cells brighter than this (linear luminance band lo..hi: white stars, numbers) stay clean of dust and mottle.
uniform float decal_lum_lo = 0.65;
uniform float decal_lum_hi = 0.75;
/// Mud: colour (dark wet earth), opacity at full coverage, roughness.
uniform vec4 mud_color : source_color = vec4(0.27, 0.22, 0.17, 1.0);
uniform float mud_opacity = 0.6;
uniform float mud_roughness = 0.62;
/// Mud thins on bevelled edges (wheel-hub rims, plate edges near the ground: rubbed clean), as a fraction of the mud.
/// Uses the curvature edge estimate, so it fades with camera distance like the other edge effects.
uniform float mud_edge_clear = 0.5;
/// Noise breakup of the coverage (0 = smooth gradient, 1 = all patches) and the softness of the patch edges.
uniform float weather_breakup = 0.65;
uniform float weather_softness = 0.22;

group_uniforms realism_tread;
/// 1 = track material: detail in UV space (UV + uv_offset), moves with the belt.
uniform float tread_mode = 0.0;
/// Tiles of the detail per UV unit (U across the track, V = one link per unit).
uniform vec2 tread_detail_scale = vec2(0.5, 0.18);
/// Track texture luminance band of worn link faces (gloss / sheen from lo to hi).
uniform float tread_sheen_lo = 0.25;
uniform float tread_sheen_hi = 0.5;
/// Roughness taken off and metallic added on worn link faces.
uniform float tread_sheen_gloss = 0.3;
uniform float tread_sheen_metal = 0.35;
/// Grime along the belt: +- fraction of the value from the macro noise.
uniform float tread_grime = 0.18;
/// Mud on the track keeps the link pattern (critic m4 round 2): the mud colour is scaled by the track texture's
/// luminance over tread_mud_lum_ref (linear; ~ the texture median) by tread_mud_detail (0 = flat mud, 1 = full),
/// and dark texels (link gaps, linear luminance below tread_mud_gap_lo..hi) lose tread_mud_gap_clear of the mud.
uniform float tread_mud_lum_ref = 0.07;
uniform float tread_mud_detail = 0.8;
uniform float tread_mud_gap_lo = 0.02;
uniform float tread_mud_gap_hi = 0.06;
uniform float tread_mud_gap_clear = 0.4;

varying float weather_mask;
varying vec3 obj_pos;
varying vec3 obj_nrm;
varying float world_y;

void vertex() {
	weather_mask = 1.0 - COLOR.a;
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

/// Triplanar sample in object space; w = blend weights.
vec4 tri(vec3 p, vec3 w, float scale_m, float stretch) {
	vec3 q = p / scale_m;
	q.y /= stretch;   // side projections (zy, xy) get vertical streaks; the top projection (xz) has no y
	return texture(detail_texture, q.zy) * w.x + texture(detail_texture, q.xz) * w.y + texture(detail_texture, q.xy) * w.z;
}

/// Triplanar detail normal, returns an object-space normal. Each projection's tangent-space XY is added along that
/// projection's two axes (the grain has no direction, so the sign flips of a full tangent frame don't matter).
vec3 tri_normal(vec3 p, vec3 n, vec3 w, float scale_m, float strength) {
	vec3 q = p / scale_m;
	vec2 tx = (texture(detail_texture, q.zy).rg * 2.0 - 1.0) * strength;
	vec2 ty = (texture(detail_texture, q.xz).rg * 2.0 - 1.0) * strength;
	vec2 tz = (texture(detail_texture, q.xy).rg * 2.0 - 1.0) * strength;
	vec3 d = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	return normalize(n + d);
}

void fragment() {
	vec2 uv = UV + uv_offset;
	vec3 tex = texture(albedo_texture, uv).rgb;
	vec3 base = tex * COLOR.rgb;
	float rough = roughness;
	float metal = metallic;

	if (realism > 0.0) {
		vec3 n_obj = normalize(obj_nrm);
		vec3 w = pow(abs(n_obj), vec3(triplanar_sharpness));
		w /= max(w.x + w.y + w.z, 1e-5);
		vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float cam_dist = length(VERTEX);
		float near = 1.0 - smoothstep(detail_fade_near_m, detail_fade_far_m, cam_dist);

		float grain;
		float macro;
		bool tread = tread_mode > 0.5;
		if (tread) {
			grain = texture(detail_texture, uv * tread_detail_scale * 4.0).b;
			macro = texture(detail_texture, uv * tread_detail_scale).a;
		} else {
			grain = tri(obj_pos, w, grain_scale_m, 1.0).b;
			macro = tri(obj_pos, w, macro_scale_m, streak_stretch).a;
		}

		// curvature: normal change per metre between neighbouring pixels (world units)
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float dn = length(fwidth(nw));
		float dp = max(length(fwidth(world_pos)), 1e-4);
		float curv = dn / dp;
		float edge = smoothstep(edge_curvature_min, edge_curvature_max, curv) * near;
		float cast = smoothstep(cast_curvature_min, cast_curvature_max, curv)
				* (1.0 - smoothstep(cast_curvature_cut_lo, cast_curvature_cut_hi, curv)) * (1.0 - edge) * near;
		float amp = 1.0 + cast_grain_boost * cast;

		float paint_lum = dot(base, vec3(0.2126, 0.7152, 0.0722));
		float decal = smoothstep(decal_lum_lo, decal_lum_hi, paint_lum) * (tread ? 0.0 : 1.0);
		float g = (grain - 0.5) * 2.0;
		float m = (macro - 0.5) * 2.0;
		base *= 1.0 + realism * amp * (grain_albedo * g + mottle_albedo * m * (1.0 - decal));
		rough += realism * amp * (grain_roughness * g + mottle_roughness * m);
		rough -= realism * edge_gloss * edge;

		if (tread) {
			float lum = dot(tex, vec3(0.2126, 0.7152, 0.0722));
			float sheen = smoothstep(tread_sheen_lo, tread_sheen_hi, lum);
			rough -= realism * tread_sheen_gloss * sheen;
			metal += realism * tread_sheen_metal * sheen;
			base *= 1.0 + realism * tread_grime * m;
		}

		// weather: dust above the mud line on up-facing faces, mud below
		float h = world_y - ground_y;
		float low = 1.0 - smoothstep(mud_height_m - mud_blend_m, mud_height_m, h);
		float up = smoothstep(0.2, 0.85, nw.y);
		float top = 1.0 - dust_top_cut * smoothstep(dust_top_start_m, dust_top_end_m, h);
		float dust_amt = clamp((weather_mask + dust_auto * up) * (1.0 - low), 0.0, 1.0) * top;
		float mud_amt = clamp((weather_mask + mud_auto) * low, 0.0, 1.0);
		float n = mix(macro, grain, breakup_grain_mix) * weather_breakup;
		float dust = smoothstep(n, n + weather_softness, dust_amt * (1.0 + weather_softness));
		float mud = smoothstep(n, n + weather_softness, mud_amt * (1.0 + weather_softness));
		dust *= dust_opacity * realism * (1.0 - decal);
		mud *= mud_opacity * realism * (1.0 - mud_edge_clear * edge);
		vec3 mud_rgb = mud_color.rgb * (0.85 + 0.3 * grain);
		if (tread) {
			float tl = dot(tex, vec3(0.2126, 0.7152, 0.0722));
			mud *= 1.0 - tread_mud_gap_clear * (1.0 - smoothstep(tread_mud_gap_lo, tread_mud_gap_hi, tl));
			mud_rgb *= mix(1.0, tl / max(tread_mud_lum_ref, 1e-4), tread_mud_detail);
		}
		vec3 dusted = mix(base, dust_color.rgb, dust);
		float lift = dot(dusted, vec3(0.2126, 0.7152, 0.0722)) / max(paint_lum, 1e-4);
		if (lift > weather_max_lift && paint_lum < dot(dust_color.rgb, vec3(0.2126, 0.7152, 0.0722))) {
			dusted *= weather_max_lift / lift;
		}
		base = dusted;
		rough = mix(rough, dust_roughness, dust);
		base = mix(base, mud_rgb, mud);
		rough = mix(rough, mud_roughness, mud);
		metal *= 1.0 - max(dust, mud);

		if (!tread) {
			vec3 n2 = tri_normal(obj_pos, n_obj, w, grain_scale_m, grain_normal * realism * near * (1.0 - 0.6 * max(dust, mud)) * (1.0 + cast_normal_boost * cast));
			vec3 dn_obj = n2 - n_obj;
			NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * dn_obj, 0.0)).xyz);
		}
	}

	ALBEDO = base * albedo_tint.rgb;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	METALLIC = clamp(metal, 0.0, 1.0);
	SPECULAR = specular;
}
