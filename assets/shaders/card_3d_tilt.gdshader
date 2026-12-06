shader_type canvas_item;

// 2D 透视射线伪 3D 卡牌倾斜着色器（适用于复古塔罗牌悬停立体展示）
// 原理：vertex 阶段外扩顶点预留透视余量，fragment 阶段执行视线射线与旋转后卡牌平面的透视求交

uniform float fov : hint_range(1.0, 90.0) = 36.0;
uniform float y_rot : hint_range(-45.0, 45.0) = 0.0;
uniform float x_rot : hint_range(-45.0, 45.0) = 0.0;
uniform float inset : hint_range(0.0, 0.5) = 0.0;
uniform float glint_intensity : hint_range(0.0, 0.5) = 0.16;
uniform vec4 glint_color : source_color = vec4(0.96, 0.90, 0.72, 1.0);
// 永恒者复苏灰->彩渐变控制（0=全彩原色调，1=枯岩冷灰沉睡态）
uniform float desaturate_amount : hint_range(0.0, 1.0) = 0.0;
uniform float awaken_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 awaken_tint : source_color = vec4(0.95, 0.78, 0.38, 1.0);

varying flat vec2 o;
varying vec3 p;

void vertex() {
	float sin_b = sin(y_rot * PI / 180.0);
	float cos_b = cos(y_rot * PI / 180.0);
	float sin_c = sin(x_rot * PI / 180.0);
	float cos_c = cos(x_rot * PI / 180.0);

	// 组合绕 Y 轴（左右偏航）与绕 X 轴（上下俯仰）的逆旋转矩阵
	mat3 inv_rot_mat;
	inv_rot_mat[0][0] = cos_b;
	inv_rot_mat[0][1] = 0.0;
	inv_rot_mat[0][2] = -sin_b;

	inv_rot_mat[1][0] = sin_b * sin_c;
	inv_rot_mat[1][1] = cos_c;
	inv_rot_mat[1][2] = cos_b * sin_c;

	inv_rot_mat[2][0] = sin_b * cos_c;
	inv_rot_mat[2][1] = -sin_c;
	inv_rot_mat[2][2] = cos_b * cos_c;

	float t = tan(fov * PI / 360.0);
	p = inv_rot_mat * vec3((UV - 0.5), 0.5 / t);
	float v = (0.5 / t) + 0.5;
	p.xy *= v * inv_rot_mat[2].z;
	o = v * inv_rot_mat[2].xy;

	// 外扩顶点为透视近大远小留出渲染空间，避免边缘裁切
	VERTEX += (UV - 0.5) / TEXTURE_PIXEL_SIZE * t * (1.0 - inset);
}

void fragment() {
	// 射线-平面透视投影求交得到真实透视 UV
	vec2 uv = (p.xy / p.z).xy - o;
	uv += 0.5;

	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		discard;
	}

	vec4 tex_col = texture(TEXTURE, uv);
	if (tex_col.a <= 0.01) {
		discard;
	}

	// 灰雕沉睡态 -> 全彩复苏态平滑去饱和混合（贴合 V3.0 枯岩冷灰 #5D646B）
	vec3 base_rgb = tex_col.rgb;
	if (desaturate_amount > 0.001) {
		float lum = dot(base_rgb, vec3(0.299, 0.587, 0.114));
		vec3 stone_gray = vec3(lum * 0.86, lum * 0.89, lum * 0.93);
		base_rgb = mix(base_rgb, stone_gray, desaturate_amount);
	}

	// 随倾斜角度柔和掠过的复古哑金微光（克制不刺眼）
	float tilt_mag = clamp((abs(x_rot) + abs(y_rot)) / 28.0, 0.0, 1.0);
	vec2 light_dir = normalize(vec2(y_rot + 0.001, -x_rot + 0.001));
	float sweep = dot(uv - 0.5, light_dir);
	float band = smoothstep(0.45, 0.0, abs(sweep - 0.12 * tilt_mag));
	vec3 lit_rgb = mix(base_rgb, base_rgb + glint_color.rgb * 0.45, band * tilt_mag * glint_intensity);

	// 变彩苏醒瞬间的主题闪光（克制柔和）
	if (awaken_flash > 0.001) {
		lit_rgb = mix(lit_rgb, awaken_tint.rgb, awaken_flash * 0.55);
	}

	COLOR = vec4(lit_rgb, tex_col.a * COLOR.a);
}
