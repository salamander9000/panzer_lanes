shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_opaque;   // = StandardMaterial3D defaults
// Vertex-colour prop with the fair-view fade (game/view/fair_view.gd): the greybox prisms of houses / barns / the HQ / walls and the
// tree MultiMesh (trunk + canopy, the instance colour comes in COLOR). Looks like the StandardMaterial3D it replaces (vertex colour =
// albedo, rough 0.9); the colours in the data are sRGB. The props with real textures later include the same fair_view.gdshaderinc.
// albedo_tint multiplies (the HQ's destroyed look sets it: ViewUtil.set_tint), vertex_srgb false = the colours are already linear.
#include "res://game/view/shaders/fair_view.gdshaderinc"

uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform bool vertex_srgb = true;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	if (fair_view_hidden(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX)) {
		discard;
	}
	vec3 c = COLOR.rgb;
	ALBEDO = (vertex_srgb ? srgb_to_linear(c) : c) * albedo_tint.rgb;
	ROUGHNESS = roughness;
}
