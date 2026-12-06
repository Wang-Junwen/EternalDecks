shader_type canvas_item;

// 方案 A（已修复 COLOR 平方发黑）：单深度图「立体景深窗 + 窗框内阴影 + 前景落影 + 复古金箔扫光」
// 仅需 1 张深度图 (E-03-depth.jpg, 白近黑远)，100% 保留清澈明快的复古油画原色

uniform sampler2D depth_tex : filter_linear_mipmap, repeat_disable;

// 归一化视角倾斜偏移 [-1, 1]：x 正值表示视线偏右，y 正值表示视线偏下
uniform vec2 tilt_offset = vec2(0.0, 0.0);
// 零鬼影克制视差幅度（0.018 ~ 0.024 兼顾清晰立体感与无撕裂）
uniform float parallax_strength : hint_range(0.0, 0.04) = 0.022;
// 卡框基准零视差深度面（> 该值向前凸出，< 该值向卡框后凹陷）
uniform float zero_plane : hint_range(0.2, 0.8) = 0.52;
// 边缘预缩放安全余量，防止视差偏移露边
uniform float edge_zoom : hint_range(0.90, 1.0) = 0.955;
// 立体窗框内阴影强度（仅投射于凹陷背景，不遮挡凸出前景）
uniform float frame_shadow_strength : hint_range(0.0, 0.8) = 0.36;
// 前景人物投向背景的柔和立体落影强度
uniform float drop_shadow_strength : hint_range(0.0, 0.6) = 0.22;
// 复古太阳金箔扫光强度与色调
uniform float foil_strength : hint_range(0.0, 0.6) = 0.22;
uniform vec3 foil_tint : source_color = vec3(1.0, 0.90, 0.62);

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

// 5-tap 柔和深度采样：温和软化 90° 深度陡崖，杜绝王冠/权杖轮廓撕裂鬼影
float sample_smooth_depth(vec2 uv) {
	vec2 eps = vec2(0.0042, 0.0042);
	float c = texture(depth_tex, clamp(uv, vec2(0.002), vec2(0.998))).r * 0.40;
	float l = texture(depth_tex, clamp(uv + vec2(-eps.x, 0.0), vec2(0.002), vec2(0.998))).r * 0.15;
	float r = texture(depth_tex, clamp(uv + vec2(eps.x, 0.0), vec2(0.002), vec2(0.998))).r * 0.15;
	float u = texture(depth_tex, clamp(uv + vec2(0.0, -eps.y), vec2(0.002), vec2(0.998))).r * 0.15;
	float d = texture(depth_tex, clamp(uv + vec2(0.0, eps.y), vec2(0.002), vec2(0.998))).r * 0.15;
	return c + l + r + u + d;
}

void fragment() {
	vec2 base_uv = (UV - 0.5) * edge_zoom + 0.5;

	// 1. 两步反向平滑深度视差（Facebook 3D Photo 无鬼影范式）
	float d0 = sample_smooth_depth(base_uv);
	vec2 uv1 = base_uv - tilt_offset * parallax_strength * (d0 - zero_plane);
	float d1 = sample_smooth_depth(uv1);
	float depth_avg = 0.5 * (d0 + d1);
	vec2 final_uv = clamp(base_uv - tilt_offset * parallax_strength * (depth_avg - zero_plane), vec2(0.002), vec2(0.998));

	// 2. 100% 原汁原味采样原画色与当前像素深度（绝不重复乘 COLOR）
	vec4 albedo = texture(TEXTURE, final_uv);
	float depth_val = sample_smooth_depth(final_uv);

	// 3. 立体神龛窗框内阴影：随倾斜动态偏移，且仅落在凹陷背景/中景上（前景国王不受遮挡）
	vec2 shadow_shift = tilt_offset * 0.048;
	float left_dist = clamp(UV.x + shadow_shift.x, 0.0, 1.0);
	float right_dist = clamp(1.0 - UV.x - shadow_shift.x, 0.0, 1.0);
	float top_dist = clamp(UV.y + shadow_shift.y, 0.0, 1.0);
	float bot_dist = clamp(1.0 - UV.y - shadow_shift.y, 0.0, 1.0);
	float edge_min = min(min(left_dist, right_dist), min(top_dist, bot_dist));
	float frame_shadow_band = 1.0 - smoothstep(0.0, 0.11, edge_min);
	float bg_receiver_mask = smoothstep(0.66, 0.22, depth_val);
	float frame_occlusion = frame_shadow_band * bg_receiver_mask * frame_shadow_strength;

	// 4. 前景人物对背景的柔和立体落影（把国王主体从红底背景托离出来）
	vec2 caster_offset = vec2(-tilt_offset.x * 0.015 - 0.005, -tilt_offset.y * 0.015 - 0.007);
	float d_caster = sample_smooth_depth(final_uv + caster_offset);
	float height_gap = smoothstep(0.14, 0.42, d_caster - depth_val);
	float drop_occlusion = height_gap * bg_receiver_mask * drop_shadow_strength;

	// 5. 微妙空气透视（远景略沉、前景清透）
	float depth_clarity = mix(0.95, 1.04, smoothstep(0.18, 0.82, depth_val));

	// 6. 复古太阳金箔斜向扫光（仅随卡牌倾斜在前景高深度亮部流过）
	float tilt_mag = clamp(length(tilt_offset), 0.0, 1.2);
	float diag_coord = dot(final_uv - 0.5, vec2(0.76, 0.65));
	float sweep_center = (tilt_offset.x * 0.44 + tilt_offset.y * 0.30);
	float sheen_band = exp(-pow((diag_coord - sweep_center) * 5.0, 2.0));
	float fg_mask = smoothstep(0.42, 0.86, depth_val);
	float luma = dot(albedo.rgb, vec3(0.299, 0.587, 0.114));
	float foil_glow = sheen_band * fg_mask * smoothstep(0.18, 0.72, luma) * foil_strength * (0.25 + 0.95 * tilt_mag);

	float total_shadow = clamp(1.0 - frame_occlusion - drop_occlusion, 0.60, 1.0);
	vec3 final_rgb = albedo.rgb * depth_clarity * total_shadow + foil_tint * foil_glow;
	COLOR = vec4(final_rgb, albedo.a) * v_modulate;
}
