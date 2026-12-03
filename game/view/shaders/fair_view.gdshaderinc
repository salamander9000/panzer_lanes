// Fair-view occlusion fade: "a prop never hides a unit the player can see". Include this in the spatial shader of every TALL prop
// (tree canopies, house / barn / HQ walls and roofs, cliffs) and call fair_view_hidden() first thing in fragment().
//
// What it does: a fragment of the prop that lies between the camera and a visible unit (closer to the camera along the view axis),
// and whose screen position is inside a circle around that unit, is dithered out (screen door, no transparency, no sorting): fully
// gone inside the inner circle, thinning out to the edge of the circle. The circle's radius is metres at the unit's depth, so it
// keeps its size on screen at any zoom. Fragments below min_height_m stay (a wall, a hedge, a sandbag never hides a tank).
//
// The visible units come from the global uniforms below, set once per frame by FairView (game/view/fair_view.gd) from the units
// the player's team sees now (fog of war respected: a hidden unit is never in the list).
//   fair_view_units   RGBA32F texture, N x 1: xyz = world position of a visible unit
//   fair_view_count   how many of the N are valid (0 = the whole thing is a no-op)
//   fair_view_params  x = radius_m, y = inner_frac, z = min_height_m, w = front_margin_m (how much closer than the unit's centre
//                     a fragment must be to count as "in front of" it)
//   fair_view_extra   x = unit_height_m (the circle is centred this far above the unit's ground position)
// Godot has no global uniform arrays, hence the texture.
//
// The dither is a 4x4 Bayer matrix on the pixel position: stable, no shimmer, fine. A directional shadow pass is orthographic: PROJECTION_MATRIX[3][3] is 1 there (the game camera is a perspective one), so shadows
// are never faded: the prop casts its full shadow.

global uniform sampler2D fair_view_units : filter_nearest;
global uniform int fair_view_count;
global uniform vec4 fair_view_params;
global uniform vec4 fair_view_extra;

// frag_view = VERTEX in fragment() (view space). Returns true when the fragment has to be discarded.
// 4x4 Bayer matrix: an ordered dither (a fixed fine pattern, 16 levels) instead of white noise, so the fade reads as a smooth screen door.
const float FV_BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

bool fair_view_hidden(vec3 frag_view, vec2 frag_xy, mat4 view_m, mat4 inv_view_m, mat4 proj_m) {
	int n = fair_view_count;
	if (n <= 0 || proj_m[3][3] > 0.5) {
		return false;
	}
	float world_y = (inv_view_m * vec4(frag_view, 1.0)).y;
	if (world_y < fair_view_params.z) {
		return false;
	}
	float radius = fair_view_params.x;
	float inner = radius * fair_view_params.y;
	float keep = 1.0;
	for (int i = 0; i < n; i++) {
		vec3 u = texelFetch(fair_view_units, ivec2(i, 0), 0).xyz;
		vec3 uv = (view_m * vec4(u + vec3(0.0, fair_view_extra.x, 0.0), 1.0)).xyz;
		if (frag_view.z < uv.z + fair_view_params.w) {
			continue;   // not in front of this unit (view space looks down -Z: larger z = closer to the camera)
		}
		vec2 on_plane = frag_view.xy * (uv.z / frag_view.z);   // the fragment seen along its ray, on the unit's depth plane
		keep = min(keep, smoothstep(inner, radius, length(on_plane - uv.xy)));
	}
	if (keep >= 1.0) {
		return false;
	}
	int bx = int(mod(frag_xy.x, 4.0));
	int by = int(mod(frag_xy.y, 4.0));
	float threshold = (FV_BAYER[by * 4 + bx] + 0.5) / 16.0;
	return keep <= threshold;
}
