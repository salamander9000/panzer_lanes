shader_type spatial;
// First pass of the aimed target's contour (AimOutline): marks the pixels the model itself covers in the stencil buffer (value 1)
// without changing a colour (multiply by white), so the outline pass can leave them out: only the ring around the whole silhouette
// is drawn, not the shells of the model's parts showing over each other. Depth-tested: what hides the model hides its mask.
render_mode unshaded, cull_back, blend_mul, depth_draw_never;
stencil_mode write, compare_always, 1;

void fragment() {
	ALBEDO = vec3(1.0);
	ALPHA = 1.0;
}
