// The ground: each cell's colour comes from the terrain mesh (vertex colour),
// with faint lines on the cell borders of flat tops so you can see the grid.
shader_type spatial;

uniform float cell_size = 4.0;
uniform float line_width = 0.05;
// How much darker the grid lines are than the ground.
uniform float line_darkening = 0.78;
// Optional colour overlay (for example land value), one pixel per cell.
uniform sampler2D overlay_texture : source_color, filter_linear, repeat_disable;
uniform float overlay_strength = 0.0;
uniform float map_size = 1024.0;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Vertex colours are picked in sRGB (like the colour picker): convert to linear.
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	// Distance in metres to the nearest cell border.
	vec2 to_line = abs(fract(world_position.xz / cell_size + 0.5) - 0.5) * cell_size;
	float distance_to_line = min(to_line.x, to_line.y);
	float blur = fwidth(distance_to_line) * 1.5;
	float line = (1.0 - smoothstep(line_width, line_width + blur, distance_to_line)) * step(0.5, world_normal.y);
	vec3 color = mix(base, base * line_darkening, line * 0.7);
	if (overlay_strength > 0.0) {
		vec3 overlay = texture(overlay_texture, world_position.xz / map_size).rgb;
		color = mix(color, overlay, overlay_strength * 0.8);
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
