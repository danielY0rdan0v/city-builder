shader_type spatial;
// The flashing "no power" icon. Each MultiMesh instance is one icon; the quad
// always faces the camera and blinks with TIME, so nothing runs per frame in
// GDScript.
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform sampler2D icon : source_color, filter_linear_mipmap;
// Blinks per second.
uniform float blink_hz = 1.2;
// Opacity at the dim part of the blink.
uniform float min_alpha : hint_range(0.0, 1.0) = 0.25;

void vertex() {
	// Billboard: keep the instance's position, take the camera's rotation.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec4 c = texture(icon, UV);
	float wave = 0.5 + 0.5 * sin(TIME * TAU * blink_hz);
	ALBEDO = c.rgb;
	ALPHA = c.a * mix(min_alpha, 1.0, smoothstep(0.3, 0.7, wave));
}
