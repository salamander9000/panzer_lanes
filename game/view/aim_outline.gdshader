shader_type spatial;
// The red contour of the aimed target (AimOutline): a shell of the mesh with SMOOTHED normals (the hard-edged low-poly meshes
// have split normals; AimOutline builds the shell mesh with averaged ones so the grown copy does not crack open at the edges),
// drawn back faces only, so what shows is the silhouette ring around the model. The width is in SCREEN pixels (the vertex moves
// in clip space along the projected normal), so it reads the same at every zoom and resolution.
render_mode unshaded, cull_front, depth_draw_never;
stencil_mode read, compare_not_equal, 1;   // not where the model's own mask (aim_outline_mask) was drawn

uniform vec4 outline_color : source_color = vec4(1.0, 0.1, 0.08, 1.0);
uniform float width_px = 2.0;
uniform float ref_height_px = 1080.0;   // width_px is meant at this viewport height; it grows with it, rounded to whole pixels (never under 1)
uniform float depth_bias = 0.0005;      // clip-space depth pulled toward the camera (x w), so a ring on the ground does not z-fight it

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	vec2 dir = vec2(n.x * PROJECTION_MATRIX[0][0], n.y * PROJECTION_MATRIX[1][1]);
	float len = length(dir);
	dir = len > 0.00001 ? dir / len : vec2(0.0);
	float px = max(round(width_px * VIEWPORT_SIZE.y / ref_height_px), 1.0);
	clip.xy += dir * (2.0 * px) / VIEWPORT_SIZE * clip.w;
	clip.z += depth_bias * clip.w;   // Forward+ has a reversed depth: larger = nearer
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
	ALPHA = outline_color.a;
}
