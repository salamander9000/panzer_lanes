shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_opaque;   // = StandardMaterial3D defaults (a bare spatial shader is Lambert)
// Surface shader of a tank with BAKED textures: one albedo / normal / ORM set per tank on a unique UV atlas (materials
// design: assets/textures/tanks/<id>/<id>_body.tres and <id>_body_camo.tres). tank_surface.gdshader stays the shader of the
// palette models (tracks, wave units, structures, tanks without a bake); this one only replaces the palette look of a body.
//
// What the bake contains (Blender step of the tank builder): the albedo already holds the paint, the vertex shading
// and the weathering (dust, mud, wear), so nothing of tank_surface's procedural realism layer is repeated here; vertex
// colours (COLOR) and UV2 (the old palette UV) are ignored. UV (TEXCOORD_0) = the unique atlas UV, 0..1, no tiling.
//
// Contract with the game code (ViewUtil / TankView work on exactly these names, same as tank_surface.gdshader):
//   albedo_tint   multiplies the colour; the wreck tint (tank_view.gd), white = unchanged.
//   uv_offset     added to UV; the track scroll on tank_surface. Present for the contract; the body material leaves it at 0.
//   roughness / metallic   SCALES of the baked roughness (ORM.g) and metallic (ORM.b), 1 = as baked.
//   specular      as StandardMaterial3D (0.5 = F0 4 %).
// Per-tank copies are made with Material.duplicate(): the copy shares this shader and the textures.
//
// Maps (linear unless noted; importer settings: assets/source/tanks/check_textures.gd checks them):
//   albedo_map    sRGB colour, alpha unused.
//   normal_map    tangent space, OpenGL (Y+), Godot's hint_normal; needs mesh tangents (glb import meshes/ensure_tangents,
//                 on in the project's .import files). normal_strength scales it (1 = as baked).
//   orm_map       R = ambient occlusion, G = roughness, B = metallic. ao_strength fades the AO output (the SSAO /
//                 ambient occlusion channel of the renderer: darkens ambient light and, by ao_light_affect, direct
//                 light), ao_albedo multiplies the AO into the colour as well (0 = off: the bake's vertex shading is
//                 already in the albedo, raise it only if the plates read flat).
//   detail_texture (tank_detail.png, the shared steel grain: RG normal, B grain) for close-ups so the baked texels do not
//                 look blurry: ONE projection, picked by the dominant axis of the object-space normal (no triplanar:
//                 one read instead of three; the seam between two projections is a 1-px line where the mip level jumps
//                 and the grain averages to neutral, invisible at grain strength). Object space, so detail on a turret
//                 turns with the turret. Fades out between detail_fade_near_m and detail_fade_far_m of camera distance (the
//                 game camera at 65-240 m sees none of it and the read costs nothing visible). detail_strength = 0
//                 switches the detail and its read off (a uniform branch, free).
//
// Cost per pixel: 4 texture reads (albedo, normal, ORM, detail; 3 when detail_strength = 0), no loops, no screen-space
// derivatives of our own (so unlike tank_surface: no curvature, no triplanar blend, no weather maths).

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform float roughness : hint_range(0.0, 2.0) = 1.0;
uniform float metallic : hint_range(0.0, 2.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

group_uniforms baked;
/// Scale of the baked normal (0 = flat, 1 = as baked).
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
/// How much of the baked ambient occlusion (ORM.r) goes to the AO output (0 = none, 1 = full).
uniform float ao_strength : hint_range(0.0, 1.0) = 1.0;
/// How much the direct light is also darkened by the AO output (StandardMaterial3D ao_light_affect).
uniform float ao_light_affect : hint_range(0.0, 1.0) = 0.25;
/// Fraction of the baked AO multiplied into the albedo too (0 = off, the bake's vertex shading is already in it).
uniform float ao_albedo : hint_range(0.0, 1.0) = 0.0;

group_uniforms detail;
/// RG detail normal, B fine grain, A macro noise (tank_detail.png); linear data, tiles.
uniform sampler2D detail_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
/// Master switch of the close-up detail (0 = off and no texture read, 1 = full).
uniform float detail_strength : hint_range(0.0, 1.0) = 1.0;
/// Metres per tile of the grain.
uniform float detail_scale_m = 0.5;
/// Grain: +- fraction of the albedo value.
uniform float detail_albedo = 0.05;
/// Grain: +- roughness.
uniform float detail_roughness = 0.08;
/// Strength of the detail normal (added to the baked normal in tangent space, 0 = none).
uniform float detail_normal = 0.25;
/// Camera distance (m) where the detail starts / finishes fading out.
uniform float detail_fade_near_m = 12.0;
uniform float detail_fade_far_m = 40.0;

varying vec3 obj_pos;
varying vec3 obj_nrm;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
}

void fragment() {
	vec2 uv = UV + uv_offset;
	vec3 albedo = texture(albedo_map, uv).rgb;
	vec3 orm = texture(orm_map, uv).rgb;
	vec3 nm = texture(normal_map, uv).rgb;   // 0..1 encoded, what NORMAL_MAP expects
	float rough = orm.g * roughness;
	float metal = orm.b * metallic;

	if (detail_strength > 0.0) {   // a uniform: the whole branch (and its read) is skipped when it is off
		float near = (1.0 - smoothstep(detail_fade_near_m, detail_fade_far_m, length(VERTEX))) * detail_strength;
		// one projection along the dominant axis of the object-space normal, picked without branching
		vec3 a = abs(obj_nrm);
		float fx = step(a.y, a.x) * step(a.z, a.x);
		float fy = (1.0 - fx) * step(a.z, a.y);
		float fz = 1.0 - fx - fy;
		vec2 q = (obj_pos.zy * fx + obj_pos.xz * fy + obj_pos.xy * fz) / detail_scale_m;
		vec4 d = texture(detail_texture, q);
		float g = (d.b - 0.5) * 2.0;
		albedo *= 1.0 + detail_albedo * near * g;
		rough += detail_roughness * near * g;
		// the detail normal's offset in object space -> view space -> the surface's tangent frame, added to the baked XY
		vec2 t = (d.rg * 2.0 - 1.0) * detail_normal * near;
		vec3 dobj = vec3(0.0, t.y, t.x) * fx + vec3(t.x, 0.0, t.y) * fy + vec3(t.x, t.y, 0.0) * fz;
		vec3 dview = (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * dobj, 0.0)).xyz;
		// NORMAL_MAP_DEPTH scales the whole sum below; the detail is divided by it so its strength does not follow
		// normal_strength
		nm.xy += vec2(dot(dview, TANGENT), dot(dview, BINORMAL)) * 0.5 / max(normal_strength, 0.05);
	}

	albedo *= mix(1.0, orm.r, ao_albedo);
	ALBEDO = albedo * albedo_tint.rgb;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	METALLIC = clamp(metal, 0.0, 1.0);
	SPECULAR = specular;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = mix(1.0, orm.r, ao_strength);
	AO_LIGHT_AFFECT = ao_light_affect;
}
