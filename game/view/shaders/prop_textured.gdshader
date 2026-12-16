shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_opaque;   // = StandardMaterial3D defaults
// A baked world-kit prop (assets/models/world: one atlas per part, albedo + normal + ORM) with the fair-view fade. Built by
// FairView.textured_material() from the glb's own material, so it looks like that material (ORM: R = ambient occlusion, G = roughness,
// B unused = no metal; normal tangent space OpenGL), plus the dither that keeps tall props off the units the player sees.
// albedo_tint multiplies the colour (a structure's team marker is tinted per instance: ViewUtil.set_tint).
#include "res://game/view/shaders/fair_view.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float ao_light_affect : hint_range(0.0, 1.0) = 0.2;
uniform float lighten : hint_range(0.0, 3.0) = 1.0;      // felled trees: a lighter ...
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;   // ... and less saturated look (mix toward the colour's own grey), so a path of logs reads as open ground
uniform float roughness_scale : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	if (fair_view_hidden(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX)) {
		discard;
	}
	vec3 albedo = texture(albedo_tex, UV).rgb * albedo_tint.rgb;
	albedo = mix(albedo, vec3(dot(albedo, vec3(0.299, 0.587, 0.114))), desaturate) * lighten;
	ALBEDO = albedo;
	vec3 orm = texture(orm_tex, UV).rgb;
	ROUGHNESS = clamp(orm.g * roughness_scale, 0.0, 1.0);
	AO = orm.r;
	AO_LIGHT_AFFECT = ao_light_affect;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
}
