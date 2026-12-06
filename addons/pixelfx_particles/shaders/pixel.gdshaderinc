// Shared by every colour-layer shader: on/off alpha through a 4x4 Bayer matrix on the screen's pixel grid, and a
// snap to the effect's palette (PfxEffect sets `palette` and `palette_size` from its colour ramps).
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform int palette_size = 0;
uniform float alpha_scale = 1.0;
// true: keep real translucency (smoke, dust, mist: the original blends those) in 32 steps instead of dithering it;
// a pixel between two steps takes one or the other through the Bayer matrix, so gradients don't band and a faint
// puff fades out instead of turning into a flat disc
uniform bool translucent = false;

const float PFX_BAYER[16] = float[](0., 8., 2., 10., 12., 4., 14., 6., 3., 11., 1., 9., 15., 7., 13., 5.);

float pfx_threshold(vec2 p_fragcoord) {
	ivec2 p_grid = ivec2(p_fragcoord) % 4;
	return (PFX_BAYER[p_grid.y * 4 + p_grid.x] + 0.5) / 16.0;
}

vec3 pfx_snap(vec3 p_c) {
	if (palette_size <= 0) {
		return p_c;
	}
	float p_best = 1e9;
	vec3 p_pick = p_c;
	for (int p_i = 0; p_i < palette_size; p_i++) {
		vec3 p_q = texelFetch(palette, ivec2(p_i, 0), 0).rgb;
		vec3 p_d = p_q - p_c;
		float p_e = dot(p_d, p_d);
		if (p_e < p_best) {
			p_best = p_e;
			p_pick = p_q;
		}
	}
	return p_pick;
}

// true when the pixel should be dropped; otherwise p_c becomes opaque and snapped
bool pfx_pixel(inout vec4 p_c, vec2 p_fragcoord) {
	float p_alpha = p_c.a * alpha_scale;
	if (translucent) {
		p_alpha = floor(p_alpha * 32.0 + pfx_threshold(p_fragcoord)) / 32.0;
		if (p_alpha <= 0.0) {
			return true;
		}
		p_c = vec4(pfx_snap(p_c.rgb), p_alpha);
		return false;
	}
	if (p_alpha < pfx_threshold(p_fragcoord)) {
		return true;
	}
	p_c = vec4(pfx_snap(p_c.rgb), 1.0);
	return false;
}
