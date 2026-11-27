shader_type canvas_item;

// 永恒者图腾与净化诅咒徽章专用去饱和度灰度着色器 (PRD #102)
uniform float desaturate : hint_range(0.0, 1.0) = 1.0;
uniform float brightness : hint_range(0.0, 2.0) = 0.82;

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	float gray = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 final_rgb = mix(tex.rgb, vec3(gray) * brightness, desaturate);
	COLOR = vec4(final_rgb, tex.a);
}
