shader_type canvas_item;
render_mode unshaded;

uniform float clock = 0.0;
uniform vec4 nebula_tint : source_color = vec4(0.10, 0.45, 0.82, 1.0);

float field(vec2 p) {
	float a = length(p - vec2(0.23 + sin(clock * 0.045) * 0.045, 0.35));
	float b = length(p - vec2(0.72 + cos(clock * 0.036) * 0.055, 0.66));
	float c = length(p - vec2(0.53, 0.18 + sin(clock * 0.028) * 0.04));
	return exp(-a * 8.0) * 0.62 + exp(-b * 7.0) * 0.5 + exp(-c * 9.0) * 0.25;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV) * COLOR;
	float cloud = field(UV);
	float grain = sin(UV.x * 74.0 + sin(UV.y * 42.0 + clock * 0.15)) * 0.5 + 0.5;
	float alpha = cloud * (0.035 + grain * 0.018);
	COLOR = vec4(base.rgb + nebula_tint.rgb * alpha, base.a);
}
