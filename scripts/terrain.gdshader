shader_type spatial;
// 山坡地形：草地照片材質，陡坡自動換成岩壁；大尺度明暗變化避免重複感。
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.22;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 g = texture(grass_tex, wpos.xz * scale).rgb;
	float macro = texture(grass_tex, wpos.xz * scale * 0.071).g;
	g *= mix(0.78, 1.18, macro);
	vec3 n = abs(wnrm);
	n /= (n.x + n.y + n.z);
	vec3 c = texture(cliff_tex, wpos.zy * scale * 0.5).rgb * n.x
		+ texture(cliff_tex, wpos.xz * scale * 0.5).rgb * n.y
		+ texture(cliff_tex, wpos.xy * scale * 0.5).rgb * n.z;
	float k = smoothstep(0.82, 0.62, wnrm.y);
	ALBEDO = mix(g, c, k);
	ROUGHNESS = 0.95;
}
