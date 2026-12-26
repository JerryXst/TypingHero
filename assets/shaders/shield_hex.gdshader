shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 viewport_px = 1.0 / SCREEN_PIXEL_SIZE;
	float radius = max(viewport_px.x / 80.0, 7.0);
	float row_height = radius * 1.7320508;
	vec2 point = SCREEN_UV * viewport_px;
	float row = floor(point.y / row_height);
	point.x += mod(row, 2.0) * radius;
	vec2 local = mod(point, vec2(radius * 2.0, row_height)) - vec2(radius, row_height * 0.5);
	local /= radius;
	float edge_distance = max(abs(local.x) * 0.8660254 + abs(local.y) * 0.5, abs(local.y));
	float line = 1.0 - smoothstep(0.80, 0.89, edge_distance);
	float glow = 1.0 - smoothstep(0.84, 1.10, edge_distance);
	float vignette = 1.0 - smoothstep(0.35, 0.78, length((SCREEN_UV - vec2(0.5)) * vec2(0.8, 1.0)));
	float alpha = (line * 0.52 + glow * (0.06 + vignette * 0.04)) * COLOR.a;
	vec3 tint = COLOR.rgb + vec3(0.18, 0.36, 0.42) * line;
	COLOR = vec4(tint, alpha);
}
