// Grass with faint lines on the cell borders, so you can see the building grid.
shader_type spatial;

uniform vec4 grass_color : source_color = vec4(0.36, 0.6, 0.3, 1.0);
uniform vec4 line_color : source_color = vec4(0.27, 0.48, 0.22, 1.0);
uniform float cell_size = 4.0;
uniform float line_width = 0.05;
// Optional colour overlay (for example land value), one pixel per cell.
uniform sampler2D overlay_texture : source_color, filter_linear, repeat_disable;
uniform float overlay_strength = 0.0;
uniform float map_size = 256.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Distance in metres to the nearest cell border.
	vec2 to_line = abs(fract(world_position.xz / cell_size + 0.5) - 0.5) * cell_size;
	float distance_to_line = min(to_line.x, to_line.y);
	float blur = fwidth(distance_to_line) * 1.5;
	float line = 1.0 - smoothstep(line_width, line_width + blur, distance_to_line);
	vec3 color = mix(grass_color.rgb, line_color.rgb, line * 0.7);
	if (overlay_strength > 0.0) {
		vec3 overlay = texture(overlay_texture, world_position.xz / map_size).rgb;
		color = mix(color, overlay, overlay_strength * 0.8);
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
