shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * vec2(1.0, 0.82);
	float radius = length(centered);
	float core = exp(-radius * 6.2);
	float ring = exp(-pow((radius - 0.34) * 18.0, 2.0));
	float scan = pow(max(0.0, 1.0 - abs(UV.y - 0.5) * 2.0), 5.0);
	float alpha = (0.82 * core + 0.24 * ring + 0.10 * scan) * COLOR.a;
	vec3 tint = mix(COLOR.rgb, vec3(1.0, 0.38, 0.10), clamp(core * 0.58 + ring * 0.24, 0.0, 1.0));
	COLOR = vec4(tint, alpha);
}
